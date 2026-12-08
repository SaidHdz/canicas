# /// script
# requires-python = ">=3.10,<3.14"
# dependencies = ["vtracer>=0.6", "pillow>=10", "numpy>=1.26", "scipy>=1.11", "resvg-py"]
# ///
"""Skins de botón (estilo 3 elegido por el usuario: plumón irregular, relleno plano,
sombra negra desplazada, rayitas '//').

Se recortan de assets/ui/buttons/src/boton-3.png (GPT Image) y se VECTORIZAN:
  * tinta = píxeles oscuros (contorno, sombra, rayitas)
  * relleno = lo que la tinta encierra (nunca sale del contorno negro)
Ambas máscaras se trazan con vtracer, se guarda el SVG y se rasteriza nítido a cada tamaño.
El relleno queda blanco para teñirlo desde Godot (StyleBoxTexture.modulate_color).
    uv run tools/button_skins.py
"""
import io
from pathlib import Path

import numpy as np
import resvg_py
import vtracer
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1] / "assets/ui/buttons"
UP = 4  # sobremuestreo antes de trazar
CROPS = {  # nombre: (y0, y1, x0, x1) en la fuente, alturas de salida
    "btn_ancho": ((228, 560, 106, 920), {"btn_ancho": 120, "btn_ancho_s": 64}),
    "btn_cuadro": ((1012, 1315, 362, 662), {"btn_cuadro": 120}),
}
CFG = dict(clustering="binary", mode="spline", filter_speckle=8, corner_threshold=60,
           length_threshold=4.0, splice_threshold=45, path_precision=2)


def trace(mask: np.ndarray) -> str:
    img = Image.fromarray(np.where(mask, 0, 255).astype(np.uint8)).convert("RGB")
    buf = io.BytesIO()
    img.save(buf, "PNG")
    svg = vtracer.Config(**CFG).convert_bytes(buf.getvalue(), format="png") if hasattr(vtracer, "Config") \
        else vtracer.convert_raw_image_to_svg(buf.getvalue(), img_format="png", **CFG)
    paths = []
    for chunk in svg.split("<path")[1:]:
        p = "<path" + chunk.split("/>")[0] + "/>"
        # vtracer binario dibuja el negro; quitamos su fill para poner el nuestro
        if 'fill="#000000"' in p or "fill='#000000'" in p:
            paths.append(p.replace('fill="#000000"', "").replace("fill='#000000'", ""))
    return "\n".join(paths)


def masks(src: Image.Image, box):
    y0, y1, x0, x1 = box
    a = np.array(src.crop((x0, y0, x1, y1)).convert("L"), dtype=np.float32)
    big = np.array(Image.fromarray(a.astype(np.uint8)).resize(
        (a.shape[1] * UP, a.shape[0] * UP), Image.LANCZOS), dtype=np.float32)
    ink = big < 110
    ink = ndimage.binary_opening(ink, iterations=1)
    solid = ndimage.binary_fill_holes(ink)
    # quita islas de tinta sueltas fuera del botón
    lab, n = ndimage.label(solid)
    if n > 1:
        sizes = ndimage.sum(solid, lab, range(1, n + 1))
        solid = lab == (int(np.argmax(sizes)) + 1)
        ink &= solid
    fill = solid & ~ink
    # el relleno se mete 1 px bajo la tinta para que no quede rendija
    fill = ndimage.binary_dilation(fill, iterations=2) & solid
    return ink, fill, big.shape


def build(name, box, outs, src):
    ink, fill, (h, w) = masks(src, box)
    ys, xs = np.nonzero(ink | fill)
    pad = 2 * UP
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad, h)
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad, w)
    ink, fill = ink[y0:y1, x0:x1], fill[y0:y1, x0:x1]
    H, W = ink.shape
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">\n'
           f'<g fill="#FFFFFF">\n{trace(fill)}\n</g>\n<g fill="#0C0A0C">\n{trace(ink)}\n</g>\n</svg>\n')
    (ROOT / "src" / f"{name}.svg").write_text(svg, encoding="utf-8")
    for out_name, out_h in outs.items():
        out_w = round(W * out_h / H)
        png = resvg_py.svg_to_bytes(svg_string=svg, width=out_w, height=out_h)
        im = Image.open(io.BytesIO(bytes(png))).convert("RGBA")
        im.save(ROOT / f"{out_name}.png")
        print(out_name, im.size)


if __name__ == "__main__":
    src = Image.open(ROOT / "src/boton-3.png")
    for name, (box, outs) in CROPS.items():
        build(name, box, outs, src)
