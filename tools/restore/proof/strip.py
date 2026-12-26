#!/usr/bin/env python3
"""Writes compact copies of the restoration's modules for typing into a Studio play session
through execute_luau (the only route: Roblox refuses HttpService to this PC from a game script).

Usage: python3 -I tools/restore/proof/strip.py <out folder>
Full-line and trailing comments and leading whitespace are removed; nothing else changes. The
data module is written without its packed paint map (the proof reads the map from the meshes
in the place, RestoreKit.paintMap). After each module is put, compare its character count
with the count printed here plus one (the string's closing newline).
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
OUT = pathlib.Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)


def strip(src):
    out = []
    for line in src.splitlines():
        t = line.strip()
        if not t:
            continue
        if t.startswith("--") and not t.startswith("--!native") and not t.startswith("--!optimize"):
            continue
        i = t.find(" -- ")
        if i > 0 and t[:i].count('"') % 2 == 0:
            t = t[:i].rstrip()
        out.append(t)
    return "\n".join(out)


FILES = [
    ("RestorePlan", "src/client/RestorePlan.luau"),
    ("RestorePaint", "src/client/RestorePaint.luau"),
    ("RestoreKit", "src/client/RestoreKit.luau"),
    ("CounterRestore", "src/client/CounterRestore.luau"),
    ("RestoreReveal", "src/client/RestoreReveal.luau"),
    ("CounterMoment", "src/client/CounterMoment.luau"),
    ("RestoreProofRunner", "tools/restore/proof/runner.luau"),
]
for name, path in FILES:
    text = strip((ROOT / path).read_text(encoding="utf-8"))
    (OUT / (name + ".luau")).write_text(text, encoding="utf-8", newline="\n")
    print(name, len(text))
data = (ROOT / "src/shared/RestorePaintData.luau").read_text(encoding="utf-8")
text = strip(data[: data.index('\tblob = "')] + '\tblob = "",\n}\n')
(OUT / "RestorePaintData.luau").write_text(text, encoding="utf-8", newline="\n")
print("RestorePaintData", len(text))
