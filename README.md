# VIctory — 6 GB VRAM / 16 GB RAM edition

One file. Double-click **`VICTORY.BAT`**.

```
update  ->  build (first time only, 20-60 min)  ->  launcher
```

That is the whole program. Everything else in this folder exists because
`VICTORY.BAT` calls it.

| You want | Do this |
|---|---|
| play | `VICTORY.BAT` |
| the other fork (CCS03) | `VICTORY.BAT ccs03` |
| rebuild | `VICTORY.BAT build` |
| fix a build that says the edit table is wrong | `VICTORY.BAT repair` |
| open the logs | `VICTORY.BAT logs` |

## Where things are

| Path | What is in it |
|---|---|
| `VICTORY.BAT` | the only file you touch |
| `harness\setup\nvidia-6gb\` | **the program**: `victory.exe`, `budget.txt`, `6GB-EDITION.txt`, its `src\` and `logs\` |
| `harness\data\` | **your logs and settings** (what `VICTORY.BAT logs` opens) |
| `harness\` | the launcher and the build scripts, `START.cmd`, `BUILD-6GB.bat`, `REPAIR-TABLES.bat`, `logdigest.py` |
| `docs\` | everything written: what is compiled in, provenance, the protocol, the archive |
| `build\6gb\` | the 17 edits applied to the source, and the checker (`REPAIR-TABLES.bat` restores them) |
| `pull.bat` / `pull.ps1` | the updater `VICTORY.BAT` runs (also menu `[9]` in the launcher) |

`VICTORY.BAT` prints the first three of those at the end of every run, so you do
not have to remember them.

## What "6 GB edition" means

The memory decisions are **compiled into the program**, not passed as environment
variables: a 5120 MB card budget that the fork's texture line, card buffer copies
and render-target room all derive from, 640 MB kept free for the driver, 3072 MB
arenas, 1024 MB in-place title memory, 2560 MB soft texture budget, and `play`
starting at a 1080p scene upscaled to 1440p.

Proof, from the binary itself:

```
harness\setup\nvidia-6gb\victory.exe budget
```

It must print `6 GB / 16 GB edition`. `harness\setup\nvidia-6gb\6GB-EDITION.txt`
records the upstream commit (`5fabb46e`), the patch-table SHA-256, every patched
file's hash, and the budget.

## Limits, stated plainly

The compatibility layer is experimental and build-specific. A black game window,
dark areas, black character textures and a driver reset are different failures
with different causes; the ambient-light setting is only a fallback and cannot
repair a broken present path, missing shaders or missing textures.

Nothing here has been compiled on the machine that wrote it, and no frame rate
was measured here — `docs/PROVENANCE.md` separates pulled facts, my arithmetic, my
guesses, and the corrections. No game files and no NVIDIA binaries are included.
Third-party build scripts are not official game software; inspect them and follow
applicable law.

## Reading, if you want it

- [What is compiled in, and how to prove it](docs/PORTWATCH_BUILD_6GB.md)
- [Provenance: every number's source, and what I got wrong](docs/PROVENANCE.md)
- [The profile bundle a helper can read](docs/PROFILE_BUNDLE.md) · [the game's structure without the game](docs/GAME_TREE.md)
- [Harness manual](harness/README.md) · [black-screen runbook](docs/PORTWATCH_720P_BLACKSCREEN.md) · [public-fix audit](docs/PORTWATCH_FIX_REPORT.md)
