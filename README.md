# Duplicados

Buscador de archivos duplicados y fotos parecidas para Mac. Eliges carpetas o discos, te enseña qué está repetido y cuánto ocupa, y mueve las copias a la Papelera. Se puede deshacer.

Funciona sin conexión: no sube nada a ningún sitio, no tiene cuentas, anuncios ni telemetría.

![Icono](Resources/AppIcon-1024.png)

*English below.*

## Qué hace

- Encuentra archivos **idénticos byte a byte**. Compara por tamaño, luego el inicio de cada archivo y por último el contenido completo (SHA-256). No se fía del nombre ni de la fecha.
- Enseña cada grupo con miniaturas, ruta, fechas y el espacio que liberarías.
- Marca qué copia se queda: la más antigua, la de ruta más corta o la que esté en la carpeta que elijas. Puedes cambiarla en cada grupo.
- **Fotos parecidas** (pestaña aparte): ráfagas, copias reducidas o recomprimidas (por ejemplo, las que reenvía WhatsApp) y la misma foto en otro formato. Las analiza Vision, de Apple, en tu Mac. Un deslizador regula cuánto se tienen que parecer. Propone conservar la de más resolución, pero **ninguna foto viene marcada**: tú eliges cuáles van a la Papelera.
- **Mueve a la Papelera, nunca borra.** Guarda un registro, y desde el Historial puedes deshacer o restaurar.

## Para no perder nada

- Justo antes de mover, vuelve a leer el archivo que se queda y cada copia. Si algo cambió desde la búsqueda, no lo toca.
- En las fotos parecidas, la foto RAW y su JPEG de la misma cámara no se tratan como copias.
- No entra en fototecas de Fotos (`.photoslibrary`). Para esas fotos usa el álbum «Duplicados» de la app Fotos.
- No entra en paquetes (`.app`, bibliotecas de iMovie o Final Cut) ni en carpetas del sistema.
- Detecta enlaces duros y clones de APFS, que no ocupan espacio extra, para no prometer un ahorro que no existe.
- Avisa si hay archivos en iCloud Drive u otras carpetas sincronizadas: al moverlos a la Papelera desaparecen también de tus otros dispositivos.
- En discos sin Papelera (de red, de solo lectura o NTFS) no mueve nada y te lo dice.

Aun así, ten una copia de seguridad. El software se ofrece tal cual, sin garantía (ver [LICENSE](LICENSE)).

## Descargar

1. Ve a [Releases](../../releases) y descarga `Duplicados-vX.Y.Z.zip`.
2. Descomprímelo y arrastra **Duplicados** a Aplicaciones.
3. La primera vez, macOS dirá que no puede comprobar el desarrollador. La app no está firmada con una cuenta de pago de Apple. Para abrirla:
   - Intenta abrirla una vez y cierra el aviso.
   - Ve a **Ajustes del Sistema → Privacidad y seguridad**, baja hasta el mensaje sobre Duplicados y pulsa **Abrir igualmente**.
4. La primera vez que busques en Escritorio, Documentos, Descargas o un disco externo, macOS te pedirá permiso. Mientras el aviso esté abierto, la búsqueda espera.

Si prefieres no fiarte del binario, compílalo tú (abajo). Cada versión publica también su SHA-256.

Funciona en macOS 15 o posterior, en Macs con Apple Silicon e Intel.

## Compilar

Necesitas Xcode (gratis en la Mac App Store).

```bash
git clone https://github.com/sebaandrada-cell/duplicados-mac.git
cd duplicados-mac
./scripts/test.sh
./scripts/bundle.sh
open build/Duplicados.app
```

También hay una herramienta de terminal que solo lee y no mueve nada:

```bash
swift build -c release
.build/release/duplicados ~/Downloads --min 1M
```

## Cómo está hecho

Swift 6, SwiftUI y Swift Package Manager, sin dependencias externas.

- `Sources/DuplicadosCore`: búsqueda, hashes, regla de qué se queda, Papelera y registro.
- `Sources/DuplicadosUI`: la ventana.
- `Sources/duplicados`: la herramienta de terminal.
- `Tests`: pruebas con Swift Testing, con una Papelera falsa en una carpeta temporal.

El registro de lo movido está en `~/Library/Application Support/Duplicados/registro.json`.

## Límites conocidos

- Las fotos recortadas cambian de forma y no salen como parecidas.
- Los RAW de cámaras muy nuevas pueden no abrirse hasta que macOS las admita; salen como «sin leer».
- El umbral por defecto (0,35) se midió con fotos reales de catálogo en macOS 27. Con tus fotos puede convenir moverlo.

## Contribuir

Los issues y pull requests son bienvenidos. Si tocas la parte que mueve o restaura archivos, añade una prueba que falle sin tu cambio.

---

## English

**Duplicados** finds duplicate files on your Mac and moves the extra copies to the Trash, with undo. Everything runs locally: no network, no accounts, no telemetry.

- Matches files that are identical byte for byte (size, then the first 64 KB, then a full SHA-256).
- A separate tab finds similar photos (bursts, resized or recompressed copies, other formats) with Apple's Vision, on device. Nothing is pre-selected for the Trash.
- Never deletes: it moves to the Trash and keeps a log you can undo or restore from.
- Re-reads the file you keep and each copy right before moving anything.
- Skips Photos libraries, app bundles, other packages and system folders. Hard links and APFS clones are not counted as reclaimable space.

**Download:** grab the zip from [Releases](../../releases). The app is not notarized, so the first time go to *System Settings → Privacy & Security* and click *Open Anyway*. Or build it yourself with Xcode: `./scripts/test.sh` and `./scripts/bundle.sh`.

Requires macOS 15 or later, Apple Silicon or Intel. The interface is in Spanish.

MIT licensed. Provided as is, without warranty. Keep a backup.
