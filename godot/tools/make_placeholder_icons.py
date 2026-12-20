"""Placeholder fusion / evolution icons (NOT final art): written to art/icons/ on a magenta background, so tools/import_icons.gd keys
and imports them like real icons. Replace with real art of the same name and re-run import_icons.gd.

    python godot/tools/make_placeholder_icons.py <id> [<id> ...]     # composed fusions / evolutions, read from their .tres
    python godot/tools/make_placeholder_icons.py --missing           # every fusion / evolution .tres whose art/icons PNG is missing

A fusion icon is its two parents' icons overlapped (lead parent big, second small). An evolution icon is its base icon on a
pale ring with a small star. The parents and base are read from content/fusions/<id>.tres / content/evolutions/<id>.tres.
Then:  godot --headless --path godot --script res://tools/import_icons.gd -- --only=<id>,<id>   and   godot --headless --path godot --import
"""
from PIL import Image, ImageDraw, ImageFilter
import os, re, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
GODOT = os.path.join(ROOT, "godot")
ICONS = os.path.join(GODOT, "assets", "icons")
OUT = os.path.join(ROOT, "art", "icons")

def spell_icon(sid):
    """The PNG of a base spell's icon, from its .tres (ext_resource Texture2D path)."""
    t = open(os.path.join(GODOT, "content", "spells", sid + ".tres"), encoding="utf-8").read()
    m = re.search(r'path="res://assets/icons/([^"]+)\.png"', t)
    return os.path.join(ICONS, m.group(1) + ".png")

def recipe(rid):
    for folder, prefix in (("fusions", "fusion_"), ("evolutions", "evo_")):
        p = os.path.join(GODOT, "content", folder, rid + ".tres")
        if os.path.exists(p):
            t = open(p, encoding="utf-8").read()
            m = re.search(r'fusion_parents = PackedStringArray\("([^"]+)", "([^"]+)"\)', t)
            if m:
                return prefix + rid, (m.group(1), m.group(2))
            m = re.search(r'evolves_from = "([^"]+)"', t)
            return prefix + rid, (m.group(1),)
    raise SystemExit("no fusion or evolution .tres named " + rid)

def outlined(img, grow=7, col=(20, 22, 48, 255)):
    a = img.split()[3].filter(ImageFilter.MaxFilter(grow * 2 + 1))
    base = Image.new("RGBA", img.size, col)
    base.putalpha(a)
    base.alpha_composite(img)
    return base

def make(rid):
    name, parents = recipe(rid)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    if len(parents) == 2:
        a = Image.open(spell_icon(parents[0])).convert("RGBA").resize((380, 380), Image.LANCZOS)
        b = Image.open(spell_icon(parents[1])).convert("RGBA").resize((300, 300), Image.LANCZOS)
        canvas.alpha_composite(outlined(a), (20, 100))
        canvas.alpha_composite(outlined(b), (190, 30))
    else:
        d = ImageDraw.Draw(canvas)
        d.ellipse((24, 24, 488, 488), outline=(255, 244, 200, 255), width=26)
        a = Image.open(spell_icon(parents[0])).convert("RGBA").resize((400, 400), Image.LANCZOS)
        canvas.alpha_composite(outlined(a), (56, 56))
        star = [(430, 20), (450, 70), (500, 75), (462, 108), (474, 160), (430, 132), (386, 160), (398, 108), (360, 75), (410, 70)]
        d.polygon(star, fill=(255, 236, 120, 255), outline=(20, 22, 48, 255))
    bg = Image.new("RGBA", (512, 512), (255, 0, 255, 255))
    bg.alpha_composite(canvas)
    bg.convert("RGB").save(os.path.join(OUT, name + ".png"))
    print("wrote", name)

ids = [a for a in sys.argv[1:] if not a.startswith("--")]
if "--missing" in sys.argv:
    for folder, prefix in (("fusions", "fusion_"), ("evolutions", "evo_")):
        for f in sorted(os.listdir(os.path.join(GODOT, "content", folder))):
            rid = f[:-5]
            if f.endswith(".tres") and not os.path.exists(os.path.join(OUT, prefix + rid + ".png")):
                t = open(os.path.join(GODOT, "content", folder, f), encoding="utf-8").read()
                if "wisp_familiar" not in t:
                    ids.append(rid)
for rid in ids:
    make(rid)
