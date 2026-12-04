# Provenance

Where each part of Osprey came from. Add a row for every import.

| Component | Upstream | Version | License | How it got here |
| --- | --- | --- | --- | --- |
| Whole tree (base) | [KytyPS5/KytyPS5](https://github.com/KytyPS5/KytyPS5) | tag `KytyPS5-2026-12-04-d3e3251` (commit `d3e3251`) | GPL-2.0-only | Fork |
| Original Kyty code inside KytyPS5 | [InoriRus/Kyty](https://github.com/InoriRus/Kyty) | 2021–2024 | MIT (`LICENSES/Kyty-MIT.txt`) | Through KytyPS5 |
| Third-party libraries | see `.gitmodules` and `3rdparty/CMakeLists.txt` | pinned by KytyPS5 | their own licenses | Through KytyPS5 |
| Osprey changes | this repository | patch series in `0001-Osprey-day-one-fork-of-KytyPS5.patch` | GPL-2.0-only | Launcher title, standard-ELF homebrew loading and shared-page segment protection (`src/loader/elf.*`, `src/loader/runtimeLinker.cpp`), `OSPREY.md`, this file, `scripts/osprey/Build-Osprey.ps1` |

| Homebrew C library (0002), homebrew files and mounts (0003), cache aging without suspend points (0014), per-game override folder (0019), optional 1080p output (0025), new R8 masks start full (0034) | [blue0x1/EmuFive](https://github.com/blue0x1/EmuFive) `patches/kytyps5/` | commit `6dfa086` (2026-12-04), written for KytyPS5 `93cce66` | GPL-2.0, as the EmuFive README states (`LICENSE`) | `git am -3`, author Chokri Hammedi kept on each commit |

The other EmuFive patches were left out: they target the PS4's own CPU and GPU (AVX2/FMA/BMI2/ADX
lowering, mesh shaders as compute, GPU-shared memory), only add debug logging, or did not apply to
the newer KytyPS5 base. No code from AnyPS5, SharpEmu or RPCSX has been imported yet; the Intel CPU
work follows the list of instructions AnyPS5's `--to-intel` converts, written from scratch.
