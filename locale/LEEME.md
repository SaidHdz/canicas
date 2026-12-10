# Idiomas

El juego está escrito en español y cada idioma es un archivo `.po` (gettext) en esta carpeta:
el `msgid` es el texto en español tal cual sale en el código y el `msgstr` es la traducción.

- Los `Label`, `Button`, `RichTextLabel` y `Label3D` se traducen solos si su texto completo está en el `.po`.
- Los textos que el código arma (con números, nombres, etc.) usan `tr("… %d …") % valor`: en el `.po` va la
  plantilla con sus `%d`/`%s` en el mismo orden.
- `es.po` va vacío a propósito (el español es el texto original).

## Agregar un idioma (ej. portugués)
1. Copia `en.po` a `pt.po`, cambia `Language: en` por `Language: pt` y traduce cada `msgstr`
   (si uno queda vacío, sale el español).
2. Agrega `"res://locale/pt.po"` en `project.godot` → `[internationalization] locale/translations`.
3. Agrega `{"code": "pt", "name": "PORTUGUÊS"}` a `GameConfig.LANGUAGES`.

`juego.pot` tiene todos los textos sin traducir (plantilla). Las partes de `parts/` se juntan con
`python tools/merge_po.py` (genera `en.po` y `juego.pot`).
