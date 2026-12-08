"""Íconos de UI dibujados en el estilo del personaje (mascota.png) y de la bolsa BotoanaZ:
línea negra gruesa e irregular, colores planos, rayitas '//' y 'x' de detalle.
    python tools/doodle_icons.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw
from botanaz_labels import wobble, circle_pts, INK, CREAM, CORAL, WHITE

OUT = Path(__file__).resolve().parents[1] / "assets/ui/game_icons"
S = 512
LW = 26
YEL = (255, 200, 40, 255)
GRN = (150, 210, 80, 255)
BLU = (110, 180, 240, 255)
PUR = (170, 120, 240, 255)
GRY = (190, 196, 214, 255)
ORG = (255, 150, 40, 255)


def new():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im), random.Random(len(OUT.as_posix()))


def shp(d, pts, fill, rnd, lw=LW, amp=5.0):
    p = wobble(pts, rnd, amp, step=40)
    if fill:
        d.polygon(p, fill=fill)
    d.line(p + [p[0], p[1]], fill=INK, width=lw, joint="curve")


def line(d, pts, rnd, lw=LW, amp=3.0):
    d.line(wobble(pts, rnd, amp, step=40, closed=False), fill=INK, width=lw, joint="curve")


def tick(d, x, y, s=1.0):
    for i in range(2):
        ox = x + i * 30 * s
        d.line([ox, y + 26 * s, ox + 12 * s, y - 26 * s], fill=INK, width=int(14 * s))


def shine(d, x, y, s=1.0):
    for i in range(2):
        ox = x + i * 30 * s
        d.line([ox, y + 22 * s, ox + 10 * s, y - 22 * s], fill=WHITE, width=int(14 * s))


def xm(d, x, y, s=1.0):
    r = 20 * s
    d.line([x - r, y - r, x + r, y + r], fill=INK, width=int(13 * s))
    d.line([x - r, y + r, x + r, y - r], fill=INK, width=int(13 * s))


def save(im, name):
    bb = im.getbbox()
    im = im.crop(bb)
    sc = (256 - 16) / max(im.size)
    im = im.resize((int(im.width * sc), int(im.height * sc)), Image.LANCZOS)
    out = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    out.alpha_composite(im, ((256 - im.width) // 2, (256 - im.height) // 2))
    out.save(OUT / f"{name}.png")


def canica():
    im, d, r = new()
    shp(d, circle_pts(256, 256, 200, 30), BLU, r)
    # cintas de color adentro, planas
    for a0, col in ((0.3, CORAL), (2.4, YEL), (4.4, GRN)):
        pts = []
        for i in range(10):
            a = a0 + i * 0.16
            rr = 30 + i * 13
            pts.append((256 + math.cos(a) * rr, 256 + math.sin(a) * rr))
        d.line(pts, fill=col, width=40, joint="curve")
    p = wobble(circle_pts(256, 256, 200, 30), r, 5, step=40)
    d.line(p + [p[0], p[1]], fill=INK, width=LW, joint="curve")
    shine(d, 150, 160, 1.3)
    save(im, "canica")


def bolsa():
    im, d, r = new()
    shp(d, [(120, 90), (392, 90), (420, 430), (92, 430)], CORAL, r)
    for y0 in (60, 412):
        shp(d, [(110, y0), (402, y0), (402, y0 + 44), (110, y0 + 44)], CREAM, r, lw=20, amp=3)
        for x in range(130, 400, 34):
            d.line([x, y0 + 8, x + 4, y0 + 36], fill=INK, width=8)
    shp(d, circle_pts(256, 262, 80, 20), YEL, r, lw=20)
    xm(d, 230, 250, 0.9)
    xm(d, 286, 250, 0.9)
    line(d, [(222, 296), (256, 310), (292, 296)], r, 14)
    tick(d, 140, 330, 0.9)
    save(im, "bolsa")


def tienda():
    im, d, r = new()
    shp(d, [(90, 230), (422, 230), (422, 440), (90, 440)], CREAM, r)
    shp(d, [(200, 300), (312, 300), (312, 440), (200, 440)], (150, 100, 70, 255), r, lw=20)
    for i in range(5):
        x0 = 60 + i * 78
        col = CORAL if i % 2 == 0 else WHITE
        shp(d, [(x0 + 20, 80), (x0 + 96, 80), (x0 + 82, 230), (x0 - 2, 230)], col, r, lw=20, amp=3)
    for i in range(5):
        x0 = 60 + i * 78
        col = CORAL if i % 2 == 0 else WHITE
        p = [(x0 - 2 + 47 + math.cos(a) * 46, 230 + math.sin(a) * 38) for a in [k * math.pi / 8 for k in range(9)]]
        d.polygon(p, fill=col)
        d.line(p, fill=INK, width=18, joint="curve")
    tick(d, 340, 340, 0.8)
    save(im, "tienda")


def mazo():
    im, d, r = new()
    for i, col in enumerate((PUR, ORG, BLU)):
        cx, cy = 190 + i * 70, 300 - i * 50
        shp(d, circle_pts(cx, cy, 150, 30, 0.95), col, r)
        shp(d, circle_pts(cx, cy, 100, 24, 0.95), CREAM, r, lw=18, amp=3)
    xm(d, 330, 200, 1.3)
    tick(d, 296, 270, 0.8)
    save(im, "mazo")


def jugar():
    im, d, r = new()
    shp(d, [(150, 80), (440, 256), (150, 432)], WHITE, r, lw=30, amp=4)
    tick(d, 190, 256, 0.9)
    save(im, "jugar")


def skin():
    im, d, r = new()
    shp(d, circle_pts(220, 290, 170, 30), (255, 140, 190, 255), r)
    shine(d, 130, 210, 1.2)
    xm(d, 250, 330, 1.0)
    shp(d, [(300, 250), (430, 70), (470, 100), (340, 280)], (190, 130, 80, 255), r, lw=20)
    shp(d, [(280, 240), (350, 290), (310, 350), (250, 300)], YEL, r, lw=20)
    save(im, "skin")


def vs_ia():
    im, d, r = new()
    line(d, [(256, 150), (256, 70)], r, 22)
    shp(d, circle_pts(256, 60, 34, 16), CORAL, r, lw=18)
    shp(d, [(90, 150), (422, 150), (440, 420), (72, 420)], GRY, r)
    for cx in (185, 327):
        shp(d, circle_pts(cx, 270, 58, 20), WHITE, r, lw=20)
        d.ellipse([cx - 26, 250, cx + 22, 298], fill=INK)
    line(d, [(200, 362), (256, 378), (312, 362)], r, 18)
    tick(d, 110, 200, 0.7)
    save(im, "vs_ia")


def jugadores():
    im, d, r = new()
    for cx, col in ((170, BLU), (342, CORAL)):
        shp(d, circle_pts(cx, 280, 140, 28), col, r)
        for ex in (-40, 40):
            d.ellipse([cx + ex - 20, 238, cx + ex + 20, 282], fill=INK)
        line(d, [(cx - 44, 330), (cx, 352), (cx + 44, 330)], r, 16)
    xm(d, 110, 200, 0.6)
    save(im, "jugadores")


def candado():
    im, d, r = new()
    p = [(256 + math.cos(a) * 110, 210 + math.sin(a) * 130) for a in [math.pi + k * math.pi / 10 for k in range(11)]]
    d.line(p, fill=INK, width=70, joint="curve")
    d.line(p, fill=GRY, width=34, joint="curve")
    shp(d, [(100, 220), (412, 220), (420, 450), (92, 450)], YEL, r)
    d.ellipse([228, 290, 284, 346], fill=INK)
    d.polygon([(240, 320), (272, 320), (282, 400), (230, 400)], fill=INK)
    tick(d, 120, 300, 0.8)
    save(im, "candado")


def flecha(name, left):
    im, d, r = new()
    pts = [(80, 256), (260, 90), (260, 190), (440, 190), (440, 322), (260, 322), (260, 422)]
    if not left:
        pts = [(S - x, y) for x, y in pts]
    shp(d, pts, WHITE, r, lw=28)
    save(im, name)


def check():
    im, d, r = new()
    shp(d, [(60, 270), (150, 190), (220, 260), (390, 80), (470, 160), (220, 430)], GRN, r, lw=28)
    save(im, "check")


def adrenalina():
    im, d, r = new()
    shp(d, [(300, 40), (110, 290), (240, 290), (190, 470), (410, 200), (270, 200), (340, 40)], YEL, r, lw=28)
    shine(d, 250, 130, 0.8)
    save(im, "adrenalina")


def estrella():
    im, d, r = new()
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        rr = 210 if k % 2 == 0 else 95
        pts.append((256 + math.cos(a) * rr, 270 + math.sin(a) * rr))
    shp(d, pts, YEL, r, lw=26)
    xm(d, 256, 290, 0.9)
    save(im, "estrella")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for f in (canica, bolsa, tienda, mazo, jugar, skin, vs_ia, jugadores, candado, check, adrenalina, estrella):
        f()
    flecha("flecha_izq", True)
    flecha("flecha_der", False)
    print("ok")
