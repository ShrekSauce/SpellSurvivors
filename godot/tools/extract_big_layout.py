"""Extracts the picked big-map layouts from the sketch sheets into JSON for the GDScript map builders.
  python godot/tools/extract_big_layout.py            (writes godot/tools/data/big_park.json, big_graveyard.json)
Park = option 2 "Valley Run" (3rd svg of big_park_layouts.html is option 3; option 2 is the 2nd .map svg),
Graveyard = option C "Fogmoor Crossing" (3rd .map svg). Coordinates stay in sketch (svg) units; the builders subtract
the sketch position of today's heart to get world units (park (84,166), graveyard (160,84))."""
import re, json, sys, os
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(ROOT, "..", "..", "art", "concepts", "environment")

def panel(fn, idx):
    s = open(os.path.join(ART, fn), encoding="utf8").read()
    starts = [m.start() for m in re.finditer(r'<svg class="map"', s)]
    seg = s[starts[idx]:s.find("</svg>", starts[idx]) + 6]
    seg = re.sub(r"&#\d+;|&\w+;", " ", seg)
    seg = seg.replace('<use href=', '<use href=')
    return ET.fromstring(seg)

def tag(e): return e.tag.split("}")[-1]
def f(v, d=0.0): return float(v) if v is not None else d

def parse_transform(t):
    tx = ty = rot = 0.0; sc = 1.0
    if t:
        m = re.search(r"translate\(([-\d.]+)[ ,]([-\d.]+)\)", t)
        if m: tx, ty = float(m.group(1)), float(m.group(2))
        m = re.search(r"rotate\(([-\d.]+)", t)
        if m: rot = float(m.group(1))
        m = re.search(r"scale\(([-\d.]+)", t)
        if m: sc = float(m.group(1))
    return tx, ty, rot, sc

HEART_TR = ""
def walk(root, handler):
    # Skips the heart group (translate(...) containing the old map): handler gets (elem, in_heart, clip_depth).
    def rec(e, heart, off):
        for c in e:
            t = tag(c)
            h = heart
            o = off
            if t == "g":
                tr = c.get("transform") or ""
                if tr.strip() == HEART_TR:
                    h = True
                handler(c, heart, "g")
                rec(c, h, o)
            else:
                handler(c, heart, t)
    rec(root, False, (0, 0))

def common(e, out):
    t = tag(e)
    a = e.attrib
    if t == "use":
        href = a.get("href", "").lstrip("#")
        if "transform" in a:
            tx, ty, rot, sc = parse_transform(a["transform"])
        else:
            tx, ty, rot, sc = f(a.get("x")), f(a.get("y")), 0.0, 1.0
        out["uses"].append({"k": href, "x": tx, "y": ty, "rot": rot, "s": sc})
    elif t == "circle":
        if a.get("stroke") == "#ffd23f" and a.get("stroke-dasharray"):
            out["pads"].append([f(a["cx"]), f(a["cy"]), f(a["r"])])
        elif a.get("stroke") == "#ff6a5a" and a.get("stroke-dasharray"):
            out["boss"] = [f(a["cx"]), f(a["cy"]), f(a["r"])]
    elif t == "ellipse":
        if a.get("stroke") == "#7d9a62":
            out["rings"].append([f(a["cx"]), f(a["cy"]), f(a["rx"]), f(a["ry"])])
        elif a.get("stroke") == "#2e3836":
            out["islands"].append([f(a["cx"]), f(a["cy"]), f(a["rx"]), f(a["ry"])])
    elif t == "rect" and a.get("fill") == "#c9a77a":
        tx, ty, rot, sc = parse_transform(a.get("transform"))
        m = re.search(r"rotate\(([-\d.]+) ([-\d.]+) ([-\d.]+)\)", a.get("transform", ""))
        px, py = (float(m.group(2)), float(m.group(3))) if m else (0.0, 0.0)
        out["bridges"].append([f(a["x"]), f(a["y"]), f(a["width"]), f(a["height"]), rot, px, py])
    elif t == "path":
        d = a.get("d", "")
        fill = a.get("fill"); stroke = a.get("stroke"); w = f(a.get("stroke-width"))
        if stroke == "#6fb3d6" and fill == "none":
            out["water_lines"].append({"d": d, "w": w})
        elif fill == "#6fb3d6":
            out["water_polys"].append(d)
        elif stroke in ("#e6cb96", "#a89a80") and fill == "none":
            out["roads"].append({"d": d, "w": w})
        elif stroke in ("#1f4a2a", "#26382f"):
            out["hedges"].append({"d": d, "w": w})
        elif stroke == "#6f7478" and fill == "none" and w > 1.0:
            out["cliffs"].append({"d": d, "w": w})
        elif stroke == "#2b3033" and w > 3 and fill == "none":
            pass
        elif fill and fill.startswith("#") and fill not in ("none",) and not stroke and a.get("opacity"):
            out["tints"].append({"d": d, "fill": fill, "op": f(a.get("opacity"), 1.0)})
        elif stroke == "#7d9a62":
            pass
        else:
            out.setdefault("_unclassified", []).append({"fill": fill, "stroke": stroke, "w": w, "d": d[:60]})

def run(fn, idx, name, heart_tr):
    global HEART_TR
    HEART_TR = heart_tr
    root = panel(fn, idx)
    out = {k: [] for k in ["uses", "pads", "rings", "islands", "bridges", "water_lines", "water_polys", "roads", "hedges", "cliffs", "tints"]}
    out["boss"] = None
    heart_stuff = {"uses": []}
    def handler(e, heart, t):
        if heart: return
        tt = tag(e)
        if tt == "g":
            if e.get("fill") == "#8e8a9a":    # stepping stones
                out.setdefault("stones", [])
                for c in e:
                    out["stones"].append([f(c.get("cx")), f(c.get("cy")), f(c.get("r"))])
            elif e.get("transform") and any(tag(c) == "rect" and c.get("fill") == "#2a211e" for c in e):
                tx, ty, rot, sc = parse_transform(e.get("transform"))
                out.setdefault("graves", []).append([tx, ty, rot])
            return
        common(e, out)
    walk(root, handler)
    # outline = first path
    first = [c for c in root if tag(c) == "path"][0]
    out["outline"] = first.get("d")
    # chest / shrine / curse runs: the first run of each is the new content, the second is today's heart.
    runs = {"chest": [], "shrine": [], "curse": []}
    cur = {}
    for u in out["uses"]:
        if u["k"] in runs:
            runs[u["k"]].append(u)
    # split into [new..., heart...] by order of appearance: heart is the last N (park: 10/6/3, graveyard: 10/6/3)
    heart_n = {"chest": 10, "shrine": 6, "curse": 3}
    for k in runs:
        lst = runs[k]
        out[k + "s_new"] = [[u["x"], u["y"]] for u in lst[:-heart_n[k]]]
        out[k + "s_heart"] = [[u["x"], u["y"]] for u in lst[-heart_n[k]:]]
    out["uses"] = [u for u in out["uses"] if u["k"] not in runs]
    # spawn star
    for t in root.iter():
        if tag(t) == "text" and (t.text or "").strip() == "★":
            out["spawn"] = [f(t.get("x")), f(t.get("y")) - 3.2]
    # sanity
    json.dump(out, open(os.path.join(ROOT, "data", name), "w"), indent=0)
    print(name, {k: (len(v) if isinstance(v, list) else v) for k, v in out.items() if k != "outline"})
    for u in out.get("_unclassified", [])[:20]:
        print("  unclassified", u)

os.makedirs(os.path.join(ROOT, "data"), exist_ok=True)
run("big_park_layouts.html", 1, "big_park.json", "translate(24 106)")
run("big_graveyard_layouts.html", 2, "big_graveyard.json", "translate(100 24)")
