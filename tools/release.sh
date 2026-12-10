#!/usr/bin/env bash
# Publica una APK nueva en GitHub como un release NUEVO (no reemplaza el anterior),
# así la página de Releases siempre muestra la más reciente con su fecha.
#   bash tools/release.sh "Notas del cambio"
# Sube version/code en 1 y version/name al siguiente parche (0.3.0 -> 0.3.1), o usa VERSION=x.y.z.
set -euo pipefail
cd "$(dirname "$0")/.."
NOTES="${1:-Build nuevo}"
CFG=export_presets.cfg

code=$(grep -m1 '^version/code=' "$CFG" | cut -d= -f2)
name=$(grep -m1 '^version/name=' "$CFG" | cut -d= -f2 | tr -d '"')
code=$((code + 1))
if [ -n "${VERSION:-}" ]; then
  name="$VERSION"          # p. ej. VERSION=0.4.0 bash tools/release.sh "..."
else
  IFS=. read -r ma mi pa <<< "$name"
  name="$ma.$mi.$((pa + 1))"
fi
sed -i "s/^version\/code=.*/version\/code=$code/" "$CFG"
sed -i "s/^version\/name=.*/version\/name=\"$name\"/" "$CFG"

rm -rf _tmp_test
mkdir -p build
godot.cmd --headless --path . --export-debug "Android" build/super_cursed_pool.apk >/dev/null 2>&1 || true
[ -s build/super_cursed_pool.apk ] || { echo "No se generó la APK"; exit 1; }
cp build/super_cursed_pool.apk "build/super_cursed_pool-v$name.apk"

git add -A
git commit -q -m "Versión $name

$NOTES

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || true
git push -q origin main
gh release create "v$name" "build/super_cursed_pool-v$name.apk" --title "Super Cursed Pool $name" --notes "$NOTES" --latest
echo "Publicado v$name (code $code)"
