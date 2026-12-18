#!/usr/bin/env python
"""Render SVGs to PNG with headless Edge and build logo_vec_compare.png."""
import os
import re
import subprocess
import tempfile
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
EDGE = r"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"


def shot(html_path, out, w, h):
    subprocess.run([EDGE, "--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", "--window-size=%d,%d" % (w, h + 120),
                    "--screenshot=" + out, "file:///" + html_path.replace("\\", "/")],
                   check=True, capture_output=True)
    im = Image.open(out).convert("RGBA").crop((0, 0, w, h))
    im.save(out)


def render_svg(svg, out, w):
    txt = open(svg, encoding="utf-8").read()
    vb = re.search(r'viewBox="([^"]+)"', txt).group(1).split()
    h = round(w * float(vb[3]) / float(vb[2]))
    html = os.path.join(tempfile.gettempdir(), "ss_render.html")
    open(html, "w").write('<html><body style="margin:0;background:transparent"><img src="file:///%s" '
                          'style="display:block;width:%dpx;height:%dpx"></body></html>' % (svg.replace("\\", "/"), w, h))
    shot(html, out, w, h)


if __name__ == "__main__":
    P = lambda n: os.path.join(HERE, n)
    for n in (1, 2, 3):
        render_svg(P("logo_vec_%d.svg" % n), P("logo_vec_%d.png" % n), 2000)
    render_svg(P("icon_vec.svg"), P("icon_vec.png"), 1024)
    render_svg(P("icon_vec_fg_432.svg"), P("icon_vec_fg_432.png"), 432)
    render_svg(P("icon_vec_bg_432.svg"), P("icon_vec_bg_432.png"), 432)

    # ---- comparison sheet
    html = os.path.join(HERE, "_compare.html")
    def panel(bg, items):
        return '<div class="p" style="background:%s">%s</div>' % (bg, items)
    rows = []
    for n in (1, 2, 3):
        big = '<img src="logo_vec_%d.png" style="width:700px">' % n
        small = '<img src="logo_vec_%d.png" style="width:300px">' % n
        rows.append('<div class="row"><div class="lab">%d</div>%s%s%s%s</div>' % (
            n, panel("#8fd163", big), panel("#161a3a", big), panel("#8fd163", small), panel("#161a3a", small)))
    ref = ('<div class="row"><div class="lab">A (AI original)</div>' + panel("#8fd163", '<img src="logo_A.png" style="width:700px">')
           + panel("#161a3a", '<img src="logo_A.png" style="width:700px">')
           + panel("#8fd163", '<img src="logo_A.png" style="width:300px">') + panel("#161a3a", '<img src="logo_A.png" style="width:300px">') + '</div>')
    icons = ('<div class="row"><div class="lab">icon</div><div class="p" style="background:#888;gap:30px">'
             '<img src="icon_vec.png" style="width:200px"><img src="icon_vec.png" style="width:200px;border-radius:50%">'
             '<img src="icon_vec.png" style="width:48px"><img src="icon_vec.png" style="width:48px;border-radius:50%">'
             '<img src="icon_A.png" style="width:200px"></div></div>')
    open(html, "w").write("""<html><style>body{margin:0;background:#222;font:700 30px sans-serif;color:#fff;width:2300px}
.row{display:flex;gap:12px;margin:12px;align-items:stretch}.lab{width:70px;writing-mode:vertical-rl;transform:rotate(180deg);text-align:center;font-size:34px}
.p{display:flex;align-items:center;justify-content:center;padding:16px;border-radius:12px}</style><body>%s%s%s</body></html>""" % ("".join(rows), icons, ref))
    out = P("logo_vec_compare.png")
    shot(html, out, 2300, 2700)
    im = Image.open(out).convert("RGB")
    bg = Image.new("RGB", im.size, (0x22, 0x22, 0x22))
    from PIL import ImageChops
    bb = ImageChops.difference(im, bg).getbbox()
    im.crop((0, 0, 2300, bb[3] + 12)).save(out)
    os.remove(html)
