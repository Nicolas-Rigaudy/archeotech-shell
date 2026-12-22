"""One owner applies wallpapers (item_146): only Services/Theming/Wallpapers.qml
may run wallpaper-set.sh or talk to awww."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
OWNER = "Services/Theming/Wallpapers.qml"
ALLOWED = {OWNER, "Commons/Paths.qml"}   # Paths only defines the location
CALL = re.compile(r"\bwallpaperSet\b|[\"'][^\"']*(wallpaper-set\.sh|\bawww\b|\bswww\b)")


class WallpaperOwner(unittest.TestCase):
    def test_only_the_service_applies(self):
        hits = []
        for d in ("Commons", "Modules", "Services", "Widgets", "modules", "packs", "shell.qml"):
            base = ROOT / d
            for f in [base] if base.is_file() else sorted(base.rglob("*.qml")):
                rel = str(f.relative_to(ROOT))
                if rel in ALLOWED:
                    continue
                for n, line in enumerate(f.read_text().splitlines(), 1):
                    if CALL.search(line.split("//")[0]):
                        hits.append(f"{rel}:{n}: {line.strip()}")
        self.assertEqual(hits, [])
        self.assertIn("wallpaperSet", (ROOT / OWNER).read_text())


if __name__ == "__main__":
    unittest.main()
