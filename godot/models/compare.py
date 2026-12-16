"""Builds godot/shots/compare_<name>.png: model sheet crops (left) vs fresh renders (right).
Usage: python compare.py [name ...]   (names: orbit kiln rime clover volt dusk imp ghoul brute caster charger brute_boss)
Needs Pillow and the Godot console exe path in env GODOT."""
import os, subprocess, sys
from PIL import Image, ImageDraw
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GD = os.path.join(ROOT, "godot")
GODOT = os.environ.get("GODOT", r"C:\Users\andre\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe")
# sheet, y0, y1, [front, side, back, iso] x ranges, thumbnail box
M = {
 "orbit":  ("01_hero_wizard", 150, 600, [(20,400),(420,740),(800,1140),(1165,1500)], (1388,817,1502,935)),
 "kiln":   ("02a_fire", 95, 620, [(40,400),(450,700),(770,1110),(1165,1500)], (1308,760,1486,930)),
 "rime":   ("02b_frost", 90, 570, [(70,370),(450,730),(780,1080),(1190,1470)], (1307,851,1452,992)),
 "clover": ("02c_nature", 115, 560, [(50,400),(450,750),(770,1110),(1150,1510)], (1317,862,1446,992)),
 "volt":   ("wizard_5_volt", 140, 560, [(0,430),(430,710),(710,1150),(1150,1536)], (1292,738,1485,935)),
 "dusk":   ("wizard_6_dusk", 90, 570, [(60,345),(440,690),(800,1090),(1165,1450)], (1304,800,1459,965)),
 "imp":    ("03_imp", 245, 590, [(20,390),(410,760),(780,1140),(1170,1500)], (1324,765,1495,927)),
 "ghoul":  ("04_ghoul", 245, 610, [(20,400),(410,740),(755,1140),(1165,1510)], (1348,790,1487,927)),
 "brute":  ("05_brute", 180, 560, [(10,450),(490,730),(735,1185),(1190,1520)], (1332,850,1453,970)),
 "caster": ("06_caster", 155, 640, [(50,390),(440,740),(800,1140),(1190,1490)], (1275,778,1477,967)),
 "charger":("07_charger", 130, 460, [(25,375),(380,790),(805,1130),(1140,1510)], (1357,852,1494,982)),
 "brute_boss": ("08_elite_boss", 185, 530, [(25,455),(490,690),(720,1135),(1165,1500)], (1333,847,1478,980)),
}
CLOSE = {"ghoul": 1.35, "brute": 1.2, "brute_boss": 1.2, "charger": 1.55, "caster": 1.1, "wizard_rime": 1.0}
ZOOM = {"wizard_volt": 1.15, "wizard_dusk": 1.15}
P = 400
CREAM = (253, 244, 232)

def render(view, out, yaw, pitch, dist=None, close=True):
    a = [GODOT, "--path", GD, "--position", "-10000,-10000", "--resolution", "1280x720", "res://models/model_viewer.tscn", "--",
         "--shot=" + out, "--view=" + view, "--yaw=%s" % yaw, "--pitch=%s" % pitch]
    if close: a.append("--close=%s" % CLOSE.get(view, 1.0))
    if view in ZOOM and not dist: a.append("--zoom=%s" % ZOOM[view])
    if dist: a.append("--nofog")
    if dist: a.append("--dist=%s" % dist)
    subprocess.run(a, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def fit(img, size, bg=CREAM):
    img = img.copy(); img.thumbnail(size, Image.LANCZOS)
    c = Image.new("RGB", size, bg); c.paste(img, ((size[0]-img.width)//2, (size[1]-img.height)//2)); return c

def build(name):
    sheet, y0, y1, xs, th = M[name]
    view = name if name.startswith("brute_boss") or not name in ("orbit","kiln","rime","clover","volt","dusk") else "wizard_" + name
    tmp = os.path.join(ROOT, "godot", "shots", "_tmp_%s_" % name)
    sh = Image.open(os.path.join(ROOT, "art", "concepts", sheet + ".png")).convert("RGB")
    cfg = [("FRONT", 180, 12), ("SIDE", 90, 12), ("BACK", 0, 12), ("ISO", 150, 50)]
    left, right = [], []
    for (lbl, yaw, pitch), (x0, x1) in zip(cfg, xs):
        left.append(fit(sh.crop((x0, y0, x1, y1)), (P, P)))
        out = tmp + lbl + ".png"; render(view, out, yaw, pitch)
        r = Image.open(out).convert("RGB"); k_ = r.height / 720.0; cx_, cy_ = r.width // 2, r.height // 2; r = r.crop((int(cx_-360*k_), int(cy_-360*k_), int(cx_+360*k_), int(cy_+360*k_)))
        right.append(fit(r, (P, P)));  os.remove(out)
    out = tmp + "GAME.png"; render(view, out, 150, 50, dist=22, close=True)
    g = Image.open(out).convert("RGB"); g = g.crop((int(g.width // 2 - 80 * g.height / 720), int(g.height // 2 - 80 * g.height / 720), int(g.width // 2 + 80 * g.height / 720), int(g.height // 2 + 80 * g.height / 720))).resize((P, P), Image.NEAREST); os.remove(out)
    thumb = fit(sh.crop(th), (P, P))
    W = P * 4 + 30
    img = Image.new("RGB", (W, P * 3 + 20), (30, 30, 40))
    d = ImageDraw.Draw(img)
    for i in range(4):
        cx, cy = (i % 2) * P, (i // 2) * P
        img.paste(left[i], (cx, cy)); img.paste(right[i], (cx + 2 * P + 30, cy))
        d.text((cx + 6, cy + 4), "SHEET " + cfg[i][0], fill=(20, 20, 60)); d.text((cx + 2 * P + 36, cy + 4), "RENDER " + cfg[i][0], fill=(20, 20, 60))
    img.paste(thumb, (0, 2 * P + 20)); img.paste(g, (2 * P + 30, 2 * P + 20))
    d.text((6, 2 * P + 24), "SHEET gameplay thumbnail", fill=(255, 255, 255)); d.text((2 * P + 36, 2 * P + 24), "RENDER game camera (dist 22, pitch 50, 2.5x crop)", fill=(255, 255, 255))
    img.save(os.path.join(GD, "shots", "compare_%s.png" % name))
    print("saved compare_%s.png" % name)

if __name__ == "__main__":
    for n in (sys.argv[1:] or M.keys()):
        build(n)
