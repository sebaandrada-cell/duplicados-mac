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

## Instalar

Funciona en macOS 15 o posterior, en Macs con Apple Silicon e Intel. Hay dos formas, las dos gratis.

### Opción A: descargar la app

1. Ve a [Releases](../../releases) y descarga `Duplicados-vX.Y.Z.zip`.
2. Descomprímelo y arrastra **Duplicados** a Aplicaciones.
3. Ábrela. macOS dirá que no puede comprobar el desarrollador y no la abrirá. Es normal: es un proyecto gratuito y no paga la cuota anual de Apple para firmar apps. Para abrirla:
   1. Pulsa **Hecho** en el aviso (no «Trasladar a la Papelera»).
   2. Abre **Ajustes del Sistema → Privacidad y seguridad**.
   3. Baja hasta la sección **Seguridad**. Verás «Se ha bloqueado el uso de "Duplicados"…». Pulsa **Abrir igualmente**.
   4. Confirma con tu contraseña o Touch ID y vuelve a pulsar **Abrir igualmente**.

   Solo se hace una vez. Las siguientes se abre con doble clic. Si el botón no aparece, abre la app otra vez y vuelve a Ajustes: el mensaje dura una hora.

   Si te manejas con la Terminal, puedes quitar la marca de descarga directamente:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Duplicados.app
   ```

4. La primera vez que busques en Escritorio, Documentos, Descargas o un disco externo, macOS te pedirá permiso. Mientras el aviso esté abierto, la búsqueda espera.

Cada versión publica también su SHA-256 para que puedas comprobar el zip:

```bash
shasum -a 256 ~/Downloads/Duplicados-vX.Y.Z.zip
```

### Opción B: compilarla en tu Mac, sin aviso

Una app compilada en tu propio Mac no lleva la marca de «descargada de internet», así que se abre sin el aviso. También es la forma de no tener que fiarte de un binario ajeno. Necesitas **Xcode** (gratis en la Mac App Store, unos 10 GB). Ábrelo una vez para que termine de instalarse.

```bash
git clone https://github.com/sebaandrada-cell/duplicados-mac.git ~/duplicados-mac
```

```bash
~/duplicados-mac/scripts/instalar.sh
```

Compila la app (unos minutos la primera vez) y la deja en Aplicaciones. Para pasar también las pruebas: `PRUEBAS=1 ~/duplicados-mac/scripts/instalar.sh`.

Para actualizar a una versión nueva:

```bash
git -C ~/duplicados-mac pull && ~/duplicados-mac/scripts/instalar.sh
```

## Compilar para desarrollar

```bash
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

**Download:** grab the zip from [Releases](../../releases). The app is free and not notarized, so the first time macOS blocks it: go to *System Settings → Privacy & Security*, scroll to *Security* and click *Open Anyway* (or run `xattr -dr com.apple.quarantine /Applications/Duplicados.app`).

**Build it yourself, no warning:** with Xcode installed, `git clone https://github.com/sebaandrada-cell/duplicados-mac.git ~/duplicados-mac && ~/duplicados-mac/scripts/instalar.sh` builds the app locally and copies it to Applications. Locally built apps are not quarantined, so they open without the Gatekeeper prompt.

Requires macOS 15 or later, Apple Silicon or Intel. The interface is in Spanish.

MIT licensed. Provided as is, without warranty. Keep a backup.
