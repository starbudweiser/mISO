# mISO 1.1.0: user guide

mISO mounts, creates, converts, extracts and verifies disk images. You need macOS 15 or later on an Apple silicon Mac.

## Installation

1. Download `mISO.zip` from the [Releases](https://github.com/starbudweiser/mISO/releases) page.
2. Unzip it and drag mISO into Applications.
3. Open the app. In Settings, "Extensions…" opens System Settings: turn on the mISO Finder extension.

Optional tools, installed with Homebrew: `qemu-img` (virtual disks), `7zz` (extracting .DMG and virtual disks), `chdman` (.CHD).

## The library

![The library](img/library-en.png)

- Filters: all, mounted, pinned, recent (30 days), and four format families.
- Search by name, format or volume.
- Double-click mounts an image or opens its volume.
- Right-click also pins an image or removes it from the list. The file stays on disk.

## Mounting an image

Drag the image onto the window or the Dock icon, choose "Open…" (⌘O), or right-click it in Finder. The volume is mounted read-only. mISO asks for the password of an encrypted image.

| Formats | How |
| --- | --- |
| .ISO .UDF .DMG .CDR .TOAST .IMG .RAW .SPARSEIMAGE .SPARSEBUNDLE | by macOS |
| .CUE/.BIN .MDF/.MDS .NRG .CCD .ISZ .ECM | decoded by mISO to a temporary ISO |
| .VHD .VHDX .VMDK .QCOW2 .VDI | with `qemu-img` |
| .CHD | with `chdman` |

Encrypted or bzip2-compressed .ISZ files are not supported.

## Creating an image

![The Create screen](img/create-en.png)

1. Add a folder or files, or choose "From Volume".
2. Pick a format: .ISO, .DMG, .IMG, .CDR, .CUE/.BIN or .SPARSE.
3. Check the volume name and "Save As", then "Create Image".

Five presets: universal archive (.ISO), compressed Mac container (.DMG), AES-256 encrypted vault (writable .DMG), optical master (.CUE/.BIN), raw disk (.IMG). AES-128 or AES-256 encryption is available for .DMG and .SPARSE.

Careful:

- If a file already has the chosen name, mISO asks before replacing it: keep both, replace or cancel. A source file is never replaced.
- In 1.1.0, "Blank Image" only works as .ISO or .CUE/.BIN.
- The "File System" choice has no effect on an image created from a folder.

## Convert, extract, verify

![The Convert screen](img/convert-en.png)

Add images to the queue, choose the operation and the destination folder, then start.

- Convert to .ISO, .DMG, .IMG, .CDR, or .VHD and .QCOW2 with `qemu-img`. From .CUE to .ISO, audio tracks can be saved as .WAV.
- Extract the contents into a subfolder named after the image, without mounting.
- Verify SHA-256: mISO computes the hash but does not compare it with a reference value.

"Cancel" stops the queue after the current image.

Converting and extracting never replace a file. If the name is taken, including by the original image, mISO creates "name 2", "name 3" and so on. The result reaches the destination only once it has finished without error.

An .ISO made from a .DMG keeps the Mac file system.

## Finder and menu bar

On a disk image, right-click offers Mount, Convert and Extract Contents. On a folder or another file, it offers to create an image. "Mount" and "Create" are also in the Services menu. The menu bar icon shows how many images are mounted and can eject them.

Shortcuts: ⌘O mount, ⌘N create, ⌥⌘E eject all, ⌘, settings, ⌥+ ⌥− ⌥0 interface size.

## Settings

![Settings](img/settings-en.png)

Presence (Dock, menu bar), theme, highly legible font, text and interface size, language (French, English, Spanish, Italian), opening the volume after mounting, cache, detected engines, updates.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| A tool is required | install `qemu-img` or `chdman` with Homebrew |
| No mISO menu on right-click | turn on the extension in System Settings |
| "File not found" | reconnect the drive that holds the image |
| A .CUE, .MDF or .CCD fails | keep the data file (.bin, .mdf, .img) in the same folder |
| A .CHD cannot be extracted | convert it to .ISO first |

The list is stored in `~/Library/Application Support/mISO`, decoded images in `~/Library/Caches/mISO`.

## License

MIT, as is and without warranty. mISO is part of the DESKTOP MAC TOOLKIT. Optional support: [GitHub Sponsors](https://github.com/sponsors/starbudweiser).
