# Osprey

A PS5 emulator for Windows, built on [KytyPS5](https://github.com/KytyPS5/KytyPS5).

[![License](https://img.shields.io/badge/license-GPL--2.0--only-blue.svg)](LICENSE)
[![Based on KytyPS5](https://img.shields.io/badge/based%20on-KytyPS5-2b6cb0.svg)](https://github.com/KytyPS5/KytyPS5)

<p align="center">
  <img src="docs/osprey/launcher.png" width="900"
       alt="The Osprey launcher: a grid of game covers, the selected game's details and a Play button">
  <br><sub>The launcher, shown with sample entries.</sub>
</p>

## Credits

Osprey is a fork of **[KytyPS5](https://github.com/KytyPS5/KytyPS5)**, made by the KytyPS5 team
and its contributors. KytyPS5 is itself based on **[Kyty](https://github.com/InoriRus/Kyty)** by
InoriRus. Nearly everything in Osprey is their work: the emulator core, the graphics, the kernel
and the system libraries. If Osprey is useful to you, please star and support the original
project too.

Six fixes come from **[EmuFive](https://github.com/blue0x1/EmuFive)** by Chokri Hammedi
(blue0x1), with his authorship kept on each commit. [PROVENANCE.md](PROVENANCE.md) lists where
every part came from.

Osprey is not affiliated with Sony Interactive Entertainment, PlayStation or the KytyPS5 project.
"PlayStation" and "PS5" are trademarks of Sony Interactive Entertainment Inc.

## What Osprey adds

- **A redesigned launcher.** A dark theme, a grid of cover cards that fills the window, the
  selected game's artwork behind the library and a bar with its details and a Play button.
  Search by name or serial. Covers and artwork load in the background, so large libraries stay
  smooth.
- **Homebrew in the standard ELF format.** Loads FreeBSD ELF homebrew that imports functions
  by NID, such as SharpEmu's demo, which KytyPS5 refuses to load.
- **More Intel CPU support.** Emulates the AMD-only instructions MOVNTSS, MOVNTSD (SSE4a) and
  RDPRU (Zen 2) when they trap on Intel CPUs, in addition to the ones KytyPS5 already handles.
- **An optional `sys_modules` folder.** Loads plain-CPU system libraries that you dumped from
  your own console. It is off unless you start Osprey with `--sys-modules-dir`.
- **Fixes from EmuFive.** Better homebrew support (C library, files, mounts), a per-game
  override folder, optional 1080p output and two graphics fixes.
- **A one-step Windows build** that installs the toolchain it needs.

[OSPREY.md](OSPREY.md) describes every change in detail.

## Status

For commercial games, Osprey matches KytyPS5 at the version it is based on, tag
`KytyPS5-2026-12-04-d3e3251`. See the
[KytyPS5 compatibility list](https://kytyps5.github.io/compatibility). Osprey itself has not
yet been tested with a game dumped from a console.

SharpEmu's homebrew demo plays at about 60 fps on an RTX 5060 Laptop GPU with an Intel Core
Ultra 9 275HX.

## Games

Osprey runs games and apps that you dumped from your own PS5, as a folder with `eboot.bin` and
`sce_sys`. It does not include or download games, firmware, keys or system software, and it does
not decrypt PKG files, firmware or game files.

## Build and install (Windows 10 or 11, x64)

You need a GPU with Vulkan 1.3. Visual Studio Build Tools and Qt, which the build installs if
they are missing, take several gigabytes of disk space.

1. Clone the repository to a short path:

   ```
   git clone --recurse-submodules https://github.com/sachin1024-92/Osprey.git C:\Osprey
   ```

2. Double-click `C:\Osprey\scripts\osprey\Build-Osprey.cmd`. It installs anything missing
   (Git, Python, Visual Studio 2022 Build Tools with Clang, Qt 6.10.3, glslang), asks for
   administrator rights only for those installs, and builds Osprey. Progress is written to
   `out\build-status.txt`; running it again skips the steps that are done.
3. Start `out\bin\kyty_launcher.exe` or the Osprey shortcut on your desktop. Add the folder
   that holds your games in **Global settings**, select a game and press **Play**.

To build by hand, see [OSPREY.md](OSPREY.md). KytyPS5's Linux and macOS instructions are in
[README.KytyPS5.md](README.KytyPS5.md); Osprey has only been tested on Windows so far.

## Contributing

Issues and pull requests are welcome.

- Contributions are accepted under GPL-2.0-only, the license of the project.
- When you bring in code from another project, keep its authorship (`git am` or cherry-pick)
  and add a row to [PROVENANCE.md](PROVENANCE.md).
- Never submit games, firmware, system software, keys, or code that decrypts them.
- Fixes that are not specific to Osprey help everyone more in KytyPS5 itself: please send them
  there too.

## License

GPL-2.0-only ([LICENSE](LICENSE)), the same as KytyPS5. The original Kyty code is under the MIT
license ([LICENSES/Kyty-MIT.txt](LICENSES/Kyty-MIT.txt)), and third-party libraries keep their
own licenses.
