# `build/6gb` — the patch table for the 6 GB / 16 GB edition

Data only; the scripts that use it live in `harness/`.

| Path | What it is |
|---|---|
| `edits.json` | 20 edits against `JozefDeTremmerie/CCS03` (`ccs03`). Each: `file`, `find` (an anchor that must occur exactly once), `replace`, `why`, `marker` (a string that exists only after the edit, so a second run is a no-op), and `group` (`core`, `levels`, `lto`). |
| `upstream.json` | the commit the table was checked against, and when. `build-6gb.ps1` builds that commit unless `-Ref` says otherwise. |
| `new-files/` | files copied in as-is — `crates/victory-core/src/budget.rs`, the compiled budget and its compile-time checks. |

```powershell
..\harness\patch-6gb.ps1 -Source <extracted CCS03> -Check    # report only
..\harness\build-6gb.ps1                                     # the whole pipeline
```

```bash
python3 build/6gb/check_edits.py --source <extracted CCS03>   # maintainer check
```

`check_edits.py` is the maintenance tool: it verifies every anchor, applies the
table to a temporary copy, re-applies it (the second pass must change nothing),
and, if `tree_sitter` + `tree_sitter_rust` are installed, parses every patched
Rust file. Run it before bumping `upstream.json`.

Rules for editing `edits.json`:

- `find` must be **unique in the file**. `patch-6gb.ps1` treats 0 or 2 matches as
  a failure, never as a guess, so a new upstream commit either matches or stops
  the build.
- `marker` must not occur in the unpatched source (otherwise the edit looks
  already applied). Prefer the most distinctive line of `replace`.
- Keep `core` limited to what the budget needs; anything experimental belongs in
  `levels`, anything about run speed in `lto`.
- `budget.rs` has `assert!`s in a `const` block: if a new number pushes the parts
  over the working set, the build stops with a message instead of on the card.

The rationale, the budget arithmetic and the limits are in
[`../../PORTWATCH_BUILD_6GB.md`](../../PORTWATCH_BUILD_6GB.md).
