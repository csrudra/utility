# Utility — the 6 GB / 16 GB edition of VIctory

A community compatibility layer for GTA VI on a **6 GB NVIDIA card and 16 GB of
RAM**, with the memory limits **compiled into the program** instead of passed as
environment variables. Plus the launcher, logs and diagnostics around it.

Two folders matter: **`harness\`** is the program, **`docs\`** is the reading.

## The whole job: three double-clicks

| # | Double-click | What happens | Time |
|---|---|---|---|
| 1 | `pull.bat` | updates this folder from GitHub | seconds |
| 2 | `harness\BUILD-6GB.bat` | checks the 17 edits against the source, then compiles VIctory-NVIDIA with a 5120 MB card budget compiled in; verifies `victory budget` before installing | ~1 min check + 20–60 min build |
| 3 | `harness\START.cmd` → `[1] PLAY` | starts the game with that build | — |

The result is `harness\setup\nvidia-6gb\victory.exe` — a **different file** from
an older `harness\setup\victory.exe`, which is left untouched. The build writes
its own path into `config.json`, so `[1] PLAY` uses it.

Prove which binary is running, any time:

```
harness\setup\nvidia-6gb\victory.exe budget
```

It must print `6 GB / 16 GB edition`. `6GB-EDITION.txt` beside it records the
upstream commit (`5fabb46e`), the patch-table SHA-256, every patched file's
hash and the budget.

- **Build stops with "table entries: N" or "not usable"?** Double-click
  `harness\REPAIR-TABLES.bat` — it restores `build\6gb` and proves it.
- **CCS03 instead of NVIDIA?** `harness\BUILD-6GB.bat ccs03` →
  `harness\setup\ccs03-6gb\`. The menu route is `harness\START.cmd` → `[12]`.
- **Rust missing?** `BUILD-6GB.bat` says so and opens the launcher, whose setup
  installs it. Then double-click it again.

## What is in this folder

| Item | What it is |
|---|---|
| **`harness\`** | **the only folder you use**: `START.cmd` (launcher), `BUILD-6GB.bat`, `REPAIR-TABLES.bat`, the scripts they call, your `setup\`, `data\` and `config.json` |
| `docs\` | everything worth reading: provenance, the build explained, the profile bundle, the game-tree guide, the PortWatch snapshots |
| `build\6gb\` | the patch tables: 17 edits for VIctory-NVIDIA, 20 for CCS03, plus the new `budget.rs` and the checker |
| `tools\logdigest.py` | turns a raw tracing log into `digest.md` / `digest.json` |
| `ci\` | the GitHub build workflow — see `ci\README.md` for why it needs a permission this repository does not grant |
| `portwatch-analysis\` | archived snapshot of public forks, claims and source excerpts |
| `pull.bat` / `pull.ps1` | update from GitHub (keeps `harness\setup`, `harness\data`, `config.json`) |
| `LICENSE` | GPL-3.0 |

No prebuilt binary is stored here: `harness\setup\` is created by a build, so the
executable always matches the table in `build\6gb\` that produced it. No game
files, no NVIDIA binaries.

## Reading, in the order that helps

- [The 6 GB / 16 GB edition — a build, not a flag set](docs/PORTWATCH_BUILD_6GB.md) — what is compiled in, the arithmetic, how to prove it, what fails and why
- [Provenance — pulled, computed, designed, and what was wrong](docs/PROVENANCE.md) — every number in this repository and where it came from
- [The profile bundle — what a helper can see of your machine](docs/PROFILE_BUNDLE.md) — `[13]`, redacted, no game files
- [Giving a helper the game's structure without the game](docs/GAME_TREE.md) — metadata only
- [Harness setup and usage](harness/README.md) · [Black-screen and lighting review](harness/LIGHTING_AND_BLACKSCREEN_REVIEW.md)
- [Black-screen diagnosis runbook](docs/PORTWATCH_720P_BLACKSCREEN.md) · [Public-fix audit](docs/PORTWATCH_FIX_REPORT.md) · [fix matrix](docs/PORTWATCH_FIX_MATRIX.csv)
- [Archived performance/frame-generation claims (unvalidated; not a recommendation)](docs/PORTWATCH_20FPS_WORKAROUND.md)

## Important limits

The compatibility layer is experimental, incomplete, and build-specific. A fully
black game window, dark indirect-lit areas, black character textures, and a
Windows display-driver reset are different failures with different causes. The
ambient-light setting is only a fallback approximation; it cannot repair a broken
present path, missing shaders, or missing textures.

Nothing here has been compiled on the machine that wrote it, and no frame rate
was measured here: `docs/PROVENANCE.md` separates pulled facts, my arithmetic, my
invented numbers, and the corrections. Third-party source/build scripts are not
official game software; inspect them and follow applicable law before use.
