#!/usr/bin/env python3
"""Copies the files that both GUIs share out of a StickMUDMudletGUI checkout, unchanged.

usage: tools/sync.py <path to StickMUDMudletGUI>
"""
import pathlib
import shutil
import subprocess
import sys

SHARED = [
    "Core_Bus", "Core_Timers", "Core_Realms", "Core_State", "Core_Looks", "Core_Display", "Parts_Things", "Panel_Room",
    "Panel_Bag", "Panel_Effects", "Panel_Skills", "Panel_Players", "Panel_Events", "Panel_Help",
]

root = pathlib.Path(__file__).resolve().parent.parent
source = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) == 2 else sys.exit(__doc__)


def git(*args):
    return subprocess.run(["git", "-C", source, *args], check=True, capture_output=True, text=True).stdout.strip()


scripts = source / "src/scripts/StickMUD"
if git("status", "--porcelain", "--", str(scripts), "src/resources/icons"):
    sys.exit("The Mudlet GUI has changes that are not committed. Commit them first, so the copy can name its source.")
for name in SHARED:
    shutil.copyfile(scripts / f"{name}.lua", root / "src/shared" / f"{name}.lua")
icons = root / "src/ui/icons"
shutil.rmtree(icons, ignore_errors=True)
shutil.copytree(source / "src/resources/icons", icons)
shutil.copyfile(source / "tests/fixtures.lua", root / "tests/fixtures.lua")
shutil.copytree(source / "tests/display", root / "tests/display", dirs_exist_ok=True)
shutil.copyfile(source / "tests/lib/json.lua", root / "tests/json.lua")
(root / "src/shared/SOURCE").write_text(f"StickMUDMudletGUI {git('rev-parse', 'HEAD')}\n")
print("Copied", len(SHARED), "scripts, the icons and the fixtures.")
