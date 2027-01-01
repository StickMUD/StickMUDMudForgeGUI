#!/usr/bin/env python3
"""Copies the files that both GUIs share out of a StickMUDMudletGUI checkout, unchanged, or checks the copy.

    tools/sync.py <path to StickMUDMudletGUI> [--overwrite]
    tools/sync.py --check <path to StickMUDMudletGUI> [--report <file>]

It copies from master as it was last fetched, whatever is checked out there. When a copy was edited here it stops, as
the edit would be lost. --overwrite goes on.

The check fails when a file here is not what the Mudlet GUI had at the commit in src/shared/SOURCE, when that commit is
not on its master, or when the pictures and fonts that the package loads are others. It only warns when the Mudlet GUI
has changed a shared file since. The report has what changed as Markdown, and is empty when nothing did.
"""
import argparse
import hashlib
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS = [
    "Core_Bus", "Core_LookData", "Core_Color", "Core_Moments", "Core_Timers", "Core_Realms", "Core_State", "Core_Looks",
    "Core_Display", "Core_Choices", "Parts_Things", "Panel_Room", "Panel_Bag", "Panel_Effects", "Panel_Skills",
    "Panel_Players", "Panel_Events", "Panel_Help",
]
# What is copied, and to where. A folder is copied with all that is in it, and nothing else stays there.
FILES = {f"src/scripts/StickMUD/{name}.lua": f"src/shared/{name}.lua" for name in SCRIPTS} | {
    "features.json": "src/shared/features.json",
    "src/resources/icons": "src/ui/icons",
    "tests/display": "tests/display",
    "tests/fixtures.lua": "tests/fixtures.lua",
    "tests/lib/json.lua": "tests/json.lua",
}

# What the package loads from GitHub, at the tag or commit in GUI_FILES of tools/build.py.
LOADED = ["src/resources/art", "src/resources/fonts"]


def git(mudlet, *args):
    """What git says, or None when it fails."""
    done = subprocess.run(["git", "-C", mudlet, *args], capture_output=True, text=True)
    return done.stdout.strip() if done.returncode == 0 else None


def master(mudlet):
    """The Mudlet GUI's own master. In a clone of a fork, origin has another one."""
    for name in ("refs/remotes/upstream/master", "refs/remotes/origin/master", "refs/heads/master"):
        if git(mudlet, "rev-parse", "-q", "--verify", name):
            return name
    sys.exit(f"{mudlet} is no checkout of StickMUDMudletGUI with its master branch.")


def newest(mudlet):
    """That master for people: its name and commit."""
    return f"{master(mudlet).split('/', 2)[2]} at {git(mudlet, 'rev-parse', '--short', master(mudlet))}"


def on_master(mudlet, commit):
    return git(mudlet, "merge-base", "--is-ancestor", commit, master(mudlet)) is not None


def source_of(root):
    return (root / "src/shared/SOURCE").read_text().split()[-1]


def gui_ref(root):
    return re.search(r"/StickMUDMudletGUI/([^/]+)/src/resources/", (root / "tools/build.py").read_text())[1]


def blobs(mudlet, commit, path):
    """The files at a path of a commit, each by its place under the path, with git's hash of it."""
    made = {}
    for line in git(mudlet, "ls-tree", "-r", "-z", commit, "--", path).split("\0"):
        if line:
            about, name = line.split("\t")
            made[name.removeprefix(path)] = about.split()[2]
    return made


def copied(path):
    """The same for what is here."""
    files = [one for one in path.rglob("*") if one.is_file() and one.name != ".DS_Store"] if path.is_dir() else \
        [path] if path.exists() else []
    made = {}
    for one in files:
        data = one.read_bytes()
        name = "/" + one.relative_to(path).as_posix() if path.is_dir() else ""
        made[name] = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    return made


def differing(mudlet, root, commit):
    """What is not here as it is in the commit: the name here, the name there, and whether there is something here."""
    for path, copy in FILES.items():
        wanted, there = blobs(mudlet, commit, path), copied(root / copy)
        for name in sorted(wanted.keys() | there.keys()):
            if wanted.get(name) != there.get(name):
                yield copy + name, path + name, name in there


def broken(mudlet, root=ROOT):
    """What makes the copy wrong, each a sentence."""
    commit = source_of(root)
    if not git(mudlet, "rev-parse", "-q", "--verify", commit + "^{commit}"):
        return [f"{mudlet} does not have {commit}, which src/shared/SOURCE names. Fetch its whole history."]
    said = []
    if not on_master(mudlet, commit):
        said.append(f"{commit}, which src/shared/SOURCE names, is not on the master of the Mudlet GUI. Copy from there.")
    for copy, path, _ in differing(mudlet, root, commit):
        said.append(f"{copy} is not what the Mudlet GUI had as {path}. Change it there and copy it.")
    known = {*FILES.values(), "src/shared/SOURCE"}
    for one in sorted((root / "src/shared").rglob("*")):
        name = one.relative_to(root).as_posix()
        if one.is_file() and one.name != ".DS_Store" and name not in known:
            said.append(f"{name} is not among the files that tools/sync.py copies. Name it there, or remove it.")
    ref = gui_ref(root)
    if not git(mudlet, "rev-parse", "-q", "--verify", ref + "^{commit}"):
        said.append(f"{mudlet} does not have {ref}, which GUI_FILES in tools/build.py names. Fetch its tags.")
        return said
    for path in LOADED:
        if git(mudlet, "rev-parse", f"{ref}:{path}") != git(mudlet, "rev-parse", f"{commit}:{path}"):
            said.append(f"{path} is not the same at {ref} as in the copy. Move GUI_FILES in tools/build.py to a tag or "
                        "commit that has these files.")
    return said


def behind(mudlet, root=ROOT):
    """What the Mudlet GUI has changed since the copy, each a sentence. Only for a copy that is not broken."""
    commit, now = source_of(root), master(mudlet)
    said = []
    for path in FILES:
        if git(mudlet, "diff", "--quiet", commit, now, "--", path) is None:
            gone = "" if git(mudlet, "cat-file", "-e", f"{now}:{path}") is not None else " (no longer there)"
            said.append(f"{path}{gone}: " + "; ".join(git(mudlet, "log", "--format=%h %s", f"{commit}..{now}", "--",
                                                          path).splitlines()))
    return said


def check(mudlet, report):
    wrong = broken(mudlet)
    if wrong:
        sys.exit("\n".join(wrong))
    late = behind(mudlet)
    for one in late:
        print("::warning::The copy is behind the Mudlet GUI:", one)
    if not late:
        print("The copy is up to date with", newest(mudlet) + ".")
    if report:
        report.write_text("" if not late else "The MudForge interface has an older copy of these shared files:\n\n"
                          + "".join(f"- {one}\n" for one in late)
                          + "\nIn StickMUDMudForgeGUI, `python3 tools/sync.py <path to StickMUDMudletGUI>` copies them.\n")


def copy_all(mudlet, overwrite):
    commit = git(mudlet, "rev-parse", master(mudlet))
    if not overwrite:
        held = source_of(ROOT)
        if not on_master(mudlet, held):
            sys.exit(f"The copy here is from {held}, which is not on the Mudlet GUI's {newest(mudlet)}. Fetch there "
                     "first, or this would go back to an older version. --overwrite copies all the same.")
        edited = [copy for copy, _, here in differing(mudlet, ROOT, held) if here]
        if edited:
            sys.exit("\n".join(["These were edited here, and the copy would undo that:", *edited,
                                "Make the change in the Mudlet GUI. --overwrite copies all the same."]))
    gone = [path for path in FILES if git(mudlet, "cat-file", "-e", f"{commit}:{path}") is None]
    if gone:
        sys.exit("\n".join([f"The Mudlet GUI's {newest(mudlet)} does not have:", *gone,
                            "Change the names at the top of tools/sync.py. Nothing was copied."]))
    for path, copy in FILES.items():
        files = blobs(mudlet, commit, path)
        if "" not in files:
            shutil.rmtree(ROOT / copy, ignore_errors=True)
        for name, blob in files.items():
            target = ROOT / (copy + name)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(subprocess.run(["git", "-C", mudlet, "cat-file", "blob", blob], check=True,
                                              capture_output=True).stdout)
    (ROOT / "src/shared/SOURCE").write_text(f"StickMUDMudletGUI {commit}\n")
    print("Copied", len(SCRIPTS), "scripts, the list of features, the icons and the test data from", newest(mudlet) + ".")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("mudlet", type=pathlib.Path, help="a checkout of StickMUDMudletGUI")
    parser.add_argument("--check", action="store_true", help="copy nothing, and say whether the copy is right")
    parser.add_argument("--report", type=pathlib.Path, help="with --check, a file for what the copy lacks")
    parser.add_argument("--overwrite", action="store_true", help="copy also over what was edited here")
    args = parser.parse_args()
    if args.check:
        check(args.mudlet.resolve(), args.report)
    else:
        copy_all(args.mudlet.resolve(), args.overwrite)


if __name__ == "__main__":
    main()
