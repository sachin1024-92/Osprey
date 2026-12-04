# Osprey

Osprey is a PlayStation 5 emulator for Windows, forked from
[KytyPS5](https://github.com/KytyPS5/KytyPS5) at tag `KytyPS5-2026-12-04-d3e3251`
(commit `d3e3251`). The KytyPS5 team and its contributors wrote nearly all of it; see
[README.md](README.md) for the credits. Ideas from AnyPS5, SharpEmu and RPCSX are planned
(see Roadmap).

Osprey is not affiliated with Sony Interactive Entertainment, KytyPS5, AnyPS5,
SharpEmu or RPCSX. "PlayStation" and "PS5" are trademarks of Sony Interactive
Entertainment.

## What differs from KytyPS5

- Builds identify themselves as `Fork build Osprey <commit>` in the game window
  title, the log and crash reports.
- A redesigned launcher. The Osprey theme (dark, one blue-to-violet accent) is the default;
  System, Dark and Light are still in the theme list. Games show as a grid of cover cards
  that fills the window, with PS5 Pro and VR badges, the serial and the size. Selecting a
  game shows its artwork behind the grid and a bar with its details and a Play button.
  Covers and artwork load in the background, so a large library does not freeze the window.
  Settings are kept in `Osprey.ini`, apart from KytyPS5's `Kyty.ini`.
- Loads standard FreeBSD ELF homebrew (`ET_DYN` executables that import bare NIDs), such as
  SharpEmu's demo. Official KytyPS5 rejects these files as "elf is not valid".
- Pages shared by two LOAD segments get both protections. Homebrew that places its data right
  after its code (SharpEmu's demo does) otherwise loses execute permission on that page and
  freezes on its first frame.
- Intel CPU support: SSE4a `MOVNTSS`/`MOVNTSD` and Zen 2 `RDPRU`, which do not exist on Intel
  CPUs, are emulated when they trap; with `--amd-cpu` the stores are also rewritten in place as
  `MOVSS`/`MOVSD`. KytyPS5 already covered EXTRQ, INSERTQ, CLZERO, CLWB, RDPID, MONITORX/MWAITX
  and VRSQRTPS. `virtual_memory_allocation_tests --cpu-extensions-only` checks them all.
- Optional `sys_modules` folder (off by default): `--sys-modules-dir <folder>` loads system
  libraries you dumped from your own console, looking in `<folder>\<title id>` first, then
  `<folder>`, then falling back to HLE. Only plain-CPU libraries are allowed: Ngs2, Ult,
  LibcInternal, Json, Json2, Rtc, the font libraries and the CPU audio decoders. The log lists
  where each library came from and how many imports went to LLE, HLE, a game module or a stub.
- From EmuFive (see `PROVENANCE.md`): the C library, files, directories and system calls that
  homebrew built with ps5-native-app-boilerplate needs; cache aging at flips for programs with
  no GPU suspend points; `_Override\<title id>\` files that replace a game's own;
  `KYTY_MOUNTS` (`/guest/path=C:\host\folder;...`) for extra mounts; `KYTY_OUTPUT_1080P=1` so
  games render for a 1080p output instead of 4K; and a render-target fix for Wytchwood.
- No automatic updates. KytyPS5's updater only runs in official KytyPS5 builds,
  so Osprey never downloads anything on its own.
- `scripts/osprey/Build-Osprey.ps1` (or `Build-Osprey.cmd` beside it) sets up the Windows
  toolchain from a clean PC and builds everything. Inside a clone it builds that clone and
  installs to `out\bin`; run on its own next to `0001-Osprey-day-one-fork-of-KytyPS5.patch`, it
  builds KytyPS5 at the pinned tag plus that patch. While a step runs it writes a heartbeat to `build-status.txt`
  every 30 seconds (Ninja's `[done/total]` counter while compiling) and a `STALLED?`
  line when a step prints nothing for 5 minutes.

## Build on Windows

Requirements: Python 3, Visual Studio 2022 Build Tools with the C++ workload and
"C++ Clang tools for Windows" (clang-cl; MSVC `cl.exe` is rejected at configure
time), CMake 3.22 or newer, Ninja, Qt 6.10 for msvc2022_64 (Concurrent, Network,
Widgets), glslang, Git, and a GPU with Vulkan 1.3.

From an x64 Native Tools prompt, with Visual Studio's `VC\Tools\Llvm\x64\bin` on PATH:

```
git submodule update --init --recursive
cmake -S . -B _Build/windows -G Ninja -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_C_COMPILER=clang-cl -DCMAKE_CXX_COMPILER=clang-cl ^
  -DCMAKE_PREFIX_PATH=C:/path/to/Qt/6.10.3/msvc2022_64 ^
  -DKYTY_BUILD_ORIGIN=Fork -DKYTY_BUILD_REPOSITORY=Osprey
cmake --build _Build/windows --target launcher --parallel
cmake --install _Build/windows --prefix _Build/windows/install
```

`scripts/osprey/Build-Osprey.ps1` automates the same steps: it installs the
toolchain with winget, clones the pinned upstream tag, applies the Osprey patch
and builds.

## Run

- `kyty_launcher.exe`: add your game folders, then start a game.
- Command line: `kyty_emulator.exe --game "<folder that contains eboot.bin>"`

Osprey needs games dumped from your own console, as a folder with `eboot.bin`
and `sce_sys`. It does not decrypt PKG files, firmware or keys.

## Status

Same compatibility as KytyPS5 `d3e3251` for commercial games; see the
[KytyPS5 compatibility list](https://kytyps5.github.io/compatibility). Osprey has not yet been
tested with a game dumped from a console.

Homebrew: SharpEmu's demo (a small Breakout game, `SEMU00001`) is playable at about
60 fps on an RTX 5060 Laptop GPU, started from the launcher, with keyboard input
(J = Cross, arrow keys = D-pad). KytyPS5 `d3e3251` refuses to load it.

## Roadmap

1. Sync with KytyPS5 upstream monthly and keep the `ctest` suite green.
2. AnyPS5 PRX libraries: port function bodies behind KytyPS5's NID registry,
   starting with the NIDs logged as "Unresolved import stub".
3. The rest of the AMD-only instructions on Intel CPUs (AnyPS5's `--to-intel` list): the
   precision of the older RCPPS and RSQRTPS forms, VRCPPS, and the 256-bit and scalar forms.
   MOVNTSS, MOVNTSD and RDPRU are done.
4. Shader recompiler: run AnyPS5's RDNA2-to-SPIR-V recompiler beside KytyPS5's
   and gate both with SPIRV-Tools validation.
5. SharpEmu fixes, rewritten in C++: AGC packet handling, tessellation and ray
   tracing, AMPR and PlayGo.
6. RPCSX as a reference for kernel semantics only. Its orbis-kernel is MIT;
   rpcsx-ui is GPL-3.0 and stays out.
7. Community forks get reviewed before import: Jetsku/KytyPS5,
   Coder787-source/KytyPlus, crazyquark/kytyps5.

Every import keeps its authorship (`git am` or cherry-pick) and gets a row in
`PROVENANCE.md`.

## License

GPL-2.0-only, same as KytyPS5 (see `LICENSE`). The original Kyty MIT notice is
in `LICENSES/Kyty-MIT.txt`, and third-party licenses ship in the install's
`licenses` folder. Anyone who receives an Osprey binary is entitled to its
complete corresponding source code.
