#!/usr/bin/env python3
"""
Extract the original Elf Bowling (1999, NStorm / NVision Design) assets from
YOUR OWN copy of the game's .exe and convert them into Roku-friendly files.

Nothing extracted by this script is meant to be committed: the output folders
are listed in .gitignore. The repo only contains code.

How the original stores its data
--------------------------------
The game is a Borland C++Builder app. Its art and sound live in three custom
Win32 resources inside the .exe:

  NVDPACKFILE / PACKEDFILE  magic "NVD Rules!"
        header (16 bytes magic, u32 count, u32 data_start), then `count`
        40-byte entries: name[24], u32 packed_size, u32 unpacked_size,
        u32 offset, u32 reserved. Every entry is a zlib stream holding a
        .bmp (8-bit palettized) or .wav file.
        Name prefixes are flags for the game engine:
          "#4" -> the game also builds a 1/4-size copy at runtime
          "%"  -> (purpose not yet known; kept in assets.json)
  NVDCASTFILE / CASTS       magic "The NStorm Cannon Rules!"
        frame cache: 40-byte header (u32 count at +32), then 116-byte
        records: name[32] ("#" = quarter-size copy, "RX" = mirrored copy),
        then width/height and a crop box. Copied out raw; not needed yet.
  NVDPARMFILE / PARMS       magic "NV us, you strange little monkey!"
        sprite layout: 48-byte header (u32 count at +40), then 88-byte
        records: name[28], i32 x, i32 y, u32 flags, padding. x/y are the
        sprite's CENTRE on the original 640x480 screen. Flag bits:
        0x001 shown at start, 0x100 transparent (white key),
        0x200 moved/animated by game code. Records run in screen order:
        0-1 message box, 2-42 title screen, 43-105 game screen,
        106-155 rules/exit screens. Written to roku/layout.json.

Usage
-----
    python tools/extract_assets.py path/to/elfbowl.exe

Requires Python 3.8+ and Pillow (pip install -r requirements.txt).
"""
import argparse
import io
import json
import os
import re
import struct
import sys
import wave
import zlib

try:
    from PIL import Image, ImageDraw, ImageOps
except ImportError:  # pragma: no cover
    sys.exit("Pillow is required:  pip install -r requirements.txt")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_RAW_DIR = os.path.join(ROOT, "build", "extracted")
DEFAULT_ROKU_DIR = os.path.join(ROOT, "roku")

PACK_MAGIC = b"NVD Rules!"
# Palette index 255 (pure white) is the original's transparent colour key.
# Some details (elf hat trim, collars, score boxes) use that same white, so
# only key-white CONNECTED TO THE IMAGE EDGE is made transparent; enclosed
# white stays white. Images listed here have real see-through holes instead.
KEY_INDEX = 255
KEY_ALL_WHITE = {"SnowFlake1b", "SnowFlake2b", "SnowFlake3b"}
# The layout data flags these as transparent (0x100) even though their corner
# pixel isn't the key colour, e.g. the tunnel opening in the top scenery.
KEY_FORCE = {"LeftSceneTop", "RightSceneTop"}
TARGET_RATE = 44100  # Roku plays 16-bit PCM WAV; normalise everything to this


# --------------------------------------------------------------------------
# Minimal PE resource reader (avoids a pefile dependency)
# --------------------------------------------------------------------------
def read_pe_resources(exe):
    """Return {(type_name, res_name): bytes} for named custom resources."""
    if exe[:2] != b"MZ":
        raise ValueError("not a Windows executable (missing MZ header)")
    pe = struct.unpack_from("<I", exe, 0x3C)[0]
    if exe[pe:pe + 4] != b"PE\0\0":
        raise ValueError("not a PE executable")
    nsect = struct.unpack_from("<H", exe, pe + 6)[0]
    opt_size = struct.unpack_from("<H", exe, pe + 20)[0]
    opt = pe + 24
    magic = struct.unpack_from("<H", exe, opt)[0]
    dd = opt + (96 if magic == 0x10B else 112)
    rsrc_rva, _ = struct.unpack_from("<II", exe, dd + 2 * 8)
    sections = []
    for i in range(nsect):
        s = opt + opt_size + i * 40
        vsize, va, rsize, rptr = struct.unpack_from("<IIII", exe, s + 8)
        sections.append((va, max(vsize, rsize), rptr))

    def rva2off(rva):
        for va, size, rptr in sections:
            if va <= rva < va + size:
                return rva - va + rptr
        raise ValueError("RVA %#x not in any section" % rva)

    base = rva2off(rsrc_rva)

    def name_of(entry_name):
        if entry_name & 0x80000000:
            o = base + (entry_name & 0x7FFFFFFF)
            n = struct.unpack_from("<H", exe, o)[0]
            return exe[o + 2:o + 2 + n * 2].decode("utf-16-le")
        return entry_name

    def entries(dir_off):
        named, ids = struct.unpack_from("<HH", exe, base + dir_off + 12)
        for i in range(named + ids):
            n, o = struct.unpack_from("<II", exe, base + dir_off + 16 + i * 8)
            yield name_of(n), o

    out = {}
    for tname, toff in entries(0):
        if not isinstance(tname, str) or not toff & 0x80000000:
            continue
        for rname, roff in entries(toff & 0x7FFFFFFF):
            if not roff & 0x80000000:
                continue
            for _, loff in entries(roff & 0x7FFFFFFF):
                drva, dsize = struct.unpack_from("<II", exe, base + loff)
                o = rva2off(drva)
                out[(tname, rname)] = exe[o:o + dsize]
                break
    return out


# --------------------------------------------------------------------------
# PACKEDFILE
# --------------------------------------------------------------------------
def unpack_files(pack):
    if not pack.startswith(PACK_MAGIC):
        raise ValueError("PACKEDFILE resource has unexpected magic")
    count = struct.unpack_from("<I", pack, 16)[0]
    files = []
    for i in range(count):
        o = 24 + i * 40
        raw_name = pack[o:o + 24].split(b"\0")[0].decode("latin-1")
        psize, usize, off, _ = struct.unpack_from("<IIII", pack, o + 24)
        data = zlib.decompress(pack[off:off + psize])
        if len(data) != usize:
            raise ValueError("size mismatch for %s" % raw_name)
        m = re.match(r"^(#4)?(%)?(.*)$", raw_name)
        files.append({
            "packed_name": raw_name,
            "name": m.group(3),
            "quarter_copy": bool(m.group(1)),
            "percent_flag": bool(m.group(2)),
            "data": data,
        })
    return files


# Index ranges of PARMS records per screen (see module docstring)
SCREENS = (("message", 0, 1), ("title", 2, 42), ("game", 43, 105), ("info", 106, 155))


def parse_layout(parms):
    """PARMS resource -> {screen: {sprite_name: {x, y, flags}}}"""
    count = struct.unpack_from("<I", parms, 40)[0]
    out = {s: {} for s, _, _ in SCREENS}
    for i in range(count):
        r = parms[48 + i * 88:48 + (i + 1) * 88]
        name = r[:28].split(b"\0")[0].decode("latin-1")
        if not name:
            continue
        x, y, flags = struct.unpack_from("<iiI", r, 28)
        for screen, lo, hi in SCREENS:
            if lo <= i <= hi:
                out[screen][name] = {"x": x, "y": y, "flags": flags}
    return out


def safe_stem(name):
    stem = os.path.splitext(name)[0]
    return re.sub(r"[^A-Za-z0-9_-]+", "_", stem).strip("_")


# --------------------------------------------------------------------------
# Conversions
# --------------------------------------------------------------------------
def bmp_to_png(data, key_all=False, mirror=False, force_key=False):
    """8-bit BMP -> RGBA PNG. If the top-left pixel is the white key colour the
    image is a sprite: key-white reachable from the edges becomes transparent
    (or all key-white, with key_all). mirror=True makes the original's "RX"
    left-right flipped copy."""
    im = Image.open(io.BytesIO(data))
    im.load()
    keyed = im.mode == "P" and (im.getpixel((0, 0)) == KEY_INDEX or force_key)
    rgba = im.convert("RGBA")
    if keyed:
        w, h = im.size
        mask = im.point(lambda p: 255 if p == KEY_INDEX else 0).convert("L")
        if not key_all:
            # mark edge-connected key pixels as 128, then keep only those
            for x in range(w):
                for y in (0, h - 1):
                    if mask.getpixel((x, y)) == 255:
                        ImageDraw.floodfill(mask, (x, y), 128)
            for y in range(h):
                for x in (0, w - 1):
                    if mask.getpixel((x, y)) == 255:
                        ImageDraw.floodfill(mask, (x, y), 128)
            mask = mask.point(lambda v: 255 if v == 128 else 0)
        alpha = mask.point(lambda v: 0 if v else 255)
        rgba.putalpha(alpha)
    if mirror:
        rgba = ImageOps.mirror(rgba)
    buf = io.BytesIO()
    rgba.save(buf, "PNG", optimize=True)
    return buf.getvalue(), im.size, keyed


def mirrored_names(casts):
    """Bitmaps the original also uses left-right flipped (CASTS "...RX.bmp")."""
    if not casts:
        return set()
    count, hdr = struct.unpack_from("<II", casts, 32)
    out = set()
    for i in range(count):
        name = casts[hdr + i * 116:hdr + i * 116 + 32].split(b"\0")[0].decode("latin-1")
        if name.endswith("RX.bmp") and not name.startswith("#"):
            out.add(name[:-len("RX.bmp")] + ".bmp")
    return out


def wav_to_pcm16(data, rate_out=TARGET_RATE):
    """Any 8/16-bit mono/stereo PCM WAV -> 16-bit mono WAV at rate_out
    (linear interpolation). Pure Python so it runs anywhere."""
    w = wave.open(io.BytesIO(data))
    ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
    frames = w.readframes(n)
    if width == 1:
        samples = [(b - 128) << 8 for b in frames]
    elif width == 2:
        samples = list(struct.unpack("<%dh" % (len(frames) // 2), frames))
    else:
        raise ValueError("unsupported sample width %d" % width)
    if ch > 1:
        samples = [sum(samples[i:i + ch]) // ch for i in range(0, len(samples), ch)]
    if rate != rate_out and samples:
        step = rate / rate_out
        out_n = int(len(samples) * rate_out / rate)
        last = len(samples) - 1
        res = []
        for i in range(out_n):
            pos = i * step
            j = int(pos)
            f = pos - j
            a = samples[j]
            b = samples[j + 1] if j < last else a
            res.append(int(a + (b - a) * f))
        samples = res
    buf = io.BytesIO()
    o = wave.open(buf, "wb")
    o.setnchannels(1)
    o.setsampwidth(2)
    o.setframerate(rate_out)
    o.writeframes(struct.pack("<%dh" % len(samples), *samples))
    o.close()
    return buf.getvalue(), rate, width * 8


def make_channel_art(logo_bmp, roku_dir):
    """Home-screen icons and splash built from the original logo. The logo's
    letter fills share the white key colour, so use it unkeyed on white."""
    logo = Image.open(io.BytesIO(logo_bmp)).convert("RGBA")
    bg = (255, 255, 255, 255)
    specs = {
        "icon_hd.png": (290, 218),
        "icon_fhd.png": (540, 405),
        "splash_hd.png": (1280, 720),
        "splash_fhd.png": (1920, 1080),
    }
    for fname, (w, h) in specs.items():
        canvas = Image.new("RGBA", (w, h), bg)
        scale = min(w * 0.85 / logo.width, h * 0.6 / logo.height)
        lw, lh = int(logo.width * scale), int(logo.height * scale)
        l = logo.resize((lw, lh), Image.LANCZOS)
        canvas.alpha_composite(l, ((w - lw) // 2, (h - lh) // 2))
        canvas.convert("RGB").save(os.path.join(roku_dir, "images", fname))


# --------------------------------------------------------------------------
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("exe", help="path to your elfbowl.exe")
    ap.add_argument("--raw-dir", default=DEFAULT_RAW_DIR,
                    help="where to put untouched originals (default build/extracted)")
    ap.add_argument("--roku-dir", default=DEFAULT_ROKU_DIR,
                    help="Roku app root to write converted assets into (default roku/)")
    args = ap.parse_args(argv)

    with open(args.exe, "rb") as fh:
        exe = fh.read()
    res = read_pe_resources(exe)
    pack = res.get(("NVDPACKFILE", "PACKEDFILE"))
    if pack is None:
        sys.exit("This doesn't look like Elf Bowling 1: no NVDPACKFILE resource found.")

    raw_dir = args.raw_dir
    img_dir = os.path.join(args.roku_dir, "images", "game")
    snd_dir = os.path.join(args.roku_dir, "sounds")
    for d in (os.path.join(raw_dir, "files"), img_dir, snd_dir):
        os.makedirs(d, exist_ok=True)

    for (t, n), blob in res.items():
        if t.startswith("NVD"):
            with open(os.path.join(raw_dir, "%s.bin" % n), "wb") as fh:
                fh.write(blob)

    manifest = {"images": {}, "sounds": {}}
    logo_bmp = None
    to_mirror = mirrored_names(res.get(("NVDCASTFILE", "CASTS")))
    for f in unpack_files(pack):
        with open(os.path.join(raw_dir, "files", f["name"]), "wb") as fh:
            fh.write(f["data"])
        stem = safe_stem(f["name"])
        ext = os.path.splitext(f["name"])[1].lower()
        if ext == ".bmp":
            variants = [(stem, False)]
            if f["name"] in to_mirror:
                variants.append((stem + "RX", True))
            for out_stem, mirror in variants:
                png, size, keyed = bmp_to_png(f["data"], stem in KEY_ALL_WHITE, mirror,
                                              stem in KEY_FORCE)
                with open(os.path.join(img_dir, out_stem + ".png"), "wb") as fh:
                    fh.write(png)
                # opaque area, for the original's sprite hit tests
                bbox = Image.open(io.BytesIO(png)).convert("RGBA").getchannel("A").getbbox()
                manifest["images"][out_stem] = {
                    "file": "pkg:/images/game/%s.png" % out_stem,
                    "original": f["name"], "w": size[0], "h": size[1],
                    "bbox": list(bbox) if bbox else [0, 0, size[0], size[1]],
                    "transparent": keyed, "mirrored": mirror,
                    "quarter_copy": f["quarter_copy"], "percent_flag": f["percent_flag"],
                }
            if stem == "BowlingLogo":
                logo_bmp = f["data"]
        elif ext == ".wav":
            pcm, rate, bits = wav_to_pcm16(f["data"])
            with open(os.path.join(snd_dir, stem + ".wav"), "wb") as fh:
                fh.write(pcm)
            frames = (len(pcm) - 44) // 2   # 16-bit mono after conversion
            manifest["sounds"][stem] = {
                "file": "pkg:/sounds/%s.wav" % stem,
                "original": f["name"], "orig_rate": rate, "orig_bits": bits,
                "ms": int(frames * 1000 / TARGET_RATE),   # length, for lip-sync
            }

    with open(os.path.join(args.roku_dir, "assets.json"), "w") as fh:
        json.dump(manifest, fh, indent=1, sort_keys=True)
    with open(os.path.join(raw_dir, "assets.json"), "w") as fh:
        json.dump(manifest, fh, indent=1, sort_keys=True)

    parms = res.get(("NVDPARMFILE", "PARMS"))
    if parms:
        with open(os.path.join(args.roku_dir, "layout.json"), "w") as fh:
            json.dump(parse_layout(parms), fh, indent=1, sort_keys=True)

    if logo_bmp:
        make_channel_art(logo_bmp, args.roku_dir)

    print("Extracted %d images and %d sounds" % (len(manifest["images"]), len(manifest["sounds"])))
    print("  originals  -> %s" % os.path.relpath(raw_dir, ROOT))
    print("  roku assets -> %s, %s" % (os.path.relpath(img_dir, ROOT), os.path.relpath(snd_dir, ROOT)))


if __name__ == "__main__":
    main()
