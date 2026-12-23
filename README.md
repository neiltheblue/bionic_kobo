# Bionic Reader for Kobo (KOReader Plugin)

A lightweight **KOReader plugin** (`bionicreader.koplugin`) that converts EPUB books on the fly into **Bionic Reading** format—bolding the initial characters of each word to guide eye fixation—and automatically syncs your reading position when opening the formatted copy.

Designed to work with **zero external dependencies**, using a self-contained pure-Lua ZIP writer and CRC-32 implementation so it runs cleanly on modern Kobo devices (including **Kobo OS 6 / 6.1.2+** via Nickelite + `koreader-kobov5`).

## Features

- **On-the-Fly EPUB Conversion**: Extracts the active EPUB, processes all XHTML/HTML chapters safely (preserving HTML tags, `&entities;`, `<style>`, `<script>`, `<code>`, and `<pre>` blocks), and repacks a valid EPUB archive.
- **Zero External Binaries**: Includes a built-in pure-Lua ZIP packager and IEEE 802.3 CRC-32 calculator—no system `zip` binary required.
- **UTF-8 Safe**: Properly handles multibyte/accented characters when splitting words.
- **Automatic Reading-Position Sync**: Captures your current reading percentage and paragraph `XPointer` before conversion and jumps directly to your current chapter/page in the Bionic copy.
- **Google Drive & KePub Friendly**: Supports `.epub`, `.kepub.epub`, and extensionless cloud-synced files from `.kobo/google_drive`.

## Project Structure

```text
bionic_kobo/
├── README.md
└── bionicreader.koplugin/
    ├── _meta.lua   # Plugin metadata and registration
    └── main.lua    # HTML parser, pure-Lua ZIP writer, position sync, and UI menu
```

## Prerequisites

1. **KOReader** installed on your Kobo:
   - **Kobo OS 6 (`6.1.x`)**: Install Nickelite and the **`koreader-kobov5`** build from KOReader Releases.
   - **Kobo OS 4 / 5**: Install KOReader via NickelMenu or the MobileRead One-Click Install package.

## Installation & Deployment

1. Connect your Kobo to your computer via USB (on Kobo OS 6, reboot into stock Kobo OS before connecting USB).
2. Copy `bionicreader.koplugin` into KOReader's `plugins` directory:
   ```bash
   cp -r bionicreader.koplugin /media/$USER/KOBOeReader/.adds/koreader/plugins/
   sync
   udisksctl unmount -b /dev/disk/by-label/KOBOeReader
   ```
3. Unplug your Kobo and launch **KOReader**.

## Usage

1. Open any DRM-free `.epub` book in KOReader.
2. Tap the top of the screen to open the top menu bar.
3. Open the **Typeset (`Aa`)** tab.
4. Tap **Convert & Open Bionic EPUB**.
5. Wait a moment for the conversion toast to finish—your Bionic-formatted EPUB will open automatically at your current reading position.

Converted files are cached in `/.adds/koreader/cache/bionicreader/` so you can reopen them anytime from KOReader's **History** or **File Manager** without re-converting.

## License

MIT
