"""GTA VI — Cheating: Lucia x Jason x Mandy (Python reference implementation).

Fan-made. Not affiliated with Rockstar Games.
Reference rules only; the installable ViceHook mod is ../mandy-romance-v2/main.lua.
Mirrors engine.js balance (see ../config/cheating.json).
"""

import json
import random
from pathlib import Path

CONFIG_PATH = Path(__file__).resolve().parent.parent / "config" / "cheating.json"


def load_config():
    with open(CONFIG_PATH) as f:
        return json.load(f)


class CheatingMod:
    """Pure state + rules. No game natives here — wire natives in the hook layer."""

    def __init__(self, config=None):
        self.cfg = config or load_config()
        c = self.cfg["characters"]
        self.lucia = dict(c["lucia"])
        self.mandy = dict(c["mandy"])
        self.jason = dict(c["jason"])
        self.rivalry = c["rivalry"]
        self.heat = c["heat"]
        self.evidence = []
        self.flags = {"attackedLucia": False, "defendedMandy": False, "luciaAttackedMandy": False}

    @staticmethod
    def _clamp(v):
        return max(0, min(100, v))

    def attack(self, target, weapon):
        """Jason attacks Lucia (or Mandy). Returns (damage, retaliation)."""
        w = self.cfg["weapons"][weapon]
        victim = self.lucia if target == "lucia" else self.mandy
        dmg = random.randint(w["min"], w["max"])
        victim["health"] = self._clamp(victim["health"] - dmg)
        self.heat = self._clamp(self.heat + w["heat"])
        if target == "lucia":
            self.flags["attackedLucia"] = True
            self.lucia["trust"] = self._clamp(self.lucia["trust"] - w["trustHit"])
            self.lucia["affection"] = self._clamp(self.lucia["affection"] - w["trustHit"])
            self.lucia["suspicion"] = self._clamp(self.lucia["suspicion"] + 15)
            # TODO: TASK_COMBAT_PED(player, lucia_ped); set faction hostile
        retaliation = 0
        if victim["health"] > 0 and random.random() < self.cfg["retaliation"]["chance"]:
            lo, hi = self.cfg["retaliation"]["damage"]
            retaliation = random.randint(lo, hi)
            self.jason["health"] = self._clamp(self.jason["health"] - retaliation)
        return dmg, retaliation

    def lucia_attacks_mandy(self):
        dmg = random.randint(10, 22)
        self.mandy["health"] = self._clamp(self.mandy["health"] - dmg)
        self.flags["luciaAttackedMandy"] = True
        self.rivalry = self._clamp(self.rivalry + 20)
        # TODO: TASK_COMBAT_PED(lucia_ped, mandy_ped); open defend prompt
        return dmg

    def defend_mandy(self, mode):
        self.flags["defendedMandy"] = True
        d = self.cfg["defend"]
        if mode == "block":
            lo, hi = d["block"]["jasonDamage"]
            self.jason["health"] = self._clamp(self.jason["health"] - random.randint(lo, hi))
            self.mandy["affection"] = self._clamp(self.mandy["affection"] + d["block"]["mandyAffection"])
            self.lucia["trust"] = self._clamp(self.lucia["trust"] - d["block"]["luciaTrustHit"])
            # TODO: TASK_BLOCK / shield between Lucia and Mandy
        elif mode == "counter":
            lo, hi = d["counter"]["luciaDamage"]
            self.lucia["health"] = self._clamp(self.lucia["health"] - random.randint(lo, hi))
            self.mandy["affection"] = self._clamp(self.mandy["affection"] + d["counter"]["mandyAffection"])
            self.heat = self._clamp(self.heat + d["counter"]["heat"])
            # TODO: TASK_COMBAT_PED(player, lucia_ped)
        elif mode == "talk_down":
            chance = d["talk_down"]["baseChance"] + self.mandy["affection"] / d["talk_down"]["affectionScale"]
            if random.random() < chance:
                self.lucia["suspicion"] = self._clamp(self.lucia["suspicion"] - 15)
            else:
                lo, hi = d["talk_down"]["failDamage"]
                self.mandy["health"] = self._clamp(self.mandy["health"] - random.randint(lo, hi))
            # TODO: dialogue tree
        else:
            raise ValueError(f"unknown defend mode: {mode}")

    def affection_action(self, who, kind, location="safehouse"):
        gains = {"spend_time": 8, "flirt": 6, "compliment": 5, "hug_kiss": 10,
                 "date": 14, "gift": 9, "apologize": 7, "argue": -10}
        person = self.lucia if who == "lucia" else self.mandy
        person["affection"] = self._clamp(person["affection"] + gains.get(kind, 0))
        if who == "mandy":
            risk = self.cfg["locations"][location]["risk"]
            self.lucia["suspicion"] = self._clamp(self.lucia["suspicion"] + int(risk * 0.6))
            if kind in ("gift", "date"):
                self.evidence.append("receipt")
        else:
            self.lucia["suspicion"] = self._clamp(self.lucia["suspicion"] - 6)
        # TODO: dialogue / animation / HUD update


if __name__ == "__main__":
    mod = CheatingMod()
    print("[gta6-cheating] reference Python rules loaded (mod: mandy-romance-v2/main.lua)")
    print(f"Lucia suspicion: {mod.lucia['suspicion']}, Mandy affection: {mod.mandy['affection']}")
