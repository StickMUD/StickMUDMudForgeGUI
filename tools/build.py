#!/usr/bin/env python3
"""Builds dist/stickmud-mudforge-<version>.mfp and the Client.Package message that offers it.

    tools/build.py [<address of the folder the game will offer the file from>] [--mudlet <path>] [--behind "<reason>"]

With an address it is for a release. That needs a checkout of StickMUDMudletGUI, beside this one or where --mudlet says,
and stops when the copy of the shared files is behind it. --behind goes on all the same, and wants to know why.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import zipfile

import sync

root = pathlib.Path(__file__).resolve().parent.parent
src, dist = root / "src", root / "dist"
ID = "stickmud"
GUI_FILES = "https://raw.githubusercontent.com/StickMUD/StickMUDMudletGUI/137/src/resources/"
DESCRIPTION = "Panels, chat and vitals for playing StickMUD."

version = (root / "VERSION").read_text().strip()
if not re.fullmatch(r"\d+\.\d+\.\d+", version):
    sys.exit("VERSION must be three numbers with dots, as MudForge compares it.")


def drawing(path):
    text = path.read_text().strip()
    return re.sub(r">\s+<", "><", text).replace("#000", "currentColor").replace('xmlns="http://www.w3.org/2000/svg" ', "")


def look_data():
    """The table of shared/Core_LookData.lua, which the page needs too."""
    script = "StickMUD = {} dofile(arg[1]) io.write(dofile(arg[2]).encode(StickMUD.lookData))"
    made = subprocess.run(["lua5.1", "-", src / "shared/Core_LookData.lua", root / "tests/json.lua"], input=script,
                          check=True, stdout=subprocess.PIPE, text=True)
    return json.loads(made.stdout)


def sizes(look):
    """What the pictures around a card measure, as properties that page.css counts with."""
    edge, crest, sparks = (look["sizes"][name] for name in ("edge", "crest", "sparks"))
    made = {f"edge-{name}": edge[name] for name in ("top", "bottom", "side", "corner", "length")}
    made |= {"crest-wide": crest["width"], "crest-high": crest["height"], "crest-line": crest["line"],
             "sparks-wide": sparks["width"], "sparks-high": sparks["height"]}
    return " ".join(f"--{name}: {size}px;" for name, size in made.items())


def page():
    ui = src / "ui"
    js = (ui / "page.js").read_text()
    names = set(re.findall(r'icon\("(\w+)"', js))
    lua = "\n".join(path.read_text() for path in src.rglob("*.lua"))
    names |= {path.stem for path in (ui / "icons").glob("*.svg") if re.search(rf"\b{path.stem}\b", lua)}
    icons = {name: drawing(ui / "icons" / f"{name}.svg") for name in sorted(names)}
    js = js.replace("@ICONS@", json.dumps(icons))
    look = look_data()
    js = js.replace("@LOOK@", json.dumps(look, separators=(",", ":"), sort_keys=True))
    css = (ui / "page.css").read_text().replace("@FONTS@", GUI_FILES + "fonts/").replace("@SIZES@", sizes(look))
    html = (ui / "page.html").read_text().replace("@CSS@", css).replace("@JS@", js)
    if "]==]" in html or js.count("</script"):
        sys.exit("The page has a text that would end it early.")
    # A back slash means itself in a long bracket, and the first line break after it would stay.
    return f"StickMUD.page = [==[{html}]==]\n"


def modules():
    made = {path.relative_to(src).as_posix(): path.read_text() for path in sorted(src.rglob("*.lua")) if path.name != "main.lua"}
    made["parts.lua"] = made["parts.lua"].replace("@ART@", GUI_FILES + "art/")
    made["page.lua"] = page()
    return made


def widget_id(name):
    """The id that MudForge gives a plugin's widget, by its own reckoning."""
    number = 0
    for letter in f"{ID}-{name}":
        number = (number * 31 + ord(letter)) & 0xFFFFFFFF
    return f"plugin-widget-{abs(number - (1 << 32) if number >= 1 << 31 else number):x}"


def layout():
    """MudForge's docs do not describe this file. It is what the client itself saves, in tiles of a 1600 by 814 window."""
    def tile(name, cell, column, order, wide, high, x, y, w, h):
        return {"id": name, "x": x, "y": y, "width": w, "height": h, "isVisible": True, "userHidden": False, "zIndex": 1,
                "tile": {"cell": cell, "column": column, "order": order, "colShare": wide, "rowShare": high}}

    # These have a place too: MudForge fits the windows to the screen only when each of its own has one.
    def hidden(name, cell, column, order, wide, high):
        return {**tile(name, cell, column, order, wide, high, 60, 60, 350, 300), "isVisible": False, "userHidden": True}

    return {"widgetPositions": [
        tile("terminal", "left-top", 0, 0, 0.5, 0.88, 0, 0, 798, 714),
        tile(widget_id("vitals"), "left-bottom", 0, 1, 0.5, 0.12, 0, 718, 798, 96),
        tile(widget_id("panels"), "middle", 1, 0, 0.24, 1, 802, 0, 382, 814),
        tile("map", "right-top", 2, 0, 0.26, 0.45, 1188, 0, 412, 364),
        tile(widget_id("chat"), "right-bottom", 2, 1, 0.26, 0.55, 1188, 368, 412, 446),
        # The windows of this package show the same and more.
        hidden("group", "middle", 1, 1, 0.24, 0.3),
        hidden("chat", "right-bottom", 2, 2, 0.26, 0.3),
        hidden("status", "left-bottom", 0, 2, 0.5, 0.12),
    ], "mobileWidgetPositions": [], "widgetSettings": {}, "layoutPresets": []}


def check(files):
    main = files["main.lua"]
    loaded = re.findall(r'loadModule\("([^"]+)"\)', main)
    if sorted(loaded) != sorted(set(files) - {"main.lua"}):
        sys.exit(f"main.lua does not load what there is: {set(loaded) ^ (set(files) - {'main.lua'})}")
    for name, text in files.items():
        if re.search(r"\b(setmetatable|getmetatable|loadstring) *\(|\bcoroutine\.|^\s*goto \w+$", re.sub(r"--.*", "", text), re.M) and name != "page.lua":
            sys.exit(f"{name} uses something that MudForge does not have.")
        if len(text.encode()) > 1_000_000:
            sys.exit(f"{name} is over the limit of a file.")
        subprocess.run(["luac5.1", "-p", "-"], input=text.encode(), check=True)


def check_copy(mudlet, reason):
    if not mudlet.is_dir():
        sys.exit(f"There is no checkout of StickMUDMudletGUI at {mudlet}. Say with --mudlet where it is.")
    wrong = sync.broken(mudlet)
    late = [] if wrong else sync.behind(mudlet)
    if wrong or late and not reason:
        sys.exit("\n".join(["This copy of the shared files should not be released:", *wrong, *late]))
    if late:
        print("Released behind the Mudlet GUI, because:", reason, *late, sep="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("address", nargs="?")
    parser.add_argument("--mudlet", type=pathlib.Path, default=root.parent / "StickMUDMudletGUI")
    parser.add_argument("--behind", metavar="REASON")
    args = parser.parse_args()
    if args.address:
        check_copy(args.mudlet.resolve(), args.behind)
    files = modules()
    files["main.lua"] = (src / "main.lua").read_text().replace("@VERSION@", version)
    check(files)
    # For the tests, which run what is shipped.
    out = dist / "plugin"
    for name, text in files.items():
        (out / name).parent.mkdir(parents=True, exist_ok=True)
        (out / name).write_text(text)
    manifest = [{"id": ID, "name": "StickMUD", "version": version, "author": "Tamarindo@StickMUD", "description": DESCRIPTION,
                 "files": sorted(set(files) - {"main.lua"})}]
    package = {"formatVersion": 1, "packageId": "pkg:stickmud", "name": "StickMUD", "version": version, "description": DESCRIPTION,
               "author": "Tamarindo@StickMUD", "homepage": "https://www.stickmud.com", "contents": ["plugins", "layout", "settings"], "plugins": [ID]}
    entries = {"package.json": json.dumps(package, indent=2), "plugins/manifest.json": json.dumps(manifest, indent=2),
               "layout.json": json.dumps(layout(), indent=2),
               # Version 1.0.0 made MudForge turn this off.
               "settings.json": json.dumps({"appSettings": {"dynamicWidgetLayout": True}}, indent=2), f"plugins/{ID}.lua": files["main.lua"]}
    entries.update({f"plugins/{ID}/{name}": text for name, text in files.items() if name != "main.lua"})
    path = dist / f"stickmud-mudforge-{version}.mfp"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as bundle:
        for name, text in sorted(entries.items()):
            # The same sources give the same file, and so the same sha256.
            info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            bundle.writestr(info, text)
    offer = {"client": "MudForge", "name": "StickMUD", "version": version,
             "url": (args.address or "https://example.invalid").rstrip("/") + "/" + path.name,
             "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "description": DESCRIPTION}
    (dist / "offer.json").write_text(json.dumps(offer, indent=2) + "\n")
    print(path, path.stat().st_size, "bytes")
    print(offer["sha256"])


if __name__ == "__main__":
    main()
