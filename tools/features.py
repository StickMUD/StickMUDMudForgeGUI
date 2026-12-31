#!/usr/bin/env python3
"""Writes docs/features.md from features.json and the Mudlet GUI's list in src/shared.

    tools/features.py
    tools/features.py --check    writes nothing, and ends with 1 when the page is out of date
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "docs/features.md"
ANSWERS = {"yes": "Yes", "own": "In its own way", "no": "No", "owed": "Planned", "open": "Not decided"}
TOP = """# What each client has

`tools/features.py` writes this page from `features.json` here and in the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Change it there.

The web client on [play.stickmud.com](https://play.stickmud.com) runs the GUI for Mudlet, so it has what Mudlet has.

- **Yes:** the client has it, and a test keeps it.
- **In its own way:** the client serves the same need with what its platform offers.
- **No:** the platform can't do it, or it was decided against.
- **Planned:** decided, and not built yet.
- **Not decided:** nobody has said yes or no yet.

| Feature | Mudlet | MudForge | Why or how |
| --- | --- | --- | --- |
"""


def page():
    shared = json.loads((ROOT / "src/shared/features.json").read_text("utf-8"))
    mine = json.loads((ROOT / "features.json").read_text("utf-8"))
    rows = []
    for name, one in shared.items():
        answer = mine["answers"][name]
        rows.append((one["what"], "Yes", ANSWERS[answer["is"]], answer.get("how") or answer.get("why") or answer.get("note", "")))
    rows += [(one["what"], "No", "Yes", one["why"]) for one in mine["own"].values()]
    return TOP + "".join(f"| {' | '.join(row)} |\n".replace("|  |", "| |") for row in rows)


if __name__ == "__main__":
    if sys.argv[1:] == ["--check"]:
        if not PAGE.exists() or PAGE.read_text("utf-8") != page():
            sys.exit("docs/features.md is out of date. Run python3 tools/features.py.")
    elif sys.argv[1:]:
        sys.exit(__doc__)
    else:
        PAGE.parent.mkdir(exist_ok=True)
        PAGE.write_text(page(), "utf-8")
