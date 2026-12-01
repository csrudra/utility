# Giving a helper the game's *structure* without the game

Yes, you can hand over the shape of the game — and no, the files themselves are
not just useless to a helper, they are the wrong thing to send.

## Why the files themselves are the wrong thing

- They are copyrighted, and this repository's own rule (`victory-core::policy`)
  is that game-derived **data** never goes into the source tree. That rule
  exists because a fork that ships game bytes gets taken down.
- A helper cannot use them: it cannot run a Windows binary, and a proprietary
  container is opaque without the loader that parses it — which the emulator
  already implements and already reports on.
- 100 GB of bytes answers no question that 2 MB of numbers does not.

## What to send instead — three layers, cheapest first

**Layer 1 — the tree (metadata).** `harness\collect-tree.ps1` walks the folder
and writes relative paths, extensions and sizes (SHA-256 only with `-Hash`), plus
a summary: bytes per extension, size buckets, the biggest files, the top-level
folders, the depth histogram, and which extensions look like containers.

**Layer 2 — what the emulator makes of it.** These parse the containers properly
and report structure, not content:

| Command | What it gives |
|---|---|
| `victory census "<game folder>" --missing` | the Xbox API surface: which imports are covered, which are missing, most used first |
| `victory shader-info "<game folder>" --verbose` | the shader containers' layout and counts |
| `victory translate "<game folder>" --list` | which shaders do not translate yet — the family behind missing heads and faces |

**Layer 3 — one instrumented run.** `VICTORY_TIMELINE` (frame-by-frame GPU
work), `VICTORY_SHADER_CENSUS` (per-shader instruction mix), and
`VICTORY_LOG_FILE` (every engine line, colourless, in one file). All three are
already in the engine; `[13]` turns them on.

`[13] COLLECT PROFILE FOR AI` runs layers 2 and 3 (and layer 1 with `-Tree`), so
you do not have to type any of it.

## What the tree actually buys, in engineering terms

| What the tree shows | What it decides in the source |
|---|---|
| Size of the streaming chunks (the 16–256 MB bucket) | `VICTORY_TEXTURE_STAGE_MB`, the card fetch ring, the bake allowance, the idle-floor — all of them are sized against "how big is one thing the world asks for as it streams" |
| How many containers, and how big each is | whether the loader path takes one big sequential read (a bigger buffer, fewer seeks) or many small ones |
| Depth and breadth of the tree | the `DSTORAGE` queue depth and how many requests are in flight while walking |
| Bytes per extension, and the extension mix | which asset pipeline dominates (textures vs audio vs animation), and therefore which of the emulator's pools is the one that overflows first on 16 GB |
| The biggest files, with sizes | where an out-of-memory report most likely started |
| Loose files vs one archive | whether a slow start is disk-bound or translation-bound |

None of that needs a single byte of content, and all of it is checkable against
what the emulator reports in the same bundle — which is how a claim gets
verified instead of believed.

## The rules this follows

- **Metadata only.** Paths, extensions, sizes, optional hashes. Nothing opens a
  file except `-Hash`.
- **Paths are relative**, and the collector strips the absolute root before
  writing anything. If a path contains your name, `collect-profile.ps1` replaces
  it with `<user>` before the zip is made.
- **Keep it out of the repository.** A tree of a real game is fine to analyse and
  should not be committed here, exactly like any other derived data. The digest
  that goes in a commit is counts and conclusions, not the tree.
- **A public tree and your tree are the same thing** — which is the point: send
  either, it says nothing about you.

## What a helper still cannot do with all three layers

It cannot tell you the game's *story* or level design, it cannot pre-translate
your shaders for you, and it cannot make the frame cheaper than the title's own
code allows. What it can do is stop guessing: which pool overflowed, which
shaders are missing, which API is uncovered, and how long the frame took in whose
hands.
