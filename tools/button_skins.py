"""Skins de botón (estilo 3 elegido por el usuario: plumón irregular, relleno plano,
sombra negra desplazada, rayitas '//'). Se recortan de assets/ui/buttons/src/boton-3.png
(GPT Image) y el relleno se vuelve blanco para teñirlo desde Godot (StyleBoxTexture.modulate).
    python tools/button_skins.py
"""
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / "assets/ui/buttons"
CROPS = {  # nombre: (y0, y1, x0, x1) en la imagen fuente, alto final en px
    "btn_ancho": ((228, 560, 106, 920), 120),
    "btn_ancho_s": ((228, 560, 106, 920), 64),
    "btn_cuadro": ((1012, 1315, 362, 662), 120),
}


def skin(src: Image.Image, box, out_h):
    y0, y1, x0, x1 = box
    a = np.array(src.crop((x0, y0, x1, y1)).convert("RGB")).astype(np.float32)
    h, w = a.shape[:2]
    near = a.min(axis=2) > 232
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
    lum = a @ np.array([0.299, 0.587, 0.114], np.float32)
    fill = np.median(lum[h // 3: 2 * h // 3, w // 3: 2 * w // 3])
    v = np.clip(lum / fill, 0.0, 1.0) * 255.0
    rgba = np.dstack([v, v, v, np.where(bg, 0, 255)]).astype(np.uint8)
    img = Image.fromarray(rgba, "RGBA")
    al = img.getchannel("A").filter(ImageFilter.GaussianBlur(0.7))
    img.putalpha(al)
    img = img.crop(img.getbbox())
    s = out_h / img.height
    return img.resize((int(img.width * s), out_h), Image.LANCZOS)


if __name__ == "__main__":
    src = Image.open(ROOT / "src/boton-3.png")
    for name, (box, out_h) in CROPS.items():
        im = skin(src, box, out_h)
        im.save(ROOT / f"{name}.png")
        print(name, im.size)
