#!/bin/zsh
# Crea build/Duplicados.app a partir del ejecutable de SwiftPM, con firma ad hoc (sin cuenta de
# desarrollador de Apple). Variables opcionales:
#   VERSION=0.4.0     versión que se muestra en la app (por defecto 0.3.0)
#   UNIVERSAL=1       binario para Apple Silicon e Intel
set -e
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.3.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
ARCHS=()
[[ "$UNIVERSAL" == "1" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release --product DuplicadosApp $ARCHS
BIN="$(swift build -c release --product DuplicadosApp $ARCHS --show-bin-path)/DuplicadosApp"
APP=build/Duplicados.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Duplicados"
[[ -f Resources/AppIcon.icns ]] || xcrun swift tools/make-icon.swift Resources
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Idiomas: inglés por defecto, español si el Mac (o la app, en Ajustes) está en español.
for l in Resources/*.lproj; do cp -R "$l" "$APP/Contents/Resources/"; done
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Duplicados</string>
  <key>CFBundleDisplayName</key><string>Duplicados</string>
  <key>CFBundleIdentifier</key><string>io.github.sebaandrada-cell.duplicados</string>
  <key>CFBundleExecutable</key><string>Duplicados</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
  <key>NSHumanReadableCopyright</key><string>© 2026 Sebastian Andrada · MIT License</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
# Que el Finder y el Dock vean el icono nuevo.
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true
echo "Hecho: $PWD/$APP"
