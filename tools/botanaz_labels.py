"""Dibuja las etiquetas de la bolsa BotoanaZ en el estilo del personaje (mascota.png):
colores planos, contorno negro grueso hecho a mano, formas simples, sin degradados ni mugre.

    python tools/botanaz_labels.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/textures/botanaz"
MASCOT = ROOT / "assets/tazos/personajes/mascota.png"
W, H = 1024, 1400           # UV del frente/reverso de bolsa_botoanaz.glb
SEAL = 110                  # costura arriba/abajo (zona del zigzag)
LW = 12                     # grosor de la línea de tinta
INK = (12, 10, 12, 255)
CREAM = (243, 228, 218, 255)   # el pelaje del personaje
CORAL = (255, 100, 96, 255)    # el rojo del personaje
WHITE = (255, 250, 246, 255)
FONT = "C:/Windows/Fonts/ariblk.ttf"


def wobble(pts, rnd, amp=4.0, step=26, closed=True):
    """Remuestrea un contorno y lo mueve un poco: trazo a mano, no vector perfecto."""
    out = []
    seq = pts + [pts[0]] if closed else pts
    phase = rnd.uniform(0, 6.28)
    k = 0
    for (x0, y0), (x1, y1) in zip(seq, seq[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            k += 1
            off = math.sin(k * 0.7 + phase) * amp * 0.6 + rnd.uniform(-amp, amp) * 0.4
            out.append((x0 + (x1 - x0) * t + off, y0 + (y1 - y0) * t - off * 0.5))
    if not closed:
        out.append(seq[-1])
    return out


def shape(d, pts, fill, rnd, lw=LW, amp=4.0):
    p = wobble(pts, rnd, amp)
    if fill:
        d.polygon(p, fill=fill)
    d.line(p + [p[0]], fill=INK, width=lw, joint="curve")
    for x, y in (p[0],):
        d.ellipse([x - lw / 2, y - lw / 2, x + lw / 2, y + lw / 2], fill=INK)


def circle_pts(cx, cy, r, n=28, sq=1.0):
    return [(cx + math.cos(a) * r, cy + math.sin(a) * r * sq) for a in (i * 6.2832 / n for i in range(n))]


def ticks(d, x, y, rnd, s=1.0):
    """Las dos rayitas '//' que trae el personaje en las tenazas."""
    for i in range(2):
        ox = x + i * 16 * s
        d.line([ox, y + 14 * s, ox + 6 * s, y - 14 * s], fill=INK, width=int(7 * s))


def xmark(d, x, y, s=1.0):
    r = 12 * s
    d.line([x - r, y - r, x + r, y + r], fill=INK, width=int(7 * s))
    d.line([x - r, y + r, x + r, y - r], fill=INK, width=int(7 * s))


def rays(d, cx, cy, n, c1, c2):
    d.rectangle([0, 0, W, H], fill=c1)
    R = 2000
    for i in range(n):
        if i % 2:
            continue
        a0, a1 = i * 6.2832 / n, (i + 1) * 6.2832 / n
        d.polygon([(cx, cy), (cx + math.cos(a0) * R, cy + math.sin(a0) * R),
                   (cx + math.cos(a1) * R, cy + math.sin(a1) * R)], fill=c2)


def chip(d, cx, cy, size, ang, rnd, fill=(255, 196, 70, 255)):
    pts = [(cx + math.cos(ang + i * 2.094) * size, cy + math.sin(ang + i * 2.094) * size) for i in range(3)]
    shape(d, pts, fill, rnd, lw=10, amp=3)
    ticks(d, cx - 8, cy, rnd, 0.6)


def chile(d, cx, cy, s, ang, rnd):
    pts = []
    for i in range(14):
        t = i / 13
        x, y = -60 + t * 120, math.sin(t * 3.1416) * 22 - t * 18
        w = 34 * math.sin(min(1.0, t * 1.6 + 0.15) * 1.5708) * (1 - t * 0.85) + 5
        pts.append((x, y - w))
    for i in range(13, -1, -1):
        t = i / 13
        x, y = -60 + t * 120, math.sin(t * 3.1416) * 22 - t * 18
        w = 34 * math.sin(min(1.0, t * 1.6 + 0.15) * 1.5708) * (1 - t * 0.85) + 5
        pts.append((x, y + w))
    ca, sa = math.cos(ang), math.sin(ang)
    P = [(cx + (x * ca - y * sa) * s, cy + (x * sa + y * ca) * s) for x, y in pts]
    shape(d, P, (232, 52, 52, 255), rnd, lw=10, amp=2)
    st = [(-58, -14), (-96, -40), (-84, -4), (-60, 10)]
    shape(d, [(cx + (x * ca - y * sa) * s, cy + (x * sa + y * ca) * s) for x, y in st], (90, 170, 70, 255), rnd, lw=9, amp=1)


def lime(d, cx, cy, r, rnd):
    shape(d, circle_pts(cx, cy, r), (150, 210, 80, 255), rnd, lw=10, amp=2)
    shape(d, circle_pts(cx, cy, r * 0.72), (220, 240, 150, 255), rnd, lw=7, amp=1.5)
    for i in range(6):
        a = i * 1.047
        d.line([cx, cy, cx + math.cos(a) * r * 0.7, cy + math.sin(a) * r * 0.7], fill=INK, width=5)


def cheese(d, cx, cy, r, rnd):
    shape(d, circle_pts(cx, cy, r, 22, 0.85), (255, 200, 40, 255), rnd, lw=10, amp=4)
    for i in range(3):
        a = rnd.uniform(0, 6.28)
        hx, hy = cx + math.cos(a) * r * 0.45, cy + math.sin(a) * r * 0.35
        d.ellipse([hx - 9, hy - 7, hx + 9, hy + 7], fill=(225, 150, 20, 255), outline=INK, width=4)


def text_layer(txt, size, fill, lw=14, rot=0.0, jitter=0.0, seed=1):
    """Letras de cómic, cada una un poco chueca (rotulado a mano)."""
    rnd = random.Random(seed)
    f = ImageFont.truetype(FONT, size)
    tmp = ImageDraw.Draw(Image.new("RGBA", (4, 4)))
    total = sum(tmp.textlength(c, font=f) for c in txt) + lw * 2 + 40
    lay = Image.new("RGBA", (int(total + 60), int(size * 1.7)), (0, 0, 0, 0))
    x = 30 + lw
    for c in txt:
        cw = tmp.textlength(c, font=f)
        g = Image.new("RGBA", (int(cw + lw * 2 + 20), int(size * 1.6)), (0, 0, 0, 0))
        gd = ImageDraw.Draw(g)
        gd.text((lw + 10, 10), c, font=f, fill=fill, stroke_width=lw, stroke_fill=INK)
        if jitter:
            g = g.rotate(rnd.uniform(-jitter, jitter), resample=Image.BICUBIC)
        dy = rnd.uniform(-jitter, jitter) * 1.2 if jitter else 0
        lay.alpha_composite(g, (int(x - lw - 10), int(dy + size * 0.05)))
        x += cw
    lay = lay.crop(lay.getbbox())
    if rot:
        lay = lay.rotate(rot, resample=Image.BICUBIC, expand=True)
    return lay


def put(img, lay, cx, cy):
    img.alpha_composite(lay, (int(cx - lay.width / 2), int(cy - lay.height / 2)))


def seals(d, col, rnd):
    for y0, y1 in ((0, SEAL), (H - SEAL, H)):
        d.rectangle([0, y0, W, y1], fill=col)
        for x in range(10, W, 34):
            d.line([x, y0 + 14, x + rnd.randint(-3, 3), y1 - 14], fill=INK, width=4)
        e = y1 if y0 == 0 else y0
        d.line(wobble([(0, e), (W, e)], rnd, 3, closed=False), fill=INK, width=LW)


def banner(d, cx, cy, w, h, fill, rnd):
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2
    for s in (-1, 1):  # colitas
        ex = x0 if s < 0 else x1
        tail = [(ex, y0 + 24), (ex + s * 70, y0 + 34), (ex + s * 46, cy + 18), (ex + s * 76, y1 + 18), (ex, y1)]
        shape(d, tail, tuple(int(c * 0.8) for c in fill[:3]) + (255,), rnd)
    shape(d, [(x0, y0), (cx, y0 - 12), (x1, y0), (x1, y1), (cx, y1 - 12), (x0, y1)], fill, rnd)


def tazo_badge(img, cx, cy, rnd):
    lay = Image.new("RGBA", (320, 320), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    shape(d, circle_pts(160, 160, 128), CREAM, rnd, lw=LW)
    shape(d, circle_pts(160, 160, 108), WHITE, rnd, lw=7, amp=2)
    for i, (t, s, c) in enumerate((("¡TAZO", 40, WHITE), ("GRATIS", 48, CORAL), ("ADENTRO!", 30, WHITE))):
        put(lay, text_layer(t, s, c, lw=7, seed=40 + i), 160, 100 + i * 58)
    put(img, lay.rotate(-12, resample=Image.BICUBIC, expand=True), cx, cy)


def mascot(img, cx, cy, size, flip=False):
    m = Image.open(MASCOT).convert("RGBA")
    m = m.crop(m.getbbox())
    sc = size / max(m.size)
    m = m.resize((int(m.width * sc), int(m.height * sc)), Image.LANCZOS)
    if flip:
        m = m.transpose(Image.FLIP_LEFT_RIGHT)
    padded = Image.new("RGBA", (m.width + 60, m.height + 60), (0, 0, 0, 0))
    padded.alpha_composite(m, (30, 30))
    m = padded
    # silueta crema tipo calcomanía para separarlo del fondo
    a = m.getchannel("A").point(lambda v: 255 if v > 30 else 0)
    from PIL import ImageFilter
    halo = a.filter(ImageFilter.MaxFilter(25))
    st = Image.new("RGBA", m.size, (0, 0, 0, 0))
    st.paste(Image.new("RGBA", m.size, INK), mask=halo.filter(ImageFilter.MaxFilter(9)))
    st.paste(Image.new("RGBA", m.size, WHITE), mask=halo)
    st.alpha_composite(m)
    put(img, st, cx, cy)


def front(flavor, bg1, bg2, seal_col, banner_col, logo_col, props, seed):
    rnd = random.Random(seed)
    img = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(img)
    rays(d, W / 2, 760, 22, bg1, bg2)
    props(d, rnd)
    mascot(img, W / 2, 770, 640)
    d = ImageDraw.Draw(img)
    seals(d, seal_col, rnd)
    put(img, text_layer("BotoanaZ", 128, logo_col, lw=15, rot=3, jitter=5, seed=seed), W / 2 - 70, 310)
    put(img, text_layer("¡BOTANA DE BARRIO!", 44, WHITE, lw=9, rot=3, seed=seed + 1), W / 2 - 50, 425)
    put(img, text_layer("45 g", 46, WHITE, lw=8, seed=seed + 2), 110, SEAL + 60)
    tazo_badge(img, W - 125, SEAL + 120, rnd)
    d = ImageDraw.Draw(img)
    banner(d, W / 2, 1165, 700, 120, banner_col, rnd)
    put(img, text_layer(flavor, 70, WHITE, lw=10, rot=-1, jitter=3, seed=seed + 3), W / 2, 1160)
    return img


def chile_props(d, rnd):
    for cx, cy, s, a in ((120, 560, 1.4, 0.9), (905, 540, 1.3, 2.3), (110, 960, 1.3, -0.5), (920, 980, 1.4, 3.7)):
        chile(d, cx, cy, s, a, rnd)
    for cx, cy, r in ((95, 770, 62), (935, 770, 56)):
        lime(d, cx, cy, r, rnd)
    for cx, cy, s, a in ((285, 1065, 64, 0.3), (740, 1070, 66, 1.2)):
        chip(d, cx, cy, s, a, rnd)


def queso_props(d, rnd):
    for cx, cy, r in ((120, 570, 74), (905, 560, 66), (110, 960, 70), (915, 975, 76)):
        cheese(d, cx, cy, r, rnd)
    for cx, cy, s, a in ((285, 1065, 64, 0.5), (740, 1070, 62, 1.6), (95, 770, 56, 2.6), (935, 770, 58, 0.9)):
        chip(d, cx, cy, s, a, rnd, (255, 170, 50, 255))


def back():
    rnd = random.Random(77)
    img = Image.new("RGBA", (W, H), CREAM)
    d = ImageDraw.Draw(img)
    for _ in range(26):  # confeti de rayitas, como el personaje
        x, y = rnd.randrange(40, W - 40), rnd.randrange(SEAL + 30, H - SEAL - 30)
        ticks(d, x, y, rnd, 0.5) if rnd.random() < 0.5 else xmark(d, x, y, 0.45)
    seals(d, CORAL, rnd)
    put(img, text_layer("BotoanaZ", 96, CORAL, lw=12, rot=-2, jitter=4, seed=5), W / 2, 250)
    x0, y0, x1, y1 = 140, 350, 884, 870
    shape(d, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], WHITE, rnd, amp=3)
    f_t = ImageFont.truetype(FONT, 32)
    f_r = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 30)
    d.text((x0 + 26, y0 + 24), "INFORMACIÓN NUTRIMENTAL", font=f_t, fill=INK)
    d.line(wobble([(x0 + 16, y0 + 78), (x1 - 16, y0 + 78)], rnd, 2, closed=False), fill=INK, width=7)
    rows = [("Porción", "1 bolsa (45 g)"), ("Energía", "235 kcal"), ("Grasas", "13 g"),
            ("Carbohidratos", "26 g"), ("Sodio", "310 mg"), ("Diversión", "100%"), ("Tazos", "1 GRATIS")]
    for i, (k, v) in enumerate(rows):
        y = y0 + 100 + i * 56
        d.text((x0 + 28, y), k, font=f_r, fill=INK)
        d.text((x1 - 28 - d.textlength(v, font=f_r), y), v, font=f_r, fill=INK)
        if i < len(rows) - 1:
            d.line(wobble([(x0 + 20, y + 46), (x1 - 20, y + 46)], rnd, 1.5, closed=False), fill=INK, width=3)
    put(img, text_layer("¡JUNTA TUS TAZOS!", 58, (255, 200, 40, 255), lw=10, rot=-3, jitter=3, seed=9), W / 2 - 70, 945)
    for i, (cx, cy, c) in enumerate(((150, 1190, CORAL), (290, 1215, (255, 200, 40, 255)), (430, 1185, (110, 180, 240, 255)))):
        shape(d, circle_pts(cx, cy, 58, 24, 0.5), c, rnd, lw=10)
        xmark(d, cx, cy, 0.7)
    mascot(img, 770, 1125, 330, flip=True)
    d = ImageDraw.Draw(img)
    bx, by = 120, 1040  # código de barras
    shape(d, [(bx - 10, by - 10), (bx + 250, by - 10), (bx + 250, by + 70), (bx - 10, by + 70)], WHITE, rnd, lw=6, amp=1)
    x = bx
    while x < bx + 232:
        w = rnd.choice([3, 3, 5, 7])
        d.rectangle([x, by, x + w, by + 56], fill=INK)
        x += w + rnd.choice([3, 4, 6])
    return img


def save(img, name):
    img.convert("RGB").save(OUT / name, optimize=True)
    print("ok", name)


if __name__ == "__main__":
    save(front("CHILE Y LIMÓN", (150, 210, 80, 255), (130, 196, 64, 255), (232, 52, 52, 255),
               (232, 52, 52, 255), CREAM, chile_props, 11), "bolsa_frente_chile.png")
    save(front("QUESO NACHO", (255, 206, 60, 255), (255, 188, 30, 255), (255, 140, 30, 255),
               (255, 140, 30, 255), CREAM, queso_props, 22), "bolsa_frente_queso.png")
    save(back(), "bolsa_reverso.png")
