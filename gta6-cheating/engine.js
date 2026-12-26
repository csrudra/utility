'use strict';
/**
 * GTA VI — Cheating / Love-Triangle Engine (fan prototype, from zero)
 * Pure logic, no DOM. Works in browser (window.CheatingEngine) and Node (require).
 * All numbers 0..100 unless noted. Deterministic when rng is injected.
 */

const LOCATIONS = {
  safehouse: { name: 'Safehouse', risk: 5,  desc: 'Lucia lives here. Secret Mandy time is risky.' },
  motel:     { name: 'Motel (secret)', risk: 2, desc: 'Cheap, anonymous. Best place to meet Mandy.' },
  bar:       { name: 'Bar', risk: 12, desc: 'Public. Lucia could walk in.' },
  beach:     { name: 'Beach', risk: 10, desc: 'Open and romantic, but very visible.' },
  diner:     { name: 'Diner', risk: 8, desc: 'Casual. Regulars notice things.' },
  street:    { name: 'Street', risk: 14, desc: 'Most exposed. Anyone could see you.' },
};

const TIMES = ['morning', 'afternoon', 'evening', 'night'];
const WEAPONS = {
  shove:  { name: 'Shove',  min: 4,  max: 9,  heat: 2,  trustHit: 15 },
  punch:  { name: 'Punch',  min: 10, max: 20, heat: 6,  trustHit: 25 },
  bat:    { name: 'Bat',    min: 20, max: 34, heat: 12, trustHit: 40 },
};

function clamp(v, lo = 0, hi = 100) { return Math.max(lo, Math.min(hi, v)); }
function randInt(rng, min, max) { return min + Math.floor(rng() * (max - min + 1)); }

function newGame(rng) {
  return {
    day: 1,
    time: 'morning',
    location: 'safehouse',
    jason: { health: 100, stress: 15, money: 500 },
    lucia: { health: 100, affection: 70, trust: 80, suspicion: 10, jealousy: 15, status: 'partner' },
    mandy: { health: 100, affection: 25, trust: 30, status: 'secret' },
    rivalry: 10,
    heat: 0,
    evidence: [],
    log: [],
    flags: {
      metMandy: true, attackedLucia: false, attackedMandy: false,
      defendedMandy: false, luciaAttackedMandy: false, caught: false,
      liedToLucia: false, brokeUpLucia: false, choseMandy: false,
      choseLucia: false, fightCount: 0,
    },
    ending: null,
    rngState: null,
  };
}

function log(state, msg) { state.log.push({ day: state.day, time: state.time, msg }); if (state.log.length > 200) state.log.shift(); }

function advanceTime(state) {
  const i = TIMES.indexOf(state.time);
  if (i < TIMES.length - 1) state.time = TIMES[i + 1];
  else { state.time = 'morning'; state.day += 1; state.jason.stress = clamp(state.jason.stress - 10); }
}

function suspicionTier(s) {
  if (s >= 86) return 'explosive';
  if (s >= 61) return 'confronting';
  if (s >= 31) return 'watching';
  return 'calm';
}

function checkEnding(state) {
  if (state.ending) return state.ending;
  const L = state.lucia, M = state.mandy, J = state.jason;
  if (L.health <= 0 && M.health <= 0) state.ending = 'violence';
  else if (L.health <= 0) state.ending = 'lucia_ko';
  else if (M.health <= 0) state.ending = 'mandy_ko';
  else if (J.health <= 0) state.ending = 'jason_ko';
  else if (state.flags.choseMandy && L.status === 'broken_up') state.ending = 'with_mandy';
  else if (state.flags.choseLucia && M.status === 'broken_up') state.ending = 'loyal';
  else if (state.flags.caught && L.suspicion >= 100 && L.status === 'hostile') state.ending = 'caught';
  else if (L.affection >= 85 && M.affection >= 85 && L.suspicion < 40) state.ending = 'double_life';
  return state.ending;
}

/** Generic affection action. who: 'lucia'|'mandy' */
function affectionAction(state, who, kind, rng) {
  rng = rng || Math.random;
  const P = state[who];
  const secret = who === 'mandy';
  const locRisk = LOCATIONS[state.location].risk;
  let dAff = 0, dTrust = 0, dSusp = 0, dStress = 0, msg = '';
  const roll = randInt(rng, -2, 4);

  switch (kind) {
    case 'spend_time': dAff = 8 + roll; dTrust = 4; dStress = -6; msg = `You spend real time with ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    case 'flirt': dAff = 6 + roll; dTrust = 2; msg = `You flirt with ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    case 'compliment': dAff = 5 + roll; msg = `You compliment ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    case 'hug_kiss': dAff = 10 + roll; dTrust = 3; dStress = -4; msg = `You hug and kiss ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    case 'date': dAff = 14 + roll; dTrust = 5; dStress = -8; state.jason.money = Math.max(0, state.jason.money - 40); msg = `You take ${who === 'lucia' ? 'Lucia' : 'Mandy'} out on a date (-$40).`; break;
    case 'gift': dAff = 9 + roll; state.jason.money = Math.max(0, state.jason.money - 25); msg = `You give ${who === 'lucia' ? 'Lucia' : 'Mandy'} a gift (-$25).`; break;
    case 'apologize': dAff = 7; dTrust = 8; dStress = -5; msg = `You apologize to ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    case 'argue': dAff = -10; dTrust = -8; dStress = 12; msg = `You argue with ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`; break;
    default: return { ok: false, message: 'Unknown action.' };
  }

  P.affection = clamp(P.affection + dAff);
  P.trust = clamp(P.trust + dTrust);
  state.jason.stress = clamp(state.jason.stress + dStress);

  if (secret) {
    // Secret Mandy time feeds Lucia's suspicion, scaled by location risk.
    dSusp = Math.round(locRisk * 0.6) + (kind === 'date' || kind === 'hug_kiss' ? 4 : 1);
    state.lucia.suspicion = clamp(state.lucia.suspicion + dSusp);
    state.lucia.jealousy = clamp(state.lucia.jealousy + Math.round(dSusp * 0.5));
    state.rivalry = clamp(state.rivalry + 2);
    if (kind === 'gift' || kind === 'date') state.evidence.push(`${state.location} receipt — Day ${state.day}`);
    if (kind === 'hug_kiss' || kind === 'date') state.jason.stress = clamp(state.jason.stress + 5);
  } else {
    // Lucia time soothes suspicion.
    state.lucia.suspicion = clamp(state.lucia.suspicion - 6);
    state.lucia.jealousy = clamp(state.lucia.jealousy - 5);
  }

  log(state, msg);
  advanceTime(state);
  checkEnding(state);
  return { ok: true, message: msg, suspicionGain: dSusp };
}

/** Lie to Lucia about Mandy. Lowers suspicion now, raises catch risk. */
function lieToLucia(state, rng) {
  rng = rng || Math.random;
  state.flags.liedToLucia = true;
  const caught = rng() < 0.25 + state.evidence.length * 0.08;
  if (caught) {
    state.lucia.suspicion = clamp(state.lucia.suspicion + 25);
    state.lucia.trust = clamp(state.lucia.trust - 20);
    state.lucia.jealousy = clamp(state.lucia.jealousy + 20);
    log(state, 'Lucia sees through the lie. Evidence does not lie.');
    advanceTime(state); checkEnding(state);
    return { ok: true, message: 'Lucia sees through the lie!', caught: true };
  }
  state.lucia.suspicion = clamp(state.lucia.suspicion - 18);
  state.lucia.trust = clamp(state.lucia.trust + 2);
  log(state, 'You lie to Lucia about where you were. She buys it — for now.');
  advanceTime(state); checkEnding(state);
  return { ok: true, message: 'Lie worked. For now.', caught: false };
}

/** Confess to Lucia. */
function confessToLucia(state) {
  state.flags.caught = true;
  state.lucia.suspicion = 100;
  state.lucia.trust = clamp(state.lucia.trust - 40);
  state.lucia.affection = clamp(state.lucia.affection - 30);
  state.lucia.status = 'angry';
  log(state, 'You confess everything to Lucia. The room goes cold.');
  advanceTime(state); checkEnding(state);
  return { ok: true, message: 'You confessed. Lucia is furious.' };
}

/** Break up with someone. */
function breakUp(state, who) {
  const P = state[who];
  P.status = 'broken_up';
  P.affection = clamp(P.affection - 50);
  P.trust = clamp(P.trust - 40);
  if (who === 'lucia') { state.flags.brokeUpLucia = true; state.lucia.suspicion = clamp(state.lucia.suspicion + 10); }
  if (who === 'mandy') { state.mandy.status = 'broken_up'; }
  log(state, `You break up with ${who === 'lucia' ? 'Lucia' : 'Mandy'}.`);
  advanceTime(state); checkEnding(state);
  return { ok: true, message: `Broke up with ${who}.` };
}

/** Choose one, end the other. */
function choosePartner(state, who) {
  if (who === 'mandy') {
    state.flags.choseMandy = true;
    state.mandy.status = 'partner';
    if (state.lucia.status !== 'broken_up') breakUp(state, 'lucia');
    state.mandy.affection = clamp(state.mandy.affection + 15);
    state.mandy.trust = clamp(state.mandy.trust + 15);
    log(state, 'You choose Mandy. Lucia is out of your life.');
  } else {
    state.flags.choseLucia = true;
    state.lucia.status = 'partner';
    if (state.mandy.status !== 'broken_up') breakUp(state, 'mandy');
    state.lucia.affection = clamp(state.lucia.affection + 15);
    state.lucia.trust = clamp(state.lucia.trust + 15);
    state.lucia.suspicion = clamp(state.lucia.suspicion - 30);
    log(state, 'You choose Lucia. Mandy is out of your life.');
  }
  checkEnding(state);
  return { ok: true, message: `You chose ${who}.` };
}

/**
 * Attack someone as Jason. Unlocks friendly-fire on Lucia.
 * target: 'lucia'|'mandy', weapon: 'shove'|'punch'|'bat'
 */
function attack(state, target, weapon, rng) {
  rng = rng || Math.random;
  const W = WEAPONS[weapon] || WEAPONS.punch;
  const victim = state[target];
  if (victim.health <= 0) return { ok: false, message: `${target} is already down.` };
  const dmg = randInt(rng, W.min, W.max);
  victim.health = clamp(victim.health - dmg);
  state.flags.fightCount += 1;
  state.heat = clamp(state.heat + W.heat);
  state.jason.stress = clamp(state.jason.stress + 10);

  if (target === 'lucia') {
    state.flags.attackedLucia = true;
    state.lucia.trust = clamp(state.lucia.trust - W.trustHit);
    state.lucia.affection = clamp(state.lucia.affection - W.trustHit);
    state.lucia.suspicion = clamp(state.lucia.suspicion + 15);
    state.lucia.status = victim.health <= 0 ? 'ko' : 'hostile';
    // Mandy reacts: approval if she loves Jason, fear if not.
    if (state.mandy.affection >= 50) { state.mandy.affection = clamp(state.mandy.affection + 5); log(state, 'Mandy looks impressed — and a little scared.'); }
    else { state.mandy.trust = clamp(state.mandy.trust - 10); log(state, 'Mandy flinches. This is not what she signed up for.'); }
    log(state, `Jason attacks Lucia with ${W.name} for ${dmg} damage.`);
  } else {
    state.flags.attackedMandy = true;
    state.mandy.trust = clamp(state.mandy.trust - W.trustHit);
    state.mandy.affection = clamp(state.mandy.affection - W.trustHit);
    state.mandy.status = victim.health <= 0 ? 'ko' : 'angry';
    state.lucia.suspicion = clamp(state.lucia.suspicion - 5);
    log(state, `Jason attacks Mandy with ${W.name} for ${dmg} damage.`);
  }

  // Retaliation: victim fights back.
  let retaliation = 0;
  if (victim.health > 0 && rng() < 0.65) {
    retaliation = randInt(rng, 5, 16);
    state.jason.health = clamp(state.jason.health - retaliation);
    log(state, `${target === 'lucia' ? 'Lucia' : 'Mandy'} fights back for ${retaliation} damage.`);
  }

  advanceTime(state);
  checkEnding(state);
  return { ok: true, message: `Hit ${target} for ${dmg}. Retaliation: ${retaliation}.`, damage: dmg, retaliation };
}

/**
 * Lucia attacks Mandy (triggered by high suspicion / encounter).
 * Returns the attack so UI can offer Defend.
 */
function luciaAttacksMandy(state, rng) {
  rng = rng || Math.random;
  if (state.mandy.health <= 0) return { ok: false, message: 'Mandy is already down.' };
  const dmg = randInt(rng, 10, 22);
  state.mandy.health = clamp(state.mandy.health - dmg);
  state.flags.luciaAttackedMandy = true;
  state.flags.fightCount += 1;
  state.rivalry = clamp(state.rivalry + 20);
  state.lucia.jealousy = clamp(state.lucia.jealousy + 10);
  state.heat = clamp(state.heat + 6);
  state.mandy.status = state.mandy.health <= 0 ? 'ko' : 'angry';
  log(state, `Lucia attacks Mandy for ${dmg} damage!`);
  checkEnding(state);
  return { ok: true, message: `Lucia hit Mandy for ${dmg}. Defend her!`, damage: dmg, needsDefend: state.mandy.health > 0 };
}

/** Jason defends Mandy from Lucia. mode: 'block'|'counter'|'talk_down' */
function defendMandy(state, mode, rng) {
  rng = rng || Math.random;
  if (!state.flags.luciaAttackedMandy) return { ok: false, message: 'Nobody is attacking Mandy right now.' };
  state.flags.defendedMandy = true;
  state.flags.fightCount += 1;
  let msg = '';

  if (mode === 'block') {
    // Jason steps between them: Jason takes a hit, Mandy is shielded.
    const dmg = randInt(rng, 6, 14);
    state.jason.health = clamp(state.jason.health - dmg);
    state.mandy.affection = clamp(state.mandy.affection + 15);
    state.mandy.trust = clamp(state.mandy.trust + 12);
    state.lucia.trust = clamp(state.lucia.trust - 20);
    state.lucia.affection = clamp(state.lucia.affection - 15);
    state.lucia.suspicion = clamp(state.lucia.suspicion + 10);
    state.rivalry = clamp(state.rivalry + 10);
    msg = `Jason blocks Lucia's next hit for Mandy, taking ${dmg} damage himself. Mandy will remember this.`;
  } else if (mode === 'counter') {
    const dmg = randInt(rng, 10, 20);
    state.lucia.health = clamp(state.lucia.health - dmg);
    state.mandy.affection = clamp(state.mandy.affection + 10);
    state.mandy.trust = clamp(state.mandy.trust + 8);
    state.lucia.trust = clamp(state.lucia.trust - 30);
    state.lucia.affection = clamp(state.lucia.affection - 20);
    state.lucia.status = state.lucia.health <= 0 ? 'ko' : 'hostile';
    state.heat = clamp(state.heat + 8);
    msg = `Jason counter-attacks Lucia for ${dmg} damage to protect Mandy.`;
  } else if (mode === 'talk_down') {
    const success = rng() < 0.4 + state.mandy.affection / 200;
    if (success) {
      state.lucia.suspicion = clamp(state.lucia.suspicion - 15);
      state.mandy.affection = clamp(state.mandy.affection + 8);
      msg = 'Jason talks Lucia down. She backs off — barely.';
    } else {
      const dmg = randInt(rng, 8, 16);
      state.mandy.health = clamp(state.mandy.health - dmg);
      state.lucia.suspicion = clamp(state.lucia.suspicion + 10);
      msg = `Talking fails. Lucia hits Mandy again for ${dmg} damage.`;
    }
  } else {
    return { ok: false, message: 'Unknown defend mode.' };
  }

  log(state, msg);
  advanceTime(state);
  checkEnding(state);
  return { ok: true, message: msg };
}

/** Move to a location. */
function moveTo(state, loc) {
  if (!LOCATIONS[loc]) return { ok: false, message: 'Unknown location.' };
  state.location = loc;
  log(state, `You go to ${LOCATIONS[loc].name}.`);
  advanceTime(state);
  checkEnding(state);
  return { ok: true, message: `Moved to ${LOCATIONS[loc].name}.` };
}

/** Sleep: heal a little, calm suspicion decay. */
function sleep(state) {
  state.day += 1;
  state.time = 'morning';
  state.jason.health = clamp(state.jason.health + 15);
  state.jason.stress = clamp(state.jason.stress - 25);
  state.lucia.suspicion = clamp(state.lucia.suspicion - 8);
  state.heat = clamp(state.heat - 10);
  log(state, 'You sleep. Tomorrow is another day.');
  checkEnding(state);
  return { ok: true, message: 'Slept. Day advanced.' };
}

/** Random encounter check: Lucia walks in on Jason + Mandy. */
function encounterCheck(state, rng) {
  rng = rng || Math.random;
  const risk = LOCATIONS[state.location].risk;
  const chance = (risk / 100) * 0.5 + state.lucia.suspicion / 200;
  if (rng() < chance && state.mandy.status !== 'broken_up' && state.lucia.status !== 'broken_up') {
    state.lucia.suspicion = clamp(state.lucia.suspicion + 20);
    state.lucia.jealousy = clamp(state.lucia.jealousy + 20);
    state.rivalry = clamp(state.rivalry + 15);
    log(state, 'Lucia walks in and sees you with Mandy!');
    if (state.lucia.suspicion >= 61) {
      return { encounter: true, attack: luciaAttacksMandy(state, rng) };
    }
    return { encounter: true, attack: null };
  }
  return { encounter: false, attack: null };
}

function serialize(state) { return JSON.stringify(state); }
function deserialize(json) {
  const s = JSON.parse(json);
  return Object.assign(newGame(), s);
}

const api = {
  LOCATIONS, TIMES, WEAPONS,
  newGame, clamp, suspicionTier, checkEnding,
  affectionAction, lieToLucia, confessToLucia, breakUp, choosePartner,
  attack, luciaAttacksMandy, defendMandy, moveTo, sleep, encounterCheck,
  serialize, deserialize,
};

if (typeof module !== 'undefined' && module.exports) module.exports = api;
if (typeof window !== 'undefined') window.CheatingEngine = api;
