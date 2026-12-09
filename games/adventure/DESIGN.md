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
