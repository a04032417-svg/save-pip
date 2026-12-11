# Sketch & Scavenge — visual identity (owner: «هوية اللعبة البصرية فاشلة»), diagnosis + directions

Screenshots of the game as it is now: `shots/identity/now-title.jpg`, `now-raid-desktop.jpg`,
`now-raid-phone.jpg`.

## Diagnosis (Claude, from the screenshots and the code)
1. **Nothing says "sketch".** The game's one idea is drawing with chalk, yet only the strokes are
   chalky. The world, characters, HUD and title look like a generic low-poly kit.
2. **Three styles fight.** KayKit/Kenney models, our procedural blocks with a noisy "grain" shader
   (grass, stone and wood look dithered and dirty), and flat UI panels in a dark navy that matches
   nothing in the world.
3. **The noise.** `material_grain.gdshaderinc` puts high-frequency speckle on every surface; at phone
   size it reads as compression artefacts, not texture.
4. **The UI is a default Godot theme.** Default font and button shapes, slanted sticker labels on
   the HUD (yellow/teal) next to rounded navy boxes. No logo: the title is plain text.
5. **No silhouette rules.** Characters, chests and props have no outline, so at phone size they melt
   into the grass; the floating world labels ("Sun Coin", "Hive Idol") carry the reading instead.
6. **Flat sky and a plain backdrop** on the title.

## Directions to choose from
- **A — Chalk storybook (recommended).** The world is a children's picture book drawn in chalk and
  pastel: flat, soft colour fields (no noise), a hand-drawn ink outline on every character and
  prop, chalky hatching in the shadows, a paper-grain overlay at low strength. The UI is a slate
  chalkboard: chalk-drawn borders, a hand-lettered logo, a friendly handwriting font (Latin +
  Arabic, OFL). The player's chalk strokes are the brightest thing on screen, so the core idea
  carries the look.
- **B — Paper craft.** Everything looks cut from coloured card and paper (layered edges, soft
  drop shadows), notebook-paper UI with pencil doodles. Charming, but further from "chalk".
- **C — Clean toon.** Bright cel-shading with thick outlines (party-game style). Readable and
  safe, but the least distinctive.

## Scope of the change (any direction)
One look shader for the world (replaces the grain), outlines for characters/props, a palette file
used by world and UI alike, a UI theme (`Theme` resource) for every panel/button/label, a logo, a
title backdrop, two fonts (Latin + Arabic). No gameplay changes. Before/after captures at desktop
and phone sizes for every screen; the 8-item visual gate on each.
