# Provenance — what came from where, and what is mine

This file exists because a claim's value depends on where it came from. Four
buckets, kept apart on purpose: **pulled** (someone else's data, citable),
**computed** (arithmetic on pulled data, checkable), **designed** (my numbers,
unverified), **wrong** (things I stated and later corrected).

## 1. Sources

| Source | Pinned at | Role |
|---|---|---|
| `trustno1-coder/VIctory-NVIDIA` | `5fabb46eaf6e` (`main`, 2026-12-01) | **the base that is built**: 356 `.rs`, 11 crates + `xtask`. Every one of the 17 edits in `build/6gb/nvidia/edits.json` is anchored in this tree. |
| `JozefDeTremmerie/CCS03` | `a00b2f79bf3f` (branch `ccs03`) | second target, 20 edits in `build/6gb/ccs03/edits.json`. Note: `main` has moved on (`4e17478b`); the pin is an older commit on the `ccs03` branch, which is fine because the build downloads by SHA. |
| `ImTaneax/VIctory-RTX3050-4gb` | `add7c0919ce3` (`main`, downloaded 2026-12-01 07:57Z) | **read only.** 261 `.rs`. Its `bench/nightlog.md` is the only A/B log on 4 GB / 16 GB hardware; one of its settings is compiled in by `-Measured`. No file of its is copied here. |
| `OBERON-gg/miranda` | `24378dd0fcbd` (2026-12-01) | **read only, not used.** 260 `.rs`; its repository description is word-for-word VIctory-NVIDIA's, so it is an older snapshot of it plus "crash fixes" per buildwatch. Nothing from it is in this edition. |
| `portwatch-vi.xyz` | fetched 2026-12-01 (twice) | ranking board, community reports |
| `buildwatch.online` | fetched 2026-12-01 | second ranking board, different scoring |
| this repository | `arena/b02222ee-utility` | `build/6gb/*`, `harness/*`, `harness/logdigest.py` |

### What is no longer shipped

`portwatch-analysis/source/` (1140 files, 33 MB — 96 % of everything tracked in
this repository, 25 MB of it excerpts of third-party GPL sources) was removed on
2026-12-01: it was never needed to build or run anything, and it made every
`VICTORY.BAT` update download 33 MB. The **catalogs and metadata** the reports
cite are kept, in `analysis/catalogs/` and `analysis/metadata/`. The excerpts are
recoverable from history with `git checkout 947d5e6 -- portwatch-analysis/source`.

### How the forks differ

They are not supersets of one another, which is why "just use the best one" does
not work:

- **VIctory-NVIDIA** (356 files) — newer base: precompiled compute pipelines
  (device method `0x218`), `VICTORY_SYNC_FINE` on by default, hashed descriptor
  slot locks (`const HEAD = 4096`), DLSS + Streamline frame generation, a curated
  `play.rs` settings table with dated notes.
- **RTX3050-4gb** (261 files) — older base plus its own CPU-side work: join
  capping, relay-each, page-lock-once mapping, its own `defaults.rs` that applies
  ~70 measured settings when started bare, and `low_vram` handling at
  `vram <= 6144`.
- **miranda** (260 files) — an older snapshot of VIctory-NVIDIA with crash fixes;
  no newer engine work.
- **CCS03** — a different lineage entirely: it documents small-VRAM heuristics
  (68 % texture share) but has no eviction model, and the launcher's older
  profile exported eleven switches it never reads.

## 2. Pulled (citable, not mine)

Each of these is a quote from a source above, with the file it lives in:

- Upstream defaults that this edition changes: `vram_budget_cap()` returns the
  system's DXGI budget unless `VICTORY_VRAM_BUDGET_MB` is set (`host.rs`);
  `VICTORY_TEXTURE_KEEP_FREE_MB` = 512 (`resource.rs`); `VICTORY_MEMORY_CARD_MB`
  = 4096 (`shadow.rs`); `VICTORY_INPLACE_MB` = 4096 (`inplace.rs`);
  `VICTORY_TEXTURE_SOFT_MB` = 3000 and `--res` = 1440 (`play.rs`).
- Our base already contains: `0x218` precompiled compute (`device.rs`),
  `VICTORY_SYNC_FINE` = 1 (`play.rs`), `const HEAD: u64 = 4096`
  (`descriptor/host.rs`), `VICTORY_JOIN_PARTS` = 8 (`play.rs`).
- RTX3050-4gb's measurements: `JOIN_PARTS` 8 → 16 = 6.4 → 7.2 and 7.0 fps, 32 →
  5.9 (nightlog 06:40, 06:55, 07:10); `ExecuteIndirect` 4,800–6,000 calls a frame
  at 121 µs = 300 ms CPU, tables 207–263 ms (08:10, 13:35); DLSS Performance
  black at 01:22, visible but slower (5.5 vs 6.4) at 06:20; frame generation
  costs ~1.2 real fps (01:50); its 4 GB card's DXGI budget is 3.37 GB; the
  process holds 14–17 GB on 16 GB RAM; run-to-run noise ±0.8 fps, p25–p75 4–7 fps,
  differences under ~10 % not measurable (04:40, and their own reversals at
  02:10 and 03:45).
- Both boards' scores, fetched 2026-12-01, quoted as *their* reports: portwatch
  overall −43.2 %, 1,393 testers; VIctory-NVIDIA 58.8 % at 12.6 fps (12.2–13),
  584 testers, 13.7 GB video / over 35 GB RAM, 0.94 crashes an hour, measured at
  1440p upscaled to 4K with no frame generation; foxhound 65 %; eikkapine 65.7 %.
  buildwatch: VIctory-NVIDIA #5 at 70 % with a 21 fps average — the highest
  NVIDIA frame rate it lists — and "prologue rendering broken in the latest
  build"; mandy 18 fps, hyphen 19, miranda 17.
- Issue numbers in this repository's context are **not** fetched from GitHub.
  They are comments inside VIctory-NVIDIA's own source (26 distinct `#nnnn`
  references in `play.rs`, e.g. `#4012`, `#4176`). They are upstream's claims
  about its own history; I have not read a single GitHub issue for this work.

## 3. Computed (mine, checkable)

- 51 of the 68 settings in RTX3050-4gb's `defaults.rs` name a switch our source
  reads; 17 do not (grep over the tree at `5fabb46e`).
- 0x218 / `SYNC_FINE` / `HEAD` present in our base: grep hits in the files named
  above.
- A 4 GB budget of 3.37 GB is 84 % of VRAM; 84 % of 6 GB is ≈ 5.0 GB — which is
  what the edition caps at.
- 1920 × 1080 = 2.07 Mpx against 2560 × 1440 = 3.69 Mpx → 44 % fewer pixels in
  the scene pass.
- 17 edits (15 `core`, 1 `measured`, 1 `lto`), each anchor occurring exactly once, second
  pass changing nothing, patched Rust parsing without errors (tree-sitter — a
  syntax parser, not `rustc`).
- `harness/logdigest.py` verified against a synthetic tracing log: dedupe, series
  per message, raw fallback for non-matching files.

## 4. Designed (my numbers, no measurement behind them)

- `VRAM_BUDGET_MB` 5120, `TEXTURE_KEEP_FREE_MB` 640, `ARENA_CARD_MB` 3072,
  `INPLACE_MB` 1024, `TEXTURE_SOFT_MB` 2560, `SCENE_RES` `1080to1440`.
- CCS03 edition: 3072 MB ceiling, 62 % share, 255 copies, halved pools.
- That these numbers improve stability or frame time. **Hypothesis, untested.**
- The launcher's engine profile behaviour (no memory switch exported, `play`
  instead of `run`, speed profiles as start arguments).

## 5. Wrong, and corrected

| What I said | Truth | Where fixed |
|---|---|---|
| "CCS03 scores 50.9 % on portwatch" | CCS03 is not on that board at all | `0a5619c`, in the launcher comment |
| "580 testers" for VIctory-NVIDIA | I invented the number, then removed it | present text carries no count; the board now says **584 testers, 89 with evidence** |
| "the best NVIDIA build on portwatch" | false: **foxhound scores 65 %** against 58.8 %, and both buildwatch and portwatch put mandy/hyphen/miranda above it on some axis. The defensible claim is the narrow one: near the top on both boards, **highest NVIDIA frame rate buildwatch records (21 fps)**, and the only one of these with an eviction-based memory model | this commit, in three documents |
| "portwatch's 12.6 fps is what you should expect" | that is 1440p upscaled to 4K with no frame generation; a 6 GB laptop at Series S is not that scene | stated here; the docs now say it is the board's protocol |
| "it ships a profile with issue numbers" (implying I checked them) | the numbers are comments in the source; I never opened an issue | stated here |
| "your `build\6gb\nvidia\edits.json` is stale / half-copied, and holds one entry from the other target" | **the file was correct all along.** Windows PowerShell 5.1's `ConvertFrom-Json` writes a JSON array to the pipeline as a *single* object, so `@( <text> | ConvertFrom-Json )` produced a one-element list whose only element was the whole 16-entry array; `$e.group` on it enumerated the array and the group test skipped it. `patch-6gb.ps1` reported `1 applied, 1 skipped` from that, and my count line in `build-6gb.ps1` repeated the mistake (`1 entries` next to `16 entries` from the other file, same hash). The user's file was never modified; only its line endings differed, which made the raw hash differ too | this commit: count after assignment, not after the pipeline; hashes compared with CRLF normalised |
| "the NVIDIA table is complete" | **it was missing `pub mod budget;`.** `budget.rs` was copied into the tree while `lib.rs` never declared it, so `main.rs`'s `victory_core::budget::print_summary()` could not compile and the edition's numbers could never take effect. Anchors, idempotence and syntax all passed; nothing checked that the table *wires* the module it ships | this commit: 17th edit, plus a wiring invariant in `check_edits.py` and a post-patch check that already refused to install |

## 6. Never verified at all

- **It compiles.** No Rust toolchain and no Windows SDK here; tree-sitter only
  parses. The first real Windows run of the table (2026-12-01) got as far as
  patching and then failed the wiring check, which is how the missing
  `pub mod budget;` was found — the table had never been near a compiler.
- **It runs.** No PowerShell here either; the scripts parse, they have not been
  executed.
- **That a 6 GB card's real DXGI budget matches the 84 % extrapolation.**
- **That any of it raises frame rate** on your machine, or even holds stability
  under a full card.
- The boards' numbers as anything but their own reports.

Anything in a document here that is a measurement has a source above. Anything
without one is a design decision, and is meant to be argued with.
