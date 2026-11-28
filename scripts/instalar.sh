#!/bin/zsh
# Compila Duplicados en este Mac y lo copia a Aplicaciones.
# Una app compilada aquí no lleva la marca de «descargada de internet», así que macOS la abre sin
# el aviso de desarrollador no identificado. Necesita Xcode (gratis en la Mac App Store).
#   PRUEBAS=1        pasa las pruebas antes de instalar
#   DESTINO=carpeta  instala en otra carpeta (por defecto /Applications)
set -e
cd "$(dirname "$0")/.."

if ! xcode-select -p 2>/dev/null | grep -q "\.app/Contents/Developer"; then
  echo "Hace falta Xcode, no solo las Command Line Tools."
  echo "1. Instálalo desde la Mac App Store y ábrelo una vez."
  echo "2. Ejecuta: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

if pgrep -xq Duplicados; then
  echo "Cierra Duplicados antes de instalar la versión nueva."
  exit 1
fi

VERSION="$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')"
VERSION="${VERSION:-0.0.0}"

[[ "$PRUEBAS" == "1" ]] && ./scripts/test.sh
VERSION="$VERSION" ./scripts/bundle.sh >/dev/null

if [[ -n "$DESTINO" ]]; then
  DEST="$DESTINO"
elif [[ -w /Applications ]]; then
  DEST=/Applications
else
  DEST="$HOME/Applications"   # sin permiso de escritura en /Applications (cuenta estándar)
fi
mkdir -p "$DEST"
rm -rf "$DEST/Duplicados.app"
ditto build/Duplicados.app "$DEST/Duplicados.app"
echo "Instalado: $DEST/Duplicados.app (versión $VERSION)"
echo "Ábrela desde Aplicaciones o con: open \"$DEST/Duplicados.app\""
