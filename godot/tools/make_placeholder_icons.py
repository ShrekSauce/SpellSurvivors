"""Placeholder fusion icons: the two parent icons overlapped (NOT final art), written to art/icons/ on a magenta
background so tools/import_icons.gd keys and imports them like real icons. Replace with real art of the same name.
Run:  python godot/tools/make_placeholder_icons.py   then import_icons.gd (see that script's header)."""
from PIL import Image, ImageFilter
import os
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
ICONS = os.path.join(ROOT, "godot", "assets", "icons")
OUT = os.path.join(ROOT, "art", "icons")
# result -> (big icon, small icon)
RECIPES = {
    "fusion_shatter_shot": ("magic_bolt", "frost_nova"),
    "fusion_seed_shot": ("magic_bolt", "thornline"),
    "fusion_sun_wheel": ("arcane_orbit", "fireball"),
    "fusion_bramble_guard": ("arcane_orbit", "thornline"),
    "fusion_living_conduit": ("chain_spark", "thornline"),
}
def outlined(img, grow=7, col=(20, 22, 48, 255)):
    a = img.split()[3].filter(ImageFilter.MaxFilter(grow * 2 + 1))
    base = Image.new("RGBA", img.size, col)
    base.putalpha(a)
    base.alpha_composite(img)
    return base
for rid, (big, small) in RECIPES.items():
    a = Image.open(os.path.join(ICONS, big + ".png")).convert("RGBA").resize((380, 380), Image.LANCZOS)
    b = Image.open(os.path.join(ICONS, small + ".png")).convert("RGBA").resize((300, 300), Image.LANCZOS)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    canvas.alpha_composite(outlined(a), (20, 100))
    canvas.alpha_composite(outlined(b), (190, 30))
    bg = Image.new("RGBA", (512, 512), (255, 0, 255, 255))
    bg.alpha_composite(canvas)
    bg.convert("RGB").save(os.path.join(OUT, rid + ".png"))
    print("wrote", rid)
