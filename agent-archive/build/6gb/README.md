# `build/6gb` — the patch tables for the 6 GB / 16 GB edition

Data only; the scripts that use it live in `harness/`.

| Path | What it is |
|---|---|
| `targets.json` | one record per upstream this edition can be built from: `repo`, `branch`, the `verified_commit` its anchors were matched against, `workdir`, `exe`, the cargo build arguments, the verification command, and which launcher engine profile starts it. `default` names the one `[12]` builds first. |
| `nvidia/edits.json` | 16 edits against `trustno1-coder/VIctory-NVIDIA` (`main`): 15 in `core`, 1 in `measured` (opt-in, from another fork's measurements — see `nvidia/PORTED_FROM_RTX3050.md`). No `lto` group: upstream already sets `lto = "fat"` and `codegen-units = 1` in `[profile.release]`, so the extra block used to collide with its own key. One of the 15 `core` edits declares `pub mod budget;` — without it the new module is an orphan file and `main.rs` cannot name it. |
| `nvidia/PORTED_FROM_RTX3050.md` | what the only 4 GB / 16 GB-measured fork found, what of it our source already had, what was compiled in, and what its log says to avoid. |
| `nvidia/new-files/` | `crates/victory-core/src/budget.rs`: the compiled budget, its compile-time checks and `victory budget`. |
| `ccs03/edits.json` | 20 edits against `JozefDeTremmerie/CCS03` (`ccs03`). |
| `ccs03/new-files/` | the same module, written for CCS03's numbers. |
| `check_edits.py` | the maintenance tool (below). |

Every edit has `file`, `find` (an anchor that must occur exactly once), `replace`,
`why`, `marker` (a string that exists only after the edit, so a second run is a
no-op) and `group` (`core`, plus `levels`/`lto` where a target has them).

```powershell
..\harness\patch-6gb.ps1 -Source <extracted tree> -Check               # report only
..\harness\patch-6gb.ps1 -Source <extracted tree> -Target ccs03 -Check
..\harness\build-6gb.ps1                                              # the whole pipeline
..\harness\build-6gb.ps1 -Target ccs03 -Lto -Install                  # the other one
..\harness\build-6gb.ps1 -Measured                                    # + the measured setting
```

```bash
python3 build/6gb/check_edits.py --source /path/to/VIctory-NVIDIA
python3 build/6gb/check_edits.py --target ccs03 --source /path/to/CCS03
```

`check_edits.py` is the maintenance tool: it verifies every anchor, applies the
table to a temporary copy, re-applies it (the second pass must change nothing),
and, if `tree_sitter` + `tree_sitter_rust` are installed, parses every patched
Rust file. Run it before bumping a `verified_commit`.

## The two targets

| | `nvidia` (default) | `ccs03` |
|---|---|---|
| upstream | `trustno1-coder/VIctory-NVIDIA` @ `main` | `JozefDeTremmerie/CCS03` @ `ccs03` |
| launcher engine | `nvidia`, started with `victory play` | `ccs03`, started with `victory run` |
| the card budget | **5120 MB, compiled** (`vram_budget_cap`) — the fork derives the texture line, the card buffer copies and the targets' room from it | 62 % of a ≤8 GiB card, plus a hard 3072 MB texture ceiling |
| what it does when full | sweeps idle copies (the fork's eviction model) | refuses the copy (missing-texture blocks) |
| key numbers | keep-free 640 MB, arenas 3072 MB, in-place 1024 MB, soft budget 2560 MB, `--res 1080to1440` | ceiling 3072 MB, copies 255, in-place 1 GiB, staging/fetch/queue halved |
| why it is here | 58.8 % on portwatch-vi.xyz (12.6 fps median, 584 testers) and the highest NVIDIA frame rate buildwatch.online records (21 fps); foxhound scores higher overall (65 %) but its reports say faces are not drawn. Its memory model is the one that fits a 5 GiB budget | the launcher's original fork; its source documents the small-VRAM heuristics, but it has no eviction |

Both editions print the same edition string from `victory budget`, and the
manifest next to the executable records which target it is
(`target=nvidia|ccs03`), so the launcher knows whether to export memory switches
(it does not, for either) and which start command to use.

Rules for editing an `edits.json`:

- `find` must be **unique in the file**. `patch-6gb.ps1` treats 0 or 2 matches as
  a failure, never as a guess, so a new upstream commit either matches or stops
  the build.
- `marker` must not occur in the unpatched source (otherwise the edit looks
  already applied). Prefer the most distinctive line of `replace`.
- Keep `core` limited to what the budget needs; anything experimental belongs in
  its own group.
- `budget.rs` has `assert!`s in a `const` block: if a new number pushes the parts
  over the working set, the build stops with a message instead of on the card.

The rationale, the budget arithmetic and the limits are in
[`../../docs/PORTWATCH_BUILD_6GB.md`](../../docs/PORTWATCH_BUILD_6GB.md).
