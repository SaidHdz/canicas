#!/usr/bin/env bash
# Genera el AAB firmado para subirlo a Google Play (Play Console → Pruebas → Prueba interna → Crear versión).
#   bash tools/play_aab.sh
# Usa la llave de subida (upload key). Godot la toma de Editor → Configuración del editor →
# Exportar → Android → Release Keystore / User / Password, o de estas variables de entorno:
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH, GODOT_ANDROID_KEYSTORE_RELEASE_USER, GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
# Sube version/code en 1 (Play no acepta repetir un code) pero no toca version/name.
set -euo pipefail
cd "$(dirname "$0")/.."
CFG=export_presets.cfg

code=$(grep -m1 '^version/code=' "$CFG" | cut -d= -f2)
name=$(grep -m1 '^version/name=' "$CFG" | cut -d= -f2 | tr -d '"')
code=$((code + 1))
sed -i "s/^version\/code=.*/version\/code=$code/" "$CFG"   # cambia los dos presets (Android y Google Play)

mkdir -p build
out="build/super_cursed_pool-v$name-$code.aab"
rm -f "$out"
godot.cmd --headless --path . --export-release "Google Play" "$out" >/dev/null 2>&1 || true
[ -s "$out" ] || { echo "No se generó el AAB (¿falta configurar la llave de subida?)"; exit 1; }
echo "Listo: $out (version $name, code $code). Súbelo en Play Console."
