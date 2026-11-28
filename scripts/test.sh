#!/bin/zsh
# Ejecuta las pruebas. Sin Xcode completo, swift test no encuentra solo el plugin de macros de Swift Testing.
set -e
cd "$(dirname "$0")/.."
PLUGIN=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools* && -d "$PLUGIN" ]]; then
  swift test -Xswiftc -plugin-path -Xswiftc "$PLUGIN" "$@"
else
  swift test "$@"
fi
