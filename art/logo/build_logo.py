#!/usr/bin/env python
"""Spell Survivors vector logo generator.

Outputs (in this folder): logo_vec_1.svg .. logo_vec_3.svg, icon_vec.svg,
icon_vec_fg_432.svg, icon_vec_bg_432.svg.  Text is converted to outlines with
fontTools so the SVGs have no font dependency.  Render with render.py.

Run:  python build_logo.py
Tweak the constants below (colours, kerning, tracking, arc, outline).
"""
import math
import os
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = {
    "lilita": os.path.join(HERE, "font", "LilitaOne-Regular.ttf"),
    "titan": os.path.join(HERE, "font", "TitanOne-Regular.ttf"),
}

# ---------------------------------------------------------------- colours
NAVY = "#1b1d3a"        # outlines
EXTRUDE = "#3d2b86"     # extruded 3D layer
GOLD_STOPS = [(0, "#ffe55e"), (0.4, "#ffc23a"), (1, "#ff8a1c")]
ICE_STOPS = [(0, "#ffffff"), (0.4, "#b4f1ff"), (1, "#2fa6ff")]
HILITE = "#ffffff"
HILITE_OPACITY = 0.85
GOLD = "#ffc13d"
GOLD_LIGHT = "#ffe58a"
CYAN = "#52f0ff"
ICON_BG = "#1c2246"

# ---------------------------------------------------------------- variants
# word spec: text, cap height (px), tracking (px), kerning dict, arc radius (None = straight)
COMMON = dict(outline=17, ring=7, depth=24, hi=15)
VARIANTS = {
    1: dict(font="lilita", extrude=True, hi_h=15,
            spell=dict(cap=470, track=22, kern={}, arc=None),
            surv=dict(cap=300, track=14, kern={}, arc=None)),
    2: dict(font="lilita", extrude=False, hi_h=12,
            spell=dict(cap=470, track=22, kern={}, arc=None),
            surv=dict(cap=300, track=14, kern={}, arc=None)),
    3: dict(font="titan", extrude=True, hi_h=14, outline=13, ring=6,
            spell=dict(cap=470, track=20, kern={}, arc=None),
            surv=dict(cap=300, track=12, kern={}, arc=None)),
}
GAP = 40   # vertical gap between baseline of SPELL and cap-top of SURVIVORS (negative = overlap)


def f(x):
    return ("%.2f" % x).rstrip("0").rstrip(".")


_font_cache = {}


def load(name):
    if name not in _font_cache:
        t = TTFont(FONTS[name])
        _font_cache[name] = (t, t.getGlyphSet(), t.getBestCmap())
    return _font_cache[name]


def layout_word(fontname, text, cap, track, kern, arc):
    """Return (list of (path_d, transform_str), bbox(x0,y0,x1,y1)) with baseline y=0, centred on x=0."""
    t, gs, cmap = load(fontname)
    s = cap / t["OS/2"].sCapHeight
    # pen advance
    items = []
    x = 0.0
    for i, ch in enumerate(text):
        gn = cmap[ord(ch)]
        g = gs[gn]
        bp = BoundsPen(gs)
        g.draw(bp)
        items.append([gn, x, g.width, bp.bounds])
        x += g.width * s + track + kern.get(text[i:i + 2], 0)
    total = x - track
    # optical centring using ink bounds
    first_ink = items[0][1] + items[0][3][0] * s
    last_ink = items[-1][1] + items[-1][3][2] * s
    cx = (first_ink + last_ink) / 2
    out = []
    bx0 = by0 = 1e9
    bx1 = by1 = -1e9
    for gn, px, w, b in items:
        ox = px - cx
        ink_c = ox + (b[0] + b[2]) / 2 * s
        dy = 0.0
        rot = 0.0
        if arc:
            dy = ink_c ** 2 / (2 * arc)
            rot = math.degrees(math.atan2(ink_c, arc))
        pen = SVGPathPen(gs, ntos=f)
        # glyph units -> px, flip y
        tp = TransformPen(pen, (s, 0, 0, -s, 0, 0))
        gs[gn].draw(tp)
        d = pen.getCommands()
        # transform: place at ox, dy then rotate about glyph ink centre bottom
        pivx = (b[0] + b[2]) / 2 * s
        tr = "translate(%s %s) rotate(%s %s 0)" % (f(ox), f(dy), f(rot), f(pivx))
        out.append((d, tr))
        # approx bbox
        for (cxg, cyg) in ((b[0], b[1]), (b[2], b[1]), (b[0], b[3]), (b[2], b[3])):
            lx = cxg * s - pivx
            ly = -cyg * s
            a = math.radians(rot)
            rx = lx * math.cos(a) - ly * math.sin(a) + pivx + ox
            ry = lx * math.sin(a) + ly * math.cos(a) + dy
            bx0, bx1 = min(bx0, rx), max(bx1, rx)
            by0, by1 = min(by0, ry), max(by1, ry)
    return out, (bx0, by0, bx1, by1)


def grad(id_, stops, y0, y1):
    s = "".join('<stop offset="%s" stop-color="%s"/>' % (f(o), c) for o, c in stops)
    return ('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="0" y1="%s" x2="0" y2="%s">%s</linearGradient>'
            % (id_, f(y0), f(y1), s))


def word_svg(wid, glyphs, bbox, cx, cy, fillgrad, extrude, P, hi_h):
    """cy = baseline y.  Returns (defs, body) strings for one word."""
    O, R, D = P["outline"], P["ring"], P["depth"]
    paths = "".join('<path d="%s" transform="%s"/>' % (d, tr) for d, tr in glyphs)
    defs = '<g id="%s">%s</g>' % (wid, paths)
    place = "translate(%s %s)" % (f(cx), f(cy))
    u = lambda dy, attrs: '<use href="#%s" transform="translate(%s %s)" %s/>' % (wid, f(cx), f(cy + dy), attrs)
    body = ['<g transform="">']
    rj = 'stroke-linejoin="round" stroke-linecap="round"'
    if extrude:
        steps = list(range(0, D + 1, 3))
        if steps[-1] != D:
            steps.append(D)
        # outer navy ring around whole extruded mass
        for dy in steps:
            body.append(u(dy, 'fill="%s" stroke="%s" stroke-width="%s" %s' % (NAVY, NAVY, f(2 * (O + R)), rj)))
        for dy in steps:
            body.append(u(dy, 'fill="%s" stroke="%s" stroke-width="%s" %s' % (EXTRUDE, EXTRUDE, f(2 * O - 3), rj)))
        # face outline
        body.append(u(0, 'fill="%s" stroke="%s" stroke-width="%s" %s' % (NAVY, NAVY, f(2 * O), rj)))
    else:
        body.append(u(0, 'fill="%s" stroke="%s" stroke-width="%s" %s' % (NAVY, NAVY, f(2 * (O + R)), rj)))
    # face
    body.append(u(0, 'fill="url(#g_%s)"' % wid))
    # highlight: clipped to glyph shape; light layer then gradient copy shifted down
    body.append('<g clip-path="url(#c_%s)">' % wid)
    body.append(u(0, 'fill="%s" fill-opacity="%s"' % (HILITE, HILITE_OPACITY)))
    body.append(u(hi_h, 'fill="url(#g_%s)"' % wid))
    body.append('</g>')
    body.append('</g>')
    cpaths = "".join('<path d="%s" transform="%s %s"/>' % (d, place, tr) for d, tr in glyphs)
    clip = '<clipPath id="c_%s">%s</clipPath>' % (wid, cpaths)
    return defs + clip, "".join(body)


# ---------------------------------------------------------------- shapes
def poly(pts, fill, stroke=None, sw=0):
    p = " ".join("%s,%s" % (f(x), f(y)) for x, y in pts)
    st = ' stroke="%s" stroke-width="%s" stroke-linejoin="round"' % (stroke or fill, f(sw or 1.5))
    return '<polygon points="%s" fill="%s"%s/>' % (p, fill, st)


def star(cx, cy, rx, ry, pinch, fill, light, outline, ow, tilt=0):
    """Four-point sparkle; left-up half in lighter tone for a faceted look."""
    k = pinch
    pts = [(0, -ry), (rx * k, -ry * k), (rx, 0), (rx * k, ry * k), (0, ry), (-rx * k, ry * k), (-rx, 0), (-rx * k, -ry * k)]
    pts = [(cx + x, cy + y) for x, y in pts]
    g = ['<g transform="rotate(%s %s %s)">' % (f(tilt), f(cx), f(cy))]
    g.append(poly(pts, outline, outline, ow * 2))
    g.append(poly(pts, fill, fill, 1))
    # light facet: top + left quadrant triangle fan toward centre
    facet = [pts[0], pts[1], (cx, cy), pts[7]]
    facet2 = [pts[6], pts[7], (cx, cy), pts[5]]
    g.append(poly(facet, light, light, 1))
    g.append(poly(facet2, light, light, 1))
    g.append('</g>')
    return "".join(g)


HAT_OUT = [(372, 235), (530, 103), (692, 140), (588, 225), (695, 455), (840, 525), (725, 595), (318, 632), (185, 595), (305, 495)]


def hat(ow=14, line=NAVY):
    """Faceted low-poly hat in a 1024 icon coordinate system. ow = outline half-width."""
    g = []
    g.append(poly(HAT_OUT, line, line, ow * 2))
    face = [
        ([(372, 235), (532, 115), (450, 266), (458, 390), (335, 428)], "#b48cff"),
        ([(532, 115), (636, 155), (488, 268), (450, 266)], "#7648dc"),
        ([(450, 266), (488, 268), (500, 392), (458, 390)], "#7648dc"),
        ([(636, 155), (688, 140), (575, 222), (560, 214)], "#4a3aa8"),
        ([(488, 268), (575, 220), (588, 225), (692, 458), (658, 396), (500, 392)], "#44369e"),
        ([(335, 428), (458, 390), (500, 392), (658, 396), (692, 462), (465, 462), (316, 500)], CYAN),
        ([(316, 500), (465, 462), (692, 462), (840, 525), (474, 534), (186, 594)], "#9566ff"),
        ([(186, 594), (474, 534), (840, 525), (725, 595), (318, 632)], "#3a2c7e"),
    ]
    for pts, c in face:
        g.append(poly(pts, c))
    g.append(star(525, 424, 78, 88, 0.26, GOLD, GOLD_LIGHT, line, 11, tilt=6))
    return "".join(g)


def hat_group(x, y, scale, rot, ow):
    # origin of hat art centre ~ (510, 478)
    return '<g transform="translate(%s %s) rotate(%s) scale(%s) translate(-510 -478)">%s</g>' % (f(x), f(y), f(rot), f(scale), hat(ow))


def sparkle(cx, cy, r, fill, light, ow, ry=None):
    return star(cx, cy, r * 0.8, ry or r, 0.2, fill, light, NAVY, ow)


# ---------------------------------------------------------------- wordmark
def build_wordmark(n):
    V = VARIANTS[n]
    P = dict(COMMON)
    P.update({k: V[k] for k in ("outline", "ring") if k in V})
    sp, su = V["spell"], V["surv"]
    g1, b1 = layout_word(V["font"], "SPELL", sp["cap"], sp["track"], sp["kern"], sp["arc"])
    g2, b2 = layout_word(V["font"], "SURVIVORS", su["cap"], su["track"], su["kern"], su["arc"])
    # baselines: SPELL baseline at y=0; SURVIVORS cap top = baseline + GAP
    cx = 0
    base1 = 0
    base2 = su["cap"] + GAP
    top1 = base1 + b1[1]
    defs = []
    grads = []
    d1, body1 = word_svg("w1", g1, b1, cx, base1, None, V["extrude"], P, V["hi_h"])
    d2, body2 = word_svg("w2", g2, b2, cx, base2, None, V["extrude"], P, V["hi_h"])
    grads.append(grad("g_w1", GOLD_STOPS, b1[1], b1[3]))
    grads.append(grad("g_w2", ICE_STOPS, b2[1], b2[3]))
    defs += [d1, d2]

    # hat sits on the S of SPELL: S left edge at b1[0], top at base1+b1[1]
    sx = b1[0]
    sy = base1 + b1[1]
    hat_scale = 0.75
    hat_svg = hat_group(sx + 180, sy - 70, hat_scale, -4, 17)
    # sparkles
    sw1 = (b1[2] + 140, sy + 150)
    sparks = (
        sparkle(sw1[0], sw1[1], 105, GOLD, GOLD_LIGHT, 10, 150)
        + sparkle(sw1[0] + 175, sw1[1] - 170, 36, CYAN, "#c6fbff", 6)
        + sparkle(b1[0] - 110, base1 + b1[3] - 140, 52, GOLD, GOLD_LIGHT, 7, 72)
    )
    body = body1 + body2 + hat_svg + sparks
    # extents
    pad = P["outline"] + P["ring"] + 10
    x0 = min(b2[0], b1[0] - 40) - pad
    x1 = max(b2[2], sw1[0] + 175 + 50) + pad
    y0 = sy - 400  # hat tip headroom
    y1 = base2 + b2[3] + P["depth"] + pad
    return defs, grads, body, (x0, y0, x1, y1)


def write_wordmark(n):
    defs, grads, body, (x0, y0, x1, y1) = build_wordmark(n)
    w, h = x1 - x0, y1 - y0
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s %s %s %s" width="%s" height="%s">'
           '<title>Spell Survivors logo, variant %d</title><defs>%s%s</defs>%s</svg>'
           % (f(x0), f(y0), f(w), f(h), f(w), f(h), n, "".join(grads), "".join(defs), body))
    with open(os.path.join(HERE, "logo_vec_%d.svg" % n), "w", encoding="utf-8") as fh:
        fh.write(svg)
    return w, h


# ---------------------------------------------------------------- icon
def face(ow=11):
    pts = [(300, 600), (293, 645), (335, 760), (512, 832), (692, 760), (718, 640), (715, 600)]
    g = poly(pts, "#14162f", "#7755d8", 22)
    g += '<rect x="388" y="636" width="56" height="118" fill="#fff6dc"/>'
    g += '<rect x="580" y="634" width="56" height="120" fill="#fff6dc"/>'
    return g


def icon_art():
    return face() + hat(14, "#14162f")


def write_icon():
    # art centred: bbox ~ x170..855, y95..860 -> centre (512, 478)
    art = '<g transform="translate(0 34)">%s</g>' % icon_art()
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
           '<title>Spell Survivors icon</title><rect width="1024" height="1024" rx="200" fill="%s"/>%s</svg>' % (ICON_BG, art))
    open(os.path.join(HERE, "icon_vec.svg"), "w", encoding="utf-8").write(svg)
    # adaptive layers 432: safe zone is the central 66dp circle of 108dp -> 264px; art kept within ~280px wide
    s = 0.40
    fg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 432 432" width="432" height="432">'
          '<g transform="translate(216 216) scale(%s) translate(-512 -478)">%s</g></svg>' % (f(s), icon_art()))
    open(os.path.join(HERE, "icon_vec_fg_432.svg"), "w", encoding="utf-8").write(fg)
    bg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 432 432" width="432" height="432">'
          '<rect width="432" height="432" fill="%s"/></svg>' % ICON_BG)
    open(os.path.join(HERE, "icon_vec_bg_432.svg"), "w", encoding="utf-8").write(bg)


if __name__ == "__main__":
    for n in VARIANTS:
        print(n, write_wordmark(n))
    write_icon()
