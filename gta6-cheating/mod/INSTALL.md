# Install — Mandy Romance & Affection v2.1.0

The mod in this package is `mandy-romance-v2/` — your v2.0.0 Mandy romance mod merged
with the full Lucia × Jason × Mandy triangle (Attack Lucia, Defend Mandy, suspicion
tiers, zones, Choose Mandy, endings + HUD). Full feature list:
[mandy-romance-v2/README.md](mandy-romance-v2/README.md).

## Requirements

- ViceHook 0.21.0+ (manifest `min_vicehook`; the v2.0.0 NOTES target 0.34.0)
- `ViceMenu.asi` + `ViceLua.asi` in `vodka/mods/`

## Install

1. Close the game and back up your saves.
2. Copy `mandy-romance-v2/main.lua` and `mandy-romance-v2/manifest.ini` into
   `vodka/mods/scripts/jason-not-refuse-mandy/` (create the folder if needed).
   Do **not** copy `mandy-romance-v2/archive/` — the original v2.0.0 scripts live
   there so a Lua scanner can't load them by mistake.
3. Start the game, or use **ViceMenu → Lua mods → Reload Lua mods**.

Remove by deleting the `jason-not-refuse-mandy` folder. Mod state lives in
`state.txt` inside that folder.

## Controls

| Input | What |
|---|---|
| `PAGEUP` | Call Mandy, then open the interaction menu (arrows + ENTER, BACKSPACE closes) |
| ViceMenu → Lua mods → Mandy Romance & Affection | Same actions plus combat/status actions |

Menu highlights: Talk / Flirt / Hug / Kiss / dates, **Attack Lucia: Shove/Punch/Bat**,
**Defend Mandy: Block/Counter/Talk Down** (while Lucia is attacking Mandy),
**Choose Mandy**, **Status & Endings**. The always-on HUD shows Lucia suspicion,
Mandy affection/stage, Jason health/money, partner and zone.

## First run

Watch `ViceHook.log` — an error disables only this mod. Damage goes through
`APPLY_DAMAGE_TO_PED` with a `SET_ENTITY_HEALTH` fallback; voice lines and the
paired hug/kiss animation clips still need in-game capturing (see
[mandy-romance-v2/NOTES.txt](mandy-romance-v2/NOTES.txt)).

## Package contents

| File | What |
|---|---|
| `mandy-romance-v2/main.lua` | The mod (v2.1.0) |
| `mandy-romance-v2/manifest.ini` | Mod manifest (v2.1.0) |
| `mandy-romance-v2/archive/v2.0.0/` | Your original v2.0.0, untouched |
| `mod.json` | Package manifest |
| `config/cheating.json` | Shared balance numbers (mirrors `../engine.js`) |
| `scripts/cheating.lua`, `scripts/cheating.py` | Reference implementations of the same rules |

## Legal note

Fan-made project. GTA VI, Lucia, Jason and all related names are trademarks of
Rockstar Games / Take-Two Interactive. This package contains no game files and
redistributes none.
