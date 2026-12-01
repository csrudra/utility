# The profile bundle — what an AI helper can see, and what it cannot

A helper reading this repository has the engine's source, two forks' source, and
two ranking boards. It does **not** have your card, your driver, your pagefile,
your game's API surface, the shaders that fail to translate, or where your frame
time actually goes. That gap is why so much of the advice ends in "try it and
tell me".

`[13] COLLECT PROFILE FOR AI` (or `harness\collect-profile.ps1`) closes most of
it in one file, without you sending anything copyrighted.

## What it collects

| File | Where it comes from | What it tells a helper |
|---|---|---|
| `system.txt` | Windows | card, driver version and date, OS build, RAM, pagefile size and peak, disk media type |
| `binary.txt` | the exe | SHA-256, build time, and the `6GB-EDITION.txt` manifest (upstream commit, patch-table hash, every patched file's hash) |
| `budget.txt` | `victory budget` | the numbers actually compiled into the binary |
| `config.txt` | `victory config` | the configuration this PC resolved |
| `census.txt` | `victory census <game> --missing` | the game's Xbox API surface: which imports the runtime covers, which are missing, most used first |
| `shader-info.txt` | `victory shader-info <game> --verbose` | the layout of the shader containers it finds (counts, sizes) |
| `translate.txt` | `victory translate <game> --list` | which shaders the translator cannot handle yet — the family that produces missing heads and faces |
| `timeline.txt` | `VICTORY_TIMELINE` on a run | a frame-by-frame timeline of GPU work, written by the engine itself |
| `shader-census.csv` | `VICTORY_SHADER_CENSUS` on a run | per-shader instruction mix |
| `victory-engine.log` | `VICTORY_LOG_FILE` on the run | every engine line, colourless, in one file — not scraped from a console pipe |
| `victory-*.log` | the fork's own log | its memory lines, the DXGI budget it got, device creation, DLSS/Streamline state |
| `highlights.txt` | the collector | the warnings, errors and memory/device/DLSS lines, pulled out of the log so you can see them without reading 80 statistics lines every five seconds |
| `game-tree.csv`, `game-tree-summary.md/json` | `collect-tree.ps1` (`-Tree`) | the game folder's structure: relative paths, sizes, bytes per extension, biggest files, depth — see `GAME_TREE.md` |

`translate.txt` is opt-in (`-Translate`, or "yes" to the slow question): it walks
every shader once and takes minutes. The tree is asked for by the launcher
(`-Tree`); the collector itself only walks the folder when told to, so a plain
`collect-profile.ps1` stays fast. Everything else is seconds plus one run.

The bundle also carries `digest.md` / `digest.json` / `digest.jsonl` once
`harness\logdigest.py` has run over it:

```
python3 harness/logdigest.py <the-unzipped-bundle>
```

That turns every log line into a structured event and writes the readable part:
what broke (deduplicated), numbers that moved (frame ms, draws, lists, tables,
texture MB, with min/p50/max), what to read first, and how many lines the log
itself dropped. Unknown files (a timeline, a CSV) are kept as `raw` lines instead
of being lost.

## What it does not collect, and why

No game file, no game asset, no texture, no shader binary, no save, no
screenshot. Only counts, hashes, function names and timings — the same class of
information the emulator prints in its own log. This is also the rule the
emulator itself enforces (`victory-core::policy` refuses to write game-derived
data into the source tree), so the bundle follows it rather than working around
it.

Paths are rewritten before the zip is written: your game executable and folder,
the install folder, the repository folder and your Windows profile become
`<game>`, `<game-folder>`, `<install>`, `<repo>` and `<user>`.

## What a helper can do with it that it cannot do now

- Say **why** a scene is slow for you instead of guessing: the timeline shows
  whether the frame waits on the card, on a copy, or on the title's own thread.
- Tell whether a failure is a *coverage* gap (`census.txt` missing imports),
  a *translation* gap (`translate.txt`), or a memory decision (`victory-*.log`
  with `budget.txt` next to it).
- Check whether the build you are running is the one that was built: the
  manifest's hashes cannot be argued with.
- Answer "is this a 6 GB problem at all?" — the fork's log has the DXGI budget
  it actually received, and `system.txt` has the pagefile that makes or breaks a
  16 GB machine.

## Do you even need all of this? An honest ladder

No, most people don't. In order of cost:

1. **Just run it.** Use the fork's published `victory.exe` (or any build here)
   with `victory play "<game exe>"`, Series X/S as you like, and
   `victory shaders "<game folder>"` **once** before playing. On this hardware
   class that single preload step is worth more than every memory knob in this
   repository: without it the emulator translates shaders while you play —
   1–2 fps, 100–226 draws a frame dropped, "missing heads" — which is a startup
   cost, not your frame rate.
2. **If it stutters or the driver resets at a full card**, use the 6 GB edition
   (`[12]`). That is what it is for: it makes the memory decision once, in code,
   instead of hoping a flag was read.
3. **If it crashes, black-screens, or is far slower than the boards suggest**,
   collect the profile (`[13]`). Guessing at that point costs days; a timeline
   and a census cost one zip.

What no build here can do is raise the frame rate much: on a 4 GB/16 GB machine
the measured frame is CPU-bound in the title's own code (4,800–6,000
`ExecuteIndirect` calls a frame ≈ 300 ms of CPU, of which building descriptor
tables is 207–263 ms — see `build/6gb/nvidia/PORTED_FROM_RTX3050.md`). Memory
work removes freezes and deaths; it does not create milliseconds.

So: if it already runs acceptably, the simple setup in step 1 is the right
answer and the rest of this repository is optional insurance. The engineering
earns its keep only when something is actually broken — and then the bundle is
what turns "it's broken" into a diagnosis.
