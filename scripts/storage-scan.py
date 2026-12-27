#!/usr/bin/env python3
"""storage-scan.py: read-only disk scan for the Storage panel.

    storage-scan.py --root                    free space only (instant)
    storage-scan.py [--depth N]               free space, cleanup entries, size tree of ~
    storage-scan.py --tree PATH [--depth N]   size tree of one folder (Explore drill-down)
    storage-scan.py --run '{"entries":[{"id":..,"commands":[..]}]}'
                                              run what the user confirmed (JSON lines)

A scan prints one JSON object and never deletes anything: each cleanup entry carries
the exact shell commands the panel shows and, once the user confirms, runs
(entries with "root": true run behind one pkexec prompt).

Cleanup sources are data, described in docs/STORAGE.md: the shipped
storage-sources.json next to this script, then the user's
${XDG_CONFIG_HOME:-~/.config}/archeotech/storage-sources.json, then any
--sources files. A later source with the same id replaces an earlier one, and
"disabled": true hides it. A source that would remove or trash a personal
folder ($HOME, the XDG user dirs and what is inside them, ~/.config, ~/.ssh,
system folders) is never offered: it is listed under "rejected" instead.

--run plans each confirmed entry again from the sources and runs only the
commands that fresh plan still produces (admin ones first, behind one pkexec
prompt; STORAGE_SCAN_PKEXEC overrides the wrapper for tests). It prints
{"event":"start"|"done",...} lines, then {"event":"result","freed":N,...}.

--timeout S (default 25) bounds the whole scan. A scan that runs out of time
reports what it has with "partial": true.
"""
import argparse
import concurrent.futures as cf
import datetime as dt
import fcntl
import glob
import json
import os
import random
import re
import shlex
import shutil
import stat
import struct
import subprocess
import sys
import time
import zlib

HERE = os.path.dirname(os.path.realpath(__file__))
SHIPPED = os.path.join(HERE, "storage-sources.json")
TIERS = ("safe", "review")
ACTIONS = ("remove", "trash", "command", "open")
KEEP = (24, 12, 8)          # children kept per tree level (1, 2, 3+); the rest become one box
FILES_KEPT = 12             # loose files listed in the folder being looked at


# ── environment ──────────────────────────────────────────────────────────────
def home():
    return os.path.realpath(os.path.expanduser("~"))


def user_dirs():
    """XDG user dirs (Desktop, Documents, ...) as {KEY: realpath}, from
    user-dirs.dirs over the usual defaults; a dir set to $HOME is left out."""
    h = home()
    out = {"DESKTOP": "Desktop", "DOCUMENTS": "Documents", "DOWNLOAD": "Downloads",
           "MUSIC": "Music", "PICTURES": "Pictures", "PUBLICSHARE": "Public",
           "TEMPLATES": "Templates", "VIDEOS": "Videos"}
    out = {k: os.path.join(h, v) for k, v in out.items()}
    cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(h, ".config")
    try:
        with open(os.path.join(cfg, "user-dirs.dirs"), encoding="utf-8") as f:
            for line in f:
                m = re.match(r'\s*XDG_(\w+)_DIR="(.*)"\s*$', line)
                if m:
                    out[m.group(1)] = m.group(2).replace("$HOME", h)
    except OSError:
        pass
    return {k: os.path.realpath(v) for k, v in out.items() if os.path.realpath(v) != h}


def setup_env():
    """Fill in the variables source paths may use (this process only).
    An unset or empty XDG base dir means its default, as the spec says."""
    h = home()
    for k, d in (("XDG_CACHE_HOME", ".cache"), ("XDG_DATA_HOME", ".local/share"),
                 ("XDG_CONFIG_HOME", ".config"), ("XDG_STATE_HOME", ".local/state")):
        if not os.environ.get(k):
            os.environ[k] = os.path.join(h, d)
    for k, v in user_dirs().items():
        os.environ.setdefault("XDG_%s_DIR" % k, v)


def expand(p):
    return os.path.expanduser(os.path.expandvars(p))


def tilde(p):
    h = home()
    return "~" + p[len(h):] if p == h or p.startswith(h + "/") else p


def inside(p, d):
    return p == d or p.startswith(d.rstrip("/") + "/")


# ── safety guard ─────────────────────────────────────────────────────────────
SYSTEM_DIRS = ("/", "/bin", "/boot", "/dev", "/efi", "/etc", "/home", "/lib", "/lib64",
               "/mnt", "/opt", "/proc", "/root", "/run", "/sbin", "/srv", "/sys", "/tmp",
               "/usr", "/var", "/var/cache", "/var/lib", "/var/log")
# Settings, keys and programs: nothing in them is offered.
HOME_KEEP_TREE = (".config", ".ssh", ".gnupg", ".password-store", ".pki", ".mozilla", ".local/bin")
# Parents of caches: the folder itself is refused, folders inside may be offered.
HOME_KEEP_EXACT = (".cache", ".local", ".local/share", ".local/state")


def keep_dirs():
    """([folders refused with everything inside], [folders refused themselves])."""
    h, env = home(), os.environ
    tree = [os.path.join(h, k) for k in HOME_KEEP_TREE]
    exact = [os.path.join(h, k) for k in HOME_KEEP_EXACT]
    if env.get("XDG_CONFIG_HOME"):
        tree.append(env["XDG_CONFIG_HOME"])
    for k in ("XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"):
        if env.get(k):
            exact.append(env[k])
    return [os.path.realpath(d) for d in tree], [os.path.realpath(d) for d in exact]


def personal_reason(path):
    """Why removing or trashing `path` is refused, or None when it is allowed."""
    rp = os.path.realpath(path)
    h = home()
    if rp in SYSTEM_DIRS:
        return "system folder"
    if inside(h, rp):
        return "home folder or one of its parents"
    if (inside(rp, "/home") or inside(rp, "/root")) and not inside(rp, h):
        return "another user's folder"
    tree, exact = keep_dirs()
    for d in tree:
        if inside(rp, d):
            return "%s holds settings, keys or programs" % tilde(d)
    if rp in exact:
        return "%s holds other apps' data" % tilde(rp)
    for d in user_dirs().values():
        if inside(rp, d) or inside(d, rp):
            return "personal folder (%s)" % tilde(d)
    return None


def children_base_reason(base):
    """A children source offers every folder inside its base, so the base must
    be a cache area: $XDG_CACHE_HOME or $XDG_STATE_HOME (or inside them), or a
    folder inside $XDG_DATA_HOME. None when allowed."""
    rp, env = os.path.realpath(base), os.environ
    for k in ("XDG_CACHE_HOME", "XDG_STATE_HOME"):
        if env.get(k) and inside(rp, os.path.realpath(env[k])):
            return None
    data = env.get("XDG_DATA_HOME")
    if data and inside(rp, os.path.realpath(data)) and rp != os.path.realpath(data):
        return None
    return "children only works inside ~/.cache, ~/.local/state or a folder in ~/.local/share"


def guarded(s):
    """Whether the source acts on its paths (so they must pass the guard)."""
    a = s["action"]
    return a in ("remove", "trash") or (a == "command" and ("{path}" in s["command"] or "{paths}" in s["command"]))


# ── sizes ────────────────────────────────────────────────────────────────────
class Clock:
    """The scan's time budget; every subprocess gets what is left of it."""

    def __init__(self, budget):
        self.end = time.monotonic() + budget
        self.partial = False

    def left(self):
        return max(0.5, self.end - time.monotonic())

    def expired(self):
        """Out of time: the caller skips its work and the result is partial."""
        if time.monotonic() >= self.end:
            self.partial = True
            return True
        return False


def du(args, clock):
    """Run `du -x -B1 ARGS` (allocated blocks); return ([(bytes, path)], complete). Lines printed
    before a timeout are kept. Unreadable parts make the result incomplete."""
    if clock.expired():
        return [], False
    try:
        p = subprocess.run(["du", "-x", "-B1"] + args, capture_output=True, text=True,
                           errors="replace", timeout=clock.left())
        out, complete = p.stdout, p.returncode == 0
    except subprocess.TimeoutExpired as e:
        out = e.stdout.decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
        complete = False
        clock.partial = True
    except OSError:
        return [], False
    lines = []
    for line in out.splitlines():
        b, _, path = line.partition("\t")
        if b.isdigit() and path:
            lines.append((int(b), path))
    return lines, complete


# ── space a delete gives back ────────────────────────────────────────────────
FIEMAP = 0xC020660B                     # _IOWR('f', 11, struct fiemap), needs no root
FE_LAST, FE_NO_PLACE, FE_ENCODED, FE_INLINE, FE_SHARED = 0x1, 0x2 | 0x4, 0x8, 0x200, 0x2000
FE_INSIDE = 1 << 32                     # ours: used by two files of the same set
FE_BATCH = 256
SAMPLE_BYTES, SAMPLE_SECS = 32 * 1024 * 1024, 1.0  # repacked per entry to learn its compression


def extents(fd):
    """[(physical, length, flags, logical)] of one open file; OSError where unsupported."""
    out, start = [], 0
    while True:
        buf = bytearray(struct.pack("=QQIIII", start, 2 ** 64 - 1 - start, 0, 0, FE_BATCH, 0)
                        + bytes(56 * FE_BATCH))
        fcntl.ioctl(fd, FIEMAP, buf)
        n = struct.unpack_from("=I", buf, 20)[0]
        for i in range(n):
            logical, phys, length, _, _, flags = struct.unpack_from("=QQQQQI", buf, 32 + 56 * i)
            out.append((phys, length, flags, logical))
        if n == 0 or flags & FE_LAST:
            return out
        start = logical + length


def packer():
    """btrfs's usual compressor (zstd:1), or zlib where Python has no zstd."""
    try:
        from compression import zstd
        return lambda data: len(zstd.compress(data, level=1))
    except ImportError:
        return lambda data: len(zlib.compress(data, 1))


def packed_ratio(places, seconds=SAMPLE_SECS):
    """Disk bytes per unpacked byte of compressed extents [(path, logical, length)].

    The kernel tells only root the packed size of an extent, so a random sample
    is read and packed again the way btrfs does it (whole 4K blocks). None when
    nothing could be read."""
    pack, stop = packer(), time.monotonic() + seconds
    disk = unpacked = 0
    for path, logical, length in random.Random(0).sample(places, len(places)):
        if unpacked >= SAMPLE_BYTES or time.monotonic() > stop:
            break
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
            try:
                data = os.pread(fd, min(length, 1 << 20), logical)
            finally:
                os.close(fd)
        except OSError:
            continue
        if data:
            unpacked += len(data)
            disk += min(len(data), -(-pack(data) // 4096) * 4096)
    return disk / unpacked if unpacked else None


def sum_extents(ext, ratio=packed_ratio, snapshots=False):
    """(freed, held, approx) of [(physical, length, flags, held, place)].

    Compressed extents report their unpacked length: `ratio` tells how much of it
    is on disk. Data inlined in the metadata frees no data blocks and is left out.
    A shared extent met in two files of the set is taken as shared between those
    only, unless the filesystem has `snapshots`; else something outside holds it."""
    placed, sums, guessed = {}, [0, 0], False   # sums: freed, held
    for phys, length, flags, kept, place in ext:
        if flags & FE_INLINE:
            continue
        if flags & FE_NO_PLACE:
            sums[kept] += length
        else:                           # one extent used by several files counts once
            old = placed.get(phys, (0, 0, True, place))
            both = old[3][0] != place[0] and not snapshots
            placed[phys] = (max(old[0], length), old[1] | flags | (FE_INSIDE if both else 0), old[2] and kept, place)
    packed, places = [0, 0], []
    for length, flags, kept, place in placed.values():
        if flags & FE_SHARED:
            if flags & FE_INSIDE:
                guessed = True
            else:
                kept = True
        if flags & FE_ENCODED:
            packed[kept] += length
            places.append(place + (length,))
        else:
            sums[kept] += length
    if places:
        r = ratio(places)
        r = 1 if r is None else r
        sums = [n + int(p * r) for n, p in zip(sums, packed)]
    return sums[0], sums[1], guessed or packed[0] > 0


def disk_size(paths, clock):
    """(freed or None, held, approx): what deleting `paths` gives back on disk.
    held = bytes that stay in use because a snapshot, a reflink copy or a hard
    link outside `paths` still has them. Out of time, the size is unknown rather
    than a part of it. Like `du -x`, stays on one filesystem."""
    if clock.expired():
        return None, 0, True
    ext, links, approx, found, snapshots = [], {}, False, False, False

    def failed(_):
        nonlocal approx
        approx = True

    def add(path, dev):
        nonlocal approx
        try:
            st = os.lstat(path)
        except OSError:
            return
        if not stat.S_ISREG(st.st_mode) or st.st_dev != dev:
            return
        key = (st.st_dev, st.st_ino) if st.st_nlink > 1 else None
        if key:
            seen = links.setdefault(key, [0, st.st_nlink])
            seen[0] += 1
            if seen[0] > 1:
                return
        found_ext = None
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
            try:
                found_ext = extents(fd)
            finally:
                os.close(fd)
        except PermissionError:
            approx = True
        except OSError:                 # no FIEMAP here (tmpfs, NFS…)
            pass
        if found_ext is None:
            found_ext = [(0, st.st_blocks * 512, FE_NO_PLACE, 0)]
        ext.extend((p, n, f, key, (path, at)) for p, n, f, at in found_ext)

    for top in paths:
        try:
            st = os.lstat(top)
        except OSError:
            approx = True
            continue
        found = True
        snapshots = snapshots or st.st_dev in snapshot_devs()
        if not stat.S_ISDIR(st.st_mode):
            add(top, st.st_dev)
            if clock.expired():
                return None, 0, True
            continue
        if not os.access(top, os.R_OK | os.X_OK):
            return None, 0, True
        for base, dirs, files in os.walk(top, onerror=failed):
            try:
                dirs[:] = [d for d in dirs if os.lstat(os.path.join(base, d)).st_dev == st.st_dev]
            except OSError:
                approx = True
            for f in files:
                if clock.expired():
                    return None, 0, True
                add(os.path.join(base, f), st.st_dev)
    if not found and paths:
        return None, 0, True
    freed, held, guessed = sum_extents(
        [(p, n, f, k is not None and links[k][0] < links[k][1], at) for p, n, f, k, at in ext],
        lambda places: packed_ratio(places, max(0.1, min(SAMPLE_SECS, clock.left()))), snapshots)
    return freed, held, approx or guessed


_snapshot_devs = None


def snapshot_devs():
    """Device numbers of the subvolumes snapper takes snapshots of."""
    global _snapshot_devs
    if _snapshot_devs is None:
        devs = set()                    # assigned whole: entries are sized in threads
        try:
            out = subprocess.run(["snapper", "--csvout", "list-configs", "--columns", "subvolume"],
                                 capture_output=True, text=True, timeout=3).stdout
        except (OSError, subprocess.TimeoutExpired):
            out = ""
        for line in out.splitlines()[1:]:
            try:
                devs.add(os.stat(line.strip()).st_dev)
            except OSError:
                pass
        _snapshot_devs = devs
    return _snapshot_devs


def held_by(paths):
    """What keeps the held bytes of `paths` in use: "snapshots" or "other files"."""
    return "snapshots" if on_snapshots(paths) else "other files"


def files_from(cmd, clock):
    """The paths a source's files_command lists (NUL or newline separated), or None."""
    if clock.expired():
        return None
    try:
        p = subprocess.run(["sh", "-c", cmd], capture_output=True, text=True, errors="surrogateescape",
                           timeout=min(15, clock.left()))
    except (OSError, subprocess.TimeoutExpired):
        return None
    if p.returncode != 0:
        return None
    return sorted({f for f in re.split(r"[\0\n]", p.stdout) if os.path.isabs(f)})


ARCHIVED = re.compile(r"@.*-([0-9a-f]{16})\.journal$|@([0-9a-f]{16})-[0-9a-f]{16}\.journal~$")


def vacuum_files(paths, keep):
    """The files `journalctl --vacuum-size=KEEP` deletes: archived journals only,
    oldest first, until each folder fits in `keep`. The files in use count towards
    `keep` but are never deleted. A file older than its name says goes by its own times."""
    out = []
    for top in paths:
        for base, _, files in os.walk(top):
            old, total = [], 0
            for f in files:
                if not f.endswith((".journal", ".journal~")):
                    continue
                p = os.path.join(base, f)
                try:
                    st = os.lstat(p)
                except OSError:
                    continue
                total += st.st_blocks * 512
                m = ARCHIVED.search(f)
                if m:
                    when = min(int(m.group(1) or m.group(2), 16),
                               int(min(st.st_mtime, st.st_ctime, st.st_atime) * 1e6))
                    old.append((when, st.st_blocks * 512, p))
            for _, b, p in sorted(old):
                if total <= keep:
                    break
                out.append(p)
                total -= b
    return out


def open_deleted(paths, proc="/proc"):
    """(bytes, [program names]) of deleted files inside `paths` a program still has
    open: the disk gets them back only when it closes them."""
    tops = [os.path.realpath(p) for p in paths]
    seen, names = {}, set()
    for fd in glob.iglob(os.path.join(proc, "[0-9]*", "fd", "*")):
        try:
            to = os.readlink(fd)
            if not to.endswith(" (deleted)") or not any(inside(to[:-10], t) for t in tops):
                continue
            st = os.stat(fd)
            if not stat.S_ISREG(st.st_mode):
                continue
            seen[(st.st_dev, st.st_ino)] = st.st_blocks * 512
            with open(os.path.join(os.path.dirname(os.path.dirname(fd)), "comm"), encoding="utf-8") as f:
                names.add(f.read().strip())
        except OSError:
            pass
    return sum(seen.values()), sorted(names)


def reported_bytes(text):
    """What a tool says it deleted ("Total reclaimed space: 1.2GB", docker), or None."""
    m = re.search(r"^Total reclaimed space:\s*([\d.]+)\s*([kKMGT]?)B", text or "", re.M)
    return int(float(m.group(1)) * 1000 ** " KMGT".index(m.group(2).upper() or " ")) if m else None


def on_snapshots(paths):
    """Whether snapper takes snapshots of a subvolume that holds one of `paths`."""
    for p in paths:
        try:
            if os.stat(p).st_dev in snapshot_devs():
                return True
        except OSError:
            pass
    return False


def shell_text(cmd, clock):
    if clock.expired():
        return ""
    try:
        return subprocess.run(["sh", "-c", cmd], capture_output=True, text=True,
                              timeout=min(10, clock.left())).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


# ── free space ───────────────────────────────────────────────────────────────
def root_info(mount="/"):
    """Free space of `mount`; None when it cannot be read."""
    try:
        st = os.statvfs(mount)
    except OSError:
        return None
    size = st.f_blocks * st.f_frsize
    info = {"mount": mount, "fstype": "", "size": size,
            "used": (st.f_blocks - st.f_bfree) * st.f_frsize,
            "free": st.f_bavail * st.f_frsize,
            "btrfs_metadata_free": None, "btrfs_unallocated": None}
    try:
        info["fstype"] = subprocess.run(["findmnt", "-no", "FSTYPE", "-T", mount], capture_output=True,
                                        text=True, timeout=3).stdout.strip().splitlines()[0]
    except (OSError, subprocess.TimeoutExpired, IndexError):
        pass
    if info["fstype"] == "btrfs" and shutil.which("btrfs"):
        try:
            u = subprocess.run(["btrfs", "filesystem", "usage", "-b", mount],
                               capture_output=True, text=True, timeout=5).stdout
            m = re.search(r"Free \(estimated\):\s+(\d+)", u)
            if m:
                info["free"] = min(info["free"], int(m.group(1)))   # lower wins, as disk-alert
            m = re.search(r"Device unallocated:\s+(\d+)", u)
            if m:
                info["btrfs_unallocated"] = int(m.group(1))
            d = subprocess.run(["btrfs", "filesystem", "df", "-b", mount],
                               capture_output=True, text=True, timeout=5).stdout
            m = re.search(r"^Metadata[^:]*:\s*total=(\d+), used=(\d+)", d, re.M)
            if m:
                info["btrfs_metadata_free"] = int(m.group(1)) - int(m.group(2))
        except (OSError, subprocess.TimeoutExpired):
            pass
    info["free_pct"] = int(info["free"] * 100 // size) if size else 0
    # free_pct is rounded down for the alert levels; the exact ones are for display.
    info["free_pct_exact"] = round(info["free"] * 100 / size, 2) if size else 0
    info["used_pct_exact"] = round(100 - info["free_pct_exact"], 2)
    info["used_pct"] = int(info["used_pct_exact"] + 0.5)
    return info


# ── sources ──────────────────────────────────────────────────────────────────
def has_children(s):
    """A children source sizes each folder inside its path; {} means the defaults."""
    return isinstance(s.get("children"), dict)


def check_source(s):
    """A problem with one source definition, or None."""
    if not isinstance(s, dict) or not isinstance(s.get("id"), str) or not s["id"]:
        return "a source without an id"
    if s.get("disabled"):
        return None
    sid = s["id"]
    if not isinstance(s.get("label"), str) or not s["label"]:
        return "%s: no label" % sid
    if s.get("tier") not in TIERS:
        return "%s: tier must be %s" % (sid, " or ".join(TIERS))
    if s.get("action") not in ACTIONS:
        return "%s: action must be one of %s" % (sid, ", ".join(ACTIONS))
    if s["action"] == "command" and not isinstance(s.get("command"), str):
        return "%s: action command needs a command" % sid
    if not (s.get("path") or s.get("paths") or s["action"] == "command"):
        return "%s: no path" % sid
    if s.get("files_command") is not None and not isinstance(s["files_command"], str):
        return "%s: files_command must be a command" % sid
    if type(s.get("keep_bytes", 0)) is not int or s.get("keep_bytes", 0) < 0:
        return "%s: keep_bytes must be a number of bytes" % sid
    if type(s.get("journal_keep_bytes", 0)) is not int or s.get("journal_keep_bytes", 0) < 0:
        return "%s: journal_keep_bytes must be a number of bytes" % sid
    if "children" in s and not has_children(s):
        return "%s: children must be an object" % sid
    if has_children(s) and s["action"] not in ("remove", "trash"):
        return "%s: children works with remove or trash only" % sid
    return None


def load_sources(files, errors):
    """Merge source files in order; a later id replaces an earlier one."""
    merged, order = {}, []
    for f in files:
        if not f or not os.path.exists(f):
            continue
        try:
            with open(f, encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as e:
            errors.append("%s: %s" % (tilde(f), e))
            continue
        items = data.get("sources") if isinstance(data, dict) else data
        if not isinstance(items, list):
            errors.append("%s: expected {\"sources\": [...]}" % tilde(f))
            continue
        for s in items:
            problem = check_source(s)
            if problem:
                errors.append("%s: %s" % (tilde(f), problem))
                continue
            if s["id"] not in merged:
                order.append(s["id"])
            merged[s["id"]] = dict(s, _user=os.path.realpath(f) != SHIPPED)
    return [merged[i] for i in order if not merged[i].get("disabled")]


def candidates(s):
    """The source's existing paths: variables and ~ expanded, globs matched.
    A path with an unset variable does not apply to this machine."""
    raw = s.get("paths") or ([s["path"]] if s.get("path") else [])
    out = []
    for p in raw:
        p = expand(p)
        if "$" in p:
            continue
        matches = sorted(glob.glob(p)) if s.get("glob") else ([p] if os.path.lexists(p) else [])
        out.extend(m.rstrip("/") or "/" for m in matches)
    return out


def commands_for(s, paths):
    q = [shlex.quote(p) for p in paths]
    a = s["action"]
    if a == "remove":
        return ["rm -rf -- %s" % x for x in q]
    if a == "trash":
        return ["gio trash -- %s" % x for x in q]
    if a == "command":
        cmd = s["command"]
        if "{path}" in cmd:
            return [cmd.replace("{path}", x) for x in q]
        return [cmd.replace("{paths}", " ".join(q))]
    return []                                   # open: the panel opens the folder


def fill(text, path, shell=False):
    """{name}, {path} and {mtime} (YYYY-MM-DD) of a path in a label or detail.
    shell=True (detail_command, which sh runs): name and the real path are quoted."""
    if not text:
        return ""
    try:
        mtime = dt.date.fromtimestamp(os.lstat(path).st_mtime).isoformat() if path else ""
    except OSError:
        mtime = ""
    name = os.path.basename(path or "")
    shown = (path or "") if shell else tilde(path or "")
    if shell:
        name, shown = shlex.quote(name), shlex.quote(shown)
    return text.replace("{name}", name).replace("{path}", shown).replace("{mtime}", mtime)


def plan_entries(sources, clock, rejected, every_child=False):
    """What to size: [(source, paths, known_bytes, entry_id)]. Plain sources go
    first so a children source never lists a folder a specific source owns.
    every_child (a run): children of any size, as a cache may have shrunk since the scan."""
    claimed, plans = set(), []
    for s in sources:
        if has_children(s) or (s.get("requires") and not shutil.which(s["requires"])):
            continue
        ok = []
        for p in candidates(s):
            why = personal_reason(p) if guarded(s) else None
            rp = os.path.realpath(p)
            if why:
                rejected.append({"id": s["id"], "path": tilde(p), "reason": why})
            elif not any(inside(rp, c) or inside(c, rp) for c in claimed):
                claimed.add(rp)                 # nested in (or holding) a claimed path: counted once
                ok.append(p)
        if not ok and (s.get("path") or s.get("paths")):
            continue                            # nothing of it on this machine
        if s.get("glob") and not s.get("group"):
            plans += [(s, [p], None, "%s:%s" % (s["id"], os.path.basename(p))) for p in ok]
        else:
            plans.append((s, ok, None, s["id"]))
    for s in sources:
        if not has_children(s) or (s.get("requires") and not shutil.which(s["requires"])):
            continue
        ch = s["children"]
        exclude = {os.path.realpath(expand(e)) for e in ch.get("exclude", [])}
        kids = []
        for base in candidates(s):
            why = children_base_reason(base)     # each child still passes personal_reason below
            if why:
                rejected.append({"id": s["id"], "path": tilde(base), "reason": why})
                continue
            lines, _ = du(["--max-depth=1", base], clock)
            for b, p in lines:
                rp = os.path.realpath(p)
                # A folder holding (or held by) another source's path would count it twice.
                if rp == os.path.realpath(base) or rp in exclude or (b < int(ch.get("min_bytes", 0)) and not every_child) \
                        or any(inside(c, rp) or inside(rp, c) for c in claimed):
                    continue
                why = personal_reason(p)
                if why:
                    rejected.append({"id": s["id"], "path": tilde(p), "reason": why})
                else:
                    kids.append((b, p))
        kids = sorted(kids, reverse=True)
        if not every_child:
            kids = kids[:int(ch.get("max", 8))]
            claimed.update(os.path.realpath(p) for _, p in kids)
        if not kids:
            continue
        if ch.get("group", True):
            plans.append((s, [p for _, p in kids], sum(b for b, _ in kids), s["id"]))
        else:
            plans += [(s, [p], b, "%s:%s" % (s["id"], os.path.basename(p))) for b, p in kids]
    return plans


def make_entry(plan, clock):
    s, paths, known, eid = plan
    held, approx, upto = 0, False, bool(s.get("upto"))
    if s.get("size") == "none":
        b = None
    else:
        # A command follows a cache folder that is a symlink; rm and the Trash do not.
        targets = [os.path.realpath(p) for p in paths] if s.get("action") == "command" else paths
        if s.get("files_command"):
            targets = files_from(s["files_command"], clock)
            if targets is None:         # the folder's own size is only a ceiling
                targets, upto = paths, True
        elif s.get("journal_keep_bytes") is not None:
            targets = vacuum_files(targets, s["journal_keep_bytes"])
        b, held, approx = disk_size(targets, clock)
        if b is None:
            b = known                   # du's figure, before compression
            upto = upto or b is not None
        elif s.get("keep_bytes"):
            b = max(0, b - s["keep_bytes"])
            if b == 0:
                held, approx, upto = 0, False, False
    first = paths[0] if paths else ""
    grouped = has_children(s) and s["children"].get("group", True)
    if grouped:
        names = [os.path.basename(p) for p in paths]
        detail = ", ".join(names[:5]) + (" +%d" % (len(names) - 5) if len(names) > 5 else "")
    else:
        detail = fill(s.get("detail", "{path}"), first)
    note = ""
    if s.get("detail_command"):
        note = shell_text(fill(s["detail_command"], first, shell=True), clock)
        detail = note or detail
    checked = s.get("checked", s["tier"] == "safe" and s["action"] != "open" and bool(b))
    return {
        "id": eid, "source": s["id"], "label": fill(s["label"], first), "detail": detail,
        "cost": fill(s.get("cost", ""), first), "tier": s["tier"], "action": s["action"],
        "root": bool(s.get("root")), "bytes": b, "approx": approx, "upto": upto,
        "held": held, "held_by": held_by(paths) if held else "", "note": note,
        "snapshotted": on_snapshots([expand(s["data_path"])] if s.get("data_path") else paths),
        "paths": paths, "commands": commands_for(s, paths), "checked": bool(checked),
        "user": s["_user"],
    }


def build_entries(sources, clock, rejected):
    plans = plan_entries(sources, clock, rejected)
    with cf.ThreadPoolExecutor(max_workers=6) as ex:
        entries = list(ex.map(lambda p: make_entry(p, clock), plans))
    return sorted(entries, key=lambda e: (TIERS.index(e["tier"]), -(e["bytes"] or 0)))


# ── what the map leaves out ──────────────────────────────────────────────────
OUTSIDE = ("/usr", "/opt", "/var/lib", "/var/cache", "/var/log", "/var/tmp", "/etc", "/srv")


def same_filesystem(path, mount):
    """btrfs subvolumes have their own device number but share one block count."""
    try:
        a, b = os.statvfs(path), os.statvfs(mount)
    except OSError:
        return False
    return (a.f_blocks, a.f_files, a.f_frsize) == (b.f_blocks, b.f_files, b.f_frsize)


def coverage(top, mount, clock):
    """The folders outside `top` on the same filesystem: {"outside": [{path, bytes,
    complete}]}, or None when `top` is on another disk. complete = false: parts need
    admin rights, so the size is a lower bound."""
    if not same_filesystem(top, mount):
        return None

    def one(p):
        lines, complete = du(["-s", p], clock)
        return {"path": p, "bytes": lines[-1][0], "complete": complete} if lines else None

    paths = [p for p in OUTSIDE if os.path.isdir(p) and not os.path.islink(p) and same_filesystem(p, mount)]
    with cf.ThreadPoolExecutor(max_workers=3) as ex:
        found = [r for r in ex.map(one, paths) if r]
    return {"outside": sorted(found, key=lambda r: -r["bytes"])}


# ── size tree ────────────────────────────────────────────────────────────────
def tier_rows(sources):
    """[(realpath, tier)] of the sources' cleanable paths, for colouring the
    tree. A children source's base ends in "/": it colours what is inside."""
    rows = []
    for s in sources:
        if s["action"] == "open" or (s.get("requires") and not shutil.which(s["requires"])):
            continue
        for p in candidates(s):
            if has_children(s):
                if not children_base_reason(p):
                    rows.append((os.path.realpath(p).rstrip("/") + "/", s["tier"]))
            elif not guarded(s) or not personal_reason(p):
                rows.append((os.path.realpath(p), s["tier"]))
    return sorted(rows, key=lambda r: r[0].endswith("/"))   # specific sources win


def tier_of(path, rows, udirs):
    rp = os.path.realpath(path)
    for p, t in rows:
        if rp.startswith(p) if p.endswith("/") else inside(rp, p):
            return t
    for d in udirs:
        if inside(rp, d):
            return "personal"
    return ""


def loose_files(path):
    """Regular files directly in `path`, largest first: [(bytes, name)]."""
    out = []
    try:
        with os.scandir(path) as it:
            for de in it:
                try:
                    if de.is_file(follow_symlinks=False):
                        out.append((de.stat(follow_symlinks=False).st_blocks * 512, de.name))
                except OSError:
                    pass
    except OSError:
        pass
    return sorted(out, reverse=True)


def build_tree(root, depth, lines, complete, rows):
    """Nested {name, path, bytes, kind, tier?, children?} from `du --max-depth`
    lines. kind: dir, file, more (folders lumped together), files (loose files)."""
    sizes = {p: b for b, p in lines}
    kids = {}
    for p in sizes:
        if p != root:
            kids.setdefault(os.path.dirname(p), []).append(p)
    udirs = list(user_dirs().values())

    def size(p):
        # du prints a folder after its contents: a timed-out walk may lack the parent line.
        return sizes[p] if p in sizes else sum(size(c) for c in kids.get(p, []))

    def node(p, level):
        b = size(p)
        n = {"name": os.path.basename(p) or p, "path": p, "bytes": b, "kind": "dir"}
        t = tier_of(p, rows, udirs)
        if t:
            n["tier"] = t
        if level >= depth:
            return n
        ch = sorted(kids.get(p, []), key=size, reverse=True)
        keep = KEEP[min(level, len(KEEP) - 1)]
        children = [node(c, level + 1) for c in ch[:keep]]
        if ch[keep:]:
            children.append({"name": "%d more folders" % len(ch[keep:]), "path": p, "kind": "more",
                             "bytes": sum(size(c) for c in ch[keep:])})
        loose = b - sum(size(c) for c in ch)
        if level == 0:                          # the folder being looked at: name its files
            files = loose_files(p)
            for fb, name in files[:FILES_KEPT]:
                if 0 < fb <= loose:
                    f = {"name": name, "path": os.path.join(p, name), "bytes": fb, "kind": "file"}
                    if t:
                        f["tier"] = t
                    children.append(f)
                    loose -= fb
            if loose > 0 and (children or len(files) > FILES_KEPT):
                children.append({"name": "%d smaller files" % max(0, len(files) - FILES_KEPT)
                                 if len(files) > FILES_KEPT else "other files",
                                 "path": p, "kind": "files", "bytes": loose})
        elif loose > 0 and children:
            children.append({"name": "files", "path": p, "kind": "files", "bytes": loose})
        if children:
            n["children"] = sorted(children, key=lambda c: c["bytes"], reverse=True)
        return n

    tree = node(root, 0)
    tree["complete"] = complete
    return tree


# ── run (after the user confirmed) ───────────────────────────────────────────
# Offered by the result screen after a big cleanup leaves btrfs no unallocated
# space (same command disk-report.sh suggests). Fixed here, never from a source.
BALANCE = {"id": "@balance", "root": True, "commands": ["btrfs balance start -dusage=50 /"]}
CMD_TIMEOUT = 1800          # one cleanup command (a balance can take minutes)


def already_gone(cmd):
    """Whether a remove / trash command names a folder that no longer exists."""
    try:
        path = shlex.split(cmd)[-1]
    except (ValueError, IndexError, AttributeError):
        return False
    return os.path.isabs(path) and not os.path.lexists(path)


def run_jobs(sources, wanted, clock, rejected):
    """The panel's confirmed list [{id, commands}] -> ([(id, root, commands)], [(id, why)]).
    Each entry is planned again from the sources (same guard as the scan) and
    only commands the fresh plan still produces run: a hand-made or stale
    request runs nothing. A cache folder that is already gone is skipped."""
    plans = {p[3]: p for p in plan_entries(sources, clock, rejected, every_child=True)}
    jobs, refused = [], []
    for w in wanted:
        eid, asked = w.get("id"), w.get("commands") or []
        if eid == BALANCE["id"]:
            fresh, root = BALANCE["commands"], True
        elif eid in plans:
            s, paths = plans[eid][0], plans[eid][1]
            fresh, root = commands_for(s, paths), bool(s.get("root"))
            if has_children(s):
                asked = [c for c in asked if c in fresh or not already_gone(c)]
        else:
            refused.append((eid, "not found any more; rescan"))
            continue
        if not asked or any(c not in fresh for c in asked):
            refused.append((eid, "changed since the scan; rescan"))
            continue
        jobs.append((eid, root, list(asked)))
    return jobs, refused


def size_jobs(sources, jobs, clock):
    """{id: entry} of the jobs, sized just before they run. A cache group is sized
    on the folders the user confirmed, not on every child there is."""
    asked = {eid: cmds for eid, _, cmds in jobs}
    plans = []
    for s, paths, known, eid in plan_entries(sources, clock, [], every_child=True):
        if eid in asked:
            if has_children(s):
                paths, known = [p for p in paths if commands_for(s, [p])[0] in asked[eid]], None
            plans.append((s, paths, known, eid))
    with cf.ThreadPoolExecutor(max_workers=6) as ex:
        return {e["id"]: e for e in ex.map(lambda p: make_entry(p, clock), plans)}


def _emit(**ev):
    print(json.dumps(ev, separators=(",", ":")), flush=True)


def settle(mount):
    """btrfs gives deleted space back at the next commit: force it before reading."""
    try:
        subprocess.run(["sync", "-f", mount], timeout=30, capture_output=True)
    except (OSError, subprocess.TimeoutExpired):
        pass


def avail(mount):
    """Bytes free on `mount` once deleted data is given back."""
    settle(mount)
    try:
        st = os.statvfs(mount)
        return st.f_bavail * st.f_frsize
    except OSError:
        return None


def outcome(entry, freed, said=None, in_use=(0, [])):
    """What a finished row reports: `freed` is measured on the filesystem around the
    command (other programs writing meanwhile lower it), `expected` is what the files
    came to just before. `held` stays in use by `held_by` (snapshots, other files)."""
    entry = entry or {}
    expected = said if said is not None else entry.get("bytes")
    held, by = entry.get("held") or 0, entry.get("held_by") or ""
    if entry.get("action") == "trash":
        expected, held, by = 0, 0, ""            # moved, not deleted
    if said is not None and entry.get("snapshotted") and freed is not None and freed < said:
        held, by = said - freed, "snapshots"
    return {"freed": freed, "expected": expected, "upto": bool(entry.get("upto")), "held": held,
            "held_by": by, "in_use": in_use[0], "in_use_by": in_use[1]}


def gain(before, after):
    return None if before is None or after is None else max(0, after - before)


def run_cleanup(jobs, pkexec, mount="/", sized=None):
    """Admin jobs first, all in one `pkexec sh -c` (one password prompt, asked
    straight away), then the user's own. Prints one JSON line per event, with the
    space each job gave back. Returns (failed, freed)."""
    failed, total, sized = 0, 0, sized or {}
    root_jobs = [j for j in jobs if j[1]]
    if root_jobs:
        at = shlex.quote(mount)
        # btrfs frees a deleted snapshot in the background: wait for it, then read.
        read = ("timeout 300 btrfs subvolume sync %s >/dev/null 2>&1; sync -f %s 2>/dev/null; "
                "echo \"@@free %%s $(stat -f -c '%%%%a %%%%S' %s)\"" % (at, at, at))
        script = ["set +e", read % "start"]
        for i, (eid, _, cmds) in enumerate(root_jobs):
            script.append("rc=0")
            script += ["( %s ) </dev/null >&2 || rc=$?" % c for c in cmds]
            script += ["echo \"@@rc %d $rc\"" % i, read % i]
        for eid, _, _ in root_jobs:
            _emit(event="start", id=eid)
        try:
            p = subprocess.run(pkexec + ["sh", "-c", "\n".join(script)], capture_output=True,
                               text=True, errors="replace", timeout=CMD_TIMEOUT * len(root_jobs))
            out, err, code = p.stdout, p.stderr, p.returncode
        except (OSError, subprocess.TimeoutExpired) as e:
            out, err, code = "", str(e), -1
        rcs = {int(m.group(1)): int(m.group(2)) for m in re.finditer(r"^@@rc (\d+) (\d+)$", out, re.M)}
        free = {m.group(1): int(m.group(2)) * int(m.group(3))
                for m in re.finditer(r"^@@free (\w+) (\d+) (\d+)$", out, re.M)}
        last = (err.strip().splitlines() or [""])[-1][:200]
        for i, (eid, _, _) in enumerate(root_jobs):
            failed += rcs.get(i, 1) != 0
            if i in rcs:
                freed = gain(free.get(str(i - 1) if i else "start"), free.get(str(i)))
                total += freed or 0
                _emit(event="done", id=eid, ok=rcs[i] == 0, error="" if rcs[i] == 0 else last or "exit %d" % rcs[i],
                      **outcome(sized.get(eid), freed))
            else:                       # 126/127: the prompt was dismissed or not authorized
                _emit(event="done", id=eid, ok=False,
                      error=("no password prompt: no polkit agent running" if "authentication agent" in err
                             else "password prompt cancelled" if code in (126, 127) else last or "did not run"))
    was = avail(mount)
    for eid, _, cmds in [j for j in jobs if not j[1]]:
        _emit(event="start", id=eid)
        ok, last, said = True, "", None
        for c in cmds:
            try:
                p = subprocess.run(["sh", "-c", c], stdin=subprocess.DEVNULL, capture_output=True,
                                   text=True, errors="replace", timeout=CMD_TIMEOUT)
                n = reported_bytes(p.stdout)
                said = n if said is None else said + (n or 0)
                if p.returncode:
                    ok, last = False, ((p.stderr.strip().splitlines() or [""])[-1][:200]
                                       or "exit %d" % p.returncode)
            except (OSError, subprocess.TimeoutExpired) as e:
                ok, last = False, str(e)[:200]
        failed += not ok
        now, entry = avail(mount), sized.get(eid) or {}
        freed, was = gain(was, now), now
        total += freed or 0
        in_use = open_deleted(entry["paths"]) if entry.get("paths") and entry["action"] != "trash" else (0, [])
        _emit(event="done", id=eid, ok=ok, error=last, **outcome(entry, freed, said, in_use))
    return failed, total


# ── main ─────────────────────────────────────────────────────────────────────
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", action="store_true", help="free space only")
    ap.add_argument("--tree", metavar="PATH", help="size tree of one folder")
    ap.add_argument("--depth", type=int, default=3)
    ap.add_argument("--timeout", type=float, default=25)
    ap.add_argument("--mount", default="/")
    ap.add_argument("--sources", action="append", default=[], help="extra source file (repeatable)")
    ap.add_argument("--no-user-sources", action="store_true")
    ap.add_argument("--run", metavar="JSON", help='run confirmed entries: {"entries":[{"id","commands"}]}')
    a = ap.parse_args(argv)

    setup_env()
    started = time.monotonic()
    if a.run is not None:
        return main_run(a)
    clock = Clock(a.timeout)
    out = {"version": 1, "generated": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
           "root": root_info(a.mount)}
    if out["root"] is None:
        out["error"] = "cannot read free space of %s" % a.mount
        print(json.dumps(out))
        return 1
    if a.root:
        print(json.dumps(out))
        return 0

    errors, rejected = [], []
    user = [] if a.no_user_sources else [
        os.path.join(os.environ["XDG_CONFIG_HOME"], "archeotech", "storage-sources.json")]
    sources = load_sources([SHIPPED] + user + a.sources, errors)
    depth = max(1, a.depth)
    top = os.path.realpath(a.tree) if a.tree else home()   # a real folder name: no ~ or $ expansion
    if not os.path.isdir(top):
        out["error"] = "no such folder: %s" % a.tree
        print(json.dumps(out))
        return 1
    with cf.ThreadPoolExecutor(max_workers=2) as ex:
        walk = ex.submit(du, ["--max-depth=%d" % depth, top], clock)
        # Its own clock: a slow system folder does not make the scan partial.
        rest = None if a.tree else ex.submit(coverage, top, a.mount, Clock(a.timeout))
        if not a.tree:
            out["entries"] = build_entries(sources, clock, rejected)
            out["rejected"] = rejected
        lines, complete = walk.result()
        if rest:
            out["coverage"] = rest.result()
    out["tree"] = build_tree(top, depth, lines, complete, tier_rows(sources))
    out["errors"] = errors
    out["partial"] = clock.partial
    out["elapsed"] = round(time.monotonic() - started, 2)
    print(json.dumps(out, separators=(",", ":")))
    return 0


def main_run(a):
    try:
        wanted = json.loads(a.run)["entries"]
        assert isinstance(wanted, list) and all(isinstance(w, dict) for w in wanted)
    except (ValueError, KeyError, TypeError, AssertionError):
        _emit(event="result", ok=False, error="bad --run request", freed=0)
        return 2
    errors, rejected = [], []
    user = [] if a.no_user_sources else [
        os.path.join(os.environ["XDG_CONFIG_HOME"], "archeotech", "storage-sources.json")]
    sources = load_sources([SHIPPED] + user + a.sources, errors)
    settle(a.mount)                     # space deleted earlier is not this run's
    before = root_info(a.mount)
    jobs, refused = run_jobs(sources, wanted, Clock(60), rejected)
    sized = size_jobs(sources, jobs, Clock(20))
    for eid, why in refused:
        _emit(event="done", id=eid, ok=False, error=why)
    pkexec = shlex.split(os.environ.get("STORAGE_SCAN_PKEXEC", "pkexec"))
    failed, freed = run_cleanup(jobs, pkexec, a.mount, sized)
    failed += len(refused)
    settle(a.mount)
    after = root_info(a.mount)
    _emit(event="result", ok=failed == 0, before=before, after=after, freed=freed, failed=failed)
    return 0


if __name__ == "__main__":
    sys.exit(main())
