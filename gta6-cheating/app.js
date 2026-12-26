'use strict';
/* UI layer — all rules live in engine.js */
const E = window.CheatingEngine;
let state = E.newGame();

const $ = (id) => document.getElementById(id);
const el = (tag, text) => { const n = document.createElement(tag); if (text) n.textContent = text; return n; };

function meter(label, value, cls) {
  const m = el('div', ''); m.className = 'meter';
  m.appendChild(el('span', `${label}: ${Math.round(value)}`));
  const bar = el('div', ''); bar.className = 'bar';
  const fill = el('div', ''); fill.className = `fill ${cls}`; fill.style.width = `${value}%`;
  bar.appendChild(fill); m.appendChild(bar);
  return m;
}

function render() {
  const L = state.lucia, M = state.mandy, J = state.jason;
  // HUD
  $('hud').innerHTML = '';
  const chips = [
    `Day ${state.day} · ${state.time}`,
    `📍 ${E.LOCATIONS[state.location].name}`,
    `💰 $${J.money}`,
    `🔥 Heat ${state.heat}`,
    `🧾 Evidence ${state.evidence.length}`,
  ];
  chips.forEach(c => { const s = el('span', c); s.className = 'chip'; $('hud').appendChild(s); });

  // Cards
  $('cards').innerHTML = '';
  const cards = [
    { cls: '', name: 'Lucia', status: L.status, meters: [['Health', L.health, 'health'], ['Affection', L.affection, 'affection'], ['Trust', L.trust, 'trust'], ['Suspicion', L.suspicion, 'suspicion']] },
    { cls: 'mandy', name: 'Mandy', status: M.status, meters: [['Health', M.health, 'health'], ['Affection', M.affection, 'affection'], ['Trust', M.trust, 'trust']] },
    { cls: 'jason', name: 'Jason (you)', status: `stress ${Math.round(J.stress)}`, meters: [['Health', J.health, 'health']] },
  ];
  cards.forEach(c => {
    const card = el('div', ''); card.className = `card ${c.cls}`;
    card.appendChild(el('h3', c.name));
    const st = el('div', c.status); st.className = 'status'; card.appendChild(st);
    c.meters.forEach(([label, v, cls]) => card.appendChild(meter(label, v, cls)));
    $('cards').appendChild(card);
  });
  const tier = E.suspicionTier(L.suspicion);
  const tierEl = el('div', `Lucia suspicion tier: ${tier} · Rivalry Lucia↔Mandy: ${Math.round(state.rivalry)}`);
  tierEl.className = 'status'; $('cards').appendChild(tierEl);

  // Locations
  $('locations').innerHTML = '';
  Object.entries(E.LOCATIONS).forEach(([key, loc]) => {
    const b = el('button', `${loc.name} (risk ${loc.risk})`);
    b.disabled = state.location === key;
    b.onclick = () => { E.moveTo(state, key); afterAction(); };
    $('locations').appendChild(b);
  });

  // Social actions
  const social = [
    ['spend_time', '⏱️ Spend time'], ['flirt', '😏 Flirt'], ['compliment', '💬 Compliment'],
    ['hug_kiss', '🤗 Hug & kiss'], ['date', '🍽️ Date (-$40)'], ['gift', '🎁 Gift (-$25)'], ['apologize', '🙏 Apologize'], ['argue', '😤 Argue'],
  ];
  [['lucia', $('luciaActions')], ['mandy', $('mandyActions')]].forEach(([who, box]) => {
    box.innerHTML = '';
    social.forEach(([kind, label]) => {
      const b = el('button', label);
      b.onclick = () => { E.affectionAction(state, who, kind); afterAction(); };
      box.appendChild(b);
    });
  });

  // Combat
  [['lucia', $('luciaCombat')], ['mandy', $('mandyCombat')]].forEach(([who, box]) => {
    box.innerHTML = '';
    Object.entries(E.WEAPONS).forEach(([key, w]) => {
      const b = el('button', `⚔️ ${w.name} (${w.min}–${w.max} dmg)`);
      b.onclick = () => { E.attack(state, who, key); afterAction(); };
      box.appendChild(b);
    });
  });

  // Defend panel visibility
  $('defendPanel').hidden = !(state.flags.luciaAttackedMandy && state.mandy.health > 0 && !state.flags.defendedMandy);

  // Log
  $('log').innerHTML = '';
  [...state.log].reverse().forEach(entry => {
    const d = el('div', '');
    d.appendChild(el('span', `Day ${entry.day} ${entry.time} — `)).className = 'meta';
    d.appendChild(el('span', entry.msg));
    $('log').appendChild(d);
  });

  // Ending
  if (state.ending) {
    const endings = {
      with_mandy: ['💔 You chose Mandy', 'Lucia is out. Mandy is in. The triangle is over — but Lucia will not forget.'],
      loyal: ['💍 You chose Lucia', 'Mandy is out. Lucia stays. The secret dies with you.'],
      lucia_ko: ['🚑 Lucia is down', 'You knocked out your own partner. There is no coming back from this.'],
      mandy_ko: ['🚑 Mandy is down', 'The secret ended in blood. Lucia wins — at a cost.'],
      jason_ko: ['💀 Jason is down', 'You lost the fight. The triangle decides without you.'],
      violence: ['🩸 Both down', 'Lucia and Mandy both went down. Nobody wins this.'],
      caught: ['📱 Caught', 'Lucia caught you and turned hostile. The double life collapsed.'],
      double_life: ['😎 Double life', 'Both affections maxed, suspicion low. You are living the cheat perfectly — for now.'],
    };
    const [t, txt] = endings[state.ending] || ['Ending', ''];
    $('endingTitle').textContent = t;
    $('endingText').textContent = txt;
    $('endingPanel').hidden = false;
  } else {
    $('endingPanel').hidden = true;
  }
}

function afterAction() {
  // Random encounter after secret time at risky locations
  if (state.mandy.status !== 'broken_up' && state.lucia.status !== 'broken_up') {
    const enc = E.encounterCheck(state);
    if (enc.encounter) alert(enc.attack ? 'Lucia walked in and attacked Mandy! Defend her below.' : 'Lucia walked in and saw you with Mandy!');
  }
  render();
}

// Wire static buttons
$('sleepBtn').onclick = () => { E.sleep(state); render(); };
$('triggerBtn').onclick = () => { const r = E.luciaAttacksMandy(state); alert(r.message); render(); };
document.querySelectorAll('[data-defend]').forEach(b => b.onclick = () => { E.defendMandy(state, b.dataset.defend); render(); });
$('lieBtn').onclick = () => { const r = E.lieToLucia(state); alert(r.message); render(); };
$('confessBtn').onclick = () => { E.confessToLucia(state); render(); };
$('chooseMandyBtn').onclick = () => { E.choosePartner(state, 'mandy'); render(); };
$('chooseLuciaBtn').onclick = () => { E.choosePartner(state, 'lucia'); render(); };
$('saveBtn').onclick = () => { localStorage.setItem('gta6-cheating-save', E.serialize(state)); alert('Saved.'); };
$('loadBtn').onclick = () => { const s = localStorage.getItem('gta6-cheating-save'); if (s) { state = E.deserialize(s); render(); } else alert('No save found.'); };
$('exportBtn').onclick = () => {
  const blob = new Blob([E.serialize(state)], { type: 'application/json' });
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'gta6-cheating-save.json'; a.click();
};
$('resetBtn').onclick = () => { state = E.newGame(); render(); };
$('againBtn').onclick = () => { state = E.newGame(); render(); };

render();
