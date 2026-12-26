-- GTA VI — Cheating: Lucia x Jason x Mandy (Lua reference implementation).
-- Fan-made. Not affiliated with Rockstar Games.
-- Reference rules only; the installable ViceHook mod is ../mandy-romance-v2/main.lua.
-- Mirrors engine.js balance (see ../config/cheating.json).

local Config = {
  weapons = {
    shove = { min = 4,  max = 9,  heat = 2,  trustHit = 15 },
    punch = { min = 10, max = 20, heat = 6,  trustHit = 25 },
    bat   = { min = 20, max = 34, heat = 12, trustHit = 40 },
  },
  locations = { safehouse = 5, motel = 2, diner = 8, beach = 10, bar = 12, street = 14 },
  retaliationChance = 0.65,
}

local State = {
  lucia = { health = 100, affection = 70, trust = 80, suspicion = 10, status = "partner" },
  mandy = { health = 100, affection = 25, trust = 30, status = "secret" },
  jason = { health = 100 },
  rivalry = 10, heat = 0, evidence = {},
  flags = { attackedLucia = false, defendedMandy = false, luciaAttackedMandy = false },
}

local function clamp(v) return math.max(0, math.min(100, v)) end
local function randInt(a, b) return math.random(a, b) end

-- TODO (when VI hooks ship): resolve ped handles for Lucia / Mandy / Jason
-- local luciaPed = GetPedByName("Lucia")  -- placeholder, real native TBD
-- local mandyPed = GetPedByName("Mandy")  -- placeholder, real native TBD

local function attack(target, weapon)
  local W = Config.weapons[weapon] or Config.weapons.punch
  local victim = State[target]
  local dmg = randInt(W.min, W.max)
  victim.health = clamp(victim.health - dmg)
  State.heat = clamp(State.heat + W.heat)
  if target == "lucia" then
    State.flags.attackedLucia = true
    State.lucia.trust = clamp(State.lucia.trust - W.trustHit)
    State.lucia.affection = clamp(State.lucia.affection - W.trustHit)
    State.lucia.suspicion = clamp(State.lucia.suspicion + 15)
    -- TODO: TASK_COMBAT_PED / APPLY_DAMAGE_TO_PED on luciaPed
    -- TODO: set Lucia AI faction to hostile toward Jason
  end
  -- Retaliation
  if victim.health > 0 and math.random() < Config.retaliationChance then
    local r = randInt(5, 16)
    State.jason.health = clamp(State.jason.health - r)
    -- TODO: APPLY_DAMAGE_TO_PED on playerPed
  end
  -- TODO: show notification "Hit <target> for <dmg>"
end

local function luciaAttacksMandy()
  local dmg = randInt(10, 22)
  State.mandy.health = clamp(State.mandy.health - dmg)
  State.flags.luciaAttackedMandy = true
  State.rivalry = clamp(State.rivalry + 20)
  -- TODO: TASK_COMBAT_PED luciaPed -> mandyPed; open defend prompt
end

local function defendMandy(mode)
  State.flags.defendedMandy = true
  if mode == "block" then
    local dmg = randInt(6, 14)
    State.jason.health = clamp(State.jason.health - dmg)
    State.mandy.affection = clamp(State.mandy.affection + 15)
    State.lucia.trust = clamp(State.lucia.trust - 20)
    -- TODO: TASK_BLOCK / TASK_SHIELD between Lucia and Mandy
  elseif mode == "counter" then
    local dmg = randInt(10, 20)
    State.lucia.health = clamp(State.lucia.health - dmg)
    State.mandy.affection = clamp(State.mandy.affection + 10)
    -- TODO: TASK_COMBAT_PED jasonPed -> luciaPed
  elseif mode == "talk_down" then
    local chance = 0.4 + State.mandy.affection / 200
    if math.random() < chance then
      State.lucia.suspicion = clamp(State.lucia.suspicion - 15)
      -- TODO: TASK_TALK / dialogue tree
    else
      State.mandy.health = clamp(State.mandy.health - randInt(8, 16))
    end
  end
end

local function affectionAction(who, kind)
  local P = State[who]
  local gains = { spend_time = 8, flirt = 6, compliment = 5, hug_kiss = 10, date = 14, gift = 9, apologize = 7, argue = -10 }
  P.affection = clamp(P.affection + (gains[kind] or 0))
  if who == "mandy" then
    local risk = Config.locations[State.location or "safehouse"] or 5
    State.lucia.suspicion = clamp(State.lucia.suspicion + math.floor(risk * 0.6))
    if kind == "gift" or kind == "date" then table.insert(State.evidence, "receipt") end
  else
    State.lucia.suspicion = clamp(State.lucia.suspicion - 6)
  end
  -- TODO: dialogue / animation / HUD update
end

-- Keybinds (placeholder — bind when VI input API ships):
-- F6: attack Lucia (punch) | F7: flirt Mandy | F8: defend Mandy (block)
-- RegisterCommand("cheat_attack_lucia", function() attack("lucia", "punch") end, false)
-- RegisterCommand("cheat_flirt_mandy", function() affectionAction("mandy", "flirt") end, false)
-- RegisterCommand("cheat_defend_mandy", function() defendMandy("block") end, false)

print("[gta6-cheating] reference Lua rules loaded (mod: mandy-romance-v2/main.lua)")
