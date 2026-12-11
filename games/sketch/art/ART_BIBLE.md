# Chalk-Pop Craft — the game's visual identity (owner: Gemini)

The owner approved this identity on 2026-12-11. Gemini is the art director: it makes every art decision and generates the art. Claude only assembles Gemini's assets in Godot and makes no art decisions. Gemini's concepts are in `art/gemini/`.

## Owner's rules
- Every screen uses one language only (English or Arabic, chosen in settings). Never both together.
- Develop the identity further than the concepts.

## Style bible (copied word for word at the start of every asset prompt)
Chalk-Pop Craft game art style, chunky rounded toy and die-cut papercraft aesthetic mixed with luminous hand-drawn chalk strokes and subtle chalk dust, bold dark ink outlines, high-contrast mobile-friendly readability, flat unlit/cel-shaded look suitable for Godot 4 Compatibility with zero complex shaders, strict color palette anchored by deep ocean navy #1D2440, coral pink #FF4B72, neon cyan chalk #00E5FF, warm gold #FFC72C, lush grass green #10D174, magic purple #A352FF, and warm chalk white #FFF7E6, no embedded text, no letters, no words, no watermarks.

## Production pipeline (Gemini's decision)
- **2D billboards** (Sprite3D / AnimatedSprite3D) with a blob shadow:
  - the 4 heroes;
  - the 4 monsters;
  - spring, shield and chalk-dust effects.
- **Simple low-poly 3D shapes with painted textures:**
  - islands, cliffs and platforms;
  - chests, dock, trees and rocks;
  - the chalk bridge, as a glowing cyan strip.
- **UI:**
  - NinePatch panels and large round touch buttons, all without text;
  - one icon atlas;
  - all text drawn by Godot Labels in the active language, with RTL layout for Arabic.
- **Consistent heroes:**
  - one master reference sheet per hero, front view, passed as the reference image for every other angle;
  - 8 compass directions: S, SE, E, NE, N, NW, W, SW;
  - a fixed walk cycle of 4–6 frames;
  - one atlas per hero.
- **Fonts (OFL):**
  - Latin: Fredoka / Lilita One;
  - Arabic: Baloo Bhaijaan 2 / Cairo Black.

## Asset list (all text-free)

| Asset | Size (px) | Background | Content |
|---|---|---|---|
| hero_knight_sheet_8dir | 2048² atlas | transparent | coral-pink knight, plumed helmet, 8 directions + walk |
| hero_mage_sheet_8dir | 2048² atlas | transparent | purple mage, hat, glowing staff |
| hero_ranger_sheet_8dir | 2048² atlas | transparent | green hooded ranger, goggles, bow, chalk sticks |
| hero_smith_sheet_8dir | 2048² atlas | transparent | gold smith, apron, hammer, soot |
| monster_bee_anim | 1024×512 | transparent | fly + attack |
| monster_ram_anim | 1024×512 | transparent | walk + charge |
| monster_ghost_anim | 1024×512 | transparent | float + fade |
| monster_frog_anim | 1024×512 | transparent | jump + lunge |
| prop_treasure_chest | 512² | transparent | closed / open-glowing |
| tex_island_top_grass | 1024² | tileable | grass with chalk scribbles |
| tex_island_cliff_side | 1024×512 | tileable | papercraft cliff layers |
| tex_chalk_bridge_strip | 1024×256 | transparent | glowing cyan/white chalk bridge |
| chalk_spring_prop | 512² | transparent | coiled / extended |
| chalk_shield_prop | 512² | transparent | glowing dome |
| prop_dock_and_props | 1024² | transparent | dock, trees, rocks |
| tex_ocean_water | 1024² | tileable | navy water with chalk ripples |
| ui_panel_ninepatch | 512² | transparent | papercraft card with chalk edge |
| ui_btn_round_clean | 256² | transparent | round touch button, no text |
| ui_icons_atlas | 1024² | transparent | pencil, spring, shield, hand, ping, chest, tide |

Note: the Arabic logo came with a stray shadda (كنّز) twice; Claude painted it out in art/gemini/logo/logo_ar.png (source kept in art/gemini/src/logo_ar_v2.png).
