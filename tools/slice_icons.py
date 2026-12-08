"""Recorta las hojas de íconos estilo B (3x3, GPT Image con la mascota como guía de trazo)
en PNG con transparencia.
Fuente: assets/ui/game_icons/src/iconos-b*.png  ->  assets/ui/game_icons/<nombre>.png (256x256)
    python tools/slice_icons.py
"""
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / "assets/ui/game_icons"
SHEETS = {
    "iconos-b1.png": ["canica", "bolsa", "tienda", "mazo", "jugar", "skin", "vs_ia", "jugadores", "candado"],
    "iconos-b3.png": ["moneda", "monedas_pila", "monedas_monton", "bolsa_chica", "bolsa_mediana", "bolsa_familiar", "reloj", "regalo", "bolsa_canicas"],
    "iconos-b2.png": ["check", "flecha_izq", "flecha_der", "cambiar", "adrenalina", "trofeo", "ajustes", "cerrar", "estrella"],
}
OUT = 256


def cut(cell: Image.Image) -> Image.Image:
    a = np.array(cell.convert("RGBA")).astype(np.int32)
    h, w = a.shape[:2]
    near = (a[:, :, 0] > 232) & (a[:, :, 1] > 232) & (a[:, :, 2] > 232)
    bg = np.zeros((h, w), bool)
    q = deque((y, x) for y in range(h) for x in (0, w - 1) if near[y, x])
    q.extend((y, x) for x in range(w) for y in (0, h - 1) if near[y, x])
    for y, x in q:
        bg[y, x] = True
    while q:
        y, x = q.popleft()
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < h and 0 <= nx < w and near[ny, nx] and not bg[ny, nx]:
                bg[ny, nx] = True
                q.append((ny, nx))
    alpha = Image.fromarray(np.where(bg, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    img = cell.convert("RGBA")
    img.putalpha(alpha)
    img = img.crop(img.getbbox())
    s = (OUT - 12) / max(img.size)
    img = img.resize((max(1, int(img.width * s)), max(1, int(img.height * s))), Image.LANCZOS)
    out = Image.new("RGBA", (OUT, OUT), (0, 0, 0, 0))
    out.alpha_composite(img, ((OUT - img.width) // 2, (OUT - img.height) // 2))
    return out


for sheet, names in SHEETS.items():
    im = Image.open(ROOT / "src" / sheet)
    cw, ch = im.width / 3, im.height / 3
    for i, n in enumerate(names):
        x, y = i % 3, i // 3
        # pequeño margen para no tocar íconos vecinos
        box = (int(x * cw) + 6, int(y * ch) + 6, int((x + 1) * cw) - 6, int((y + 1) * ch) - 6)
        cut(im.crop(box)).save(ROOT / f"{n}.png")
print("ok")
