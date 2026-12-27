"""Tests for scripts/storage-scan.py (item_181). Run: python3 -m unittest discover tests/py

Every test runs on a temp $HOME with its own XDG dirs and only the source files
it writes (--no-user-sources, no shipped list unless asked), so nothing on the
real machine is scanned beyond `du`/`statvfs` of the temp folders."""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

_p = pathlib.Path(__file__).resolve().parents[2] / "scripts" / "storage-scan.py"
_spec = importlib.util.spec_from_file_location("storage_scan", _p)
ss = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ss)

MB = 1024 * 1024


def blob(path, size):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f:
        f.write(os.urandom(size))           # real blocks, so du agrees with the size


class TempHome(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.realpath(self.tmp.name)
        env = {"HOME": self.home, "XDG_CACHE_HOME": "", "XDG_DATA_HOME": "",
               "XDG_CONFIG_HOME": "", "XDG_STATE_HOME": "", "UV_CACHE_DIR": ""}
        self.env = mock.patch.dict(os.environ, env)
        self.env.start()
        for k in [k for k in os.environ if k.startswith("XDG_") and k.endswith("_DIR")]:
            del os.environ[k]
        ss.setup_env()
        self.outside = mock.patch.object(ss, "OUTSIDE", ())     # no walk of the real /usr
        self.outside.start()

    def tearDown(self):
        self.outside.stop()
        self.env.stop()
        self.tmp.cleanup()

    def h(self, rel):
        return os.path.join(self.home, rel)

    def sources(self, items, name="extra.json"):
        f = self.h(name)
        with open(f, "w") as fh:
            json.dump({"sources": items}, fh)
        return f

    def scan(self, *args, shipped=False):
        argv = ["--no-user-sources", "--timeout", "20"] + list(args)
        out = io.StringIO()
        target = ss.SHIPPED if shipped else self.h("none.json")
        with mock.patch.object(ss, "SHIPPED", target), contextlib.redirect_stdout(out):
            code = ss.main(argv)
        return code, json.loads(out.getvalue())


class SourceFormat(TempHome):
    def test_check_source(self):
        ok = {"id": "x", "label": "X", "path": "~/x", "tier": "safe", "action": "remove"}
        self.assertIsNone(ss.check_source(ok))
        self.assertIn("tier", ss.check_source(dict(ok, tier="maybe")))
        self.assertIn("action", ss.check_source(dict(ok, action="shred")))
        self.assertIn("needs a command", ss.check_source(dict(ok, action="command")))
        self.assertIn("no path", ss.check_source({k: v for k, v in ok.items() if k != "path"}))
        self.assertIn("no label", ss.check_source(dict(ok, label="")))
        self.assertIn("children", ss.check_source(dict(ok, action="open", children={})))
        self.assertIn("object", ss.check_source(dict(ok, children=True)))
        self.assertIsNone(ss.check_source({"id": "x", "disabled": True}), "a disabling stub needs only the id")
        self.assertIsNone(ss.check_source({"id": "c", "label": "C", "tier": "review", "action": "command",
                                           "command": "true"}), "a command source needs no path")

    def test_merge_override_disable_and_errors(self):
        a = self.sources([{"id": "one", "label": "One", "path": "~/a", "tier": "safe", "action": "remove"},
                          {"id": "two", "label": "Two", "path": "~/b", "tier": "safe", "action": "remove"}], "a.json")
        b = self.sources([{"id": "one", "label": "Mine", "path": "~/c", "tier": "review", "action": "trash"},
                          {"id": "two", "disabled": True},
                          {"id": "bad", "label": "Bad", "tier": "nope", "action": "remove", "path": "~/d"}], "b.json")
        broken = self.h("broken.json")
        pathlib.Path(broken).write_text("{not json")
        errors = []
        got = ss.load_sources([a, b, broken, self.h("missing.json")], errors)
        self.assertEqual([s["id"] for s in got], ["one"])
        self.assertEqual(got[0]["label"], "Mine", "a later file replaces the same id")
        self.assertEqual(len(errors), 2, errors)
        self.assertTrue(any("bad: tier" in e for e in errors))
        self.assertTrue(any("broken.json" in e for e in errors))

    def test_candidates_expand_glob_and_unset_vars(self):
        for d in (".cdx/profiles/.a.remove.1", ".cdx/profiles/.b.remove.2", ".cdx/profiles/keep"):
            os.makedirs(self.h(d))
        s = {"path": "~/.cdx/profiles/.*.remove.*", "glob": True}
        self.assertEqual([os.path.basename(p) for p in ss.candidates(s)], [".a.remove.1", ".b.remove.2"])
        os.makedirs(self.h(".cache/uv"))
        self.assertEqual(ss.candidates({"paths": ["$UV_CACHE_DIR", "$XDG_CACHE_HOME/uv"]}), [self.h(".cache/uv")],
                         "an empty XDG_CACHE_HOME means ~/.cache; an unset variable drops the path")
        self.assertEqual(ss.candidates({"path": "~/nothing"}), [])

    def test_commands_are_quoted(self):
        p = self.h("odd name; rm -rf ~")
        self.assertEqual(ss.commands_for({"action": "remove"}, [p]), ["rm -rf -- '%s'" % p])
        self.assertEqual(ss.commands_for({"action": "trash"}, [p]), ["gio trash -- '%s'" % p])
        self.assertEqual(ss.commands_for({"action": "command", "command": "uv cache clean --cache-dir {path}"},
                                         ["/a", "/b c"]),
                         ["uv cache clean --cache-dir /a", "uv cache clean --cache-dir '/b c'"])
        self.assertEqual(ss.commands_for({"action": "command", "command": "tool gc"}, ["/x"]), ["tool gc"])
        self.assertEqual(ss.commands_for({"action": "open"}, ["/x"]), [])

    def test_shipped_sources_are_valid(self):
        errors = []
        got = ss.load_sources([str(_p.parent / "storage-sources.json")], errors)
        self.assertEqual(errors, [])
        ids = {s["id"] for s in got}
        for need in ("pacman", "paru", "yay", "journal", "trash", "uv", "pip", "npm", "flatpak",
                     "docker", "snapper", "app-caches", "downloads"):
            self.assertIn(need, ids)
        for s in got:
            if s["action"] in ("remove", "trash"):
                self.assertFalse(s.get("root"), "%s: root sources run a command, never rm" % s["id"])

    def test_shipped_trash_row_empties_without_gio(self):
        """gio trash --empty wedges gvfsd-metadata on a large Trash (dotfiles item_186)."""
        got = ss.load_sources([str(_p.parent / "storage-sources.json")], [])
        trash = next(s for s in got if s["id"] == "trash")
        self.assertNotIn("gio", trash["command"])
        self.assertNotIn("requires", trash)
        blob(self.h(".local/share/Trash/files/big/a"), MB)
        blob(self.h(".local/share/Trash/info/big.trashinfo"), 100)
        _, d = self.scan("--sources", self.sources([trash]))
        self.assertEqual(d["rejected"], [])
        cmds = [c for e in d["entries"] if e["source"] == "trash" for c in e["commands"]]
        self.assertEqual(len(cmds), 1)
        subprocess.run(["sh", "-c", cmds[0]], check=True)
        self.assertTrue(os.path.isdir(self.h(".local/share/Trash")))
        self.assertEqual(os.listdir(self.h(".local/share/Trash")), [])


class Guard(TempHome):
    def test_personal_and_system_paths_are_refused(self):
        for p in ("/", "/usr", "/var/cache", self.home, os.path.dirname(self.home), self.h("Documents"),
                  self.h("Documents/old"), self.h("Downloads"), self.h(".config"), self.h(".ssh"),
                  self.h(".cache"), self.h(".local/share")):
            self.assertIsNotNone(ss.personal_reason(p), p)
        for p in (self.h(".ssh/id_rsa"), self.h(".gnupg/private-keys-v1.d"), self.h(".config/zen"),
                  self.h(".local/bin/tool"), "/home/someone-else/cache", "/root/.cache"):
            self.assertIsNotNone(ss.personal_reason(p), "%s: inside a kept folder" % p)
        for p in (self.h(".cache/zen"), self.h(".npm/_cacache"), self.h(".local/share/Trash"), "/var/cache/pacman/pkg"):
            self.assertIsNone(ss.personal_reason(p), p)

    def test_children_base_must_be_a_cache_area(self):
        blob(self.h("Projects/code/a"), 2 * MB)
        blob(self.h("dev/a"), 2 * MB)
        blob(self.h(".local/share/app/x/a"), 2 * MB)
        f = self.sources([
            {"id": "h", "label": "Home", "path": "~", "tier": "safe", "action": "remove", "children": {}},
            {"id": "data", "label": "Data", "path": "$XDG_DATA_HOME", "tier": "review", "action": "trash",
             "children": {}},
            {"id": "app", "label": "App", "path": "$XDG_DATA_HOME/app", "tier": "review", "action": "trash",
             "children": {}}])
        _, d = self.scan("--sources", f)
        self.assertEqual([e["source"] for e in d["entries"]], ["app"])
        self.assertEqual(sorted(r["id"] for r in d["rejected"]), ["data", "h"])
        self.assertNotIn("safe", [c.get("tier") for c in d["tree"]["children"] if c["name"] in ("Projects", "dev")],
                         "a refused base colours nothing")

    def test_a_command_given_the_path_is_guarded(self):
        f = self.sources([{"id": "c", "label": "C", "path": "~", "tier": "safe", "action": "command",
                           "command": "tool clean --dir {path}"}])
        _, d = self.scan("--sources", f)
        self.assertEqual(d["entries"], [])
        self.assertEqual([r["id"] for r in d["rejected"]], ["c"])

    def test_detail_command_quotes_the_path(self):
        os.makedirs(self.h("junk/a;touch pwned"))
        f = self.sources([{"id": "g", "label": "{name}", "path": "~/junk/*", "glob": True, "tier": "review",
                           "action": "trash", "detail_command": "echo {name}"}])
        _, d = self.scan("--sources", f)
        self.assertEqual(d["entries"][0]["detail"], "a;touch pwned")
        self.assertFalse(os.path.exists("pwned") or os.path.exists(self.h("pwned")))

    def test_user_dirs_file_adds_folders(self):
        cfg = self.h(".config")
        os.makedirs(cfg)
        pathlib.Path(cfg, "user-dirs.dirs").write_text('XDG_PROJECTS_DIR="$HOME/Projects"\nXDG_MUSIC_DIR="$HOME"\n')
        self.assertIn("personal folder", ss.personal_reason(self.h("Projects/x")))
        self.assertIsNone(ss.personal_reason(self.h("Music")), "a user dir set to $HOME is not a folder of its own")

    def test_a_personal_source_is_rejected_not_offered(self):
        blob(self.h("Documents/thesis.pdf"), MB)
        blob(self.h(".cache/app/x"), MB)
        f = self.sources([
            {"id": "evil", "label": "Docs", "path": "$XDG_DOCUMENTS_DIR", "tier": "safe", "action": "remove"},
            {"id": "evil2", "label": "Home", "path": "~", "tier": "safe", "action": "trash"},
            {"id": "ok", "label": "App", "path": "~/.cache/app", "tier": "safe", "action": "remove"},
            {"id": "dl", "label": "Downloads", "path": "$XDG_DOCUMENTS_DIR", "tier": "review", "action": "open"}])
        _, d = self.scan("--sources", f)
        self.assertEqual(sorted(e["source"] for e in d["entries"]), ["dl", "ok"])
        self.assertEqual(sorted(r["id"] for r in d["rejected"]), ["evil", "evil2"])
        for e in d["entries"]:
            for c in e["commands"]:
                self.assertNotIn("Documents", c)


class Entries(TempHome):
    def test_user_source_appears_with_size_cost_and_flags(self):
        blob(self.h(".cdx/shared-cache/uv/a"), 2 * MB)
        blob(self.h(".cdx/profiles/.old.remove.abc/x"), 3 * MB)
        blob(self.h(".cdx/profiles/.new.remove.def/x"), MB)
        blob(self.h(".pkgs/p"), MB)
        f = self.sources([
            {"id": "cdx", "label": "Old cdx profile {name}", "path": "~/.cdx/profiles/.*.remove.*", "glob": True,
             "tier": "review", "action": "trash", "cost": "Left over from {mtime}"},
            {"id": "uv-cdx", "label": "uv cache (cdx)", "path": "~/.cdx/shared-cache/uv", "tier": "safe",
             "action": "remove", "cost": "Downloads again"},
            {"id": "pac", "label": "pkgs", "path": self.h(".pkgs"), "tier": "safe", "action": "command",
             "command": "paccache -rk2", "root": True, "upto": True, "size": "none"}])
        _, d = self.scan("--sources", f)
        by = {e["id"]: e for e in d["entries"]}
        self.assertEqual(set(by), {"cdx:.old.remove.abc", "cdx:.new.remove.def", "uv-cdx", "pac"})
        old = by["cdx:.old.remove.abc"]
        self.assertEqual(old["label"], "Old cdx profile .old.remove.abc")
        self.assertGreaterEqual(old["bytes"], 3 * MB)
        self.assertRegex(old["cost"], r"Left over from \d{4}-\d\d-\d\d")
        self.assertFalse(old["checked"], "review rows start unticked")
        self.assertTrue(old["user"])
        self.assertTrue(by["uv-cdx"]["checked"], "safe rows with a size start ticked")
        self.assertTrue(by["pac"]["root"] and by["pac"]["upto"])
        self.assertIsNone(by["pac"]["bytes"])
        self.assertFalse(by["pac"]["checked"], "a row without a size is never pre-ticked")
        tiers = [e["tier"] for e in d["entries"]]
        self.assertEqual(tiers, sorted(tiers, key=ss.TIERS.index), "safe rows first")

    def test_children_group_skips_paths_other_sources_own(self):
        blob(self.h(".cache/big/a"), 3 * MB)
        blob(self.h(".cache/small/a"), MB // 4)
        blob(self.h(".cache/paru/clone/pkg"), 2 * MB)
        blob(self.h(".cache/paru/other"), 2 * MB)
        blob(self.h(".cache/skip/a"), 3 * MB)
        f = self.sources([
            {"id": "caches", "label": "App caches", "path": "$XDG_CACHE_HOME", "tier": "safe", "action": "remove",
             "children": {"min_bytes": MB, "exclude": ["$XDG_CACHE_HOME/skip"]}},
            {"id": "paru", "label": "paru", "path": "$XDG_CACHE_HOME/paru/clone", "tier": "safe", "action": "remove"}])
        _, d = self.scan("--sources", f)
        by = {e["id"]: e for e in d["entries"]}
        self.assertEqual(by["caches"]["paths"], [self.h(".cache/big")],
                         "paru holds another source's folder, small is under min_bytes, skip is excluded")
        self.assertEqual(by["caches"]["detail"], "big")
        self.assertIn("paru", by)

    def test_a_nested_path_is_counted_once(self):
        blob(self.h(".cache/tool/sub/a"), 2 * MB)
        f = self.sources([
            {"id": "outer", "label": "O", "path": "~/.cache/tool", "tier": "safe", "action": "remove"},
            {"id": "inner", "label": "I", "path": "~/.cache/tool/sub", "tier": "safe", "action": "remove"}])
        _, d = self.scan("--sources", f)
        self.assertEqual([e["id"] for e in d["entries"]], ["outer"])

    def test_requires_hides_missing_tools(self):
        f = self.sources([{"id": "fp", "label": "Flatpak", "requires": "no-such-tool-xyz", "size": "none",
                           "tier": "safe", "action": "command", "command": "true"}])
        _, d = self.scan("--sources", f)
        self.assertEqual(d["entries"], [])


class Tree(TempHome):
    def setUp(self):
        super().setUp()
        blob(self.h("Projects/a/big.bin"), 4 * MB)
        blob(self.h("Projects/b/mid.bin"), 2 * MB)
        blob(self.h("Documents/doc.pdf"), MB)
        blob(self.h(".cache/zen/c"), 3 * MB)
        blob(self.h("loose.iso"), 2 * MB)
        for i in range(30):
            blob(self.h("many/d%02d/f" % i), 8192 * (i + 1))

    def test_sizes_add_up_and_tiers_colour_the_tree(self):
        f = self.sources([{"id": "caches", "label": "App caches", "path": "$XDG_CACHE_HOME", "tier": "safe",
                           "action": "remove", "children": {"min_bytes": 1}}])
        _, d = self.scan("--sources", f)
        t = d["tree"]
        self.assertTrue(t["complete"])
        self.assertEqual(t["path"], self.home)
        self.assertEqual(sum(c["bytes"] for c in t["children"]), t["bytes"], "children cover the folder exactly")
        names = [c["name"] for c in t["children"]]
        self.assertEqual(names[0], "Projects", "largest first")
        self.assertIn("loose.iso", names, "the top folder names its own files")
        by = {c["name"]: c for c in t["children"]}
        self.assertEqual(by["loose.iso"]["kind"], "file")
        self.assertEqual(by["Documents"]["tier"], "personal")
        zen = next(c for c in by[".cache"]["children"] if c["name"] == "zen")
        self.assertEqual(zen["tier"], "safe")
        many = by["many"]["children"]
        more = [c for c in many if c["kind"] == "more"]
        self.assertEqual(len(more), 1, "past the kept children the rest is one box")
        self.assertEqual(more[0]["name"], "%d more folders" % (30 - ss.KEEP[1]))
        self.assertEqual(sum(c["bytes"] for c in many), by["many"]["bytes"])

    def test_scoped_tree_has_no_entries(self):
        code, d = self.scan("--tree", self.h("Projects"), "--depth", "2")
        self.assertEqual(code, 0)
        self.assertNotIn("entries", d)
        self.assertEqual([c["name"] for c in d["tree"]["children"]], ["a", "b"])
        a = d["tree"]["children"][0]
        self.assertGreaterEqual(a["bytes"], 4 * MB)
        self.assertNotIn("children", a, "below the top folder only subfolders get boxes")
        code, d = self.scan("--tree", self.h("nope"))
        self.assertEqual(code, 1)
        self.assertIn("no such folder", d["error"])

    def test_depth_limits_nesting(self):
        _, d = self.scan("--depth", "1")
        self.assertTrue(all("children" not in c for c in d["tree"]["children"]))


class Partial(TempHome):
    def test_timeout_keeps_what_du_printed(self):
        real = subprocess.run

        def slow(cmd, **kw):
            if cmd[:3] == ["du", "-x", "-B1"] and "--max-depth=3" in cmd:
                raise subprocess.TimeoutExpired(cmd, 1, output=b"100\t%s/x/y\n300\t%s/x\n" % (
                    self.home.encode(), self.home.encode()))
            return real(cmd, **kw)

        with mock.patch.object(ss.subprocess, "run", side_effect=slow):
            _, d = self.scan()
        self.assertTrue(d["partial"])
        self.assertFalse(d["tree"]["complete"])
        self.assertEqual(d["tree"]["bytes"], 300, "a missing parent line is the sum of what was printed")

    def test_root_mode_is_free_space_only(self):
        _, d = self.scan("--root")
        self.assertEqual(set(d), {"version", "generated", "root"})
        r = d["root"]
        self.assertGreater(r["size"], 0)
        self.assertAlmostEqual(r["free_pct_exact"] + r["used_pct_exact"], 100, places=1)
        self.assertEqual(r["free_pct"], int(r["free"] * 100 // r["size"]))
        self.assertLessEqual(abs(r["used_pct"] - r["used_pct_exact"]), 0.51, "nearest whole percent")

    def test_bad_mount_reports_an_error(self):
        code, d = self.scan("--root", "--mount", self.h("no-such-mount"))
        self.assertEqual(code, 1)
        self.assertIn("cannot read free space", d["error"])


class DiskSize(TempHome):
    """bytes is what the delete gives back, not the size of the files."""

    def total(self, *ext, ratio=None):
        rows = [(phys, n, flags, kept, ("f", 0)) for phys, n, flags, kept in ext]
        return ss.sum_extents(rows, ratio or (lambda places: self.fail("nothing is compressed")))

    def test_sum_extents_plain_shared_and_repeated(self):
        self.assertEqual(self.total((0, 10 * MB, 0, False), (50 * MB, 4 * MB, ss.FE_SHARED, False)),
                         (10 * MB, 4 * MB, False), "a shared extent stays in use")
        self.assertEqual(self.total((0, MB, 0, False), (0, MB, 0, False)), (MB, 0, False),
                         "an extent two files use counts once")
        two = [(0, MB, ss.FE_SHARED, False, ("a", 0)), (0, MB, ss.FE_SHARED, False, ("b", 0))]
        self.assertEqual(ss.sum_extents(two), (MB, 0, True), "both copies are in the set")
        self.assertEqual(ss.sum_extents(two, snapshots=True), (0, MB, False), "a snapshot may have it too")
        self.assertEqual(self.total((0, MB, 0, True)), (0, MB, False), "a file linked elsewhere")
        self.assertEqual(self.total((0, 300, ss.FE_INLINE, False), (0, 200, ss.FE_NO_PLACE, False)),
                         (200, 0, False), "inline data uses no data block")
        self.assertEqual(self.total(), (0, 0, False))

    def test_sum_extents_compressed(self):
        z = ss.FE_ENCODED
        ext = [(0, 8 * MB, z, False), (9 * MB, 4 * MB, z | ss.FE_SHARED, False), (20 * MB, MB, 0, False)]
        self.assertEqual(self.total(*ext, ratio=lambda places: 0.25), (3 * MB, MB, True))
        self.assertEqual(self.total(*ext, ratio=lambda places: None), (9 * MB, 4 * MB, True),
                         "no sample could be read: the unpacked size")

    def test_packed_ratio_repacks_a_sample(self):
        blob(self.h("random"), MB)
        pathlib.Path(self.h("text")).write_bytes(b"archeotech " * (MB // 11 + 1))
        chunk = 128 * 1024
        self.assertEqual(ss.packed_ratio([(self.h("random"), 0, chunk)]), 1, "never more than unpacked")
        self.assertEqual(ss.packed_ratio([(self.h("text"), 0, chunk)]), 4096 / chunk, "whole 4K blocks")
        self.assertIsNone(ss.packed_ratio([(self.h("gone"), 0, chunk)]))

    def test_hard_link_outside_the_set_is_held(self):
        blob(self.h("c/a"), 2 * MB)
        blob(self.h("c/b"), MB)
        os.link(self.h("c/a"), self.h("keep"))
        os.link(self.h("c/b"), self.h("c/b2"))
        freed, held, _ = ss.disk_size([self.h("c")], ss.Clock(20))
        self.assertAlmostEqual(freed, MB, delta=MB // 8)
        self.assertAlmostEqual(held, 2 * MB, delta=MB // 8)

    def test_sparse_file_counts_its_blocks(self):
        os.makedirs(self.h("c"))
        with open(self.h("c/sparse"), "wb") as f:
            f.truncate(50 * MB)
        self.assertLess(ss.disk_size([self.h("c")], ss.Clock(20))[0], MB)

    def test_missing_or_late(self):
        self.assertIsNone(ss.disk_size([self.h("nope")], ss.Clock(20))[0])
        self.assertIsNone(ss.disk_size([self.home], ss.Clock(0))[0])

    def test_btrfs_reflink_and_compression(self):
        with tempfile.TemporaryDirectory(dir="/var/tmp") as d:
            a, b, z = (os.path.join(d, n) for n in ("a", "b", "z"))
            fstype = subprocess.run(["stat", "-f", "-c", "%T", d], capture_output=True, text=True).stdout.strip()
            if fstype != "btrfs":
                self.skipTest("needs btrfs, /var/tmp is " + fstype)
            blob(a, 4 * MB)
            subprocess.run(["cp", "--reflink=always", a, b], check=True)
            open(z, "w").close()
            subprocess.run(["chattr", "+c", z], check=True)
            pathlib.Path(z).write_bytes(b"archeotech " * (8 * MB // 11))
            for p in (a, z):
                fd = os.open(p, os.O_RDONLY)
                os.fsync(fd)
                os.close(fd)
            freed, held, _ = ss.disk_size([a], ss.Clock(20))
            self.assertEqual((freed, held), (0, 4 * MB), "its copy keeps the data")
            with mock.patch.object(ss, "_snapshot_devs", set()):
                self.assertEqual(ss.disk_size([a, b], ss.Clock(20))[:2], (4 * MB, 0), "both copies go")
            freed, _, approx = ss.disk_size([z], ss.Clock(20))
            self.assertLess(freed, MB, "8 MB of repeated text packs to almost nothing")
            self.assertTrue(approx)

    def entry(self, **kw):
        s = dict({"id": "x", "label": "X", "path": self.h(".pkgs"), "tier": "safe", "action": "command",
                  "command": "true"}, **kw)
        self.assertIsNone(ss.check_source(s))
        _, d = self.scan("--sources", self.sources([s]))
        return d["entries"][0]

    def test_files_command_sizes_only_what_goes(self):
        blob(self.h(".pkgs/new"), 4 * MB)
        blob(self.h(".pkgs/old one"), MB)
        e = self.entry(files_command="printf '%s\\0' \"$HOME/.pkgs/old one\"")
        self.assertAlmostEqual(e["bytes"], MB, delta=MB // 8)
        self.assertFalse(e["upto"])
        e = self.entry(files_command="true")
        self.assertEqual((e["bytes"], e["checked"]), (0, False), "nothing to delete: 0 and not ticked")
        e = self.entry(files_command="false")
        self.assertGreaterEqual(e["bytes"], 5 * MB)
        self.assertTrue(e["upto"], "the list failed: the folder is only a ceiling")

    def test_shipped_pacman_list_command_prints_the_files(self):
        """paccache -q hides the list in a dry run, which read as "nothing to delete"."""
        with open(_p.parent / "storage-sources.json") as f:
            cmd = next(s for s in json.load(f)["sources"] if s["id"] == "pacman")["files_command"]
        if not shutil.which("paccache"):
            self.assertNotIn("q", "".join(re.findall(r" -(\w+)", cmd)))
            self.skipTest("needs paccache")
        cache = self.h("pkg")
        os.makedirs(cache)
        for v in "1234":
            r = self.h("r")
            os.makedirs(r, exist_ok=True)
            pathlib.Path(r, ".PKGINFO").write_text("pkgname = zz-test\npkgver = %s-1\narch = any\n" % v)
            subprocess.run(["tar", "-cf", os.path.join(cache, "zz-test-%s-1-any.pkg.tar" % v), "-C", r, ".PKGINFO"],
                           check=True)
        got = ss.files_from(cmd.split("&&")[0].strip() + " -c '%s'" % cache, ss.Clock(20))
        self.assertEqual([os.path.basename(p) for p in got], ["zz-test-1-1-any.pkg.tar", "zz-test-2-1-any.pkg.tar"])

    def test_keep_bytes(self):
        blob(self.h(".pkgs/log"), 4 * MB)
        self.assertAlmostEqual(self.entry(keep_bytes=MB, upto=True)["bytes"], 3 * MB, delta=MB // 8)
        e = self.entry(keep_bytes=9 * MB, upto=True)
        self.assertEqual((e["bytes"], e["upto"], e["checked"]), (0, False, False))
        self.assertIn("keep_bytes", ss.check_source({"id": "x", "label": "X", "path": "~/x", "tier": "safe",
                                                     "action": "remove", "keep_bytes": "500M"}))

    def test_held_by_names_snapshots(self):
        blob(self.h("c/a"), MB)
        dev = os.stat(self.home).st_dev
        with mock.patch.object(ss, "_snapshot_devs", {dev}):
            self.assertEqual(ss.held_by([self.h("c")]), "snapshots")
        with mock.patch.object(ss, "_snapshot_devs", set()):
            self.assertEqual(ss.held_by([self.h("c")]), "other files")


class Run(TempHome):
    """--run (item_182): what the panel confirmed is planned again; only commands
    the fresh plan produces run, admin ones first behind one wrapper call."""

    def run_(self, entries, src, pkexec="env"):
        out = io.StringIO()
        argv = ["--no-user-sources", "--sources", src, "--run", json.dumps({"entries": entries})]
        with mock.patch.object(ss, "SHIPPED", self.h("none.json")), \
                mock.patch.dict(os.environ, {"STORAGE_SCAN_PKEXEC": pkexec}), \
                contextlib.redirect_stdout(out):
            code = ss.main(argv)
        lines = [json.loads(l) for l in out.getvalue().splitlines()]
        done = {l["id"]: l for l in lines if l["event"] == "done"}
        return code, lines, done, lines[-1]

    def setUp(self):
        super().setUp()
        self.log = self.h("ran.log")
        blob(self.h(".cache/junk/a"), MB)
        self.src = self.sources([
            {"id": "junk", "label": "Junk", "path": "~/.cache/junk", "tier": "safe", "action": "remove"},
            {"id": "sys", "label": "Sys", "path": self.h(".pkgs"), "tier": "safe", "action": "command",
             "command": "echo sys >> '%s'" % self.log, "root": True, "size": "none"},
            {"id": "look", "label": "Look", "path": "~/.cache", "tier": "review", "action": "open"}])
        os.makedirs(self.h(".pkgs"))
        _, scan = self.scan("--sources", self.src)
        self.by = {e["id"]: e for e in scan["entries"]}

    def ask(self, *ids):
        return [{"id": i, "commands": self.by[i]["commands"]} for i in ids]

    def test_runs_admin_first_then_user_and_reports(self):
        code, lines, done, res = self.run_(self.ask("junk", "sys"), self.src)
        self.assertEqual(code, 0)
        self.assertTrue(done["junk"]["ok"] and done["sys"]["ok"], lines)
        self.assertFalse(os.path.exists(self.h(".cache/junk")))
        self.assertEqual(pathlib.Path(self.log).read_text(), "sys\n")
        order = [l["id"] for l in lines if l["event"] == "start"]
        self.assertEqual(order, ["sys", "junk"])
        self.assertEqual(res["event"], "result")
        self.assertTrue(res["ok"])
        self.assertEqual(res["failed"], 0)
        self.assertIn("free", res["after"])

    def test_a_command_the_plan_does_not_produce_never_runs(self):
        code, _, done, res = self.run_([{"id": "junk", "commands": ["rm -rf -- '%s'" % self.home]}], self.src)
        self.assertIn("changed since the scan", done["junk"]["error"])
        self.assertTrue(os.path.isdir(self.home) and os.path.exists(self.h(".cache/junk/a")))
        self.assertFalse(res["ok"])

    def test_an_entry_gone_since_the_scan_is_refused(self):
        _, _, done, _ = self.run_([{"id": "nope", "commands": ["true"]}], self.src)
        self.assertIn("rescan", done["nope"]["error"])

    def test_open_entries_run_nothing(self):
        _, _, done, _ = self.run_([{"id": "look", "commands": []}], self.src)
        self.assertFalse(done["look"]["ok"])
        self.assertTrue(os.path.exists(self.h(".cache/junk/a")))

    def test_a_cancelled_password_prompt_is_reported_and_user_jobs_still_run(self):
        _, _, done, res = self.run_(self.ask("junk", "sys"), self.src, pkexec="sh -c 'exit 126' x")
        self.assertEqual(done["sys"]["error"], "password prompt cancelled")
        self.assertFalse(os.path.exists(self.log))
        self.assertTrue(done["junk"]["ok"])
        self.assertEqual(res["failed"], 1)

    def test_a_failing_admin_command_names_its_error(self):
        src = self.sources([{"id": "bad", "label": "Bad", "path": self.h(".pkgs"), "tier": "safe",
                             "action": "command", "command": "echo nope >&2; exit 3", "root": True,
                             "size": "none"}], "bad.json")
        _, _, done, _ = self.run_([{"id": "bad", "commands": ["echo nope >&2; exit 3"]}], src)
        self.assertFalse(done["bad"]["ok"])
        self.assertEqual(done["bad"]["error"], "nope")

    def test_balance_is_a_fixed_command(self):
        jobs, refused = ss.run_jobs([], [ss.BALANCE, {"id": "@balance", "commands": ["rm -rf /"]}],
                                    ss.Clock(5), [])
        self.assertEqual(jobs, [("@balance", True, ss.BALANCE["commands"])])
        self.assertEqual(len(refused), 1)

    def test_a_bad_request_is_an_error(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(ss.main(["--no-user-sources", "--run", "{not json"]), 2)
        self.assertFalse(json.loads(out.getvalue())["ok"])


class ShippedSources(TempHome):
    """Every shipped cleanup source, run for real on throwaway data: it deletes what
    its row says, nothing else. System tools that act on the machine (docker, snapper,
    flatpak) are stand-ins; paccache and journalctl are pointed at a temp folder."""

    def setUp(self):
        super().setUp()
        with open(ss.SHIPPED) as f:
            self.shipped = {s["id"]: s for s in json.load(f)["sources"]}
        self.bin = self.h("bin")
        os.makedirs(self.bin)

    def tool(self, name, body):
        p = os.path.join(self.bin, name)
        pathlib.Path(p).write_text("#!/bin/sh\necho \"%s $*\" >> '%s'\n%s\n" % (name, self.h("calls"), body))
        os.chmod(p, 0o755)

    def calls(self):
        p = pathlib.Path(self.h("calls"))
        return p.read_text().splitlines() if p.exists() else []

    def run_row(self, source, before_run=None):
        """(scan entry, done line) of one source."""
        src = self.sources([source], "one.json")
        with mock.patch.dict(os.environ, {"PATH": self.bin + ":" + os.environ["PATH"], "STORAGE_SCAN_PKEXEC": "env"}):
            _, d = self.scan("--sources", src)
            e = next(e for e in d["entries"] if e["source"] == source["id"])
            if before_run:
                before_run()
            out = io.StringIO()
            with mock.patch.object(ss, "SHIPPED", self.h("none.json")), contextlib.redirect_stdout(out):
                ss.main(["--no-user-sources", "--sources", src, "--run",
                         json.dumps({"entries": [{"id": e["id"], "commands": e["commands"]}]})])
        lines = [json.loads(l) for l in out.getvalue().splitlines()]
        return e, next(l for l in lines if l["event"] == "done")

    def test_every_source_has_a_test(self):
        self.assertEqual(set(self.shipped), {"pacman", "paru", "yay", "journal", "trash", "uv", "pip", "npm", "cargo",
                                             "go-build", "flatpak", "docker", "snapper", "app-caches", "downloads"})

    def test_folder_caches(self):
        for sid, rel in (("paru", ".cache/paru/clone"), ("yay", ".cache/yay"), ("pip", ".cache/pip"),
                         ("npm", ".npm/_cacache"), ("cargo", ".cargo/registry/cache"), ("go-build", ".cache/go-build")):
            with self.subTest(sid):
                blob(self.h(rel + "/d/a"), MB)
                blob(self.h(os.path.dirname(rel) + "/keep"), 4096)
                e, done = self.run_row(self.shipped[sid])
                self.assertAlmostEqual(e["bytes"], MB, delta=MB // 8)
                self.assertTrue(done["ok"], done)
                self.assertAlmostEqual(done["expected"], MB, delta=MB // 8)
                self.assertFalse(os.path.exists(self.h(rel)))
                self.assertTrue(os.path.exists(self.h(os.path.dirname(rel) + "/keep")))

    def test_trash(self):
        for d in ("files", "info", "expunged"):
            blob(self.h(".local/share/Trash/%s/a" % d), MB)
        e, done = self.run_row(self.shipped["trash"])
        self.assertAlmostEqual(e["bytes"], 3 * MB, delta=MB // 4)
        self.assertTrue(done["ok"], done)
        self.assertEqual(os.listdir(self.h(".local/share/Trash")), [])

    @unittest.skipUnless(shutil.which("uv"), "needs uv")
    def test_uv(self):
        blob(self.h(".cache/uv/archive-v0/x/a"), MB)
        with open(self.h(".cache/uv/CACHEDIR.TAG"), "w") as f:      # uv refuses a folder without it
            f.write("Signature: 8a477f597d28d172789f06886806bc55")
        del os.environ["UV_CACHE_DIR"]      # uv reads an empty value as a usage error
        _, done = self.run_row(self.shipped["uv"])
        self.assertTrue(done["ok"], done)
        self.assertFalse(os.path.exists(self.h(".cache/uv/archive-v0/x/a")))

    def test_app_caches_run_after_one_shrank_and_one_went(self):
        for n in ("one", "two", "three"):
            blob(self.h(".cache/%s/a" % n), 2 * MB)
        s = dict(self.shipped["app-caches"], children={"min_bytes": MB, "max": 8, "group": True})

        def meanwhile():
            os.truncate(self.h(".cache/one/a"), 10)
            shutil.rmtree(self.h(".cache/two"))
            blob(self.h(".cache/new/a"), 2 * MB)
        e, done = self.run_row(s, meanwhile)
        self.assertEqual(len(e["commands"]), 3)
        self.assertTrue(done["ok"], done)
        self.assertEqual(os.listdir(self.h(".cache")), ["new"], "only what was confirmed goes")
        self.assertAlmostEqual(done["expected"], 2 * MB, delta=MB // 8)

    @unittest.skipUnless(shutil.which("paccache"), "needs paccache")
    def test_pacman(self):
        cache, r = self.h("pkg"), self.h("r")
        os.makedirs(cache)
        os.makedirs(r)
        blob(os.path.join(r, "data"), MB)
        for v in "1234":
            pathlib.Path(r, ".PKGINFO").write_text("pkgname = zz-test\npkgver = %s-1\narch = any\n" % v)
            subprocess.run(["tar", "-cf", os.path.join(cache, "zz-test-%s-1-any.pkg.tar" % v), "-C", r,
                            ".PKGINFO", "data"], check=True)
        # Only the "keep 2" half: the other one asks the real package database.
        s = dict(self.shipped["pacman"], path=cache)
        for k in ("command", "files_command"):
            s[k] = s[k].split("&&")[0].strip() + " -c '%s'" % cache
        e, done = self.run_row(s)
        self.assertAlmostEqual(e["bytes"], 2 * MB, delta=MB // 4)
        self.assertTrue(done["ok"], done)
        self.assertEqual(sorted(os.listdir(cache)), ["zz-test-3-1-any.pkg.tar", "zz-test-4-1-any.pkg.tar"])

    @unittest.skipUnless(shutil.which("journalctl"), "needs journalctl")
    def test_journal_size_is_what_vacuum_deletes(self):
        j = self.h("journal")
        for i in range(5):
            blob(j + "/system@%s-%016x-%016x.journal" % ("ab" * 16, i + 1, 0x0006500000000000 + i), 4 * MB)
        blob(j + "/system@%016x-%016x.journal~" % (0x0006400000000000, 7), 4 * MB)
        blob(j + "/system.journal", 8 * MB)
        s = dict(self.shipped["journal"], path=j, journal_keep_bytes=12 * MB,
                 command="journalctl --directory='%s' --vacuum-size=12M" % j)
        self.assertEqual(self.shipped["journal"]["command"], "journalctl --vacuum-size=500M")
        self.assertEqual(self.shipped["journal"]["journal_keep_bytes"], 500 * MB)
        predicted = {os.path.basename(p) for p in ss.vacuum_files([j], 12 * MB)}
        was = set(os.listdir(j))
        e, done = self.run_row(s)
        self.assertTrue(done["ok"], done)
        self.assertEqual(was - set(os.listdir(j)), predicted)
        self.assertEqual(e["bytes"], len(predicted) * 4 * MB)

    def test_docker_says_what_snapshots_keep(self):
        self.tool("docker", 'case "$1" in system) [ "$2" = prune ] && echo "Total reclaimed space: 1.5GB" '
                            '|| echo "Build Cache=0B";; esac')
        s = dict(self.shipped["docker"], data_path=self.home)
        with mock.patch.object(ss, "_snapshot_devs", {os.stat(self.home).st_dev}):
            e, done = self.run_row(s)
        self.assertIsNone(e["bytes"])
        self.assertTrue(e["snapshotted"])
        self.assertIn("0 dangling images", e["note"])
        self.assertIn("docker system prune -f", self.calls())
        self.assertEqual((done["ok"], done["expected"]), (True, 1500000000))
        self.assertEqual((done["held_by"], done["held"]), ("snapshots", 1500000000 - done["freed"]))

    def test_snapper_note_compares_with_the_limit(self):
        os.makedirs(self.h("snaps"))
        s = dict(self.shipped["snapper"], path=self.h("snaps"))
        for limit, said in (("2-10", "little or nothing to remove"), ("2", "the oldest go")):
            self.tool("snapper", 'case "$*" in *get-config*) echo "NUMBER_LIMIT,%s";; '
                                 "*columns*) printf 'cleanup\\nnumber\\ntimeline\\nnumber\\nnumber\\n';; esac" % limit)
            e, done = self.run_row(s)
            self.assertIn("3 numbered snapshots", e["note"])
            self.assertIn(said, e["note"])
            self.assertTrue(done["ok"], done)
        self.assertIn("snapper -c root cleanup number", self.calls())

    def test_flatpak_shows_its_error(self):
        self.tool("flatpak", "echo 'error: no remote' >&2; exit 3")
        _, done = self.run_row(self.shipped["flatpak"])
        self.assertEqual((done["ok"], done["error"]), (False, "error: no remote"))
        self.assertEqual(self.calls(), ["flatpak uninstall --unused -y"])

    def test_a_move_to_the_trash_frees_nothing(self):
        self.tool("gio", "")
        blob(self.h("old/a"), MB)
        e, done = self.run_row({"id": "old", "label": "Old", "path": "~/old", "tier": "review", "action": "trash"})
        self.assertAlmostEqual(e["bytes"], MB, delta=MB // 8)
        self.assertEqual((done["ok"], done["expected"], done["held"]), (True, 0, 0))

    def test_downloads_only_opens(self):
        blob(self.h("Downloads/a"), MB)
        _, d = self.scan("--sources", self.sources([self.shipped["downloads"]]))
        self.assertEqual((d["entries"][0]["commands"], d["entries"][0]["checked"]), ([], False))


class Measured(TempHome):
    """The freed figure comes from the filesystem, read before and after each row."""

    def test_freed_matches_the_disk(self):
        with tempfile.TemporaryDirectory(dir="/var/tmp") as d:
            fstype = subprocess.run(["stat", "-f", "-c", "%T", d], capture_output=True, text=True).stdout.strip()
            if fstype == "tmpfs":
                self.skipTest("needs a disk")
            size, seen = 128 * MB, []
            for _ in range(4):      # other programs share the disk: a disturbed reading is taken again
                cmds = []
                for n in ("user", "root"):
                    blob(os.path.join(d, n, "a"), size)
                    cmds.append((n, n == "root", ["rm -rf -- '%s'" % os.path.join(d, n)]))
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    ss.settle(d)
                    failed, freed = ss.run_cleanup(cmds, ["env"], d)
                done = {l["id"]: l for l in map(json.loads, out.getvalue().splitlines()) if l["event"] == "done"}
                self.assertEqual(failed, 0)
                self.assertEqual(freed, done["user"]["freed"] + done["root"]["freed"])
                seen.append([done[n]["freed"] for n in ("user", "root")])
                if all(abs(b - size) < size // 3 for b in seen[-1]):
                    return
            self.fail("freed should be near %d, read %s" % (size, seen))

    def test_a_deleted_file_still_open_is_reported(self):
        blob(self.h(".cache/app/a"), MB)
        with open(self.h(".cache/app/a"), "rb"):
            shutil.rmtree(self.h(".cache/app"))
            n, by = ss.open_deleted([self.h(".cache/app")])
            self.assertEqual((n, len(by)), (MB, 1))
            self.assertEqual(ss.open_deleted([self.h(".cache/other")]), (0, []))
        self.assertEqual(ss.open_deleted([self.h(".cache/app")]), (0, []))

    def test_reported_bytes(self):
        self.assertEqual(ss.reported_bytes("Deleted\nTotal reclaimed space: 12.5kB\n"), 12500)
        self.assertEqual(ss.reported_bytes("Total reclaimed space: 0B"), 0)
        self.assertIsNone(ss.reported_bytes("done"))

    def test_coverage_adds_the_folders_outside_home(self):
        blob(self.h("sys/a"), MB)
        blob(self.h("me/a"), MB)
        with mock.patch.object(ss, "OUTSIDE", (self.h("sys"), self.h("none"))):
            c = ss.coverage(self.h("me"), self.home, ss.Clock(20))
        self.assertEqual([(o["path"], o["complete"]) for o in c["outside"]], [(self.h("sys"), True)])
        self.assertAlmostEqual(c["outside"][0]["bytes"], MB, delta=MB // 8)
        self.assertIsNone(ss.coverage("/proc", self.home, ss.Clock(20)), "another filesystem")

    def test_tree_counts_blocks_not_holes(self):
        os.makedirs(self.h("t"))
        with open(self.h("t/sparse"), "wb") as f:
            f.truncate(50 * MB)
        _, d = self.scan("--tree", self.h("t"))
        self.assertLess(d["tree"]["bytes"], MB)


if __name__ == "__main__":
    unittest.main()
