"""Draws the five movement / dodge tome icons (rush_rune, blink_pearl, alarm_bell, pinwheel, drifting_feather) in the
faceted low-poly style of the existing tome icons: flat light / mid / dark facets, a thick navy outline, gold accents.
Writes transparent 512x512 PNGs to art/icons/ and godot/assets/icons/ (then `godot --headless --import` once).
Run: python godot/tools/make_tome_icons.py"""
from PIL import Image, ImageDraw
import math, os
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUTS = [os.path.join(ROOT, "art", "icons"), os.path.join(ROOT, "godot", "assets", "icons")]
S = 4            # supersampling
N = 512 * S
NAVY = (31, 34, 71, 255)
GOLD_L = (255, 224, 102, 255); GOLD_M = (255, 190, 56, 255); GOLD_D = (244, 150, 38, 255)
BLUE_L = (186, 228, 255, 255); BLUE_M = (82, 150, 255, 255); BLUE_D = (52, 76, 190, 255)
CYAN_L = (150, 240, 255, 255); CYAN_M = (40, 200, 250, 255); CYAN_D = (36, 110, 200, 255)
LILAC_L = (236, 226, 255, 255); LILAC_M = (176, 150, 250, 255); LILAC_D = (112, 92, 206, 255)
W = 13 * S      # outline width

def P(pts):
    return [(x * S, y * S) for x, y in pts]

class Canvas:
    def __init__(self):
        self.im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
    def outline_shape(self, pts, col=NAVY, w=W):
        """fill the silhouette navy, grown by w/2 (draws the outline under the facets)."""
        pts = P(pts)
        self.d.polygon(pts, fill=col)
        self.d.line(pts + [pts[0]], fill=col, width=w, joint="curve")
        for x, y in pts:
            self.d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=col)
    def poly(self, pts, fill):
        self.d.polygon(P(pts), fill=fill)
    def facet_line(self, pts, w=5, col=NAVY):
        p = P(pts)
        self.d.line(p, fill=col, width=w * S // 2 * 1, joint="curve")
    def circle(self, c, r, fill, outline=True):
        x, y = c[0] * S, c[1] * S
        if outline:
            ro = r * S + W / 2
            self.d.ellipse([x - ro, y - ro, x + ro, y + ro], fill=NAVY)
        self.d.ellipse([x - r * S, y - r * S, x + r * S, y + r * S], fill=fill)
    def save(self, name):
        out = self.im.resize((512, 512), Image.LANCZOS)
        for o in OUTS:
            out.save(os.path.join(o, name + ".png"))
        print("wrote", name)

def star(c, r, fill, inner=0.28):
    pts = []
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        rr = r if k % 2 == 0 else r * inner
        pts.append((c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr))
    return pts

# ---------------------------------------------------------------- Rush Rune (dash): a fat arrowhead with speed streaks
def rush_rune():
    c = Canvas()
    # speed streaks (left)
    for (y, x0, x1) in [(170, 40, 200), (256, 18, 170), (342, 58, 200)]:
        pts = [(x0, y - 20), (x1, y - 20), (x1 + 20, y), (x1, y + 20), (x0, y + 20)]
        c.outline_shape(pts)
        c.poly(pts, BLUE_L)
        c.poly([(x0, y), (x1 + 20, y), (x1, y + 20), (x0, y + 20)], BLUE_M)
    # gold back chevron
    back = [(168, 70), (300, 70), (470, 256), (300, 442), (168, 442), (300, 256)]
    c.outline_shape(back)
    c.poly(back, GOLD_M)
    c.poly([(168, 70), (300, 70), (470, 256), (384, 256), (300, 256)], GOLD_L)
    c.poly([(300, 256), (384, 256), (470, 256), (300, 442), (168, 442)], GOLD_D)
    # blue front arrowhead
    front = [(250, 110), (352, 110), (470, 256), (352, 402), (250, 402), (352, 256)]
    c.outline_shape(front)
    c.poly(front, CYAN_M)
    c.poly([(250, 110), (352, 110), (470, 256), (352, 256)], CYAN_L)
    c.poly([(352, 256), (470, 256), (352, 402), (250, 402)], CYAN_D)
    c.save("tome_dash")

# ---------------------------------------------------------------- Blink Pearl: a faceted pearl, a ghost copy, sparkles
def blink_pearl():
    c = Canvas()
    # ghost pearl (where you were)
    gx, gy, gr = 150, 330, 92
    ghost = [(gx + math.cos(a) * gr, gy + math.sin(a) * gr) for a in [k * math.pi / 4 + math.pi / 8 for k in range(8)]]
    c.outline_shape(ghost)
    c.poly(ghost, (206, 222, 255, 255))
    c.poly([ghost[5], ghost[6], ghost[7], ghost[0], (gx, gy)], (160, 186, 250, 255))
    # gold loop clasp
    c.d.ellipse([(330 - 52) * S, (84 - 52) * S, (330 + 52) * S, (84 + 52) * S], fill=NAVY)
    c.d.ellipse([(330 - 30) * S, (84 - 30) * S, (330 + 30) * S, (84 + 30) * S], fill=(0, 0, 0, 0))
    c.d.ellipse([(330 - 38) * S, (84 - 38) * S, (330 + 38) * S, (84 + 38) * S], outline=GOLD_M, width=18 * S // 2)
    # main pearl (octagon, facets)
    cx, cy, r = 330, 285, 168
    ring = [(cx + math.cos(a) * r, cy + math.sin(a) * r) for a in [k * math.pi / 4 + math.pi / 8 for k in range(8)]]
    c.outline_shape(ring)
    c.poly(ring, BLUE_M)
    cols = [BLUE_D, BLUE_D, BLUE_M, BLUE_L, BLUE_L, BLUE_M, BLUE_M, BLUE_D]
    inner = [(cx + math.cos(a) * r * 0.45, cy + math.sin(a) * r * 0.45) for a in [k * math.pi / 4 + math.pi / 8 for k in range(8)]]
    for k in range(8):
        c.poly([ring[k], ring[(k + 1) % 8], inner[(k + 1) % 8], inner[k]], cols[k])
    c.poly(inner, CYAN_M)
    c.poly([inner[3], inner[4], inner[5], inner[6], inner[7], inner[0], (cx, cy)], CYAN_D)
    c.poly([inner[1], inner[2], inner[3], (cx, cy)], CYAN_L)
    # sparkles
    for (sx, sy, sr, col) in [(130, 150, 62, GOLD_L), (470, 120, 38, (255, 255, 255, 255)), (440, 440, 44, GOLD_L)]:
        st = star((sx, sy), sr, col)
        c.outline_shape(st, w=9 * S)
        c.poly(st, col)
    c.save("tome_blink")

# ---------------------------------------------------------------- Alarm Bell
def alarm_bell():
    c = Canvas()
    cx = 256
    # ring (loop) on top
    c.d.ellipse([(cx - 46) * S, (28) * S, (cx + 46) * S, (122) * S], fill=NAVY)
    c.d.ellipse([(cx - 22) * S, (52) * S, (cx + 22) * S, (98) * S], fill=(0, 0, 0, 0))
    c.d.ellipse([(cx - 34) * S, (42) * S, (cx + 34) * S, (110) * S], outline=GOLD_M, width=16 * S // 2)
    # body
    body = [(cx - 60, 118), (cx + 60, 118), (cx + 118, 190), (cx + 138, 330), (cx + 186, 392), (cx + 186, 420),
            (cx - 186, 420), (cx - 186, 392), (cx - 138, 330), (cx - 118, 190)]
    c.outline_shape(body)
    c.poly(body, GOLD_M)
    c.poly([(cx - 60, 118), (cx, 118), (cx, 420), (cx - 186, 420), (cx - 186, 392), (cx - 138, 330), (cx - 118, 190)], GOLD_L)
    c.poly([(cx, 118), (cx + 60, 118), (cx + 118, 190), (cx + 138, 330), (cx + 186, 392), (cx + 186, 420), (cx, 420)], GOLD_D)
    # shine
    c.poly([(cx - 96, 200), (cx - 66, 200), (cx - 86, 330), (cx - 112, 330)], (255, 247, 200, 255))
    # rim band
    rim = [(cx - 186, 392), (cx + 186, 392), (cx + 186, 420), (cx - 186, 420)]
    c.poly(rim, (232, 130, 30, 255))
    c.poly([(cx - 186, 392), (cx, 392), (cx, 420), (cx - 186, 420)], GOLD_M)
    # clapper
    c.circle((cx, 452), 36, (88, 100, 220, 255))
    c.poly([(cx - 20, 436), (cx + 8, 436), (cx + 8, 452), (cx - 28, 452)], BLUE_L)
    # ringing marks
    for sgn in (-1, 1):
        for rr, wd in [(250, 16), (300, 14)]:
            pts = []
            for k in range(7):
                a = math.radians(-28 + k * 9)
                pts.append((cx + sgn * math.cos(a) * rr, 250 + math.sin(a) * rr * 0.9 - 40))
            p = P(pts)
            c.d.line(p, fill=NAVY, width=(wd + 10) * S, joint="curve")
            c.d.line(p, fill=CYAN_L, width=wd * S, joint="curve")
    c.save("tome_alarm_bell")

# ---------------------------------------------------------------- Pinwheel
def pinwheel():
    c = Canvas()
    cx, cy = 256, 214
    R = 176
    # stick
    stick = [(cx - 14, cy), (cx + 14, cy), (cx + 14, 480), (cx - 14, 480)]
    c.outline_shape(stick)
    c.poly(stick, GOLD_M)
    c.poly([(cx - 14, cy), (cx, cy), (cx, 480), (cx - 14, 480)], GOLD_L)
    # four blades: a corner triangle + a folded half
    cols = [(CYAN_L, CYAN_M), (BLUE_L, BLUE_M), (GOLD_L, GOLD_M), (LILAC_L, LILAC_M)]
    blades = []
    for k in range(4):
        a = -math.pi / 2 + k * math.pi / 2
        corner = (cx + math.cos(a) * R * 1.0, cy + math.sin(a) * R * 1.0)
        # the blade sweeps clockwise: from the corner, a side point at the next axis
        b = a + math.pi / 2
        side = (cx + math.cos(b) * R * 0.62, cy + math.sin(b) * R * 0.62)
        mid = (cx + math.cos(a + math.pi / 4) * R * 0.98, cy + math.sin(a + math.pi / 4) * R * 0.98)
        blades.append((corner, mid, side))
    for k, (corner, mid, side) in enumerate(blades):
        c.outline_shape([(cx, cy), corner, mid, side])
    for k, (corner, mid, side) in enumerate(blades):
        l, m = cols[k]
        c.poly([(cx, cy), corner, mid, side], m)
        c.poly([(cx, cy), corner, mid], l)
    c.circle((cx, cy), 34, GOLD_M)
    c.circle((cx, cy), 16, GOLD_L, outline=False)
    c.save("tome_pinwheel")

# ---------------------------------------------------------------- Drifting Feather
def feather():
    c = Canvas()
    def bez(t):
        p0, p1, p2 = (118, 440), (214, 232), (410, 78)
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        dx = 2 * (1 - t) * (p1[0] - p0[0]) + 2 * t * (p2[0] - p1[0])
        dy = 2 * (1 - t) * (p1[1] - p0[1]) + 2 * t * (p2[1] - p1[1])
        l = math.hypot(dx, dy)
        return (x, y), (-dy / l, dx / l)
    steps = 14
    left, right, spine = [], [], []
    for i in range(steps + 1):
        t = i / steps
        (x, y), n = bez(t)
        w = 98 * (math.sin(math.pi * min(1.0, t * 1.06)) ** 0.75) * (1.0 - 0.18 * t) + (4 if 0 < t < 1 else 0)
        # barbs: little notches on the outer edge
        if 3 <= i <= steps - 2:
            w *= 0.93 if i % 2 else 1.04
        left.append((x + n[0] * w, y + n[1] * w))
        right.append((x - n[0] * w * 0.9, y - n[1] * w * 0.9))
        spine.append((x, y))
    shape = left + right[::-1]
    c.outline_shape(shape)
    c.poly(shape, LILAC_M)
    c.poly(left + spine[::-1], LILAC_L)
    c.poly(right + spine[::-1], LILAC_D)
    # a few facet lines on the vane
    for i in (4, 7, 10):
        c.d.line(P([spine[i], left[i]]), fill=(150, 126, 232, 255), width=4 * S, joint="curve")
        c.d.line(P([spine[i], right[i]]), fill=(88, 70, 176, 255), width=4 * S, joint="curve")
    sp = P(spine)
    c.d.line(sp, fill=NAVY, width=14 * S, joint="curve")
    c.d.line(sp, fill=GOLD_M, width=7 * S, joint="curve")
    # quill
    q = [(118, 440), (84, 484), (100, 488), (140, 452)]
    c.outline_shape(q)
    c.poly(q, GOLD_M)
    c.poly([(118, 440), (84, 484), (100, 488)], GOLD_L)
    c.save("tome_dodge")

if __name__ == "__main__":
    rush_rune(); blink_pearl(); alarm_bell(); pinwheel(); feather()
