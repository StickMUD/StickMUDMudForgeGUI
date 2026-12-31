#!/usr/bin/env python3
"""Copies the files that both GUIs share out of a StickMUDMudletGUI checkout, unchanged.

usage: tools/sync.py <path to StickMUDMudletGUI>
"""
import pathlib
import shutil
import subprocess
import sys

SCRIPTS = [
    "Core_Bus", "Core_LookData", "Core_Timers", "Core_Realms", "Core_State", "Core_Looks", "Core_Display", "Parts_Things",
    "Panel_Room", "Panel_Bag", "Panel_Effects", "Panel_Skills", "Panel_Players", "Panel_Events", "Panel_Help",
]
# What is copied, and to where. A folder is copied with all that is in it, and nothing else stays there.
FILES = {f"src/scripts/StickMUD/{name}.lua": f"src/shared/{name}.lua" for name in SCRIPTS} | {
    "features.json": "src/shared/features.json",
    "src/resources/icons": "src/ui/icons",
    "tests/display": "tests/display",
    "tests/fixtures.lua": "tests/fixtures.lua",
    "tests/lib/json.lua": "tests/json.lua",
}

root = pathlib.Path(__file__).resolve().parent.parent
source = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) == 2 else sys.exit(__doc__)


def git(*args):
    return subprocess.run(["git", "-C", source, *args], check=True, capture_output=True, text=True).stdout.strip()


if git("status", "--porcelain", "--", *FILES):
    sys.exit("The Mudlet GUI has changes that are not committed. Commit them first, so the copy can name its source.")
for path, copy in FILES.items():
    if (source / path).is_dir():
        shutil.rmtree(root / copy, ignore_errors=True)
        shutil.copytree(source / path, root / copy)
    else:
        shutil.copyfile(source / path, root / copy)
(root / "src/shared/SOURCE").write_text(f"StickMUDMudletGUI {git('rev-parse', 'HEAD')}\n")
print("Copied", len(SCRIPTS), "scripts, the list of features, the icons and the test data.")
