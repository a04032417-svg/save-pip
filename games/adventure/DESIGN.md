# Finding Pip — design (owner decisions 2026-12-09)

- Look: **stylized like Kena** (not photoreal). First release: **one hour**, then updates add story events.
- Platforms: Windows/Steam first-class + web + Android from one Godot 4.7 project (consoles later: Godot's free PS5/Xbox porting is planned for 2027; publishing there needs a registered company and Sony/Microsoft approval).
- Must beat Kena, A Short Hike and It Takes Two on polish. Plan reviewed and criticised by Gemini before work.

## Art bible
- Palette anchors: sunlit green #6BA344, golden ochre #D4A359, indigo shadow #3B4675; fog #88B2CC.
- Shading: 3-band toon (diffuse_toon + soft ramp), Fresnel rim light; no inverted-hull outlines; strong silhouette value contrast.
- Foliage: MultiMesh crossed alpha-scissor cards, vertex wind sway, colour gradient into the ground.
- Sky: procedural golden-hour sky, exponential height fog, light glow. Must run in the Compatibility renderer (web/Android).

## One-hour structure
| Zone | Minutes | New chalk drawing | Bee set piece |
|---|---|---|---|
| Sunlit meadow | 0–20 | Bridge (creeks), Ramp (ledges) | flower-trail sprint, cover head, one swarm |
| Wind canyon | 20–40 | Shield (gusts, pebbles), Hook (chasms) | narrow bridge, two staggered swarms |
| Night forest | 40–60 | Lantern (light orbs, clears brambles) | root gauntlet, light reveals hives |
Core loop: spot Pip's trail → read the obstacle → draw the matching chalk tool → pass the swarm → campfire checkpoint.
Ending: Pip inside a glowing hollow oak; Bridge + Lantern calm the guardian hive; sunrise reunion.
Child safety: caught by bees = child covers head, fade to white, retry at the obstacle. Never hurt.

## Milestones (each ends playable and screenshot-tested)
1. Greybox core: rigged child run/jump/cover-head, chalk bridge spline.
2. Meadow zone with toon shading, wind grass, first swarm chase.
3. Canyon: Shield, Hook, multi-swarm timing.
4. Night forest: emissive chalk, Lantern, reunion cutscene.
5. Platforms: Steam build, web export, Android touch controls.

## Polish from day one
Coyote time and jump buffer (0.12 s); chalk scrape sound pitched by stroke speed + sparkles + squash pop; lean into turns, knee squash on landing, camera lag on sprint; chalk endpoints auto-snap to anchors; 0.3 s fade respawn.

## Character
CC0 base (Quaternius / Kenney), child proportions, Mixamo animations (free, royalty-free in games; needs the owner's Adobe login) retargeted with SkeletonProfileHumanoid.

## Quality gate (no AI needed, runs in CI)
1. Value bands: grayscale screenshot separates foreground / mid / background by > 20 % luminance.
2. Palette harmony: > 85 % of sampled pixels within 15° hue of the palette anchors.
3. Frame budget: ≤ 16.7 ms in the Compatibility renderer with 2,000 animated grass blades.
Plus the blind side-by-side comparison with competitor screenshots (quality/gate.py) when a judge is available.

## Science-based design (draft 2026-12-09, Gemini review pending)
| Theory | In the game |
|---|---|
| Self-Determination Theory (Deci & Ryan): autonomy, competence, relatedness | every obstacle has 2-3 valid chalk solutions; clear success feedback; Pip reacts to the player's drawings |
| Flow channel (Csikszentmihalyi) | invisible difficulty: after 2 catches the swarm slows 10 %, after an easy pass it speeds up a little |
| Zone of Proximal Development (Vygotsky) + kishotenketsu | each chalk drawing: safe intro → develop → twist → combine with earlier drawings |
| Prospect-refuge (Appleton) + Kaplan preference matrix | open vistas (prospect) alternate with campfire refuges; paths half-hidden for mystery; legible landmarks |
| Kindchenschema (Lorenz) + uncanny valley (Mori) | Pip and child with large heads/eyes, stylized, never near-human |
| Peak-end rule (Kahneman) | one peak per zone (canyon bee bridge = biggest); reunion at sunrise = end |
| Attention Restoration Theory (Kaplan) | calm "soft fascination" meadow stretches between tense set pieces |
| Gestalt + light guidance | warm chalk light vs cool world and leading lines guide the eye; no arrows or markers |
| Fitts's and Hick's laws | radial chalk menu with at most 5 big targets on touch screens |
| IKEA effect (Norton) | the player's own drawings are saved; ending montage replays them as a sketchbook |
| Zeigarnik effect (ethical) | one open mystery at the end (where the chalk came from) leads into updates; no loot boxes or dark patterns for children |
Innovation: an automated playtest bot runs every build, logs fails per obstacle and checks the difficulty stays inside the flow channel before release.

## v2 — long-play design (owner 2026-12-09: more creative, built for long hours with updates; Gemini review pending, Chrome extension not connected)
Core innovation: FREE-DRAW CHALK. The player draws any shape; an offline gesture recognizer ($Q, zero cost) turns it into a living object
(bridge, ladder, umbrella vs bees, kite to glide, boat, ball, chalk creature). Many valid answers per obstacle.
- Sketchbook: ~120 recognizable drawings at launch, undiscovered ones shown as silhouettes (information-gap curiosity, Loewenstein);
  secret combos (cloud + rain grows plants). Starts with 3 filled (endowed progress, Nunes & Dreze).
- Pip learns from drawings (draw a ball -> fetch) and grows tricks; visible progress to the next trick (goal-gradient, Hull/Kivetz).
- The world remembers: drawings persist, creatures use them (birds nest in a chalk tree); revisits show change.
- Chalk Dreams: each night a procedural dream island (roguelite run) with a shared daily seed; every past seed stays playable (no FOMO).
- Make & share: players build chalk levels and share them as a code string (level compressed into the code: no server, no chat).
- Co-op for two (one draws, one runs; parent + child), local and Steam Remote Play Together.
- Treehouse home base decorated with finds and drawings (cozy long loop).
- Mastery: bee-dance challenge rooms, medals, speedrun-friendly movement.
- Updates: each adds a biome, 20-30 drawings, a Pip trick, a story chapter ending on an open mystery.
Loops: seconds (draw -> it comes alive, surprise = reward-prediction error, Schultz) / minutes (obstacle -> own solution -> new drawing) /
hours (sketchbook %, Pip growth, treehouse, dreams, shared levels, chapters).
Hours: story 1 h at launch + sketchbook 6-10 h + endless dreams and shared levels + chapters.
Ethics for a family game: no loot boxes, no paid randomness, no punishing streaks, optional break reminder.

## v3 — after Gemini's critique (2026-12-09) — this supersedes v2 where they differ
Accepted fixes:
- Recognition by context: the surface under the stroke sets the priors (gap -> bridge, cliff -> ladder, sky -> kite, near bees -> umbrella/shield), so a sketch never summons the wrong thing.
- Launch with 24 deeply systemic drawings sharing tags (flammable, buoyant, conductive, warm, sticky...) instead of 120 scripted ones; updates add more.
- Dream islands built from handcrafted modules (hand-tuned pacing), not raw procedural terrain.
- Save drawings as stroke data (points), rebuilt on load: tiny saves, no navmesh breakage.
- Co-op: the drawer aims with a floating chalk-mote cursor in the runner's view (one camera, no motion sickness).
New ideas adopted:
- Living sketch ecology (SDT autonomy): drawings interact (chalk fire warms chalk sheep -> wool -> rope bridge).
- Musical strokes (flow): stroke speed/curvature play pentatonic notes; smooth confident strokes sound musical and give a short speed aura.
- Pip mimicry (Bandura, social learning): Pip watches your solutions and later scratches a rough copy of your last drawing to rescue you.
- Eraser side (Gestalt insight): flip the chalk to erase shadow walls and stone plugs into chalk dust, the resource for bigger drawings.
- Ghost strokes (Vygotsky ZPD): instead of text hints, faint dotted strokes show the first 20 % of a valid drawing near hard puzzles.
- Fear lines: near bees the child's hand trembles and lines come out jagged and spiky (spiky shields work against bees).
Daily return without manipulation: the Morning Postcard: each real day Pip brings one sketch prompt + a 3-minute handmade diorama island; never expires; kept on the treehouse corkboard like a stamp album.
Trailer hook: cornered by bees at a cliff -> time slows -> a crude golden umbrella pops into 3D -> kite mid-fall, bone for Pip, boulder erased to stardust -> "If you can sketch it, Pip can follow."

## v4 — OWNER DECISION 2026-12-09: "Sketch & Scavenge" replaces Finding Pip as the main game
Why: Gemini's ranking with market data — co-op "friendslop" games are the proven small-team hits (PEAK: made in ~4 months, 11M copies;
R.E.P.O.: millions), they spread by themselves through funny clips and give long play hours; a single-player story spoils fast.
Pitch: up to 4 chunky Fortnite-look scavengers raid whimsical cursed islands for treasure and draw chalk gadgets to survive slapstick monsters.
Play with friends, random players (matchmaking) or bots.
Loop: drop on island -> scavenge before tide/storm -> chalk bridges/shields/decoys -> draw a raft to extract -> upgrade the shared treehouse airship.
Tech (after Gemini critique):
- Godot 4.7; GodotSteam lobbies + Steam relay for PC (free, no servers), host-authoritative, 4 players, host migration/checkpoint save.
- Transport behind Godot MultiplayerAPI from day 1: SteamMultiplayerPeer on PC, ENet/WebRTC for Android/web; ENet on localhost for CI bot soak tests.
- Chalk sync: recognise locally, replicate only {drawing_id, start, end, scale}; every client spawns the same deterministic prefab.
- Voice: Steam voice later (ring buffer + 3D attenuation), not in M1.
- Bots: 0.35 s reaction delay, panic sprint on roars, helpful chalk assists, emotes/pings; same bots run automated playtests.
- Characters: CC0 chunky packs (KayKit / Quaternius) recoloured to our style + CC0 animations.
- Family friendly: slapstick monsters, no gore.
M1 = prove the fun: one canyon gap + a chasing bee swarm + 1 human + 1 bot. A runs to the cliff with heavy treasure, B (or bot) draws a bridge
just in time, A draws a decoy so the bees chase the chalk dummy. If that 20-second loop is funny, the game works.
M2 one full island round; M3 matchmaking + 4 monsters + 8 drawings; M4 airship hub + progression; M5 Steam/Android/web.
Finding Pip's chalk ideas (context recognition, musical strokes, eraser, ghost strokes) carry over.

## v6 — SS-M4 plan draft (Claude, 2026-12-10; Gemini critique and Codex debate pending, Chrome extension unreachable)
Goal: make the loop "raid → bring loot home → improve the airship → raid again" last for many sessions without pay-to-win, loot boxes or fake rewards.

1. **Airship hub scene.** The treehouse airship is a small walkable scene between rounds. It uses the same lobby seats: the host's airship is the shared save, and bots stay seated.
   - Stations: the map table (pick an island and tide length), the workbench (upgrades), the trophy shelf (loot actually extracted), the wardrobe (cosmetics earned in play).
   - **Lifecycle (Codex P2):** add a `HUB` state to `Lobby`, so the flow is `WAITING → PLAYING → HUB → PLAYING …`. The round ends on extraction, wipe or host choice.
     - On round end, the host settles rewards (point 3), frees the island scene on every peer (or resets it with the replay path when the next island is the same one), and moves all seats to `HUB`.
     - The map table calls a new `Lobby.start_from_hub()`, which accepts only `HUB` and reuses ready/start. `prepare_round()` must tolerate an existing game by disposing it first.
     - Acceptance: two raids in a row in one session on a real ENet host and a client, with zero orphaned nodes and the round state fresh on every peer.
2. **Progression is earned and visible.**
   - Extracted loot becomes shared "salvage". Upgrades cost salvage and change play, never stats alone:
     - one extra chalk charge;
     - longer lantern life;
     - a sturdier shield (one more hit);
     - the hook anchor shows from farther away;
     - new island variants with a new monster mix.
   - Each upgrade is a data row (id, cost, effect, prerequisite), so balance changes need no code.
   - No currency for sale, no random paid rewards, and no daily-login traps. Sessions end on a natural stop: back at the hub after extraction.
3. **Save and settlement (Codex P2).**
   - The host owns a versioned JSON save (schema version, salvage, upgrades, trophies, cosmetics, `settled_rounds`), written atomically (temp file + fsync + rename), with a migration function for each schema bump.
   - Every round gets a `round_id` (a UUID) at start.
   - **Settlement is the only way loot becomes durable.** It happens at the moment of extraction, before any transition to the hub. It credits salvage and trophies and appends the `round_id` to `settled_rounds` in one atomic write.
   - Settling a `round_id` that is already in `settled_rounds` is a no-op, so retries and crashes can never award a round twice. If the host quits before the write, that round's loot is lost: it was never durable, and the player sees no false reward.
   - Clients receive a read-only snapshot on join and after each settlement.
   - Tests: restart before settlement (nothing credited), restart after settlement (credited once), settle twice (credited once), and a corrupt or partial temp file (the previous save is kept).
4. **Gates.**
   - Headless tests: save round-trip and migration from v1; spending rules (cannot overspend, prerequisites enforced); each upgrade changes the gadget it names in a real ENet host round; hub join and leave leaves zero orphaned nodes.
   - CI captures a hub overview and a workbench close-up, judged by the same 8-point visual gate.
   - Small PRs, in this order: save plus settlement; hub lifecycle (two raids in a row); workbench and upgrades; map table and island variants; cosmetics.
