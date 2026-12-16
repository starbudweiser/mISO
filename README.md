# mISO

Create, mount, convert, extract and inspect disk images across all common formats on macOS.

## About

mISO is part of the **DESKTOP MAC TOOLKIT**.

- Authors: Starbudweiser & Antigravity (Google DeepMind)
- License: MIT. © 2026 Starbudweiser.
- Provided as is, without warranty of any kind.
- Full details are also available from the **About mISO** menu item inside the app.

## Supported formats

- **Native macOS (`hdiutil` / `diskutil`)**: `.ISO` (ISO 9660 / Joliet / UDF), `.DMG` (UDRO, UDRW, UDZO, ULFO, UDBZ, AES-128/256 encryption), `.IMG`, `.CDR`, `.TOAST`, `.SPARSEIMAGE`, `.SPARSEBUNDLE`.
- **Built-in Swift decoders & encoders**: `.CUE` / `.BIN` (data tracks and `.WAV` audio extraction), `.MDF` / `.MDS`, `.NRG` (v1/v2), `.CCD` / `.IMG`, `.ISZ`, `.ECM`.
- **Optional engines detected automatically**: `qemu-img` (`.VHD`, `.VHDX`, `.VMDK`, `.QCOW2`, `.VDI`), `7zz` / `bsdtar` (direct content extraction without mounting), `chdman` (`.CHD`), `xorriso`.

## Finder integration

- Top-level right-click menu in Finder via the embedded `FinderSync` extension (*Mount with mISO*, *Convert with mISO…*, *Extract Contents with mISO…*, *Create Disk Image with mISO…*).
- macOS System Services (`NSServices`) registered for Quick Actions and Services.
- Menu bar icon with mounted volume counter and quick eject.

## Reading comfort

- Optional highly legible font (Atkinson Hyperlegible Next, OFL license) and text size from 100 to 150%.
- Interface size from 90 to 150%, from Settings, the View menu or ⌥+ / ⌥− / ⌥0.

## Support / Soutenir

Si mISO vous est utile, vous pouvez soutenir le projet sur [GitHub Sponsors](https://github.com/sponsors/starbudweiser).
