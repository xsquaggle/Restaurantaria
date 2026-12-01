"""Minimal PNG reader/writer on numpy + zlib (8-bit, non-interlaced; gray, RGB, palette, RGBA)."""
import struct
import zlib

import numpy as np

SIG = b"\x89PNG\r\n\x1a\n"


def _paeth_row(filt, prior, bpp):
    out = bytearray(filt)
    n = len(out)
    for x in range(n):
        a = out[x - bpp] if x >= bpp else 0
        b = prior[x]
        c = prior[x - bpp] if x >= bpp else 0
        p = a + b - c
        pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        if pa <= pb and pa <= pc:
            pr = a
        elif pb <= pc:
            pr = b
        else:
            pr = c
        out[x] = (out[x] + pr) & 255
    return out


def _avg_row(filt, prior, bpp):
    out = bytearray(filt)
    for x in range(len(out)):
        a = out[x - bpp] if x >= bpp else 0
        out[x] = (out[x] + ((a + prior[x]) >> 1)) & 255
    return out


def read(path):
    data = open(path, "rb").read()
    assert data[:8] == SIG, "not a PNG"
    pos = 8
    idat = []
    plte = None
    trns = None
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            w, h, depth, ctype, comp, filt, inter = struct.unpack(">IIBBBBB", body)
        elif kind == b"PLTE":
            plte = np.frombuffer(body, np.uint8).reshape(-1, 3)
        elif kind == b"tRNS":
            trns = body
        elif kind == b"IDAT":
            idat.append(body)
        elif kind == b"IEND":
            break
    assert depth == 8 and inter == 0, (depth, inter)
    chans = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    bpp = chans
    stride = w * chans
    raw = zlib.decompress(b"".join(idat))
    rows = np.zeros((h, stride), np.uint8)
    prior = bytes(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)]
        if f == 0:
            cur = np.frombuffer(line, np.uint8)
        elif f == 1:
            a = np.frombuffer(line, np.uint8).reshape(w, chans).astype(np.int64)
            cur = (np.cumsum(a, axis=0) % 256).astype(np.uint8).reshape(-1)
        elif f == 2:
            cur = ((np.frombuffer(line, np.uint8).astype(np.int16) + np.frombuffer(prior, np.uint8)) % 256).astype(np.uint8)
        elif f == 3:
            cur = np.frombuffer(bytes(_avg_row(line, prior, bpp)), np.uint8)
        elif f == 4:
            cur = np.frombuffer(bytes(_paeth_row(line, prior, bpp)), np.uint8)
        else:
            raise ValueError("bad filter %d" % f)
        rows[y] = cur
        prior = cur.tobytes()
    px = rows.reshape(h, w, chans)
    if ctype == 6:
        return px.copy()
    out = np.zeros((h, w, 4), np.uint8)
    if ctype == 2:
        out[..., :3] = px
        out[..., 3] = 255
    elif ctype == 0:
        out[..., :3] = px
        out[..., 3] = 255
    elif ctype == 4:
        out[..., :3] = px[..., :1]
        out[..., 3] = px[..., 1]
    elif ctype == 3:
        idx = px[..., 0]
        out[..., :3] = plte[idx]
        alpha = np.full(256, 255, np.uint8)
        if trns:
            alpha[:len(trns)] = np.frombuffer(trns, np.uint8)
        out[..., 3] = alpha[idx]
    return out


def _chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)


def write(path, img, alpha=True):
    img = np.ascontiguousarray(img)
    h, w = img.shape[:2]
    if not alpha:
        img = img[..., :3]
    chans = img.shape[2]
    ctype = 6 if chans == 4 else 2
    a = img.astype(np.int16)
    sub = a.copy()
    sub[:, 1:, :] = (a[:, 1:, :] - a[:, :-1, :]) % 256
    sub = sub.astype(np.uint8).reshape(h, w * chans)
    raw = np.concatenate([np.ones((h, 1), np.uint8), sub], axis=1).tobytes()
    out = SIG + _chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ctype, 0, 0, 0))
    out += _chunk(b"IDAT", zlib.compress(raw, 9)) + _chunk(b"IEND", b"")
    open(path, "wb").write(out)
