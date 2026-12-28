#!/usr/bin/env python3
"""Films the game's real client code without Studio: runs it on a stepped clock (roblox.luau), then
draws every frame in Chromium (draw.html) and encodes an mp4. A preview for composition and timing
while Studio is busy, never the proof: that is a recording in Studio.

usage: python3 -I tools/preview/film.py <scenario.luau> <out.mp4> --view 1104x624 --inset 36
         --pictures <folder> [--pictures <folder>] --fonts <folder> --back <picture> [--set k=v]
         [--stills 1.2,3.4] [--fps 30]
Needs the Luau CLI ($LUAU), node with playwright, ffmpeg, and fontTools + Pillow.
The fonts folder holds fredoka.ttf, n600.ttf, n700.ttf and n800.ttf.
"""
import argparse, base64, json, os, pathlib, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
a = argparse.ArgumentParser()
a.add_argument("scenario")
a.add_argument("out")
a.add_argument("--view", default="1104x624")
a.add_argument("--inset", type=int, default=36)
a.add_argument("--pictures", action="append", default=[])
a.add_argument("--fonts", required=True)
a.add_argument("--back", required=True)
a.add_argument("--set", action="append", default=[])
a.add_argument("--stills", default="")
a.add_argument("--fps", type=int, default=30)
a.add_argument("--from", dest="start", type=float, default=0)
a.add_argument("--to", dest="end", type=float, default=1e9)
a.add_argument("--scale", type=float, default=1)
o = a.parse_args()
w, h = map(int, o.view.split("x"))


def quote(text):
    n = 1
    while "]" + "=" * n + "]" in text:
        n += 1
    return "[" + "=" * n + "[\n" + text + "]" + "=" * n + "]"


from fontTools.ttLib import TTFont
from PIL import Image

fonts = []
for name in ("fredoka", "n600", "n700", "n800"):
    f = TTFont(f"{o.fonts}/{name}.ttf")
    up, cmap, hmtx, hhea = f["head"].unitsPerEm, f.getBestCmap(), f["hmtx"], f["hhea"]
    adv = ",".join(f"[{c}]={hmtx[cmap[c]][0] / up:.4f}" for c in range(32, 127) if c in cmap)
    fonts.append(f"{name}={{line={(hhea.ascent - hhea.descent) / up:.4f},up={hhea.ascent / up:.4f},adv={{{adv}}}}}")
pictures = {}
for folder in o.pictures:
    for p in sorted(pathlib.Path(folder).glob("*.png")):
        pictures[p.stem] = p
sizes = {k: Image.open(p).size for k, p in pictures.items()}
sources = {str(p.relative_to(ROOT)): p.read_text() for d in ("src/shared", "src/client") for p in (ROOT / d).rglob("*.luau")}
code = "local FONTS = {" + ",".join(fonts) + "}\n"
code += "local PICTURES = {" + ",".join(f'["{k}"]={{{s[0]},{s[1]}}}' for k, s in sizes.items()) + "}\n"
code += "local SOURCES = {\n" + ",\n".join(f"[{json.dumps(k)}] = {quote(v)}" for k, v in sources.items()) + "}\n"
code += (HERE / "roblox.luau").read_text()
code += f"\nVIEW.w, VIEW.h, VIEW.inset = {w}, {h}, {o.inset}\nlocal SET = {{" + ",".join(f'["{s.split("=")[0]}"]="{s.split("=")[1]}"' for s in o.set) + f"}}\nlocal FPS = {o.fps}\n"
code += pathlib.Path(o.scenario).read_text()
tmp = pathlib.Path(tempfile.mkdtemp())
(tmp / "run.luau").write_text(code)
r = subprocess.run([os.environ.get("LUAU", "luau"), str(tmp / "run.luau")], capture_output=True, text=True)
frames, notes = [], []
for line in r.stdout.splitlines():
    (frames if line.startswith("F{") else notes).append(line)
print("\n".join(notes[-40:]))
if r.returncode:
    sys.exit((r.stderr or r.stdout)[-3000:])
frames = [f[1:] for f in frames]
stills = [float(s) for s in o.stills.split(",") if s]
if stills:
    keep = [min(len(frames) - 1, round(s * o.fps)) for s in stills]
else:
    keep = [i for i in range(len(frames)) if o.start <= i / o.fps <= o.end]
(tmp / "frames.json").write_text("[" + ",".join(frames[i] for i in keep) + "]")
used = {k: str(p) for k, p in pictures.items()}
used["_back"] = o.back
data = {k: "data:image/%s;base64,%s" % ("jpeg" if p.endswith("jpg") else "png", base64.b64encode(open(p, "rb").read()).decode()) for k, p in used.items()}
ff = {n: "data:font/ttf;base64," + base64.b64encode(open(f"{o.fonts}/{n}.ttf", "rb").read()).decode() for n in ("fredoka", "n600", "n700", "n800")}
(tmp / "setup.json").write_text(json.dumps({"pictures": data, "fonts": ff, "w": w, "h": h + o.inset, "inset": o.inset, "scale": o.scale}))
subprocess.run(["node", str(HERE / "draw.js"), str(HERE / "draw.html"), str(tmp)], check=True)
shots = sorted(tmp.glob("shot*.jpg"))
if stills:
    base = pathlib.Path(o.out).with_suffix("")
    for s, p in zip(stills, shots):
        Image.open(p).save(f"{base}-{s:05.2f}.png")
else:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(o.fps), "-i", str(tmp / "shot%05d.jpg"), "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-c:v", "libx264", "-crf", "16", "-preset", "veryfast", "-pix_fmt", "yuv420p", o.out], check=True)
print(len(shots), "frames", tmp)
