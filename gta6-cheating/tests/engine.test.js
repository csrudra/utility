'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const E = require('../engine.js');

// Deterministic RNG: always 0.5
const rng = () => 0.5;

test('new game starts with Lucia as partner and Mandy as secret', () => {
  const s = E.newGame();
  assert.equal(s.lucia.status, 'partner');
  assert.equal(s.mandy.status, 'secret');
  assert.equal(s.lucia.affection, 70);
  assert.equal(s.mandy.affection, 25);
  assert.equal(s.lucia.suspicion, 10);
});

test('affection with Mandy rises and feeds Lucia suspicion', () => {
  const s = E.newGame();
  const before = s.lucia.suspicion;
  const r = E.affectionAction(s, 'mandy', 'flirt', rng);
  assert.equal(r.ok, true);
  assert.ok(s.mandy.affection > 25, 'Mandy affection should rise');
  assert.ok(s.lucia.suspicion > before, 'secret Mandy time should raise suspicion');
});

test('time with Lucia lowers suspicion and raises affection', () => {
  const s = E.newGame();
  s.lucia.suspicion = 60;
  E.affectionAction(s, 'lucia', 'spend_time', rng);
  assert.ok(s.lucia.suspicion < 60);
  assert.ok(s.lucia.affection > 70);
});

test('Jason can attack Lucia: health drops, trust collapses, flag set', () => {
  const s = E.newGame();
  const r = E.attack(s, 'lucia', 'punch', rng);
  assert.equal(r.ok, true);
  assert.ok(r.damage > 0);
  assert.ok(s.lucia.health < 100);
  assert.ok(s.lucia.trust < 80);
  assert.equal(s.flags.attackedLucia, true);
  assert.ok(s.heat > 0);
});

test('Lucia attacks Mandy, then Jason defends Mandy (block)', () => {
  const s = E.newGame();
  s.mandy.affection = 60;
  const atk = E.luciaAttacksMandy(s, rng);
  assert.equal(atk.ok, true);
  assert.ok(atk.damage > 0);
  assert.ok(s.mandy.health < 100);
  assert.equal(s.flags.luciaAttackedMandy, true);
  const mandyHealthAfterAttack = s.mandy.health;
  const jasonHealthBefore = s.jason.health;
  const r = E.defendMandy(s, 'block', rng);
  assert.equal(r.ok, true);
  assert.equal(s.flags.defendedMandy, true);
  assert.ok(s.mandy.affection > 60, 'defending should raise Mandy affection');
  assert.ok(s.jason.health < jasonHealthBefore, 'blocking costs Jason health');
  assert.equal(s.mandy.health, mandyHealthAfterAttack, 'block shields Mandy from extra damage');
});

test('defend Mandy with counter damages Lucia', () => {
  const s = E.newGame();
  E.luciaAttacksMandy(s, rng);
  const luciaBefore = s.lucia.health;
  E.defendMandy(s, 'counter', rng);
  assert.ok(s.lucia.health < luciaBefore);
  assert.ok(s.lucia.trust < 80);
});

test('suspicion tiers escalate correctly', () => {
  assert.equal(E.suspicionTier(10), 'calm');
  assert.equal(E.suspicionTier(50), 'watching');
  assert.equal(E.suspicionTier(70), 'confronting');
  assert.equal(E.suspicionTier(95), 'explosive');
});

test('lie to Lucia can be caught when evidence exists', () => {
  const s = E.newGame();
  s.evidence = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'];
  const r = E.lieToLucia(s, () => 0.1); // low roll + lots of evidence = caught
  assert.equal(r.ok, true);
  assert.equal(r.caught, true);
  assert.ok(s.lucia.suspicion > 10);
});

test('choosing Mandy ends with with_mandy', () => {
  const s = E.newGame();
  E.choosePartner(s, 'mandy');
  assert.equal(s.ending, 'with_mandy');
  assert.equal(s.lucia.status, 'broken_up');
  assert.equal(s.mandy.status, 'partner');
});

test('choosing Lucia ends with loyal', () => {
  const s = E.newGame();
  E.choosePartner(s, 'lucia');
  assert.equal(s.ending, 'loyal');
  assert.equal(s.mandy.status, 'broken_up');
});

test('KO endings trigger when health hits zero', () => {
  const s = E.newGame();
  s.lucia.health = 1;
  E.attack(s, 'lucia', 'bat', rng);
  assert.ok(s.lucia.health <= 0);
  assert.equal(s.ending, 'lucia_ko');
});

test('serialize/deserialize round-trips', () => {
  const s = E.newGame();
  E.affectionAction(s, 'mandy', 'date', rng);
  const s2 = E.deserialize(E.serialize(s));
  assert.equal(s2.mandy.affection, s.mandy.affection);
  assert.equal(s2.day, s.day);
});

test('move and sleep advance time', () => {
  const s = E.newGame();
  E.moveTo(s, 'motel');
  assert.equal(s.location, 'motel');
  const dayBefore = s.day;
  E.sleep(s);
  assert.equal(s.day, dayBefore + 1);
  assert.equal(s.time, 'morning');
});
