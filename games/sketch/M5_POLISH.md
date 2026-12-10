# SS-M5.1 polish plan — before the web build is published (for discussion; nothing built yet)
Owner's choice (2026-12-10): all four first-session items + "appearance, characters, quality, motion and controls".
Publishing: the owner decides after he sees the improved build. Deadline: today.
Please challenge every line; open questions are marked **Q**.

## 1. Title screen + choosing where to go (owner: discuss deeply)
- Title over the live airship deck: game name, one-line goal ("Grab treasure, draw your way past monsters,
  sail home before the tide"), big **Play** button, small **How to play** and **Sound** buttons.
- **Q1 first click:** (a) straight into Sunbreak Cove with the guided first minute — islands 2–3 stay
  unlocked by upgrades (earned progression, as designed); (b) island picker on the title, all three open.
  Claude's view: (a) — one click to fun, and unlocking islands is the reason to come back.
- **Q2 character:** pick one of the 4 KayKit adventurers (Knight, Mage, Rogue, Barbarian) on the title,
  remembered in the save; bots take the other three. Cheap, and gives players ownership.

## 2. First minute teaches drawing (tutorial in the world, not a text wall)
- Three timed prompts, each shown once per save and only until the player succeeds:
  1. at the first gap: "Hold left mouse and draw a line across the gap → bridge" with a ghost line drawn
     on the ground; 2. first bee swarm: "Draw a circle around yourself → shield";
  3. carrying treasure: "Draw a long loop at the shore → raft, then press E on it".
- Other tools (ramp, lantern, hook, decoy, slick, spring) appear as a "new chalk" toast the first time
  they would help, and in How to play.
- **Q3:** skip button / "I know how to play" for returning players — yes (also skipped after the first win).

## 3. End-of-raid card
- On escape or flood: a card over the frozen scene — result (Escaped / Washed out), treasure names and
  salvage banked, time left on the tide, best run on this island; buttons **Back to the airship** and
  **Raid again** (same island). Replaces the silent 6 s auto-return (auto-return stays as a 20 s fallback
  for online rooms).

## 4. Sound + pause
- No audio assets exist today. Proposal: synthesize the SFX at build time with a small Python script
  (sfxr-style: chalk stroke, bridge pop, pickup, bee buzz, ram rumble, tide horn, UI click) → .wav in the
  repo, CC0 by construction, no downloads, no keys. Music: one calm loop synthesized the same way.
  **Q4:** good enough, or find CC0 recorded sounds on GitHub-hosted packs (allowed hosts only)?
- Web audio unlocks on the Play click. Master volume + mute in pause and title, remembered in the save.
- Pause (Esc / P): stops the round when solo; online rooms show the menu without stopping the host.
  Controls sheet in pause. Esc no longer leaves the room directly (Leave moves into pause).

## 5. Look, characters, motion, controls
- Controls: hold right mouse to orbit the camera (Q/R stay), mouse wheel zoom within limits,
  gamepad support (left stick move, right stick camera, A jump, X interact, RT draw with a cursor).
  **Q5:** pointer lock (mouse-look like a shooter) or right-drag orbit? Claude's view: right-drag — left
  mouse is already the chalk.
- Motion: run/idle/carry blend times tuned, turn smoothing so characters don't snap, landing squash,
  footstep dust puffs; bots slow down near the player instead of overlapping.
- Look on web (Compatibility renderer): stronger rim light and fog color grading to make up for no SSAO;
  water foam band brighter; character outline-free toon shading kept.
- **Q6:** what is the single biggest visual weakness in the web captures (shots/web-solo-raid.png)?

## Order today (each a PR: CI green → one Codex review → Gemini critique → merge)
1 title + character + first-click flow → 2 end-of-raid card → 3 pause + sound → 4 tutorial →
5 controls + motion → 6 web look pass with captures. Then the owner decides publishing.

## Who
Claude builds (holds the context; Codex has no cloud environment in this repo). Codex reviews each PR and
this plan. Gemini judges captures and the text on screen (English; Arabic later).

## Gemini's critique (web, 2026-12-10 ~20:30 Riyadh) — adopted
- Q1 (a): straight into Sunbreak Cove; islands 2–3 stay earned. Q2 yes: pick a hero on the title, saved.
- Q3 yes, plus an inline "Skip tutorial" in the prompt banner.
- Q4: synthesized SFX (mono 22.05 kHz .wav) + a soft ocean/wind ambience; **no synthesized music** (fatiguing).
- Q5: right-drag orbit, no pointer lock; decoy moves from right mouse to **F**.
- Q6 biggest web weakness: objects look floating without SSAO → contact/blob shadows under characters and
  props, stronger Fresnel rim, warm-light/cool-shadow grading.
- Cut today: gamepad + virtual draw cursor (v1.1). Tutorial step 3 = decoy (F) on a patrolling monster or a
  generous raft check, so the tutorial cannot soft-lock.
- 4 PRs instead of 6: (1) title + hero + first click + audio unlock; (2) results card + SFX + pause;
  (3) first-minute prompts; (4) right-drag orbit + wheel zoom + motion polish + web look pass. Keep the web
  build under ~35–45 MB.
