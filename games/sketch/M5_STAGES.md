# SS-M5.2 plan — more stages (for discussion; nothing built yet)
Owner (2026-12-10, after seeing the M5.1 captures): "develop it more, then add more stages". Not publishing yet.
Gemini (web) critiqued this plan: SHIP WITH SCOPE TRIM — its trims are applied below. Codex: please review.

## Stage campaign — data rows, no new geometry tonight
- 9 stages in 3 chapters, shown as pins with stars on the deck's map table. Escaping unlocks the next stage.
  Title **Play** = continue at the first unbeaten stage; the map table can replay any unlocked stage.
- Each row (`m5/stages.gd`, `SketchStages.ROWS`): island variant (Sunbreak Cove / Ram Ridge / Lantern Marsh),
  chest layout (A = today's, B = one chest on the high ledge past the second gap + one behind the ram lane,
  C = spread wide toward the dock flank), goal (bring 1, 2 or 3 treasures), tide seconds, modifiers.
- Modifiers tonight (Gemini Q2, max 3): **fast ram**, **extra bees** (a second swarm), **night tint**.
  Storm wind is cut (would make drawing feel buggy).
- Stars (Gemini Q3, treasures + time): 1 = escaped with the goal; 2 = the goal and ≥ 35 % tide left, or one
  treasure more than the goal; 3 = all three treasures and ≥ 35 % tide left. Best stars kept per stage on the
  airship save (host); new stars pay a small salvage bonus once (+5 per new star) — earned, no shop, exactly-once
  like settlement (keyed by stage + star count).
- Online rooms: the host's map table picks the stage like it picks the island today; guests see the pins.
- Unlocks: islands 2–3 stay earned by upgrades as designed; a stage on a locked island shows "needs <upgrade>".

## Round flow (Gemini Q4)
- The stage goal is shown at the start ("Stage 4 · Bring 2 treasures before the tide") in the HUD objective.
- End-of-raid card: stars earned, best, and buttons **Next stage** (when unlocked) / **Retry** / **Airship**.
- A raid that escapes below the goal counts as escaped (loot is still banked) but does not clear the stage.

## Polish folded in (develop more)
- Contact shadows under deck props and island props (Gemini Q6); Salvage label clear of the railing; balloon framing.
- GitHub Gemini critic: catch read timeouts as "busy" and retry once (it failed on 3 images in #30).

## Tests
- Stage rows are valid (positions on land, goal ≤ 3, tide > 0); stars rule table; unlock order; bonus paid once.
- ENet solo: play stage 1 → escape with the goal → stage 2 unlocked, stars saved and shown on the map table;
  retry and next-stage buttons; a stage below goal does not unlock.
- Web smoke unchanged + one capture of the map table pins and one of a night stage.

## Who
Claude builds (holds the context); Codex reviews the plan and the PR; Gemini judges captures. One PR.
