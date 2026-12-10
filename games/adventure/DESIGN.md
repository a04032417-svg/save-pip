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

## v5 — SS-M3 implementation plan

A four-seat lobby starts the existing island round. Players can host or join a friend's address directly, including from a locally saved list. Bot companions fill vacant seats when the host starts the round.

1. **Lobby and matchmaking.** Put the room roster, ready state, and start transition behind Godot MultiplayerAPI. Use ENet for the lobby and game session. M3 uses direct IP and port entry plus an editable local address list. Defer auto-discovery and a shared room directory. Keep desktop transport selection separate so Steam lobbies and relay can replace discovery later. The host owns seats and round state. Accept at most three remote peers, fill vacant seats with bots when the host starts, and wait for connected clients to initialize the round scene before replicating gameplay entities. A bad address, full room, timeout, or host disconnect returns the player to a usable lobby with a clear message.
2. **Four monsters.** The existing bee swarm follows players and takes decoy bait. A rolling ram winds up, charges in a straight line, and tumbles past dodgers. A marsh frog telegraphs a tongue pull that a shield can block. A lantern-shy bog ghost rustles before lunging and retreats from light. Catches use slapstick reactions and the existing retry loop. Give each monster a distinct silhouette, warning sound, and recovery window. Simulate monster physics on the host and interpolate replicated state on clients. Use an Area3D or a distance-and-angle check for the Lantern counter so the ghost behavior can run headless.
3. **Eight chalk gadgets.** Bridge spans gaps, Decoy draws attention, and Shield blocks a single hit or gust. Ramp climbs a low ledge, Hook pulls the player toward a marked anchor, Lantern reveals routes and repels the ghost, Spring Pad launches players across low obstacles, and Slick Puddle makes a charging monster skid. The dock raft remains the extraction gesture. Show an immediate ghost stroke on the client. Send bounded, simplified points to the host. The host validates the points, checks edge, floor, and anchor tags before matching shape, then replicates only accepted gadget placements. Keep timed effects and cleanup on the host. Introduce each gadget in a safe spot before asking players to use it under pressure.
4. **Small PRs and gates.** First land the four-seat ENet lobby, bot fill, and host-disconnect test. Follow with host-side stroke recognition and the first gadgets, then the rolling ram and its interactions. Deliver the remaining monsters and gadgets in similarly playable slices against the same island. CI runs M1 co-op, M2 island extraction, and M3 tests for ready/start, seat refill, disconnect recovery, all eight placements, and each monster's telegraph and counter. The first network slice should test lobby recovery within 5 seconds of a host disconnect, a responsive session under an injected 100 ms round-trip delay and 2% packet loss, and zero orphaned player nodes after repeating a join and disconnect. CI publishes gameplay-gap, island-overview, and character-closeup captures, with the existing eight-point visual gate applied to the milestone head. Merge the milestone after green CI, a clean Codex review, and Gemini's 8/8 verdict.
