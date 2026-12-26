# GTA VI — Cheating: Lucia × Jason × Mandy

Cheating made available: Jason can have **affection with Mandy** (not just Lucia),
**attack Lucia as Jason**, and **defend Mandy when Lucia attacks her** — plus the
suspicion, evidence, jealousy, combat and endings systems that make cheating matter.

> Includes a playable browser prototype (`index.html`) and the merged ViceHook Lua mod
> in `mod/mandy-romance-v2/` (v2.1.0). See [DESIGN.md](DESIGN.md) for the full design.

## Play

Open `index.html` in a browser, or serve the folder:

```bash
python3 -m http.server 8000 --directory gta6-cheating
# then open http://localhost:8000
```

## Test

```bash
node --test gta6-cheating/tests/engine.test.js
```

## Quick start (the triangle in 30 seconds)

1. Go to **Motel** (lowest risk) → **Flirt / Date / Hug & kiss** with Mandy. Watch Lucia's suspicion climb.
2. Go to **Safehouse** → **Attack Lucia** (Shove / Punch / Bat). She retaliates; trust collapses.
3. Press **Lucia attacks Mandy (provoke)** → the red panel appears → **Block / Counter / Talk down** to defend Mandy.
4. End it: **Choose Mandy**, **Choose Lucia**, get caught, or knock someone out — 8 endings.

## Mod package

`mod/` contains the merged ViceHook Lua mod (`mandy-romance-v2/`, v2.1.0) plus the
reference Lua/Python balance scripts and shared config. Install steps are in
[mod/INSTALL.md](mod/INSTALL.md) and [mod/mandy-romance-v2/README.md](mod/mandy-romance-v2/README.md).

### Your Mandy mod, merged (v2.1.0)

`mandy-romance-v2/` is **your supplied `mandy-romance-v2-0802.zip`** (ana for Mla, v2.0.0)
extended with the full triangle: **Attack Lucia as Jason**, **Defend Mandy**
(Block / Counter / Talk down), Lucia suspicion tiers, zone risk, Choose Mandy,
Status & Endings, and an always-on HUD. The original v2.0.0 is kept under
`mod/mandy-romance-v2/archive/v2.0.0/`.

## Files

| File | What |
|---|---|
| `engine.js` | All game rules (pure JS, testable in Node) |
| `app.js` + `index.html` + `style.css` | Browser UI |
| `DESIGN.md` | Full design: meters, suspicion tiers, combat, endings |
| `tests/engine.test.js` | 13 automated tests |
| `mod/` | ViceHook mod package: `mandy-romance-v2/` (v2.1.0), `mod.json`, reference scripts, `config/cheating.json` |
