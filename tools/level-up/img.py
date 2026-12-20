# Small image helpers for the level-up art prep: ffmpeg does the file I/O, numpy the pixels.
# Run with Blender's bundled Python (it has numpy).
import subprocess, json
import numpy as np

FFMPEG = "Z:/ffmpeg/ffmpeg.exe"
FFPROBE = "Z:/ffmpeg/ffprobe.exe"


def size(path):
    out = subprocess.run([FFPROBE, "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "json", path], capture_output=True, text=True, check=True).stdout
    s = json.loads(out)["streams"][0]
    return s["width"], s["height"]


def load(path):
    w, h = size(path)
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgba", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.uint8).reshape(h, w, 4).astype(np.float32) / 255.0


def save(path, img):
    a = np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8)
    h, w = a.shape[:2]
    subprocess.run([FFMPEG, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{w}x{h}", "-i", "-", "-frames:v", "1", "-update", "1", path], input=a.tobytes(), check=True)


def hexof(px):
    return "#%02X%02X%02X" % tuple(int(round(float(c) * 255)) for c in px[:3])
