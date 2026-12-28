#!/usr/bin/env python3
"""Lays the bench's sounds end to end in one file, so they go to Roblox as one upload and load together.

Usage: python3 -I tools/bench/sounds.py <folder of bnc_*.wav> <sheet.wav>
Prints the Luau table for Sounds.SHEETS (where each sound starts and how long it is). The samples
are copied as they are; only silence goes between them.
"""

import pathlib
import sys
import wave

RATE = 44100
LEAD = 0.10  # silence in front of the first
GAP = 0.12  # at least this much between two, so none runs into the next after Roblox's encoding
GRID = 0.05  # and each starts on a round time

folder, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
sheet = bytearray()
at = LEAD
lines = []
for path in sorted(folder.glob("bnc_*.wav")):
    with wave.open(str(path)) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth()) == (RATE, 1, 2), path.name
        frames, count = w.readframes(w.getnframes()), w.getnframes()
    start = round(at * RATE)
    sheet += bytes(start * 2 - len(sheet)) + frames
    long = count / RATE
    lines.append(f"{path.stem} = {{ {at:.2f}, {long:.2f} }},")
    steps = -(-(at + long + GAP) // GRID)
    at = round(steps * GRID, 2)
sheet += bytes(round(GAP * RATE) * 2)
with wave.open(str(out), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(bytes(sheet))
print("\n".join(lines))
print(f"-- {len(lines)} sounds, {len(sheet) / 2 / RATE:.2f} s", file=sys.stderr)
