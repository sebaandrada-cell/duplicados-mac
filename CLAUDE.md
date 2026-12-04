# Duplicados

Buscador de archivos duplicados y fotos parecidas para macOS (SwiftUI, Swift 6, SwiftPM, sin dependencias
externas). Mueve las copias a la Papelera con registro y Deshacer. 100 % local: sin red, cuentas ni telemetría.
Licencia MIT. Repo público: https://github.com/sebaandrada-cell/duplicados-mac

Este archivo es el estado del proyecto. Es público: no pongas rutas de tu Mac, emails, claves ni nada personal.

## Estado (02/12/2026)

- Versión publicada: **v0.5.0** (Releases). App universal (Apple Silicon e Intel), macOS 15 o posterior,
  firma ad hoc, sin notarizar.
- Hecho:
  - Duplicados idénticos: tamaño → SHA-256 de los primeros 64 KB → SHA-256 completo.
  - Ventana SwiftUI con dos modos, «Idénticos» y «Fotos parecidas».
  - Papelera con verificación, registro, Deshacer e Historial.
  - Herramienta de terminal de solo lectura.
  - Icono propio.
  - Interfaz en inglés por defecto y en español como opción (v0.5.0). Revisada en pantalla en inglés.
  - Instalación desde el código con `scripts/instalar.sh`.
- Pendiente o sin probar:
  - Pestaña «Fotos parecidas» con fotos reales del usuario, en pantalla.
  - La ventana en español en la v0.5.0 (los textos se han comprobado cargándolos desde la app, no en pantalla).
  - `instalar.sh` instalando de verdad en /Applications y desde un clon limpio en otro Mac.
  - Carpetas con miles de fotos, RAW de cámaras reales, iCloud Drive y discos externos.
  - Aviso de Gatekeeper al abrir la app descargada con el navegador, en macOS 27.
  - Rutas escritas a mano con otras mayúsculas (CLI).
  - Etiquetas y atributos extendidos no cuentan al comparar.
  - Cancelar no interrumpe un archivo enorme a medio leer.
  - Caché de análisis de Vision en disco: no hecha a propósito; añadirla solo si al medir con miles de
    fotos hace falta.

## Reglas que no se rompen

- **Nunca borrar**: solo mover a la Papelera (`FileManager.trashItem`). En discos sin Papelera, fallar sin borrar.
- **Verificar justo antes de mover**, sin la caché de propiedades de `URL` (usa `lstat` vía `Snapshot`):
  - Idénticos: el archivo que se queda se relee (SHA-256, mismo inode, tamaño y fecha) antes de tocar el
    grupo, y se comprueba con `lstat` antes de mover cada copia. Cada copia se relee y se compara con
    `lstat` antes y después.
  - Parecidas: la que se queda y cada marcada tienen que coincidir con la huella del análisis (SHA-256,
    inode, tamaño y fecha).
- **Fotos parecidas: ninguna marcada por defecto.** Nunca entran en el plan de los idénticos.
- El registro se guarda tras cada grupo. Un registro dañado se aparta (`registro.json.dañado-…`), nunca se pisa.
- No entrar en fototecas de Fotos (`.photoslibrary`), paquetes (`.app`, bibliotecas) ni carpetas del sistema,
  tampoco si se eligen como carpeta.
- No emparejar un RAW con su JPEG gemelo (mismo nombre y carpeta).
- Enlaces duros y clones APFS no cuentan como espacio recuperable.

## Arquitectura

- `Sources/DuplicadosCore`
  - `FileScanner`: recorre carpetas, aplica exclusiones y lee inode y nº de enlaces.
  - `DuplicateFinder`: búsqueda de idénticos. `KeeperPolicy`: qué archivo se queda.
  - `Trash.swift`:
    - `DuplicateRemover`: mover con verificación y restaurar.
    - `TrashLog`: registro JSON en `~/Library/Application Support/Duplicados/registro.json`.
    - `SystemTrasher`: la Papelera de macOS.
    - `Snapshot`: estado del archivo leído con `lstat`.
  - `Similar.swift`:
    - `SimilarPhotoFinder`: lista, lee medidas y fecha, y forma parejas candidatas (misma forma con un 2 %
      de tolerancia; fechas a menos de 24 h, o sin fecha). Analiza con un `PhotoAnalyzing`, compara y
      guarda las parejas. El SHA-256 solo se calcula para las fotos con alguna parecida.
    - `SimilarScanResult.groups(threshold:)`: componentes conexas; es barato y se recalcula al mover el
      deslizador.
    - `SimilarKeeperRule`: la de más resolución; entre resoluciones parecidas (menos de 1,5×), la menos
      comprimida.
  - `VisionAnalyzer`: medidas con ImageIO; huella con `GenerateImageFeaturePrintRequest` (API Swift de Vision,
    macOS 15+) sobre una miniatura de 512 px.
  - `SimilarRemover`: Papelera de parecidas. Mismo registro, con `kind: .similar` en cada entrada.
- `Sources/DuplicadosUI`
  - `ScanModel` y `SimilarModel`: estado de la ventana, `@MainActor @Observable`.
  - `ContentView`, `TrashViews` y `SimilarViews`: la interfaz.
- `Sources/DuplicadosApp`: punto de entrada. Acepta carpetas como argumentos.
- `Sources/duplicados`: CLI de solo lectura.
- Concurrencia: el paquete activa `NonisolatedNonsendingByDefault`. Lo pesado (`find`, `moveToTrash`,
  `restore`) va marcado `@concurrent` para que nunca corra en el hilo principal. Si añades otra función
  async pesada, márcala igual.

## Umbral de fotos parecidas

Distancias de Vision medidas en macOS 27.2 con 24 fotos reales de catálogo (`SimilarDefaults`):

| Caso | Mediana | Máximo |
|---|---|---|
| Copias tipo WhatsApp | 0,007 | 0,21 |
| HEIC | 0,03 | 0,28 |
| Muy degradadas | 0,21 | 0,62 |
| Fotos distintas | 1,29 | — (el 95 % por encima de 0,65) |

- Umbral por defecto: 0,35. Tope del deslizador: 1,0.
- Las imágenes sintéticas (formas planas) tienen otra escala: no sirven para calibrar. Por eso las
  pruebas con Vision usan su propio umbral.
- Si cambia la versión de macOS o de Vision, vuelve a medir con fotos reales antes de tocar los valores.

## Comandos

- Pruebas: `./scripts/test.sh` (Swift Testing). Con solo Command Line Tools, el script añade el plugin
  de macros; SwiftUI necesita Xcode.
- App: `./scripts/bundle.sh` → `build/Duplicados.app`.
  - `UNIVERSAL=1` para Intel y Apple Silicon.
  - `VERSION=x.y.z` para la versión.
- Instalar desde el código (sin aviso de Gatekeeper): `./scripts/instalar.sh`. Compila, y copia la app a
  /Applications, o a ~/Applications si no hay permiso. `PRUEBAS=1` pasa las pruebas antes y
  `DESTINO=carpeta` cambia el destino. Si la app está abierta, se para.
- Abrir con carpetas: `open build/Duplicados.app --args ~/Pictures`
- CLI: `swift build -c release && .build/release/duplicados ~/Downloads --min 1M`
- Icono: `xcrun swift tools/make-icon.swift Resources`

## Cómo se trabaja

- Castellano en código, comentarios y commits. La interfaz sale en inglés por defecto y en español si el Mac
  está en español (`CFBundleDevelopmentRegion` = en, `en.lproj` y `es.lproj` en la app).
- Traducciones: las claves son el texto en español del código. El inglés va en `tools/traducciones_en.py`;
  `python3 tools/traducciones_en.py` genera `Resources/en.lproj` y `es.lproj`. `./scripts/comprobar-traducciones.sh`
  (también en el CI) compila con `-emit-localized-strings` y falla si falta o sobra algún texto.
- No insertar palabras en español dentro de una frase traducible (`"\(n) \(n == 1 ? "archivo" : "archivos")"`):
  escribir la frase entera en cada caso. Los `String` que se enseñan usan `String(localized:)`; los parámetros
  de texto de las vistas, `LocalizedStringKey`. La CLI sigue solo en español.
- README en inglés (`README.md`) y en español (`README.es.md`): cambiar los dos a la vez.
- Primero la prueba que falla, después el código. Las pruebas que mueven archivos usan una Papelera falsa
  (`FolderTrasher`, `GateTrasher`) en una carpeta temporal; nunca la Papelera real.
- Sin pruebas que dependan de tiempos: usar compuertas (semáforos) en vez de esperas.
- Un cambio = una rama nueva + un PR. Fusionar solo con el CI en verde.
- Commits con el email anónimo de GitHub (`…@users.noreply.github.com`).

## CI y publicación

- `.github/workflows/gitleaks.yml`: secretos en cada push y PR.
- `.github/workflows/tests.yml`: pruebas y app universal en macOS 26, en cada push a `main` y en cada PR
  que toca código.
- `.github/workflows/release.yml`: al subir una etiqueta `vX.Y.Z` → pruebas, app universal, zip y SHA-256
  en Releases.
- Dependabot actualiza las acciones (fijadas por hash). Escaneo de secretos y protección de envío activados.
  `main` no se puede borrar ni reescribir.
- Publicar una versión: con `main` al día y en verde, `git tag -a vX.Y.Z -m "…" && git push origin vX.Y.Z`.
- Si GitHub cancela la publicación (pasó con la v0.5.1: «not acquired by Runner», sin máquinas macOS libres),
  relanzarla con `gh workflow run release.yml -f etiqueta=vX.Y.Z` o desde Actions → publicar → Run workflow.
  Si la versión ya existe en Releases, el workflow para sin tocarla.
- Si GitHub tampoco tiene máquinas, publicar a mano desde el Mac:
  1. `./scripts/test.sh`
  2. `UNIVERSAL=1 VERSION=X.Y.Z ./scripts/bundle.sh`
  3. Comprimir con `ditto` y calcular el SHA-256.
  4. `gh release create vX.Y.Z … --verify-tag`.

  El zip, una vez publicado, no se rehace: cada compresión da otro SHA-256.
