"""wallpaper-set.sh --span (item_148 wave 3): one image across the arrangement.

A fake `wlr-randr` prints the arrangement from $WLR_JSON (the fake `awww` of
test_wallpaper_fit logs the img calls), so no compositor or wallpaper daemon
is touched. Checks the part sizes, that neighbouring parts continue each other
(seams), scale, rotation, gaps, and the span marker (restore, logo toggle,
plain set). Needs ImageMagick; skipped without it.
"""
import json
import pathlib
import shutil
import subprocess
import unittest

from test_wallpaper_fit import Harness

FAKE_RANDR = """#!/bin/bash
cat "$WLR_JSON"
"""


def out(name, x, y, w, h, scale=1.0, transform="normal", enabled=True):
    return {"name": name, "enabled": enabled, "position": {"x": x, "y": y},
            "transform": transform, "scale": scale,
            "modes": [{"width": w, "height": h, "refresh": 60.0, "current": True}]}


class Span(Harness):
    def setUp(self):
        super().setUp()
        (self.bin / "wlr-randr").write_text(FAKE_RANDR)
        (self.bin / "wlr-randr").chmod(0o755)
        self.layout = self.home / "randr.json"
        # 320x100 horizontal stripes of columns: a 32-step grey ramp, so every
        # canvas column range has its own value and seams can be compared.
        self.ramp = self.home / "ramp.png"
        subprocess.run(["magick", "-size", "100x320", "gradient:black-white",
                        "-rotate", "-90", str(self.ramp)], check=True)

    def arrange(self, *outputs):
        self.layout.write_text(json.dumps(list(outputs)))

    def span(self, img=None, rc=0, **env):
        return self.run_script(args=[str(img or self.img), "--span"], rc=rc, WLR_JSON=str(self.layout), **env)

    def grey(self, path, x, y):
        return int(self.pixel(path, x, y)[:2], 16)

    def test_side_by_side_parts_continue_each_other(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100))
        sent = self.span()
        self.assertEqual(self.size(sent["eDP-1"]), "160x100")
        self.assertEqual(self.size(sent["DP-1"]), "160x100")
        # 300x200 cover-fitted to 320x100: thirds red | green | blue across both.
        self.assertEqual(self.pixel(sent["eDP-1"], 10, 50), "FF0000")
        self.assertEqual(self.pixel(sent["eDP-1"], 150, 50), "00FF00")
        self.assertEqual(self.pixel(sent["DP-1"], 150, 50), "0000FF")

    def test_seam_is_continuous(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100))
        sent = self.span(img=self.ramp)
        a, b = self.grey(sent["eDP-1"], 159, 50), self.grey(sent["DP-1"], 0, 50)
        self.assertLessEqual(abs(a - b), 3, (a, b))
        self.assertLess(self.grey(sent["eDP-1"], 0, 50), 10)
        self.assertGreater(self.grey(sent["DP-1"], 159, 50), 245)

    def test_rotated_portrait_next_to_landscape(self):
        # A 160x90 mode turned 90 degrees is a 90x160 portrait screen.
        self.arrange(out("DP-3", 0, 0, 160, 90, transform="90"), out("eDP-1", 90, 30, 160, 100))
        sent = self.span(img=self.ramp)
        self.assertEqual(self.size(sent["DP-3"]), "90x160")
        self.assertEqual(self.size(sent["eDP-1"]), "160x100")
        # Canvas 250 wide: DP-3 is its left 90 columns, eDP-1 the rest.
        a, b = self.grey(sent["DP-3"], 89, 50), self.grey(sent["eDP-1"], 0, 20)
        self.assertLessEqual(abs(a - b), 3, (a, b))

    def test_scaled_output_gets_its_pixel_size(self):
        # 200x125 at scale 1.25 is 160x100 logical: the same width as DP-1.
        self.arrange(out("eDP-1", 0, 0, 200, 125, scale=1.25), out("DP-1", 160, 0, 160, 100))
        sent = self.span(img=self.ramp)
        self.assertEqual(self.size(sent["eDP-1"]), "200x125")
        self.assertEqual(self.size(sent["DP-1"]), "160x100")
        a, b = self.grey(sent["eDP-1"], 199, 60), self.grey(sent["DP-1"], 0, 50)
        self.assertLessEqual(abs(a - b), 3, (a, b))

    def test_gap_between_screens_is_not_shown(self):
        # 40 px between the screens: the right one starts at canvas column 200.
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 200, 0, 160, 100))
        sent = self.span(img=self.ramp)
        a, b = self.grey(sent["eDP-1"], 159, 50), self.grey(sent["DP-1"], 0, 50)
        jump = 255 * 40 / 360
        self.assertGreater(b - a, jump - 6, (a, b))

    def test_disabled_output_is_left_out(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100, enabled=False))
        sent = self.span()
        self.assertEqual(list(sent), ["eDP-1"])
        self.assertEqual(self.pixel(sent["eDP-1"], 80, 50), "00FF00", "the canvas is eDP-1 alone")

    def test_marker_replays_on_restore_and_clears_on_a_plain_set(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100))
        first = self.span()
        marker = self.home / ".cache" / "wallpaper" / "last-span"
        self.assertTrue(marker.exists())
        self.log.unlink()
        again = self.run_script(args=["--restore"], WLR_JSON=str(self.layout))
        self.assertEqual(again, first)
        self.log.unlink()
        self.run_script(WLR_JSON=str(self.layout))
        self.assertFalse(marker.exists())

    def test_screen_images_are_dropped_in_span(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100))
        other = self.home / "other.png"
        subprocess.run(["magick", "-size", "50x50", "xc:#ffffff", str(other)], check=True)
        sent = self.run_script(args=[str(self.img), "--screen", "DP-1", str(other), "--span"],
                               WLR_JSON=str(self.layout))
        self.assertEqual(self.pixel(sent["DP-1"], 150, 50), "0000FF")
        self.assertFalse((self.home / ".cache" / "wallpaper" / "last-screens").exists())

    def test_without_wlr_randr_it_does_not_span(self):
        # wlr-randr that fails (no wlr-output-management): the per-screen path.
        (self.bin / "wlr-randr").write_text("#!/bin/bash\nexit 1\n")
        sent = self.span()
        self.assertEqual(sent, {"eDP-1": str(self.img), "DP-3": str(self.img)})

    @unittest.skipUnless(shutil.which("rsvg-convert"), "rsvg-convert not installed")
    def test_logo_toggle_keeps_the_span_and_centres_a_logo_per_output(self):
        self.arrange(out("eDP-1", 0, 0, 160, 100), out("DP-1", 160, 0, 160, 100))
        plain = self.span()
        self.log.unlink()
        on = self.run_script(args=["--toggle-logo", "arch"], WLR_JSON=str(self.layout))
        for name in ("eDP-1", "DP-1"):
            self.assertIn("-arch-span-", on[name])
            self.assertEqual(self.size(on[name]), "160x100")
        self.assertNotEqual(on["eDP-1"], plain["eDP-1"])


if __name__ == "__main__":
    unittest.main()
