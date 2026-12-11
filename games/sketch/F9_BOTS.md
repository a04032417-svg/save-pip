# SS-F9 — bots that play (owner issue #29), plan for critique before code

Codex owns F9 in FIX_PLAN, but Codex is at its review limit, so per the owner's rule the work moves to
Claude; Codex reviews when back. Today `m2/bots.gd` is 52 lines: every bot follows the leader and the
first one draws bridges. Bots never carry, never shield, never help with the raft.

## Roles (by bot seat order; the same in solo and in online rooms with empty seats)
1. **Builder** — as today: bridges at each gap ahead of the crew (both banks count). New: once no
   raft lesson is showing, if a crewmate carrying treasure is within 8 m of the dock and no raft
   exists, the Builder draws the raft ring at `RAFT_CENTER` (the same stroke a player would draw).
2. **Guard** — stays one step behind the leader. When the bee swarm is within 6 m of a crewmate (a
   carrier first), it draws a shield ring around that crewmate through the normal host check
   (reach, cooldown). At most one shield per 8 s from bots, so bees stay a threat.
3. **Hauler** — only when the stage needs more treasure than the humans are carrying: walks to the
   nearest free chest no human is within 4 m of (never steals the chest a player is heading for),
   picks it up through `TreasureChest.pickup` (bots have no input), follows the crew's route
   (gaps only over bridges, z → 0 near a gap), and steps onto the raft. It never sails alone: the
   existing departure rules decide.

## Limits that keep the player the hero
- Bots never draw the bridge or raft while that lesson is showing (as `holding_first_gap` today).
- No bots in the practice cove; bots stop when the raid ends (as today).
- A stunned bot drops its chest like a player (existing chest rules).

## Tests (headless, before merge)
- monster_test: the Guard shields a crewmate the bees reach; never twice within 8 s.
- stroke_test or a new bots_test: the Hauler skips a chest a human stands by, picks a free one, crosses
  only on a bridge, boards the raft; the Builder draws the raft only after the raft lesson.
- run_m3 solo role and M2 still pass; one solo raid with stage 2 (goal 2) extracts with the Hauler's help.

Owner: Claude (Codex reviews). Reviewers: Gemini (/gemini) first.

## After Gemini's FIX FIRST on the plan
- **Hauler never freezes**: it heads for the dock on its own route even if the leader stops or splits off;
  with no progress for 6 s it sets the chest down and goes back to following. A fall into a gap uses
  the existing respawn (the chest drops where it fell); the Hauler then plans again.
- **No stealing**: it skips any chest a human is within 4 m of, or is at least 2 m closer to than the bot.
- **Raft race**: the Builder waits 6 s after a carrier reaches the dock before drawing; the host's raft
  check is atomic (`raft_drawn`), so a human's ring at the same moment simply finds the raft there.
- **Danger stays real**: the Guard shields only when bees are within 3.5 m of a crewmate who has no
  shield, at most once per 12 s for all bots together, never around a human who is drawing.
- Extra tests: a Hauler that falls drops the chest and re-plans; the Guard never shields twice in 12 s.
