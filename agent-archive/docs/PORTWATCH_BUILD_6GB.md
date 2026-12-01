# The 6 GB / 16 GB edition — a build, not a flag set

**Status:** 2026-12-01. This is the build-level answer to "target 6 GB VRAM and
16 GB RAM". It changes a fork's source, compiles it, and proves what it built.
It does not promise a frame rate, and it does not replace measuring on your
machine.

Two forks can be built. **VIctory-NVIDIA** is the default and the recommended
one (§1); the CCS03 edition that came before is kept as the second target (§2).

| | `nvidia` | `ccs03` |
|---|---|---|
| upstream | `trustno1-coder/VIctory-NVIDIA` @ `main`, pinned to a commit | `JozefDeTremmerie/CCS03` @ `ccs03`, pinned to a commit |
| the memory decision | **one** compiled card budget (5120 MB); the fork derives the texture line, the card buffer copies and the targets' room from it | a compiled texture ceiling (3072 MB) and share (62 %), plus pool sizes |
| when the card is full | sweeps idle copies (eviction) | refuses the copy (missing-texture blocks) |
| portwatch-vi.xyz, 2026-12-01 | 58.8 % overall, 12.6 fps median, 584 testers (foxhound scores higher at 65 %, but its reports say faces are not drawn) | not listed on that board |
| start command | `victory play` (the fork's own profile, compiled) | `victory run --execute --console series-s` |

Both print `6 GB / 16 GB edition (…)` from `victory budget`, and the manifest
next to the executable records `target=`, so the launcher knows which numbers the
binary owns and how it must be started.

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

`build/6gb/<target>/edits.json` is the patch table (16 edits for VIctory-NVIDIA,
20 for CCS03, each with an exact anchor, a reason, and a marker),
`harness/patch-6gb.ps1` applies one and `harness/build-6gb.ps1` downloads,
patches, builds and verifies. `build/6gb/targets.json` names the upstreams.

---

## 1. VIctory-NVIDIA — what is compiled in (the default target)

Why this fork: it is near the top of both boards and has the highest NVIDIA
frame rate either records (portwatch-vi.xyz 58.8 % at 12.6 fps median, 584
testers; buildwatch.online 21 fps average). `foxhound` scores higher on portwatch
(65 %) but reports that faces and heads are not drawn, and `Whiplash-NVIDIA`
carries a 1.9-crash-an-hour rate; those boards' numbers are their own reports,
not reproduced here.
it has the DLSS/Frame-Generation
path this hardware class needs, and — the reason it is the better *base* for a
budget edition — it already has a memory-separation model in its source: a card
budget that the texture line, the card buffer copies and the render targets' room
are all shares of, plus sweeps that let idle copies go. Its own built-in profile
is a curated table in `apps/victory/src/play.rs`, measured on 12–32 GB cards.

That last point is also the problem: those numbers were tuned on cards with two
to five times the VRAM. Portwatch's own listing shows the cost — this build is
the most RAM-hungry of the NVIDIA forks (over 35 GB of commit on a 31 GB
machine). So the edition changes the numbers the fork sizes that model from:

| Knob (`VICTORY_*` or code) | Upstream | This edition | What it holds |
|---|---|---|---|
| `vram_budget_cap()` — `VICTORY_VRAM_BUDGET_MB` | not set: **the system's DXGI budget** (≈5.6 GiB on a 6 GiB card, and larger cards give more) | **5120 MB, compiled** | The one number the rest is derived from: the texture queue's line, the card copies of title buffers and the room kept for render targets |
| `VICTORY_TEXTURE_KEEP_FREE_MB` | 512 MB | **640 MB** | Card bytes the texture sweep leaves free for the driver's own command lists — a run that reached its budget had the driver refuse one and end |
| `VICTORY_MEMORY_CARD_MB` | 4096 MB | **3072 MB** | Ray-tracing arenas of title memory by address, kept on the card |
| `VICTORY_INPLACE_MB` | 4096 MB | **1024 MB** | Title memory placed in place: opening it **locks the pages** into the PC's memory, which cannot be paged out — the worst kind of RAM on a 16 GB machine |
| `VICTORY_TEXTURE_SOFT_MB` (in the fork's own `play.rs` table) | 3000 MB | **2560 MB** | Past this, idle host copies are let go. It never refuses a copy — the fork's notes record that a *hard* budget of 5000 there turned a scene black |
| `--res` (the `play` default) | `1440` (1440p scene) | **`1080to1440`** (1080p scene, upscaled) | A 6 GB card renders the scene at 1080p; F1 changes it per run |
| `victory budget` | — | **added** | Prints the compiled numbers; the build script refuses an executable that does not answer |

Two supporting edits keep the source honest: `victory-gpu` gains the
`victory-core` dependency it needs to read the table, and the four affected doc
comments state the new defaults instead of the old ones.

Two of this fork's own notes were corrected by another fork's measurements —
see `build/6gb/nvidia/PORTED_FROM_RTX3050.md`: DLSS Performance is not a free
fps win (it went black for them, and later was simply slower than Balanced on a
CPU-bound frame), and frame generation costs about 1.2 real fps while doubling
what is displayed.

`-Measured` adds the one setting from that log that our source can honour and
that beat its noise floor twice: `VICTORY_JOIN_PARTS=16` instead of 8
(6.4 → 7.0–7.2 fps there; 32 was worse).

There is deliberately **no** hard texture ceiling in this edition. The fork's own
notes are explicit that refusing copies at a limit is what turns a scene black at
5000 MB; its soft budget plus the budget cap achieve the same bound without
refusals.

### Why a budget cap is the right lever here

In this fork the card's budget is not a log line — `host.rs` takes
`own.Budget.min(cap)` and the rest of the separation model sizes itself from it:

```
card budget 5120 MB
  − 640 MB kept free for the driver
  − what the title already has on the card (targets, buffers, scratch)
  = the line the texture queue may fill to
```

Lowering the cap moves every one of those lines at once, and it holds whatever
the driver reports — so the same binary behaves the same way on a 6 GB laptop
whose desktop compositor is using 400 MB as it does on an idle one.

## 2. CCS03 — what is compiled in (the second target)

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

## 3. Build it

```
START.cmd  ->  [12] BUILD 6 GB EDITION  (asks which fork; VIctory-NVIDIA is 1)
```

or from PowerShell in `harness\`:

```powershell
.\build-6gb.ps1                       # VIctory-NVIDIA: download, patch, build, verify, install
.\build-6gb.ps1 -Target ccs03         # the CCS03 edition instead
.\build-6gb.ps1 -LevelsOnDemand       # CCS03 only: + levels on demand, tiles on a full card
.\build-6gb.ps1 -Lto                  # + thin LTO, one codegen unit (faster run)
.\build-6gb.ps1 -Check                # dry run: verify every edit, write nothing
.\build-6gb.ps1 -NoBuild              # patch only, print the source path
.\build-6gb.ps1 -Force                # download the source again
.\build-6gb.ps1 -Ref main             # try the current branch tip (may not match)
.\build-6gb.ps1 -Ref <commit>         # pin another commit
```

`harness\BUILD-6GB.bat` is the same thing without typing:
double-click it (it never passes `-Force`, because `-Check` writes nothing), and
`harness\BUILD-6GB.bat ccs03` for the other fork. It always runs the dry run first:

```
Step 1 of 2: build-6gb.ps1 -Target nvidia -Measured -Lto -Check   ~1 minute
Step 2 of 2: build-6gb.ps1 -Target nvidia -Measured -Lto -Install  20-60 min
```

The log names the table it read before it names the source — `Table : 16 entries,
sha256 …` — because when a build fails, "which table did it read?" is the first
question and it should be answerable from the log rather than by arithmetic on
the last three lines.

Requirements: Windows, Rust/cargo (the launcher's auto setup installs it),
internet for the source archive, and 20–60 minutes. `[12]` asks three questions
and defaults all of them to yes (measured, LTO, and "build it now" is `n`); the
`.bat` answers measured and LTO yes without asking. The script:

1. resolves the upstream to a **commit hash** and downloads that archive
   (`codeload.github.com/.../zip/<sha>`) — never a moving branch tip. The default
   is the commit each table was checked against (`build/6gb/targets.json`:
   `nvidia` → `5fabb46e`, `ccs03` → `a00b2f79`, both 2026-12-01). `-Ref main`
   tries the current branch tip instead, and if an anchor has moved the build
   stops;
2. applies `build/6gb/<target>/edits.json` (16 edits for NVIDIA — 15 `core`, 1
   `measured`; 20 for CCS03 — 17 `core`, 2 `levels`, 1 `lto`). NVIDIA has no `lto`
   group because upstream already builds with `lto = "fat"` and `codegen-units = 1`.
   An anchor that does not match exactly once is a **failure**: no guessing, no
   partial patch;
3. builds `cargo build --release -p victory` into
   `harness\setup\nvidia-6gb\src` (or `ccs03-6gb\src`);
4. runs `victory budget` on the result and **refuses to install it** unless the
   output says `6 GB / 16 GB edition`;
5. writes `harness\setup\<target>-6gb\victory.exe`, `budget.txt` and
   `6GB-EDITION.txt` (target, upstream commit, patch-table SHA-256, every source
   file's SHA-256, the budget).

### Two failures that were mine, and what they taught the code

**`1 applied, 0 already in place, 1 skipped by group`, out of a 16-edit table.**
The patcher was reading the right file and counting it wrong. Windows PowerShell
5.1's `ConvertFrom-Json` writes a JSON array to the pipeline as a **single**
object, so `@( <text> | ConvertFrom-Json )` produced a one-element list whose only
element was the whole array: `$e.group` enumerated it, `-notcontains` failed, and
the one "entry" was skipped. The count is now taken after assignment, not after
the pipeline, and the counters must add up to the table's entry count or the run
exits `3`. (I blamed the user's file for this. It was never wrong.)

**`16 edits applied` … then `lib.rs declares it: False`.** The table copied
`budget.rs` into the tree and never declared `pub mod budget;`, so
`main.rs`'s `victory_core::budget::print_summary()` could not compile: the edition
had no module to speak from. That is now the **17th** edit, and two checks exist
so it cannot recur:

- `check_edits.py` verifies *wiring*: a shipped module must be declared by its
  parent, and every `victory_core::budget::X` the tree calls must be defined;
- `targets.json` records `expected_entries`, `allowed_groups` and `table_sha256`
  (hashed with CRLF normalised, so a Windows checkout is not "different"), and
  `patch-6gb.ps1` refuses a table that disagrees. A table that is simply not the
  shipped one now says so:

```
FAILED: the patch table is not usable, so no source file was touched.
  entries: 1
  - it has 1 entries, but target 'nvidia' expects 17
FIX: double-click REPAIR-TABLES.bat, beside this script.
```

`harness\REPAIR-TABLES.bat` restores `build\6gb` with `git restore` in a checkout, or by
downloading the file from `raw.githubusercontent.com` in a ZIP copy, then verifies
the count and SHA-256 and offers to build. Two rules follow from the failures:

- a tree left by a failed run is **replaced**, not patched again — `budget.rs`
  present without `pub mod budget;` in `lib.rs` means the previous run died
  halfway, and `-Force`-ing a fresh extract is cheaper than debugging it;
- `applied + already + skipped + failed` must equal the table's entry count.
  If it does not, the run exits `3` instead of claiming success.

### Where the binary comes from if you cannot build it yourself

`ci/build-6gb.yml` runs this same `harness/build-6gb.ps1` on a Windows runner and
uploads the result, so the edition can be downloaded instead of compiled. It
lives in `ci/` rather than `.github/workflows/` because the automation that wrote
this repository had no permission to create workflow files; installing it is one
copy:

```powershell
mkdir .github\workflows -Force
copy ci\build-6gb.yml .github\workflows\build-6gb.yml
```

Then, once, or on any push that touches `build/6gb` or `harness`:

- the `tables` job first re-applies both patch tables to the pinned upstreams
  (fast, catches a moved anchor before a 40-minute build);
- the `build` job runs the script, prints `victory budget` and the manifest into
  the run summary, and uploads `victory.exe`, `6GB-EDITION.txt` and `budget.txt`
  as an artifact;
- a tag `v*` also attaches those three files to a release, which is the
  download link to hand out.

This is also the honest way to answer "does it compile": nothing in this
repository claims the patch builds until that job is green. It is the same
script, the same table and the same pinned commit a user's `[12]` runs.

`-Install` (what menu `[12]` passes) also points `config.json` at the new
executable with the engine its `targets.json` record names (`nvidia` or `ccs03`).

## 4. Prove it, don't trust it

```powershell
.\setup\nvidia-6gb\victory.exe budget
```

```
6 GB / 16 GB edition (VIctory-NVIDIA): compiled for 6144 MB of VRAM and 16384 MB of system RAM
  card budget        : 5120 MB of the card, whatever the driver reports
  kept free          : 640 MB for the driver's command lists
  arenas on the card : at most 3072 MB; in place: at most 1024 MB of page-locked RAM
  texture soft budget: 2560 MB (idle copies go past it; no copy is ever refused)
  `victory play` scene: 1080to1440 (F1 changes it per run)
  compiled defaults (an environment variable still wins):
    VICTORY_VRAM_BUDGET_MB               5120 MB  default        the card's budget every other VRAM line is a share of
    ...
```

The CCS03 edition prints its own table:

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

## 5. What the launcher no longer does

- For the CCS03 profile it exports **no memory switch at all**. The source's own
  small-VRAM logic (68 % of the card's budget) was being overridden by
  `768 MB`/`86 %`; with this edition the ceiling and the share come from the
  binary.
- For the `nvidia` profile it exports **no memory switch** either, and it starts
  the binary with `victory play` rather than `victory run`. That matters: only
  `play` applies the fork's built-in profile (the table in `play.rs`), so a
  `run` start would ignore the very tuning this fork is chosen for. The
  launcher's speed profiles become `--series-s` / `--res 1080to1440` arguments
  for this engine, because the fork takes resolution at start, not as a switch.
- When it detects `6GB-EDITION.txt` next to the executable, it refuses to export
  any switch in `budget.rs`'s table — including ones from `config.json`'s
  `extraEnv` — and prints which ones it suppressed. Those numbers are owned by
  the build now.
- The 11 switches the CCS03 source never reads are gone from the profile.

## 6. Limits, stated plainly

- **Not benchmarked here.** This checkout cannot build or run Windows binaries.
  The edits were applied and re-applied against the real trees — VIctory-NVIDIA
  `main` (`5fabb46e`) and CCS03 `ccs03` (`a00b2f79`), both on 2026-12-01 — to
  prove every anchor matches exactly once, that a second pass changes nothing,
  and that the patched Rust parses; the *effect* on frame rate and stability on
  your machine is unmeasured. Use the scene test loop and compare before/after runs of the same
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

## 7. What the other forks' low-VRAM work contributed — and what was left out

The survey in [`PORTWATCH_FIX_MATRIX.csv`](PORTWATCH_FIX_MATRIX.csv) indexes the
public low-VRAM work. Its families map onto this build as follows:

| Public work (row in the matrix) | Here | Why |
|---|---|---|
| `Beaver6513/ztrx-lowvram` — cap texture copies at a share of the card's budget; `Ryanabcraft` — bound texture copies; `Dolberthi/neptune-…-8gb` — cap and evict | **taken**: hard ceiling + 62 % share | Same family of change, different number: 768 MB starves a 6 GB card, 100 % resets it, 3072 MB with a 62 % share leaves room for targets |
| `Dolberthi` — trim RAM, pool command lists; `Itsbatt/victory-unified` — bound the memory pool | **taken**: in the CCS03 table above, and in the NVIDIA edition through its compiled budget (which is what its pools and rings are sized from) | Bounded, not unbounded caches |
| `trustno1-coder/VIctory-NVIDIA` — a card budget every separation line is a share of, with eviction sweeps instead of refusals | **made the default target**: the budget is compiled at 5120 MB and the pool ceilings are lowered | The best existing model for this machine shape; its only flaw was the numbers it shipped with |
| `Linox-IDK/LNX-victory` — skip the top mip of large textures; `wardevsa`, `GiovannaSGuerrera`, CCS03 itself — mip drop | **left out** (still available per run as `VICTORY_TEXTURE_DROP_MIPS=1`) | The source says dropping one level roughly quarters a texture's bytes but **triples GPU time per frame**. On a laptop already below 30 fps that trade should be the user's, not a compiled default |
| `VKarameloVI` — half render scale, own upscaler, Series S | **left out of the build** | That is a launch-profile decision (the launcher already reports 1080p and passes `--console series-s` for CCS03); changing it in the source would force it on everyone |
| `VKarameloVI` — `VICTORY_BVH_MISS`, descriptor slots | **left out** | Changes lighting/correctness, and CCS03 does not read those switches at all |
| `DexNom`, `Belobug`, `xcl` — vendor-specific descriptor, heap and cache work | **left out** | Not portable across forks and licences (see §7), and CCS03 already has its own small-VRAM heuristics |

The pattern: **bound the consumers and let the source's own heuristics work**,
rather than invent numbers and push them in from outside — which is what the old
`768 MB` / `86 %` profile did.

## 8. Undo

Nothing in the patch set touches `config.json` except `-Install`. To go back to
an unpatched build, delete `harness\setup\ccs03-6gb\` and run the setup again
(`START.cmd` → auto setup), or run `build-6gb.ps1 -Force` after removing the
patch groups you no longer want. The stock CCS03 build still receives the
launcher's behavioural switches; it simply gets no memory numbers from it.

## Files

| File | Role |
|---|---|
| `build/6gb/targets.json` | the targets: repo, branch, verified commit, workdir, exe, cargo arguments, verification, engine |
| `build/6gb/nvidia/edits.json` | the VIctory-NVIDIA table: 16 edits (15 `core`, 1 `measured`), each with anchor, replacement, reason, marker |
| `build/6gb/nvidia/new-files/crates/victory-core/src/budget.rs` | the compiled budget, its compile-time checks, `victory budget` output |
| `build/6gb/ccs03/edits.json`, `build/6gb/ccs03/new-files/` | the same for CCS03 (20 edits) |
| `build/6gb/check_edits.py` | maintainer check: anchors, idempotency, optional Rust parse (`--target`) |
| `harness/patch-6gb.ps1` | applies a table (`-Target`, `-Check` to report only), fails loudly on drift |
| `harness/build-6gb.ps1` | download → patch → build → verify → manifest → install (`-Target`) |
| `harness/setup/<target>-6gb/6GB-EDITION.txt` | what was built, from which commit, with hashes |
