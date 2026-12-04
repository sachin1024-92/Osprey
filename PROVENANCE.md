# Provenance

Where each part of Osprey came from. Add a row for every import.

| Component | Upstream | Version | License | How it got here |
| --- | --- | --- | --- | --- |
| Whole tree (base) | [KytyPS5/KytyPS5](https://github.com/KytyPS5/KytyPS5) | tag `KytyPS5-2026-12-04-d3e3251` (commit `d3e3251`) | GPL-2.0-only | Fork |
| Original Kyty code inside KytyPS5 | [InoriRus/Kyty](https://github.com/InoriRus/Kyty) | 2021–2024 | MIT (`LICENSES/Kyty-MIT.txt`) | Through KytyPS5 |
| Third-party libraries | see `.gitmodules` and `3rdparty/CMakeLists.txt` | pinned by KytyPS5 | their own licenses | Through KytyPS5 |
| Osprey changes | this repository | patch series in `0001-Osprey-day-one-fork-of-KytyPS5.patch` | GPL-2.0-only | Launcher title, standard-ELF homebrew loading and shared-page segment protection (`src/loader/elf.*`, `src/loader/runtimeLinker.cpp`), `OSPREY.md`, this file, `scripts/osprey/Build-Osprey.ps1` |

No code from AnyPS5, SharpEmu or RPCSX has been imported yet.
