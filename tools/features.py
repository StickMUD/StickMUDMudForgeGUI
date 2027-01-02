#!/usr/bin/env python3
"""Writes docs/features.md from features.json, beipmu/features.json and the Mudlet GUI's list in src/shared.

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

`tools/features.py` writes this page from `features.json` here, in `beipmu`, and in the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Change it there.

The web client on [play.stickmud.com](https://play.stickmud.com) runs the GUI for Mudlet, so it has what Mudlet has.

- **Yes:** the client has it, and a test keeps it.
- **In its own way:** the client serves the same need with what its platform offers.
- **No:** the platform can't do it, or it was decided against.
- **Planned:** decided, and not built yet.
- **Not decided:** nobody has said yes or no yet.

| Feature | Mudlet | MudForge | BeipMU | Why or how |
| --- | --- | --- | --- | --- |
"""


def reason(answer):
    return answer.get("how") or answer.get("why") or answer.get("note", "")


def page():
    shared = json.loads((ROOT / "src/shared/features.json").read_text("utf-8"))
    mine = json.loads((ROOT / "features.json").read_text("utf-8"))
    beipmu = json.loads((ROOT / "beipmu/features.json").read_text("utf-8"))
    rows = []

    def add(name, what, mudlet, answer):
        # What beipmu/features.json doesn't name is the same there as in MudForge, and has the same reason.
        other = beipmu["answers"].get(name, answer)
        said = [reason(answer)] + ([f"BeipMU: {reason(other)}"] if other is not answer and reason(other) else [])
        rows.append((what, mudlet, ANSWERS[answer["is"]], ANSWERS[other["is"]], " ".join(filter(None, said))))

    for name, one in shared.items():
        add(name, one["what"], "Yes", mine["answers"][name])
    for name, one in mine["own"].items():
        add(name, one["what"], "No", {"is": "yes", "why": one["why"]})
    rows += [(one["what"], "No", "No", "Yes", one["why"]) for one in beipmu["own"].values()]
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
