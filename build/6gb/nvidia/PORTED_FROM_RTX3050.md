# What the 4 GB / 16 GB fork measured, and what of it is in this edition

`ImTaneax/VIctory-RTX3050-4gb` (GPL-3.0) is the only public fork tuned **and
measured** on hardware as small as this edition's target: an RTX 3050 Laptop
4 GB with **16 GB of RAM**. Its `bench/nightlog.md` is a timestamped A/B log with
before/after medians, including everything it tried and threw away. That is worth
more than any ranking, so this document records what it changes here.

Two things first, because they set the tone:

- **Our base already contains most of it.** VIctory-NVIDIA upstream adopted the
  same fixes: the precompiled-compute-pipeline path (device method `0x218`,
  `crates/victory-gpu/src/device.rs`) that took their dropped draws from
  100–226 a frame to 0; the fine-grained descriptor sync
  (`VICTORY_SYNC_FINE`, default on in `apps/victory/src/play.rs`), which their
  fork calls `VICTORY_BEFORE_FINE` / `VICTORY_PAGES_FINE`; and hashed slot locks
  (`const HEAD: u64 = 4096`). Of their 68 measured settings, **51 are switches
  our source already reads**.
- **Their own numbers say the frame is CPU-bound.** 4,800–6,000
  `ExecuteIndirect` calls a frame at 121 µs each = 300 ms of CPU, of which
  building the tables a list needs is 207–263 ms. No VRAM setting touches that.
  This is why the 6 GB edition alone does not raise fps, and why this document
  exists.

## 1. Compiled in by this edition (`-Measured`, group `measured`)

| Setting | Our default | Their measurement | Here |
|---|---|---|---|
| `VICTORY_JOIN_PARTS` | 8 | 06:40 `8 → 16`: 6.4 → **7.2** fps; 06:55 control: 6.4 → **7.0**; 07:10 `32`: → 5.9, rejected | **16** |

Nothing else in their log met all three tests: a switch our source reads, an
effect above their noise floor, and confirmation in a second run. The honest
count of "clearly measurable wins we can compile in today" is **one**.

## 2. Measured there, not expressible here (would be engine surgery)

| Their change | Evidence | Why it is not in |
|---|---|---|
| `VICTORY_TITLE_BOOST=1` (title's threads one priority step up) | 7.7 → **8.0** and 8.0 (two runs, p75 9.0/9.1) | switch does not exist in our source |
| `VICTORY_MAP_HELD` (page-mapping copies take their lock once a call) | 20–24 % less time on the title thread that maps | theirs-only code in `xmem.rs` |
| `VICTORY_TABLED_BITS` (slot bits the remap paths never set) | 4 of 6 A/B pairs faster, mean −7 ms | theirs-only, in their descriptor code |
| `VICTORY_TEXTURE_MAX_DIM=512` (their 4–6 GB block) | their low-VRAM preset | ours has no dimension cap |
| `VICTORY_PORT_DESCRIPTORS` / `PORT_CONSTANTS` / `PORT_LIMIT_GB=1024` (map title memory straight onto the card) | 7.1 fps kept; 77 regions / 681 MB on the card instead of 1 / 185 MB | large, structural; conflicts with our `inplace` |
| Slot locks by hash, 4,096 instead of 512 | lock waits 40 → 14 ms a frame | already present here |
| Precompiled compute pipelines (`0x218`) | dropped draws 100–226 → 0 | already present here |

## 3. Measured *and rejected* there — do not re-try these

Their log is mostly rejections, which is the useful half:

- `VICTORY_LIST_BELOW` (list translator below normal): 111 vs 116 ms — nothing.
- `VICTORY_CONST_ONCE=1`: 145/175/146/150 ms off vs 151/159/166/180 ms on — worse.
- `VICTORY_FAST_CORES=0`, `VICTORY_TITLE_AFFINITY=fast`, `VICTORY_SUBMIT_PRIORITY=2`,
  `VICTORY_SLOW_LISTS=1`: all neutral or worse.
- `VICTORY_DSTORAGE_LOW=1`: 6.9–7.7 → **5.7** (streaming starves).
- `VICTORY_SUBMIT_FRAMES=2` + `SUBMIT_DEPTH=128`: the title's present wait went
  from 97 ms to 0 ms and **fps did not change** — proof that the wait was not
  the bottleneck.
- `SYNC_PAGES 8 → 32`: 6.8 → 6.0. Skipping five more ray-tracing probe passes:
  5.9 → 4.8 **and** blown-out lighting.
- `PORT_PLAIN=1` (map ordinary game memory onto the card): CPU preparation
  55 → 25–30 ms a frame, but the card went to 95–100 % reading RAM over PCIe and
  fps fell to 5.2. A reminder that "less CPU work" is not automatically faster.
- `VICTORY_FSR_NO_SPIN=1`: saves ~0.8 of a core, fps unchanged.

## 4. Two corrections to what this repository said earlier

1. **DLSS Performance is not a free fps win.** Their 01:22 run gave a **black
   picture** with `VICTORY_RENDER_SCALE=0.5`; at 06:20 the picture was fine but
   5.5 fps — *slower* than Balanced at 6.4, because the frame was CPU-bound.
   Their recommendation, kept: **Balanced**, with Quality as an option for a
   sharper picture at the same average. The launcher never sets Performance.
2. **Frame generation is not free.** 01:50: it costs about **1.2 real fps** and
   doubles what is displayed. Fine as a default for smoothness, wrong as a way to
   make the *rendered* rate look better in a comparison.

## 5. Their noise floor, which applies to our claims too

From the log: run-to-run spread is about ±0.8 fps between starts of the *same*
build; p25–p75 across a walk is 4–7 fps; their rule is that **differences under
~10 % are not measurable** with this protocol. Two of their own "kept" results
were later reversed by a control (the 02:10 re-check of the fine sync, and the
5.9 → 6.8 for `SYNC_AT_A_TIME` 256 → 1024 that a control run put at 5.4 for the
same build).

That is why this edition compiles in one setting from that log and not five, and
why `[5] SCENE TEST LOOP` exists: a claim without a same-save A/B is a story.

## 6. One number that validates the budget

Their 4 GB card reports a D3D12 budget of **3.37 GB** — 84 % of its VRAM. Scaled
to 6 GB that is ≈ 5.0 GB, which is what this edition caps (`5120 MB`) without
being told the ratio. Their own conclusion is the same one this edition is built
around: *"Still the limit: RAM. The process holds 14–17 GB on a 16 GB machine and
pages from the SSD while walking."*

## Attribution

Everything above is read from `ImTaneax/VIctory-RTX3050-4gb` at `main`
(2026-12-01): `README.md`, `apps/victory/src/defaults.rs`, `bench/nightlog.md`.
That fork is GPL-3.0, as VIctory and as this edition; the one setting compiled in
is a value in a table, and the reasoning here is theirs, credited. No file of
theirs is copied into this repository.
