# Mandy Romance & Affection — Jason Edition v2.1.0 (merged)

ViceHook Lua mod for GTA VI. Needs ViceHook 0.21.0+ (Kerosene 0.14.5 ships 0.28.1).

**v2.1.0 = your v2.0.0 + the two missing combat features** (attack Lucia, defend Mandy),
merged from the prototype engine (`../../engine.js`). Original v2.0.0 kept as
`archive/v2.0.0/main-v2.0.0.lua`, `archive/v2.0.0/manifest-v2.0.0.ini`, and
`archive/v2.0.0/README-v2.0.0.txt` (kept out of the install root so a Lua scanner
can't load the old scripts).

## What it does

Rockstar closed the Mandy route: in Pipework she flirts and Jason always turns her down.
This mod gives Jason the route in free roam. It does not edit the Pipework mission
script or your save's story flags.

### Romance (from v2.0.0)
- **PAGEUP** — Call Mandy (finds real `cs_mandy` nearby or spawns her), then menu:
  Talk / Flirt / Compliment / Tease / Hug / Kiss / Hold Hands / Ask on a Date /
  Spend Time / Invite Into Vehicle / Discuss Relationship / Date–Independent / Say Goodbye.
- Stage 0–4 progression, saved in `state.txt`. Dates, vehicle passenger, autonomous lines.
- **Lucia catches you**: flirt within ~25 m of Lucia → warning → confrontation →
  3rd time Lucia attacks Mandy and Mandy fights back.

### NEW in v2.1.0 — Attack Lucia as Jason
- PAGEUP menu or ViceMenu → **Attack Lucia: Shove / Punch / Bat** (Lucia must be within 25 m).
- Shove 4–9 · Punch 10–20 · Bat 20–34 damage (same numbers as `../../engine.js`).
- Lucia retaliates 65% of the time (5–16). Count saved as `attacks` in `state.txt`.
- Playing as Lucia, the mod refuses (you *are* Lucia).

### NEW in v2.1.0 — Defend Mandy
- When Lucia attacks Mandy (3rd catch), a **fight flag** activates and the menu gains:
  **Defend Mandy: Block / Counter / Talk Down**.
  - **Block** — Jason steps in, takes 6–14 himself, Mandy shielded.
  - **Counter** — Jason hits Lucia back for 10–20.
  - **Talk Down** — chance `0.4 + stage×0.1` to calm Lucia and end the fight;
    on fail Mandy takes 8–16 more.
- Defends saved as `defended` in `state.txt`. ViceMenu has a **Combat status** action.

### NEW in v2.1.0 — Full triangle systems (from prototype engine)
- **Lucia suspicion** — every flirt/romance caught near Lucia raises suspicion by
  `20 + zone risk` (Key Lento 8 / Beach 10 / Port Gellhorn & Downtown 12 / elsewhere 14);
  attacking Lucia adds +10 (heat). Tiers: CALM <30, WATCHING <60, CONFRONTING <86, EXPLOSIVE.
- **Zones** — current district auto-detected (Key Lento, Port Gellhorn, Vice Beach, Downtown,
  else Vice City); zone risk feeds suspicion. Shown in the HUD.
- **Choose Mandy** — PAGEUP menu / ViceMenu action sets partner to Mandy (the double-life /
  with-Mandy ending path). Lucia still doesn't know — until she catches you.
- **Status & Endings** — shows partner, current ending (`loyal` / `double_life` / `with_mandy`
  / `jason_ko`), Lucia suspicion + tier, Mandy affection (stage×25), attacks/defends, zone, money.
- **HUD (always on)** — top-left: Lucia suspicion+tier, Mandy affection+stage, Jason health+money,
  partner + zone. (Drawn via `vh.draw`; falls back silently if no draw API.)

All new state persists in `state.txt` alongside the original fields.

## Install (game closed, back up saves first)

Copy `main.lua` + `manifest.ini` from this folder to
`vodka/mods/scripts/jason-not-refuse-mandy/` (do not copy `archive/`),
then start the game or ViceMenu → Lua mods → Reload Lua mods. Remove by deleting the folder.

## Untested in game

Written against the ViceHook Lua API docs and syntax-checked only. First run: watch
`ViceHook.log`; an error disables only this mod. Damage uses
`APPLY_DAMAGE_TO_PED` with a `SET_ENTITY_HEALTH` fallback — confirm the native names
in game. Voice + paired-animation clips still need capturing (see NOTES.txt).
