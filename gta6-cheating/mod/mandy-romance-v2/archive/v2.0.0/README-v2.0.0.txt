Jason Does Not Refuse Mandy v0.4.0
ViceHook Lua mod for GTA VI build 1.0.2.1. Needs ViceHook 0.21.0 or newer
(the Kerosene 0.14.5 zip ships ViceHook 0.28.1).

WHAT IT DOES
Rockstar closed the Mandy route: in Pipework she flirts and Jason always
turns her down. This mod gives Jason the route in free roam instead.
It does not edit the Pipework mission script or your save's story flags.

CONTROLS
F11        Call Mandy. If the real Mandy (cs_mandy) is nearby she is used;
           otherwise she spawns in front of you.
F12        Flirt / talk when close to her. Each talk raises affection
           by 10 (saved in affection.txt in this folder).
           15+ Flirting (she starts following you)
           45+ Close
           75+ Together
ViceMenu > Lua mods > Mandy Says Yes has the same actions plus
"Send her home" and an affection status check.

INSTALL (only with the game closed, back up saves first)
Copy the scripts\jason-not-refuse-mandy folder into the scripts folder
beside ViceMenu.asi / ViceLua.asi in your Vodka mods folder, then start
the game or use ViceMenu > Lua mods > Reload Lua mods.

REMOVE
Delete the scripts\jason-not-refuse-mandy folder. Nothing else is changed.

NOT YET IN v0.4.0
Hug / hold-hands / kiss animations: the exact paired-animation clip names
still need capturing in game. v0.4.0 is the route itself: call her, talk,
affection, she follows you. Animation layer comes next once captured.

UNTESTED IN GAME
Written against the ViceHook Lua API docs and checked for Lua syntax only.
First run: watch ViceHook.log; an error disables only this mod.

NEW IN v0.4.0: LUCIA CATCHES YOU
Flirt with Mandy while Lucia is within about 25 metres and she sees it:
she storms over and confronts Jason. Caught count is saved in caught.txt.
1st time: warning. 2nd: confrontation. 3rd and after: Lucia goes for
Mandy and Mandy fights back, fists only, in their natural brawling styles.
Affection still rises when caught, just half as fast. Jason-only route:
Lucia does not flirt with Mandy. Playing as Lucia, F11/F12 just tell you
to switch to Jason; Lucia is only ever the one who catches him.

NEW IN v0.4.0: DATE, GIFTS, ONGOING STAY-OVER
ViceMenu > Lua mods > Mandy Says Yes:
- Start date / End date: she gets in your car as passenger while following;
  affection +2 per minute together on the date, -2 per minute if you
  abandon her far away.
- Give her a gift: cash / drink / flowers in rotation, +4 to +8 affection,
  10 second cooldown. (No money is deducted yet; the cash gift is flavour
  until the money native is confirmed in game.)
- Stay over at her house (ongoing): needs 45+ affection and being at
  Mandy's house, Peach Palm Dr, Key Lento. NO fade to morning: the scene
  runs ongoing with her lines every 20 seconds, +1 affection each, until
  you end it from the page. Lucia can still catch you during it.
  The paired stay-over animation slot (STAYOVER_ANIM in main.lua) is
  ready but empty until exact clip names are captured in game; until
  then the scene runs with facing/lines/affection, no forced animation.

NEW IN v0.4.0: UNDRESSED FREAK-OUT REACTIONS
Undress mods only change the model, not NPC brains, so normally nobody
reacts. Turn on "Undressed reactions on/off" in the Mandy page while
undressed: nearby NPCs freak out by personality -- flee, cower, stare
and trash-talk, slap/attack you, or call the cops (wanted level raise
attempted). Mandy reacts by affection level, Lucia storms over angry.
Manual toggle for now because the outfit-tag detection native
(VI_IS_PED_WEARING_OUTFIT_TAG) has unconfirmed tag values; once those
are captured in game it can auto-detect instead.
