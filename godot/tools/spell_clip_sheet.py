#!/usr/bin/env python3
"""Contact sheets of the shipped clips: 3 frames (20 %, 50 %, 80 %) per clip, read back from godot/art/previews/<id>.webp,
so what you look at is exactly what the game plays.   python godot/tools/spell_clip_sheet.py [id ...]
Writes godot/shots/previews/clips_contact_1.png (and _2.png, 8 clips each)."""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
PREV = HERE.parent / "art" / "previews"
OUT = HERE.parent / "shots" / "previews"
idx = json.loads((HERE / "data" / "spell_clips.json").read_text())
ids = sys.argv[1:] or sorted(idx)
OUT.mkdir(parents=True, exist_ok=True)
W, H = 256, 144
for part in range(0, len(ids), 8):
    chunk = ids[part:part + 8]
    sheet = Image.new("RGB", (2 * (3 * W + 8), 4 * (H + 22)), (20, 20, 28))
    d = ImageDraw.Draw(sheet)
    for k, sid in enumerate(chunk):
        m = idx[sid]
        im = Image.open(PREV / f"{sid}.webp").convert("RGB")
        ox, oy = (k % 2) * (3 * W + 8), (k // 2) * (H + 22)
        d.text((ox + 4, oy + 4), f"{sid}  ({m['frames']} f @ {m['fps']} fps, {m['bytes'] // 1024} KB)", fill=(255, 255, 255))
        for j, frac in enumerate((0.2, 0.5, 0.8)):
            n = int(m["frames"] * frac)
            fr = im.crop(((n % m["cols"]) * m["w"], (n // m["cols"]) * m["h"], (n % m["cols"] + 1) * m["w"], (n // m["cols"] + 1) * m["h"]))
            sheet.paste(fr.resize((W, H), Image.LANCZOS), (ox + j * W, oy + 22))
    p = OUT / f"clips_contact_{part // 8 + 1}.png"
    sheet.save(p)
    print(p)
