# The 6 GB / 16 GB edition — a build, not a flag set

**Status:** 2026-12-01. This is the build-level answer to "target 6 GB VRAM and
16 GB RAM". It changes the harness source, compiles it, and proves what it built.
It does not promise a frame rate, and it does not replace measuring on your
machine.

Earlier versions of this repository only assembled `VICTORY_*` environment
variables. That approach has two problems that no amount of flag tuning fixes:

1. **A variable in the environment is not proof that the binary reads it.** Of
   the 40 switches the launcher exported for its CCS03 profile, 11 appear
   nowhere in the CCS03 source (`VICTORY_OWN_UPSCALER`, `VICTORY_COMPOSE`,
   `VICTORY_DYNAMIC_SLOTS`, `VICTORY_BVH_MISS`, `VICTORY_WIDE_TEXTURES`,
   `VICTORY_HOIST_CLAMPS`, `VICTORY_HAIR`, `VICTORY_SHOW_AFTER`,
   `VICTORY_PIPELINE_PRIORITY`, `VICTORY_TURBO_THREADS`,
   `VICTORY_NO_WATCHDOG`). They did nothing.
2. **Some of the flags that *were* read made a 6 GB card worse.** The profile set
   `VICTORY_TEXTURE_BUDGET_MB=768` and `VICTORY_TEXTURE_ROOM_PERCENT=86`, which
   override the source's own small-VRAM logic (68 % of the card's DXGI budget on
   a card of 8 GiB or less). A 768 MB texture ceiling is one route to the classic
   "blocks of missing texture" on a 6 GB card — the queue is refused once the
   ceiling is reached — and 86 % of the budget is a share that fills the card to
   the point of a device reset.

So this edition puts the numbers in the **code**:

- `crates/victory-core/src/budget.rs` — one table of the numbers, with
  compile-time assertions that the parts fit the card and the RAM.
- the memory decisions in `victory-gpu` take their defaults from that table;
- a **hard texture ceiling** applies whatever the driver reports;
- `victory budget` prints the table, so a build that lost its patch is caught
  before it is installed.

`build/6gb/edits.json` is the patch table (20 edits, each with an exact anchor,
a reason, and a marker), `harness/patch-6gb.ps1` applies it and
`harness/build-6gb.ps1` downloads, patches, builds and verifies.

---

## 1. What is compiled in

| Part | Upstream default | This edition | Why |
|---|---|---|---|
| Bindless texture copies (VRAM) | share of the card's DXGI budget (68 % on ≤ 8 GiB) | **hard ceiling 3072 MB**, share 62 % (74 % with levels on demand) | The largest consumer; the ceiling holds even when the driver reports a bigger budget |
| Title-buffer copies on the card | 1024 MB | **768 MB** | Part of the same working set |
| Room kept for render targets | 1024 MB | 1024 MB (now a named number) | Stops the texture queue from eating the targets' space |
| Raw-address title memory copies | 1023 × 4 MiB (4 GiB) | **255 × 4 MiB (1020 MB)** | Kept for the whole run; 4 GiB is half a 16 GB machine |
| Title pages locked in RAM (`inplace`) | 4096 MB | **1024 MB** | Cannot be paged out — the worst kind of system RAM |
| Texture staging a frame | 192 MB | **96 MB** | System RAM in flight |
| Staging buffers kept spare | 256 MB | **128 MB** | Idle cache |
| Second-queue landing buffers | 96 MB | **48 MB** | |
| Card fetch ring in flight | 64 MB | **32 MB** | |
| Textures one bake draw uploads | 64 MB | **32 MB** | |
| Title-buffer snapshots kept | 256 MB | **128 MB** | |
| Capture frame read-back | 1024 MB | **256 MB** | |
| Tiles still given on a full card | 0 (off) | **512 MB** (with `-LevelsOnDemand`) | Blurred instead of black |

The arithmetic is checked by the compiler, not by a document:

```
VRAM working set   5632 MB   ← 3072 textures + 768 card buffers + 1024 targets = 4864 MB
system working set 11264 MB  ← in place + staging + stage + bake + queue2 + fetch
                               + capture + snapshots + title copies
card total         6144 MB
system total       16384 MB
```

`budget.rs` fails the build (`assert!` in a `const` block) if an edit pushes the
parts over the working set. The headroom that is left — about 770 MB of VRAM and
about 5 GB of RAM — is for Windows, the compositor, the driver's own allocations
and the title's non-GPU memory.

Every number is still an *upper bound on a decision*, not a reservation: the
emulator allocates what the title asks for until a limit says stop.

## 2. Build it

```
START.cmd  ->  [12] BUILD 6 GB EDITION
```

or from PowerShell in `harness\`:

```powershell
.\build-6gb.ps1                       # download, patch, build, verify, install
.\build-6gb.ps1 -LevelsOnDemand       # + levels on demand, tiles on a full card
.\build-6gb.ps1 -Lto                  # + thin LTO, one codegen unit (faster run)
.\build-6gb.ps1 -NoBuild              # patch only, print the source path
.\build-6gb.ps1 -Force                # download the source again
.\build-6gb.ps1 -Ref ccs03            # try the current branch tip (may not match)
.\build-6gb.ps1 -Ref <commit>         # pin another CCS03 commit
```

Requirements: Windows, Rust/cargo (the launcher's auto setup installs it),
internet for the source archive, and 20–60 minutes. The script:

1. resolves the upstream to a **commit hash** and downloads that archive
   (`codeload.github.com/.../zip/<sha>`) — never a moving branch tip. The default
   is the commit the table was checked against
   (`build/6gb/upstream.json`: `a00b2f79`, 2026-12-01). `-Ref ccs03` tries the
   current branch tip instead, and if an anchor has moved the build stops;
2. applies `build/6gb/edits.json`. An anchor that does not match exactly once is
   a **failure**: no guessing, no partial patch;
3. builds `cargo build --release -p victory` into `harness\setup\ccs03-6gb\src`;
4. runs `victory budget` on the result and **refuses to install it** unless the
   output says `6 GB / 16 GB edition`;
5. writes `harness\setup\ccs03-6gb\victory.exe`, `budget.txt` and
   `6GB-EDITION.txt` (upstream commit, patch-table SHA-256, every source file's
   SHA-256, the budget).

`-Install` (what menu `[12]` passes) also points `config.json` at the new
executable with engine `ccs03`.

## 3. Prove it, don't trust it

```powershell
.\setup\ccs03-6gb\victory.exe budget
```

```
6 GB / 16 GB edition: compiled for 6144 MB of VRAM and 16384 MB of system RAM
  card working set   : 5632 MB  (textures 3072 + card buffers 768 + targets 1024 = 4864 MB)
  system working set : 11264 MB  (in place 1024 + staging 128 + texture stage 96 + ...)
  texture room       : 62 % of the card's budget on 8 GiB or less (12 more with levels on demand), 90 % above; hard ceiling 3072 MB
  title memory copies: at most 255 (1020 MB)
  compiled defaults (an environment variable still wins):
    VICTORY_TEXTURE_BUDGET_MB            3072 MB  default        bindless texture copies (a ceiling in this edition)
    ...
```

When the launcher runs this build it writes that output next to the run log as
`build-budget-<date>.txt`, records `build_edition=` in `settings-*.txt`, and
includes both in the "export logs for AI" zip. So a report says which binary
produced it and what it was built for — the thing a folder of `VICTORY_*` lines
could never show.

`victory budget` also lists each environment override that is in force
(`env=<value>`), because a variable still wins over a compiled default. That is
deliberate: it lets one run test another value without rebuilding. It also means
the launcher must not export those names at random — see below.

## 4. What the launcher no longer does

- For the CCS03 profile it exports **no memory switch at all**. The source's own
  small-VRAM logic (68 % of the card's budget) was being overridden by
  `768 MB`/`86 %`; with this edition the ceiling and the share come from the
  binary.
- When it detects `6GB-EDITION.txt` next to the executable, it refuses to export
  any switch in `budget.rs`'s table — including ones from `config.json`'s
  `extraEnv` — and prints which ones it suppressed. Those numbers are owned by
  the build now.
- The 11 switches the CCS03 source never reads are gone from the profile.

## 5. Limits, stated plainly

- **Not benchmarked here.** This checkout cannot build or run Windows binaries.
  The edits were applied and re-applied against the real `ccs03` tree
  (commit `a00b2f79`, 2026-12-01) to prove every anchor matches exactly once and the patch is
  idempotent; the *effect* on frame rate and stability on your machine is
  unmeasured. Use the scene test loop and compare before/after runs of the same
  save, camera, driver and settings.
- **Ceilings can cost picture, not only speed.** A 3072 MB texture ceiling can
  show lower-resolution textures in a scene that would otherwise load more on a
  bigger card. That is the trade for not resetting the driver. If a scene looks
  worse, raise `VICTORY_TEXTURE_BUDGET_MB` for that run and compare.
- **Levels on demand is upstream-experimental.** `-LevelsOnDemand` turns on a
  path the source marks as not tried in a game; keep it off when bisecting a
  rendering bug.
- **The numbers are for one machine shape** (6 GB discrete GPU, 16 GB RAM,
  Windows 10/11). Another card does not make them wrong, only less exact — the
  share of the DXGI budget still adapts, and only the ceiling is absolute.
- **This is not a port and not a fix for black frames.** See
  [`PORTWATCH_720P_BLACKSCREEN.md`](PORTWATCH_720P_BLACKSCREEN.md): a black
  window, black textures, and a driver reset are different failures. A memory
  ceiling addresses the third and part of the second.
- **Licence.** CCS03 declares GPL-3.0; the patch set modifies that source, so
  treat the result as GPL-3.0 too and keep the upstream notices.

## 6. What the other forks' low-VRAM work contributed — and what was left out

The survey in [`PORTWATCH_FIX_MATRIX.csv`](PORTWATCH_FIX_MATRIX.csv) indexes the
public low-VRAM work. Its families map onto this build as follows:

| Public work (row in the matrix) | Here | Why |
|---|---|---|
| `Beaver6513/ztrx-lowvram` — cap texture copies at a share of the card's budget; `Ryanabcraft` — bound texture copies; `Dolberthi/neptune-…-8gb` — cap and evict | **taken**: hard ceiling + 62 % share | Same family of change, different number: 768 MB starves a 6 GB card, 100 % resets it, 3072 MB with a 62 % share leaves room for targets |
| `Dolberthi` — trim RAM, pool command lists; `Itsbatt/victory-unified` — bound the memory pool | **taken**: the pools and rings in the table above | Bounded, not unbounded caches |
| `Linox-IDK/LNX-victory` — skip the top mip of large textures; `wardevsa`, `GiovannaSGuerrera`, CCS03 itself — mip drop | **left out** (still available per run as `VICTORY_TEXTURE_DROP_MIPS=1`) | The source says dropping one level roughly quarters a texture's bytes but **triples GPU time per frame**. On a laptop already below 30 fps that trade should be the user's, not a compiled default |
| `VKarameloVI` — half render scale, own upscaler, Series S | **left out of the build** | That is a launch-profile decision (the launcher already reports 1080p and passes `--console series-s` for CCS03); changing it in the source would force it on everyone |
| `VKarameloVI` — `VICTORY_BVH_MISS`, descriptor slots | **left out** | Changes lighting/correctness, and CCS03 does not read those switches at all |
| `DexNom`, `Belobug`, `xcl` — vendor-specific descriptor, heap and cache work | **left out** | Not portable across forks and licences (see §7), and CCS03 already has its own small-VRAM heuristics |

The pattern: **bound the consumers and let the source's own heuristics work**,
rather than invent numbers and push them in from outside — which is what the old
`768 MB` / `86 %` profile did.

## 7. Undo

Nothing in the patch set touches `config.json` except `-Install`. To go back to
an unpatched build, delete `harness\setup\ccs03-6gb\` and run the setup again
(`START.cmd` → auto setup), or run `build-6gb.ps1 -Force` after removing the
patch groups you no longer want. The stock CCS03 build still receives the
launcher's behavioural switches; it simply gets no memory numbers from it.

## Files

| File | Role |
|---|---|
| `build/6gb/edits.json` | the patch table: 20 edits, each with anchor, replacement, reason, marker |
| `build/6gb/new-files/crates/victory-core/src/budget.rs` | the compiled budget, its compile-time checks, `victory budget` output |
| `build/6gb/check_edits.py` | maintainer check: anchors, idempotency, optional Rust parse |
| `build/6gb/upstream.json` | the commit the table was checked against |
| `harness/patch-6gb.ps1` | applies the table (`-Check` to report only), fails loudly on drift |
| `harness/build-6gb.ps1` | download → patch → build → verify → manifest → install |
| `harness/setup/ccs03-6gb/6GB-EDITION.txt` | what was built, from which commit, with hashes |
