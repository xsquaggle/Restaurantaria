#!/usr/bin/env python3
"""The house-style gate (STYLE.md): screens take colours, fonts and motion from the shared kit
(Theme, MotionPlan, Motion), never from numbers of their own.

Counts, in every file under src/client, the colours, fonts and tweens written straight into
the file. A file may never hold more than its allowance in style_baseline.json, and a file
that is not listed there (a new screen) may hold none. Allowances only go down: after a
screen is moved onto the kit, run with --update to lower them.

Usage: python3 -I tests/offline/style_gate.py [--update]
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
BASELINE = ROOT / "tests/offline/style_baseline.json"
# Where the tokens themselves live.
EXEMPT = {"Theme.luau"}
KINDS = {
    "colour": re.compile(r"Color3\.(?:fromHex|fromRGB|new)\("),
    "font": re.compile(r"Font\.new\(|Enum\.Font\."),
    "tween": re.compile(r"TweenInfo\.new\(|Enum\.EasingStyle\."),
}


def count():
    found = {}
    for path in sorted((ROOT / "src/client").rglob("*.luau")):
        if path.name in EXEMPT:
            continue
        code = "\n".join(line.split("--", 1)[0] for line in path.read_text(encoding="utf-8").splitlines())
        row = {kind: len(rx.findall(code)) for kind, rx in KINDS.items()}
        if any(row.values()):
            found[path.relative_to(ROOT / "src/client").as_posix()] = row
    return found


def main():
    found = count()
    if "--update" in sys.argv:
        old = json.loads(BASELINE.read_text()) if BASELINE.exists() else None
        if old is not None:
            for name, row in found.items():
                for kind, n in row.items():
                    if n > old.get(name, {}).get(kind, 0):
                        sys.exit("refused: %s %s would rise to %d; allowances only go down" % (name, kind, n))
        BASELINE.write_text(json.dumps(found, indent=1, sort_keys=True) + "\n")
    allowed = json.loads(BASELINE.read_text())
    over = []
    for name, row in found.items():
        for kind, n in row.items():
            limit = allowed.get(name, {}).get(kind, 0)
            if n > limit:
                over.append("%s: %d %s written in the file, allowance %d" % (name, n, kind, limit))
    ranked = sorted(found.items(), key=lambda kv: -sum(kv[1].values()))
    print("off-kit colours, fonts and tweens per file (0 = fully on the kit)")
    for name, row in ranked:
        print("  %-28s %3d  (colour %d, font %d, tween %d)" % (name, sum(row.values()), row["colour"], row["font"], row["tween"]))
    print("total %d in %d files" % (sum(sum(r.values()) for r in found.values()), len(found)))
    if over:
        print("STYLE GATE FAILED\n  " + "\n  ".join(over))
        sys.exit(1)
    print("STYLE GATE PASSED")


if __name__ == "__main__":
    main()
