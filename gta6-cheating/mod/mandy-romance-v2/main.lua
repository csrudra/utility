-- Mandy Romance & Affection -- Jason Edition v2.1.0 (merged)
-- GTA VI, ViceHook 0.34 Lua. PAGEUP interaction menu (arrows/enter/back).
-- Hidden relationship stage, no points UI. Jason-only romance.
-- v2.1.0 ADDED: Attack Lucia as Jason + Defend Mandy (Block/Counter/Talk Down).
-- Balance mirrors ../../engine.js + ../config/cheating.json.

local S = {stage=0, mode="independent", dates=0, caught=0, talks=0, last_event="none", attacks=0, defended=0, fight=0, suspicion=10, money=500, stress=15, partner="lucia", ending="none", zone="Vice City"}
do
  local TEXT_FIELDS = {mode=true, last_event=true, partner=true, ending=true, zone=true}
  local raw = vh.read_file("state.txt") or ""
  for k, v in raw:gmatch("([%w_]+)=([^\n]+)") do
    if TEXT_FIELDS[k] then S[k]=v else S[k]=tonumber(v) or S[k] end
  end
end
local function save()
  vh.write_file("state.txt", string.format(
    "stage=%d\nmode=%s\ndates=%d\ncaught=%d\ntalks=%d\nlast_event=%s\nattacks=%d\ndefended=%d\nfight=%d\nsuspicion=%d\nmoney=%d\nstress=%d\npartner=%s\nending=%s\nzone=%s\n",
    S.stage, S.mode, S.dates, S.caught, S.talks, S.last_event, S.attacks, S.defended, S.fight,
    S.suspicion, S.money, S.stress, S.partner, S.ending, S.zone))
end

local mandy, menu_open, menu_sel = nil, false, 1
local menu_prev_left, menu_prev_right = false, false
local queue, queue_next = {}, 0
local last_auto, last_follow, last_comment = 0, 0, 0
local date_target = nil
local HOUSE = {x=-2207.4, y=-5453.9, z=0.0}

local function me() return vh.native("PLAYER::PLAYER_PED_ID") end
local function coords(e) return vh.native("ENTITY::GET_ENTITY_COORDS", e, true) end
local function alive(e)
  return e and vh.native("ENTITY::DOES_ENTITY_EXIST", e)
     and not vh.native("ENTITY::IS_ENTITY_DEAD", e)
end
local function dist(a,b)
  local dx,dy,dz=a.x-b.x,a.y-b.y,a.z-b.z
  return math.sqrt(dx*dx+dy*dy+dz*dz)
end
local function playing_lucia()
  return vh.model_name(vh.model_key(me()))=="player_story000_00"
end

-- ===== v2.1.0: TRIANGLE SYSTEM (suspicion, zones, partner, endings, HUD) =====
-- Forward declarations: these locals are assigned below, after helpers that
-- reference them (Lua resolves locals at definition time, not call time).
local scene, find_lucia, health_of
local ZONES = {
  {name="Key Lento",     x=-2207.4, y=-5453.9, risk=8},
  {name="Port Gellhorn", x=-6373.0, y=3576.8,  risk=12},
  {name="Vice Beach",    x=-1200.0, y=2300.0,  risk=10},
  {name="Downtown",      x=-679.5,  y=482.7,   risk=12},
}
local ZONE_RISK = {["Key Lento"]=8, ["Port Gellhorn"]=12, ["Vice Beach"]=10, Downtown=12, ViceCity=14}
local function zone_of(c)
  local best, bd = "ViceCity", 1e9
  for _,z in ipairs(ZONES) do
    local d = dist(c, {x=z.x, y=z.y, z=c.z}) -- 2D zone distance; ignore height
    if d < bd then bd=d; best=z.name end
  end
  return bd > 400 and "ViceCity" or best
end
local function mandy_aff() return S.stage * 25 end
local function suspicion_tier(s)
  s = s or S.suspicion
  if s < 30 then return "CALM"
  elseif s < 60 then return "WATCHING"
  elseif s < 86 then return "CONFRONTING"
  else return "EXPLOSIVE" end
end
local function raise_suspicion(n) S.suspicion = math.min(100, math.max(0, S.suspicion + n)); save() end
local function compute_ending()
  if S.ending ~= "none" then return S.ending end
  if health_of(me()) <= 0 then return "jason_ko" end
  if S.partner == "mandy" then
    if S.caught > 0 and S.suspicion >= 100 then return "caught" end
    return "with_mandy"
  end
  -- Still with Lucia, but Mandy is fully won over and Lucia has no clue: double life.
  if S.stage >= 4 and S.suspicion < 40 then return "double_life" end
  return "loyal"
end
local function show_status()
  local aff = mandy_aff()
  local lines = {
    "Partner: " .. S.partner .. "  |  Ending: " .. compute_ending(),
    "Lucia suspicion: " .. S.suspicion .. " (" .. suspicion_tier() .. ")",
    "Mandy affection: " .. aff .. "  (stage " .. S.stage .. "/4)",
    "Attacks on Lucia: " .. S.attacks .. "  |  Defends: " .. S.defended .. "  |  Fight: " .. tostring(S.fight==1),
    "Zone: " .. S.zone .. "  |  Money: $" .. S.money,
  }
  for _,l in ipairs(lines) do vh.notify(l) end
end
local function choose_mandy()
  if playing_lucia() then return vh.notify("You ARE Lucia. Pick yourself?") end
  S.partner = "mandy"; S.last_event = "choose_mandy"; save()
  scene({{"jason","GENERIC_FLIRT","Jason: \"Lucia... it's Mandy now.\""},
         {"mandy","GENERIC_FLIRT","Mandy: \"Finally. But she'll know.\""}})
  vh.notify("You chose Mandy. Lucia still doesn't know — for now.")
end

local function joaat(s)
  local h=0
  s=s:lower()
  for i=1,#s do
    h=(h+s:byte(i)) & 0xFFFFFFFF
    h=(h+(h<<10)) & 0xFFFFFFFF
    h=h ~ (h>>6)
  end
  h=(h+(h<<3)) & 0xFFFFFFFF
  h=h ~ (h>>11)
  h=(h+(h<<15)) & 0xFFFFFFFF
  return h
end
local function say(ped, ...)
  if not alive(ped) then return false end
  for _,h in ipairs({2158325882,3307326144,4234426978,2361541527,3733236833,2401462047}) do
    local ok,played = pcall(vh.native,"AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE",ped,h)
    if ok and played then vh.log("VOICE-PLAYED hash=" .. h); return true end
  end
  return false
end
local function face(a,b)
  vh.native("TASK::TASK_TURN_PED_TO_FACE_ENTITY",a,b,1500,0.0,0.0,0.0)
end
scene = function(lines)
  queue={}
  for _,l in ipairs(lines) do table.insert(queue,l) end
  queue_next=0
end
local function progress(event)
  S.talks=S.talks+1; S.last_event=event
  if S.stage<4 and S.talks>= (S.stage+1)*4 then S.stage=S.stage+1 end
  save()
end

local DIALOGUE = {
  talk={
    {{"mandy","GENERIC_HOWS_IT_GOING","Mandy: \"Rent's due, Jason. Kidding. Mostly.\""},
     {"jason","GENERIC_HI","Jason: \"You love scaring me.\""},
     {"mandy","GENERIC_FLIRT","Mandy: \"Only because you stay.\""}},
    {{"mandy","GENERIC_HOWS_IT_GOING","Mandy: \"How's the empire, tenant?\""},
     {"jason","GENERIC_HI","Jason: \"Still standing.\""},
     {"mandy","GENERIC_FLIRT","Mandy: \"Good. I like my men employed.\""}},
  },
  flirt={
    {{"jason","GENERIC_FLIRT","Jason: \"You look good today, Mandy.\""},
     {"mandy","GENERIC_FLIRT","Mandy: \"Careful. Lucia might hear you mean it.\""}},
    {{"mandy","GENERIC_FLIRT","Mandy: \"Eyes up here, Jason.\""},
     {"jason","GENERIC_FLIRT","Jason: \"No promises.\""}},
  },
  compliment={
    {{"jason","GENERIC_THANKS","Jason: \"You're the best part of Key Lento.\""},
     {"mandy","GENERIC_THANKS","Mandy: \"Flattery gets you everywhere.\""}},
  },
  tease={
    {{"jason","GENERIC_HOWS_IT_GOING","Jason: \"Still charging me rent in kisses?\""},
     {"mandy","GENERIC_INSULT_MED","Mandy: \"You're behind on payments.\""}},
  },
  relationship={
    {{"mandy","GENERIC_HOWS_IT_GOING","Mandy: \"What are we, Jason?\""},
     {"jason","GENERIC_HI","Jason: \"Something Lucia can't know. Yet.\""},
     {"mandy","GENERIC_FLIRT","Mandy: \"Then don't waste it.\""}},
  },
}
local function play_dialogue(kind)
  local pool=DIALOGUE[kind]; if not pool then return end
  math.randomseed(vh.ticks())
  scene(pool[math.random(1,#pool)])
  progress(kind)
end

find_lucia = function()
  local p=me(); local peds=vh.nearby("ped",coords(p),25.0)
  if not peds then return nil end
  for _,ped in ipairs(peds) do
    if ped~=p and ped~=mandy and alive(ped)
       and vh.model_name(vh.model_key(ped))=="player_story000_00" then return ped end
  end
end
local function lucia_check(romantic)
  local lucia=find_lucia(); if not lucia then return false end
  S.caught=S.caught+1; S.last_event="lucia_caught"
  raise_suspicion(20 + (ZONE_RISK[S.zone] or 8)); save()
  vh.native("TASK::TASK_GO_TO_ENTITY",lucia,me(),6000,1.8,2.4)
  face(mandy,lucia)
  if S.caught==1 then
    say(lucia,"GENERIC_INSULT_MED","GENERIC_CURSE_MED")
    scene({{"lucia","GENERIC_INSULT_MED","Lucia: \"Jason. Who is this?\""},
           {"mandy","GENERIC_FLIRT","Mandy: \"His landlord, honey.\""}})
  elseif S.caught==2 then
    scene({{"lucia","GENERIC_INSULT_HIGH","Lucia: \"Again? In front of me?\""},
           {"mandy","GENERIC_INSULT_MED","Mandy: \"He came to me.\""},
           {"jason","GENERIC_HI","Jason: \"Lucia, not here.\""}})
  else
    scene({{"lucia","GENERIC_CURSE_HIGH","Lucia: \"That is IT.\""},
           {"mandy","GENERIC_INSULT_MED","Mandy: \"Come on then!\""}})
    S.fight=1; save()
    pcall(vh.native,"TASK::TASK_COMBAT_PED",lucia,mandy,0,0,0,0)
    pcall(vh.native,"TASK::TASK_COMBAT_PED",mandy,lucia,0,0,0,0)
    vh.notify("Lucia is attacking Mandy! PAGEUP > Defend Mandy.")
  end
  return true
end


-- ===== v2.1.0: ATTACK LUCIA + DEFEND MANDY (merged from prototype engine) =====
local WEAPONS = {
  shove = { min = 4,  max = 9,  trustHit = 15 },
  punch = { min = 10, max = 20, trustHit = 25 },
  bat   = { min = 20, max = 34, trustHit = 40 },
}
health_of = function(e)
  local ok, h = pcall(vh.native, "ENTITY::GET_ENTITY_HEALTH", e)
  if ok and type(h) == "number" then return h end
  return 100
end
local function deal_damage(victim, dmg)
  -- Try native damage first, fall back to direct health set.
  local ok, applied = pcall(vh.native, "ENTITY::APPLY_DAMAGE_TO_PED", victim, dmg, true)
  if not ok or applied == false then
    pcall(vh.native, "ENTITY::SET_ENTITY_HEALTH", victim, math.max(0, health_of(victim) - dmg))
  end
end
local function attack_lucia(weapon)
  if playing_lucia() then return vh.notify("You ARE Lucia. Attack yourself? No.") end
  local lucia = find_lucia()
  if not lucia then return vh.notify("Lucia is not nearby. Get within 25m first.") end
  local W = WEAPONS[weapon] or WEAPONS.punch
  local dmg = math.random(W.min, W.max)
  S.attacks = S.attacks + 1; S.last_event = "attack_lucia"
  raise_suspicion(10); save()
  pcall(vh.native, "TASK::TASK_COMBAT_PED", me(), lucia, 0, 0, 0, 0)
  deal_damage(lucia, dmg)
  vh.notify("Jason hits Lucia (" .. weapon .. ") for " .. dmg .. " damage.")
  vh.log("ATTACK-LUCIA weapon=" .. weapon .. " dmg=" .. dmg)
  -- Lucia retaliates.
  if alive(lucia) and math.random() < 0.65 then
    local r = math.random(5, 16)
    pcall(vh.native, "TASK::TASK_COMBAT_PED", lucia, me(), 0, 0, 0, 0)
    deal_damage(me(), r)
    vh.notify("Lucia fights back for " .. r .. " damage.")
  end
  if health_of(lucia) <= 0 then
    vh.notify("Lucia is down. The triangle ends here.")
    S.last_event = "lucia_ko"; save()
  end
end
local function defend_mandy(mode)
  if S.fight ~= 1 then return vh.notify("Nobody is attacking Mandy right now.") end
  local lucia = find_lucia()
  S.defended = S.defended + 1; S.last_event = "defend_mandy"; save()
  if mode == "block" then
    local dmg = math.random(6, 14)
    deal_damage(me(), dmg)
    pcall(vh.native, "TASK::TASK_GO_TO_ENTITY", me(), mandy, 3000, 1.0, 1.2)
    vh.notify("Jason blocks Lucia's hit for Mandy, taking " .. dmg .. " damage. Mandy will remember this.")
    vh.log("DEFEND-MANDY block dmg=" .. dmg)
  elseif mode == "counter" then
    local dmg = math.random(10, 20)
    if lucia then
      pcall(vh.native, "TASK::TASK_COMBAT_PED", me(), lucia, 0, 0, 0, 0)
      deal_damage(lucia, dmg)
    end
    vh.notify("Jason counter-attacks Lucia for " .. dmg .. " damage to protect Mandy.")
    vh.log("DEFEND-MANDY counter dmg=" .. dmg)
  elseif mode == "talk_down" then
    local chance = 0.4 + S.stage * 0.1
    if math.random() < chance then
      if lucia then pcall(vh.native, "TASK::CLEAR_PED_TASKS", lucia, false, false) end
      S.fight = 0; save()
      scene({{"jason","GENERIC_HI","Jason: \"Lucia. Not like this.\""},
             {"lucia","GENERIC_INSULT_MED","Lucia: \"...Fine. But this is not over.\""}})
      vh.notify("Jason talks Lucia down. She backs off — barely.")
    else
      local dmg = math.random(8, 16)
      deal_damage(mandy, dmg)
      vh.notify("Talking fails. Lucia hits Mandy again for " .. dmg .. " damage.")
    end
    vh.log("DEFEND-MANDY talk_down")
  end
end

local function call_mandy()
  if playing_lucia() then return vh.notify("Lucia does not romance Mandy. Switch to Jason.") end
  if alive(mandy) then
    vh.native("TASK::TASK_GO_TO_ENTITY",mandy,me(),8000,2.0,2.2)
    say(mandy,"GENERIC_HI","GENERIC_FLIRT")
    return vh.notify("Mandy is coming to you.")
  end
  local p=me(); local peds=vh.nearby("ped",coords(p),60.0)
  if peds then for _,ped in ipairs(peds) do
    if ped~=p and alive(ped) and vh.model_name(vh.model_key(ped))=="cs_mandy" then mandy=ped; break end
  end end
  if not alive(mandy) then
    local spot=vh.native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS",p,{x=0.0,y=3.0,z=0.0})
    mandy=vh.spawn_ped(vh.find_model("cs_mandy"),spot)
  end
  if not alive(mandy) then return vh.notify("Mandy could not be called here.") end
  vh.native("ENTITY::SET_ENTITY_AS_MISSION_ENTITY",mandy,true,true)
  vh.native("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS",mandy,true)
  vh.native("PED::SET_PED_KEEP_TASK",mandy,true)
  if vh.entity_owner then pcall(vh.entity_owner,mandy,"mandy-romance") end
  face(mandy,p); say(mandy,"GENERIC_FLIRT","GENERIC_HI")
  vh.notify("Mandy: \"Finally. PAGEUP, Jason.\"")
end

local function affection(kind)
  -- Paired hug/kiss clips are not identified yet; do close synchronized
  -- positioning + voice, and say so in the subtitle. No fake animation.
  local p=me()
  local spot=vh.native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS",p,{x=0.0,y=0.7,z=0.0})
  pcall(vh.native,"TASK::TASK_GO_TO_COORD_ANY_MEANS",mandy,spot,1.2,0,false,0,0.0)
  face(p,mandy); face(mandy,p)
  if lucia_check(true) then return end
  if kind=="hug" then
    scene({{"mandy","GENERIC_FLIRT","Mandy: \"Come here.\""},
           {"jason","GENERIC_THANKS","Jason: \"Yeah. Okay.\""}})
  elseif kind=="kiss" then
    if S.stage<1 then return vh.notify("Mandy: \"Earn it first, tenant.\"") end
    scene({{"mandy","GENERIC_FLIRT","Mandy: \"One kiss. Rent paid.\""}})
  else
    scene({{"mandy","GENERIC_FLIRT","Mandy: \"Hold my hand like you mean it.\""}})
    S.mode="date"; save()
  end
  progress(kind)
end

local DATES={
  {name="Rusty Anchor bar", x=-2207.4, y=-5453.9},
  {name="Nine1Nine club", x=-679.5, y=482.7},
  {name="Mandy's house", x=-2207.4, y=-5453.9},
  {name="Delights, Port Gellhorn", x=-6373.0, y=3576.8},
}
local function ask_date()
  math.randomseed(vh.ticks())
  date_target=DATES[math.random(1,#DATES)]
  S.mode="date"; save()
  scene({{"jason","GENERIC_HI","Jason: \"Date. " .. date_target.name .. ". You in?\""},
         {"mandy","GENERIC_FLIRT","Mandy: \"Drive. I'll judge your music.\""}})
  vh.notify("Date: drive Mandy to " .. date_target.name .. ".")
  progress("date_start")
end

local function options()
  local o={"Talk","Flirt","Compliment","Tease"}
  if S.stage>=1 then table.insert(o,"Hug"); table.insert(o,"Kiss"); table.insert(o,"Hold Hands") end
  table.insert(o,"Ask on a Date")
  table.insert(o,"Spend Time Together")
  table.insert(o,"Invite Into Vehicle")
  table.insert(o,"Discuss Relationship")
  table.insert(o, S.mode=="date" and "Independent Mode" or "Date Mode")
  table.insert(o,"Say Goodbye")
  table.insert(o,"Attack Lucia: Shove")
  table.insert(o,"Attack Lucia: Punch")
  table.insert(o,"Attack Lucia: Bat")
  if S.fight==1 then
    table.insert(o,"Defend Mandy: Block")
    table.insert(o,"Defend Mandy: Counter")
    table.insert(o,"Defend Mandy: Talk Down")
  end
  table.insert(o,"Choose Mandy")
  table.insert(o,"Status & Endings")
  return o
end
local function choose(label)
  menu_open=false
  if not alive(mandy) then return call_mandy() end
  face(me(),mandy); face(mandy,me())
  if label=="Talk" then play_dialogue("talk")
  elseif label=="Flirt" then if not lucia_check(true) then play_dialogue("flirt") end
  elseif label=="Compliment" then play_dialogue("compliment")
  elseif label=="Tease" then play_dialogue("tease")
  elseif label=="Hug" then affection("hug")
  elseif label=="Kiss" then affection("kiss")
  elseif label=="Hold Hands" then affection("hands")
  elseif label=="Ask on a Date" then ask_date()
  elseif label=="Spend Time Together" then S.mode="date"; save(); play_dialogue("talk")
  elseif label=="Invite Into Vehicle" then
    local v=vh.native("PED::GET_VEHICLE_PED_IS_USING",me(),false)
    if v then pcall(vh.native,"TASK::TASK_ENTER_VEHICLE",mandy,v,10000,0,1.8,1)
    else vh.notify("Mandy: \"Get a car first, Jason.\"") end
  elseif label=="Discuss Relationship" then play_dialogue("relationship")
  elseif label=="Date Mode" then S.mode="date"; save(); vh.notify("Mandy stays close.")
  elseif label=="Independent Mode" then S.mode="independent"; save(); vh.notify("Mandy does her own thing nearby.")
  elseif label=="Attack Lucia: Shove" then attack_lucia("shove")
  elseif label=="Attack Lucia: Punch" then attack_lucia("punch")
  elseif label=="Attack Lucia: Bat" then attack_lucia("bat")
  elseif label=="Defend Mandy: Block" then defend_mandy("block")
  elseif label=="Defend Mandy: Counter" then defend_mandy("counter")
  elseif label=="Defend Mandy: Talk Down" then defend_mandy("talk_down")
  elseif label=="Choose Mandy" then choose_mandy()
  elseif label=="Status & Endings" then show_status()
  elseif label=="Say Goodbye" then
    S.mode="independent"; save()
    say(mandy,"GENERIC_BYE","GENERIC_HI")
    vh.native("TASK::CLEAR_PED_TASKS",mandy,false,false)
    vh.native("TASK::TASK_WANDER_STANDARD",mandy,10.0,10)
    vh.notify("Mandy: \"You know where I live.\"")
  end
end

vh.hotkey("PAGEUP", function()
  if playing_lucia() then return vh.notify("Lucia does not romance Mandy. Switch to Jason.") end
  if not alive(mandy) then return call_mandy() end
  if dist(coords(me()),coords(mandy))>6.0 then return call_mandy() end
  menu_open=not menu_open; menu_sel=1
end)

vh.on_frame(function()
  local now=vh.ticks()
  -- menu input + draw
  if menu_open then
    local o=options()
    if vh.block_input then pcall(vh.block_input,"keyboard") end
    if vh.key_pressed and vh.key_pressed("UP") then menu_sel=menu_sel>1 and menu_sel-1 or #o end
    if vh.key_pressed and vh.key_pressed("DOWN") then menu_sel=menu_sel<#o and menu_sel+1 or 1 end
    if vh.key_pressed and (vh.key_pressed("BACK") or vh.key_pressed("ESCAPE")) then menu_open=false end
    if vh.key_pressed and vh.key_pressed("RETURN") then choose(o[menu_sel]) end
    if vh.draw and vh.draw.rect then
      vh.draw.rect(0.74,0.30,0.24,0.045*#o+0.05,0xE6000000)
      vh.draw.text("Mandy",0.755,0.315,0.028,0xFFFFB4C8)
      for i,label in ipairs(o) do
        local c=i==menu_sel and 0xFFFF78AA or 0xFFFFFFFF
        vh.draw.text((i==menu_sel and "> " or "  ")..label,0.755,0.345+i*0.04,0.024,c)
      end
    end
  end
  -- HUD (always on)
  S.zone = zone_of(coords(me()))
  if vh.draw and vh.draw.rect then
    local aff = mandy_aff()
    vh.draw.rect(0.01, 0.01, 0.22, 0.125, 0xCC000000)
    vh.draw.text("LUCIA SUSP " .. S.suspicion .. " " .. suspicion_tier(), 0.02, 0.02, 0.019, 0xFFFF6677)
    vh.draw.text("MANDY AFF " .. aff .. "  STAGE " .. S.stage, 0.02, 0.045, 0.019, 0xFF88CCFF)
    vh.draw.text("HEALTH " .. health_of(me()) .. "  $" .. S.money, 0.02, 0.07, 0.019, 0xFF88FF88)
    vh.draw.text("PARTNER " .. S.partner .. "  " .. S.zone, 0.02, 0.095, 0.019, 0xFFFFFF88)
  end
  -- scene playback
  if #queue>0 and now>=queue_next and alive(mandy) then
    local l=table.remove(queue,1)
    local who=l[1]=="mandy" and mandy or (l[1]=="lucia" and find_lucia() or me())
    if who then say(who,l[2],"GENERIC_HI") end
    vh.notify(l[3]); queue_next=now+2600
  end
  if not alive(mandy) then return end
  -- autonomous Mandy
  if now-last_auto>90000 and dist(coords(me()),coords(mandy))<30.0 then
    last_auto=now; math.randomseed(now)
    local roll=math.random(1,100)
    if roll<=40 then
      vh.native("TASK::TASK_GO_TO_ENTITY",mandy,me(),8000,2.0,1.8)
      say(mandy,"GENERIC_FLIRT","GENERIC_HI")
      vh.notify("Mandy: \"Miss me?\"")
    elseif roll<=70 then
      say(mandy,"GENERIC_FLIRT","GENERIC_HOWS_IT_GOING")
      vh.notify("Mandy: \"Take me out sometime, tenant.\"")
    else
      say(mandy,"GENERIC_INSULT_MED","GENERIC_HOWS_IT_GOING")
      vh.notify("Mandy: \"You're ignoring me, Jason.\"")
    end
  end
  -- companion / vehicle / date arrival
  if now-last_follow<700 then return end
  last_follow=now
  local p=me()
  local v=vh.native("PED::GET_VEHICLE_PED_IS_USING",p,false)
  if v then
    if not vh.native("PED::IS_PED_IN_VEHICLE",mandy,v,false,false,false) then
      pcall(vh.native,"TASK::TASK_ENTER_VEHICLE",mandy,v,10000,0,1.8,1)
    elseif now-last_comment>45000 then
      last_comment=now
      local speed=vh.native("ENTITY::GET_ENTITY_SPEED",v)
      if speed>28.0 then say(mandy,"GENERIC_SHOCKED_MED","GENERIC_CURSE_MED"); vh.notify("Mandy: \"Jason! Slow down!\"")
      else say(mandy,"GENERIC_FLIRT","GENERIC_HOWS_IT_GOING"); vh.notify("Mandy: \"I like riding with you.\"") end
    end
  elseif S.mode=="date" then
    local d=dist(coords(p),coords(mandy))
    if d>3.0 then vh.native("TASK::TASK_GO_TO_ENTITY",mandy,p,4000,2.0,d>12.0 and 3.0 or 1.6)
    elseif d>1.6 then face(mandy,p) end
  end
  if date_target and dist(coords(p),{x=date_target.x,y=date_target.y,z=coords(p).z})<60.0 then
    vh.notify("Date at " .. date_target.name .. ". Mandy: \"Okay, good choice.\"")
    say(mandy,"GENERIC_THANKS","GENERIC_FLIRT")
    S.dates=S.dates+1; S.last_event="date_done"; save()
    date_target=nil; progress("date_done")
  end
end)

local page=vh.page("Mandy Romance & Affection")
page:action("Call / Find Mandy", call_mandy)
page:action("Talk to Mandy", function() if alive(mandy) then play_dialogue("talk") else call_mandy() end end)
page:toggle("Date Mode", S.mode=="date", function(on) S.mode=on and "date" or "independent"; save() end)
page:action("Send Mandy Home", function() choose("Say Goodbye") end)
page:action("Attack Lucia: Shove", function() attack_lucia("shove") end)
page:action("Attack Lucia: Punch", function() attack_lucia("punch") end)
page:action("Attack Lucia: Bat", function() attack_lucia("bat") end)
page:action("Defend Mandy: Block", function() defend_mandy("block") end)
page:action("Defend Mandy: Counter", function() defend_mandy("counter") end)
page:action("Defend Mandy: Talk Down", function() defend_mandy("talk_down") end)
page:action("Combat status", function() vh.notify("Attacks on Lucia: " .. S.attacks .. " | Defends: " .. S.defended .. " | Fight active: " .. tostring(S.fight==1)) end)
page:action("Choose Mandy", choose_mandy)
page:action("Status & Endings", show_status)
page:action("Voice test (debug)", function()
  if not alive(mandy) then return call_mandy() end
  local names={"GENERIC_HI","GENERIC_FLIRT","GENERIC_HOWS_IT_GOING","GENERIC_THANKS","GREET","HELLO"}
  for _,who in ipairs({{"Jason",me()},{"Mandy",mandy}}) do
    local hash=vh.native("AUDIO::GET_AMBIENT_VOICE_NAME_HASH",who[2])
    vh.log("VOICE-PROBE " .. who[1] .. " voice_hash=" .. tostring(hash))
    vh.notify(who[1] .. " voice hash: " .. tostring(hash))
    for _,n in ipairs(names) do
      local ok,played=pcall(vh.native,"AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE",who[2],joaat(n))
      local playing=vh.native("AUDIO::IS_AMBIENT_SPEECH_PLAYING",who[2])
      vh.log("VOICE-PROBE " .. who[1] .. " " .. n .. " ok=" .. tostring(ok)
        .. " returned=" .. tostring(played) .. " is_playing=" .. tostring(playing))
      vh.notify(who[1] .. " " .. n .. " -> " .. tostring(played))
    end
  end
  vh.notify("Voice probe done. Tell ana.")
end)
-- Auto voice capture: log real speech hashes from peds talking nearby.
local capture_done=false
vh.on_frame(function()
  if capture_done then return end
  local peds=vh.nearby("ped",coords(me()),40.0)
  if not peds then return end
  for _,ped in ipairs(peds) do
    if alive(ped) and vh.native("AUDIO::IS_AMBIENT_SPEECH_PLAYING",ped) then
      local h=vh.native("AUDIO::VI_GET_PED_CURRENT_SPEECH_HASH",ped)
      local v=vh.native("AUDIO::GET_AMBIENT_VOICE_NAME_HASH",ped)
      vh.log("SPEECH-CAPTURE model=" .. tostring(vh.model_name(vh.model_key(ped)))
        .. " speech_hash=" .. tostring(h) .. " voice_hash=" .. tostring(v))
    end
  end
end)
-- Lucia interaction capture: speech + proximity log, auto.
local cap_last = 0
vh.on_frame(function()
  local now=vh.ticks()
  if now-cap_last<500 then return end
  cap_last=now
  local lucia=find_lucia()
  if not lucia then return end
  local d=dist(coords(me()),coords(lucia))
  if d>8.0 then return end
  local ls=vh.native("AUDIO::IS_AMBIENT_SPEECH_PLAYING",lucia)
  local js=vh.native("AUDIO::IS_AMBIENT_SPEECH_PLAYING",me())
  vh.log(string.format("LUCIA-CAPTURE dist=%.2f lucia_speaking=%s jason_speaking=%s lucia_speech=%s jason_speech=%s",
    d,tostring(ls),tostring(js),
    tostring(vh.native("AUDIO::VI_GET_PED_CURRENT_SPEECH_HASH",lucia)),
    tostring(vh.native("AUDIO::VI_GET_PED_CURRENT_SPEECH_HASH",me()))))
end)
