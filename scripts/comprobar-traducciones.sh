#!/bin/zsh
# Compila sacando los textos traducibles (-emit-localized-strings) y comprueba que todos están en
# tools/traducciones_en.py y que los .strings generados están al día. Falla si falta alguno.
set -e
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swift build --product DuplicadosApp --build-path "$TMP/build" \
  -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$TMP/textos" >/dev/null
python3 - "$TMP/textos" <<'PY'
import glob, json, os, subprocess, sys
sys.path.insert(0, "tools")
from traducciones_en import EN
usados = {}
for f in glob.glob(os.path.join(sys.argv[1], "*.stringsdata")):
    for tabla in json.load(open(f))["tables"].values():
        for e in tabla:
            usados.setdefault(e["key"], os.path.basename(f)[:-len(".stringsdata")])
faltan = sorted(k for k in usados if k not in EN)
sobran = sorted(k for k in EN if k not in usados)
for k in faltan: print(f"Sin traducir ({usados[k]}.swift): {k!r}")
for k in sobran: print(f"Ya no se usa: {k!r}")
antes = {p: open(p, encoding="utf-8").read() for p in glob.glob("Resources/*.lproj/Localizable.strings")}
subprocess.run([sys.executable, "tools/traducciones_en.py"], check=True, stdout=subprocess.DEVNULL)
viejos = [p for p, t in antes.items() if open(p, encoding="utf-8").read() != t]
for p in viejos: print(f"No estaba al día (regenerado): {p}")
if not usados: print("No se ha sacado ningún texto: ¿ha cambiado el compilador?")
if faltan or sobran or viejos or not usados: sys.exit(1)
print(f"Traducciones completas: {len(usados)} textos.")
PY
