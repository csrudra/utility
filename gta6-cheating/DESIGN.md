# GTA VI — Cheating: Lucia × Jason × Mandy (design)

> Fan prototype built **from zero**. GTA VI is not released and this is not a mod of the
> actual game — it is a playable model of the requested system, built so the rules can be
> tested and tuned before any real modding is possible. Not affiliated with Rockstar.

## The ask

> Right now we can only have Lucia in a relationship — why not Mandy? We want the ability
> to **attack Lucia as Jason**, **affection with Mandy**, and if **Lucia attacks Mandy**,
> the ability to **defend Mandy**.

## What was decided (reasoned, not asked)

| Decision | Choice | Why |
|---|---|---|
| Scope | Playable simulation first, not a game mod | GTA VI has no released files to mod; a tested engine is the only honest "from zero" deliverable |
| Half everything | VICTORY 6 GB build left untouched in `agent-archive/`; new system in `gta6-cheating/` | "Start from zero" without destroying existing work |
| Relationship model | Two parallel tracks: Lucia (public partner) + Mandy (secret) | Directly answers "why not Mandy" |
| Friendly fire | Attacking Lucia is always allowed (was partner-protected) | The core request |
| Defend Mandy | Three modes: Block / Counter / Talk down | Block = tank for her, Counter = hit Lucia, Talk = risky de-escalation |
| Detection | Suspicion meter + evidence + location risk | Cheating needs a cost, otherwise it is free |
| Endings | 8 endings (loyal, with Mandy, double life, caught, 3× KO, violence) | Every path must resolve |

## Systems

### Meters (0–100)
- **Affection** (Jason→Lucia, Jason→Mandy) — raised by spend time / flirt / compliment / hug & kiss / date / gift / apologize; lowered by argue / attacks / breakup.
- **Trust** — falls hard on attacks and lies; rises on apologies and time together.
- **Suspicion** (Lucia, hidden) — secret Mandy time adds `locationRisk × 0.6` (+4 for dates/kisses); Lucia time subtracts 6; lies subtract 18 unless caught.
- **Jealousy / Rivalry** — Lucia↔Mandy hostility; drives Lucia attacking Mandy.
- **Health** (all three), **Stress** (Jason), **Heat** (police/gang attention from violence), **Money** (dates/gifts cost).

### Suspicion tiers
| Suspicion | Tier | Behaviour |
|---|---|---|
| 0–30 | calm | Lucia trusts you |
| 31–60 | watching | She notices things |
| 61–85 | confronting | Encounters can turn violent (Lucia attacks Mandy) |
| 86–100 | explosive | Breakup / hostile / caught endings |

### Locations (risk = suspicion per secret action)
Safehouse 5 · Motel 2 (best for secrets) · Diner 8 · Beach 10 · Bar 12 · Street 14.
Moving costs time; every action advances morning→afternoon→evening→night→next day.

### Combat
| Weapon | Damage | Heat | Trust hit |
|---|---|---|---|
| Shove | 4–9 | +2 | −15 |
| Punch | 10–20 | +6 | −25 |
| Bat | 20–34 | +12 | −40 |
Victim retaliates 65% of the time (5–16 dmg). Attacking Lucia sets her `hostile`;
Mandy approves if her affection ≥ 50, flinches otherwise.

### Lucia attacks Mandy → Jason defends
- **Block**: Jason takes 6–14, Mandy shielded, Mandy affection +15, Lucia trust −20.
- **Counter**: Lucia takes 10–20, Mandy affection +10, heat +8.
- **Talk down**: 40% + affection/200 chance to calm Lucia (−15 suspicion), else Mandy takes 8–16 more.

### Evidence & lies
Dates/gifts leave receipts. Lying to Lucia: caught chance = 25% + 8% per evidence item.
Caught lie: suspicion +25, trust −20. Confessing: suspicion 100, Lucia angry.

### Encounters
After actions, Lucia can walk in on Jason + Mandy: chance = `risk/200 + suspicion/200`.
If suspicion ≥ 61 she attacks Mandy immediately.

### Endings
`with_mandy` (choose Mandy) · `loyal` (choose Lucia) · `double_life` (both ≥85, suspicion <40)
· `caught` · `lucia_ko` / `mandy_ko` / `jason_ko` · `violence` (both women down).

## Files
- `engine.js` — pure rules (browser + Node, no DOM). All balance lives here.
- `app.js` / `index.html` / `style.css` — UI only.
- `tests/engine.test.js` — 13 Node tests (`node --test tests/engine.test.js`).

## Future (when GTA VI actually ships)
1. Map meters to real game flags (partner / friendly-fire / AI factions).
2. Lucia/Mandy AI: patrol, encounter triggers, confrontation dialogue trees.
3. Mission hooks: jealousy missions, breakup missions, defend-Mandy set pieces.
4. Save format → real save-file patching.
