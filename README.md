# Duplicados

A duplicate file and similar photo finder for the Mac. Pick folders or disks, see what is repeated and how much space it takes, and move the extra copies to the Trash. Everything can be undone.

It works offline: nothing is uploaded anywhere, and there are no accounts, ads or telemetry.

![Icon](Resources/AppIcon-1024.png)

**English** · [Español](README.es.md)

## What it does

- Finds files that are **identical byte for byte**. It compares size first, then the beginning of each file, and finally the full contents (SHA-256). File names and dates are never trusted.
- Shows each group with thumbnails, paths, dates and the space you would get back.
- Picks which copy to keep: the oldest, the one with the shortest path, or the one in a folder you choose. You can change it in any group.
- **Similar photos** (separate tab): bursts, resized or recompressed copies (like the ones WhatsApp sends back to you) and the same photo in another format. Apple's Vision compares them on your Mac. A slider sets how close they have to be. It suggests keeping the highest resolution one, but **no photo is marked for you**: you choose which ones go to the Trash.
- **Moves to the Trash, never deletes.** It keeps a log, and you can undo or restore from History.

## So you don't lose anything

- Right before moving, it re-reads the file you keep and each copy. If anything changed since the search, it leaves it alone.
- In similar photos, a RAW file and the JPEG the camera made with it are not treated as copies.
- It doesn't go inside Photos libraries (`.photoslibrary`). For those photos, use the Duplicates album in the Photos app.
- It doesn't go inside packages (`.app`, iMovie or Final Cut libraries) or system folders.
- It detects hard links and APFS clones, which take no extra space, so it doesn't promise savings that don't exist.
- It warns you about files in iCloud Drive or other synced folders: moving them to the Trash removes them from your other devices too.
- On disks without a Trash (network, read-only or NTFS), it moves nothing and tells you.

Keep a backup anyway. The software is provided as is, without warranty (see [LICENSE](LICENSE)).

## Install

Works on macOS 15 or later, on Apple Silicon and Intel Macs. There are two ways, both free.

The app is in English, or in Spanish if your Mac is set to Spanish. To change it for this app only: **System Settings → General → Language & Region → Applications**, add Duplicados and pick a language.

### Option A: download the app

1. Go to [Releases](../../releases) and download `Duplicados-vX.Y.Z.zip`.
2. Unzip it and drag **Duplicados** to Applications.
3. Open it. macOS will say it can't verify the developer and won't open it. That's expected: this is a free project and doesn't pay Apple's yearly fee to sign apps. To open it:
   1. Click **Done** in the warning (not "Move to Trash").
   2. Open **System Settings → Privacy & Security**.
   3. Scroll down to **Security**. You'll see a message saying "Duplicados" was blocked. Click **Open Anyway**.
   4. Confirm with your password or Touch ID and click **Open Anyway** again.

   You only do this once. After that it opens with a double click. If the button isn't there, open the app again and go back to Settings: the message lasts about an hour.

   If you're comfortable with Terminal, you can remove the download flag directly:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Duplicados.app
   ```

4. The first time you search Desktop, Documents, Downloads or an external disk, macOS will ask for permission. While that prompt is open, the search waits.

Each release also publishes its SHA-256 so you can check the zip:

```bash
shasum -a 256 ~/Downloads/Duplicados-vX.Y.Z.zip
```

### Option B: build it on your Mac, no warning

An app built on your own Mac doesn't carry the "downloaded from the internet" flag, so it opens without the warning. It's also the way to avoid trusting someone else's binary. You need **Xcode** (free on the Mac App Store, about 10 GB). Open it once so it finishes installing.

```bash
git clone https://github.com/sebaandrada-cell/duplicados-mac.git ~/duplicados-mac
```

```bash
~/duplicados-mac/scripts/instalar.sh
```

It builds the app (a few minutes the first time) and puts it in Applications. To run the tests first: `PRUEBAS=1 ~/duplicados-mac/scripts/instalar.sh`.

To update to a new version:

```bash
git -C ~/duplicados-mac pull && ~/duplicados-mac/scripts/instalar.sh
```

## Build for development

```bash
./scripts/test.sh
./scripts/bundle.sh
open build/Duplicados.app
```

There's also a command-line tool that only reads and never moves anything:

```bash
swift build -c release
.build/release/duplicados ~/Downloads --min 1M
```

## How it's made

Swift 6, SwiftUI and Swift Package Manager, with no external dependencies. The code, comments and commits are in Spanish.

- `Sources/DuplicadosCore`: search, hashes, the keep rule, Trash and log.
- `Sources/DuplicadosUI`: the window.
- `Sources/duplicados`: the command-line tool.
- `Tests`: Swift Testing tests, using a fake Trash in a temporary folder.
- `tools/traducciones_en.py`: English translations. `./scripts/comprobar-traducciones.sh` fails if any text is missing.

The log of moved files is at `~/Library/Application Support/Duplicados/registro.json`.

## Known limits

- The command-line tool is only in Spanish.
- Cropped photos change shape and don't show up as similar.
- RAW files from very new cameras may not open until macOS supports them; they show up as unreadable.
- The default threshold (0.35) was measured with real stock photos on macOS 27. With your photos you may want to move it.

## Contributing

Issues and pull requests are welcome. If you change the code that moves or restores files, add a test that fails without your change. If you add or change interface text, add its English version to `tools/traducciones_en.py` and run `python3 tools/traducciones_en.py`.
