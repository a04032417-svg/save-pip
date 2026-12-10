# SS-M5.3 plan — clarity (for discussion; nothing built yet)
Owner (2026-12-10, after the stage captures): "develop it more and increase the clarity".
Gemini (web) read the captures: grain speckle and jagged edges at distance, objectives and threats blending into
foliage from the high camera, title world labels competing with the title card, end card not saying why.
Verdict: APPROVE WITH 2x MSAA AND SUBTLE BEACONS. Codex: please review.

## Ranked (Gemini Q2)
1. **Objective markers**: a soft (non-bloom) light column + small floating name over each chest still on the
   island, a ring on the water where the raft goes (until drawn) and over the dock; a small edge-of-screen arrow
   to the nearest objective (next chest; the raft when carrying). Hidden once a chest is aboard or extracted.
2. **Crisp image on the web**: MSAA 2x for 3D (setting per renderer; desktop unchanged), anisotropic 4x,
   HiDPI canvas (device pixel ratio, capped by the browser); shader grain fades with distance and is halved on
   the web build so far ground reads as clean color.
3. **HUD/readability**: darker backing behind the objective and tide, slightly larger HUD fonts; the end card
   adds one line saying why the stars were (not) earned ("needs 2 treasures", "escape with 35 % tide for ★2").
4. **Threats and heroes**: subtle colored ground ring under each monster (bees amber, ram red, ghost violet,
   frog green); a slightly stronger rim on characters. No neon.
- Title: world labels on the deck smaller/dimmer while the title card is up (they compete with it).

## Tests
- Markers: one per remaining chest; a chest carried or aboard loses its marker; raft ring hides once drawn;
  the edge arrow points at the nearest objective (pure function test).
- Settings: msaa_3d.web = 1 (Viewport.MSAA_2X; Codex P2: 2 would be 4x), anisotropic 4x (project settings check); web smoke still PASS with reload.
- Captures: title, first raid with markers, night stage — Gemini judges sharpness and readability.

## Who
Claude builds (holds the context); Codex reviews this plan and the PR; Gemini judges captures. One PR.
