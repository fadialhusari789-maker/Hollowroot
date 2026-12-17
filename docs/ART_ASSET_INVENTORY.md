# Hollowroot art asset inventory (step 6)

*Read-only research of branch `claude/project-thread-vcy3ax` (PR #7, combined step 4). Nothing in the game code was changed to write this. Written for Fadi and for whoever makes the art (ChatGPT) and imports it (Claude).*

## 1. The short version

- **The game has no image files at all today.** Every block, character, monster, item icon and effect is drawn by code at start-up from colours in the data files (`data/*.json`). There is no `.png` in the repo except the app icon.
- **There is no audio of any kind today** (no music, no sound effects, no audio code). Sound is a brand-new system, not a replacement.
- **There is no parallax background today.** The sky is a plain colour gradient with a sun, a moon and 70 stars.
- Because the art is all code, "dropping in PNGs" needs a **small loader change in about 8 places**, listed in section 12. Each one is written so that **a missing PNG falls back to the current placeholder**. That means art can arrive in pieces (tiles first, monsters later) and the game keeps working the whole time.
- **Total art to make: about 287 image files** (counted in section 11) plus roughly 10 music tracks and about 110 sound files.

## 2. Ground rules that apply to every image

| Rule | Value |
|---|---|
| Tile size | **16 x 16 pixels** (`Registry.TILE_SIZE = 16`) |
| Pixel scale | 1 art pixel = 1 game pixel. Texture filter is already **nearest** (`default_texture_filter=0` in `project.godot`), so pixels stay sharp |
| Format | PNG, 8-bit RGBA, **real transparency** (alpha 0 outside the shape). No white or checkerboard background, no drop shadow baked in, no glow baked in unless said |
| Edges | Hard pixel edges. **No anti-aliasing, no blur, no soft gradients** (alpha is only ever 0 or 255, except where an asset says "soft") |
| Facing | Everything that walks, flies or holds something faces **right**. The game mirrors it for left (`draw_set_transform` with `facing`) |
| Light direction | Shade as if the light comes from the **top-left** (the placeholder tiles already do: light top and left edge, dark bottom and right edge) |
| Lighting in game | The game darkens the world with its own light layer (night, caves, torches). **Do not paint night versions** and do not paint light glows into tiles |
| Colour changes | Hit flash (white blink) and night tint are done by code. Do not make flash frames |

**One important catch (zoom).** The camera default is `zoom = 0.8` (`data/game.json: default_zoom`, `game/main.gd`). With pixel art that means each art pixel is drawn 0.8 screen pixels wide, which looks uneven and shimmery. When the art lands I recommend changing the default to **1.0** (16-pixel block = 16 screen pixels, about 80 x 45 tiles visible at 1280 x 720) or **2.0** for a close-up look, and keeping the zoom keys on whole steps. That is a one-line data change, but it changes how much of the world you see, so it is Fadi's call.

## 3. How the code loads art today (exact)

| What | File | How it works today | Replace by |
|---|---|---|---|
| Tiles | `game/tile_atlas.gd` | `_build()` makes **one atlas image** `n_tiles*16` wide x `4*16` tall. Column = numeric tile id, **row = variant 0..3**. `_make_tile()` paints each cell with `RandomNumberGenerator` noise from `color`/`speck`/`style` in `tiles*.json`. The variant for a world cell is `((x*73856093) ^ (y*19349663)) & 3` (`WorldView.variant_for`), so it is a fixed pseudo-random pick per position | `_make_tile` first tries `res://art/tiles/<tile_id>.png` (64 x 16 = the 4 variants side by side) and blits them. ~15 lines |
| Furniture ("objects") | `tile_atlas.gd: object_image()` | Each object (chest, bed...) is a w x h block of tiles. It is drawn as ONE image of `w*16 x h*16` per **state**, then every cell takes a slice (`ox`,`oy`). Tinted variants (iron chest...) are the base art multiplied by `tint` | Try `res://art/objects/<object_id>__<state>.png` at `w*16 x h*16`. ~10 lines |
| Item icons | `game/hud.gd: _draw_item()`, `game/item_info.gd: draw_icon()` | Icons are drawn with `draw_rect/draw_line/draw_circle` by category (see section 7). Tile items use the tile art, furniture items use the object art | Try `res://art/items/<item_id>.png` (32 x 32) first. ~15 lines |
| Held weapon/tool | `game/player_view.gd` | Lines and circles from the hand | Draw the item icon rotated at the hand (section 7). ~25 lines |
| Dropped items | `game/world_overlay.gd` | 8 x 8 coloured square (tile items: tile art 10 x 10) | Draw the icon scaled to 12 x 12 |
| Player | `game/player_view.gd` | Rectangles in a 14 x 38 design space scaled to the 20 x 42 hitbox | Sprite sheet (section 5) |
| Monsters | `game/creature_art.gd` (12 drawing functions), `data/creatures.json` `art: {kind, colors}` | Primitives drawn around the hitbox centre, animated with `sin(t)`; "poses" (shake, spin, hop, flip, squash, tilt, sink, loop, nap, react, dizzy) are **transforms of the whole drawing**, so they keep working on a sprite | Add `art.sheet` and `art.frame` in `creatures.json`; `CreatureArt.draw` draws a frame from the sheet when present. ~70 lines |
| Boss | `game/boss_art.gd` | Same idea, one big drawing | Same sheet system with pose frames (section 6) |
| Sky | `game/sky_view.gd` | Gradient + 70 stars + sun/moon circles on a CanvasLayer at layer -10 | Add a `ParallaxBackground` between the sky and the world (section 9) |
| HUD / menus | `game/hud.gd`, `game/screens.gd`, `game/touch_controls.gd` | Flat `draw_rect` panels with 1 px borders, system font | Optional 9-slice textures (section 8) |
| Effects | `game/combat_view.gd`, `game/story_view.gd`, `game/tree_fall_view.gd`, `game/world_overlay.gd` | Particles, rings, projectiles drawn as circles/polygons | Keep the code-drawn particles; add sprites only for the list in section 10 |

Trees are **not special objects**: a tree is made of `log` and `leaves` tiles (data flag `"tree": "trunk"/"canopy"`), so tree art = those tile files. The falling-tree animation reuses the same tile cells (`tree_fall_view.gd`).

## 4. Tiles (42 files)

File: `art/tiles/<tile_id>.png`, **64 x 16** = four 16 x 16 variants side by side (variant 0 first). Variants should look like the same material (small differences in specks and cracks) and must tile with each other left/right/up/down because the game picks them at random per position. Solid tiles fill the whole cell. "Transparent" ones (torch, log, leaves, mushrooms) use alpha.

Numeric ids are only for reference: they are the position in the data files (air = 0).

| # | file (`art/tiles/...png`) | in-game name | style | solid | light | placeholder colour(s) | what it must look like |
|---|---|---|---|---|---|---|---|

| 1 | `dirt.png` | Dirt | block | yes | - | #80553a | Warm brown packed earth with small darker clods and a few tiny pebbles. Plain, no outline. |
| 2 | `grass.png` | Grass | grass | yes | - | #80553a #4fb43c | Same dirt body, but the top 3-5 pixel rows are bright leafy grass with uneven, ragged blades hanging a little over the dirt. Grass must start exactly at the top edge so it lines up with the grass next to it. |
| 3 | `stone.png` | Stone | block | yes | - | #80848c | Cool grey rock with a few darker cracks and lighter chips. Not too busy so ores read clearly on top of it. |
| 4 | `copper_ore.png` | Copper Ore | ore | yes | - | #80848c #d9803a | The stone tile with 4-6 small chunky clusters of orange-copper crystals. |
| 5 | `iron_ore.png` | Iron Ore | ore | yes | - | #80848c #c9b8a8 | The stone tile with clusters of pale warm-grey/beige metal flecks. |
| 6 | `gold_ore.png` | Gold Ore | ore | yes | - | #80848c #f2d338 | The stone tile with bright yellow gold nuggets, a couple of pixels of white shine. |
| 7 | `lumen_ore.png` | Lumen Crystal | ore | yes | 9 | #80848c #7ff0ff | The stone tile with glowing cyan crystal shards (this one gives light, so make the crystals bright and clean). |
| 8 | `torch.png` | Torch | torch | no | 14 | - | A wall torch on a transparent background: a short brown wooden stick in the lower half, a small teardrop flame on top (yellow centre, orange rim). Transparent everywhere else. The 4 variants can be 4 flame shapes (they are used as animation-ready alternates). |
| 9 | `bedrock.png` | Bedrock | block | yes | - | #2a2630 | Almost black purple-grey rock, uneven, with faint lighter edges. Unbreakable bottom of the world. |
| 10 | `blight_root.png` | Blight Root | blight | yes | - | #6e6a66 | Dull grey, dead, root-tangled earth (colour #6e6a66) with thin grey-violet veins (#8c7aa0) running through it like roots. Sad and lifeless, NOT sparkly, no ore look. |
| 11 | `blight_grass.png` | Blighted Grass | grass | yes | - | #5d5650 #8f8a84 | Like grass but dead: ash-grey blades (#8f8a84) on a grey base (#5d5650). |
| 12 | `blight_heart.png` | Blight Heart | heart | yes | 10 | #3e3640 #ff6a3a | A knotted dark violet-grey growth with a glowing ring (#b06cff) around a hot orange-red core (#ff6a3a). Looks alive and slightly creepy. Fills the whole tile. |
| 13 | `ancient_root.png` | Ancient Root | block | yes | - | #6b4a2e | Dark brown thick old tree roots crossing each other, mossy highlights. Used for the arena floor. |
| 14 | `ruin_brick.png` | Ruin Brick | block | yes | - | #6f7a74 | Weathered green-grey stone bricks with moss in the cracks. |
| 15 | `root_stone.png` | Root Stone | ore | yes | 8 | #3c4a48 #7ff0c8 | Dark teal stone (#3c4a48) with glowing mint-green (#7ff0c8) root-like veins. |
| 16 | `guardian_seal.png` | Guardian Seal | ore | yes | 7 | #4e3a26 #ffb040 | Dark brown carved stone (#4e3a26) with a glowing amber (#ffb040) rune/circle in the middle. |
| 17 | `amber_lantern.png` | Amber Lantern | torch | no | 13 | - | A hanging lantern: small dark iron cage with a glowing amber flame inside, tiny chain on top. Transparent background. |
| 18 | `log.png` | Tree Trunk | log | no | - | #6b4a2b | A tree trunk piece, 10 pixels wide, centred in the tile (3 px empty on each side, transparent). Brown bark with vertical dark lines; lighter on the left, darker on the right. Must stack vertically without a seam. |
| 19 | `leaves.png` | Leaves | leaves | no | - | #2f8f3a | A bushy leaf block, fills the tile but with ragged edges and a few transparent gaps. Mixed greens (#2f8f3a base, lighter and darker leaf clumps). |
| 20 | `plank.png` | Wood Block | plank | yes | - | #b8864e | Light warm wooden planks (#b8864e), horizontal boards with darker seams and tiny nail dots. |
| 21 | `mush_stone.png` | Spore Stone | block | yes | - | #5a5f8c | Cool blue-violet stone (#5a5f8c) with tiny pale speckles. |
| 22 | `mush_grass.png` | Glow Moss | grass | yes | 4 | #4a4470 #35d8b8 | Mushroom-cave "grass": blue-violet stone (#4a4470) topped with 3-5 rows of glowing teal moss (#35d8b8), tiny bright spore dots. Gives a little light. |
| 23 | `glow_mushroom.png` | Glow Mushroom | mushroom | no | 11 | #6ff2d8 | A small glowing mushroom standing on the bottom of the tile: pale stem, round teal cap (#6ff2d8) with a few violet spots. Transparent background. |
| 24 | `mush_stalk.png` | Giant Mushroom Stem | stalk | no | 6 | #c9b8e8 | A giant mushroom stalk piece: pale lilac (#c9b8e8), 6 px wide, centred, soft vertical shading. Transparent on both sides. Stacks vertically. |
| 25 | `mush_cap.png` | Giant Mushroom Cap | cap | no | 13 | #3ad0c8 | A giant mushroom cap block that fills the tile: teal (#3ad0c8) with violet (#c870f0) spots. |
| 26 | `silver_ore.png` | Silver Ore | ore | yes | - | #80848c #cfe6f2 | The stone tile with clusters of pale blue-white silver crystals. |
| 27 | `stone_brick.png` | Stone Brick | plank | yes | - | #8a8e96 | Grey brick wall block (#8a8e96), neat bricks with darker mortar. |
| 28 | `mossy_brick.png` | Mossy Stone Brick | plank | yes | - | #6f8a6a | Grey-green bricks (#6f8a6a) with moss patches. |
| 29 | `copper_brick.png` | Copper Brick | plank | yes | - | #d9803a | Orange-copper metal bricks (#d9803a) with shiny highlights. |
| 30 | `iron_brick.png` | Iron Brick | plank | yes | - | #a8a8b0 | Cool grey steel bricks (#a8a8b0) with rivets. |
| 31 | `silver_brick.png` | Silver Brick | plank | yes | - | #cfe3ee | Pale blue-silver bricks (#cfe3ee), very clean and shiny. |
| 32 | `gold_brick.png` | Gold Brick | plank | yes | - | #f2d338 | Golden yellow bricks (#f2d338) with white sparkle pixels. |
| 33 | `dark_plank.png` | Dark Wood Block | plank | yes | - | #5a3a22 | Dark brown planks (#5a3a22). |
| 34 | `pale_plank.png` | Pale Wood Block | plank | yes | - | #d8c090 | Pale sandy planks (#d8c090). |
| 35 | `glow_plank.png` | Glow Wood Block | plank | yes | 6 | #5ad8c0 | Teal-green planks (#5ad8c0) that look softly luminous, light-teal grain. |
| 36 | `amber_block.png` | Amber Block | block | yes | 10 | #e8a838 | Solid amber/honey block (#e8a838), glossy, bright inner glow. |
| 37 | `lumen_brick.png` | Lumen Brick | plank | yes | 8 | #5ad0e8 | Cyan glowing bricks (#5ad0e8). |
| 38 | `slime_block.png` | Slime Block | block | yes | - | #6fd36f | Bouncy green jelly cube (#6fd36f), glossy shine at top-left, slightly see-through look. |
| 39 | `spore_brick.png` | Spore Brick | plank | yes | - | #6a6fa0 | Violet-grey bricks (#6a6fa0) with little spore dots. |
| 40 | `sunstone_block.png` | Sunstone Block | block | yes | 13 | #ffe27a | Warm yellow-white glowing stone (#ffe27a), like a sun-coloured gem block. |
| 41 | `obsidian_brick.png` | Midnight Brick | plank | yes | - | #2a2438 | Near-black purple glassy bricks (#2a2438) with faint violet highlights. |
| 42 | `bone_brick.png` | Pale Brick | plank | yes | - | #e8e0d0 | Off-white bone-coloured bricks (#e8e0d0), with tiny cracks. |

Notes:
- `amber_lantern` and `torch` use the same code drawing today (`style: torch`); give each its own art.
- `blight_heart` also gets a pulsing violet aura from `StoryView` (code). Paint only the tile.
- There is **no auto-tiling / edge blending** in the engine: every tile is independent, so grass-over-dirt is painted into the `grass` tile itself and corners are not special-cased. (Adding edge pieces is possible later but is a bigger change.)
- Tiles are never animated today. Torch flames flicker through the light layer only. If animated torches are wanted, that is a small extra change; the 4 variants can double as flame frames.
- The mining crack overlay is code (dark lines, `world_overlay.gd`). Optional sprite version in section 10.

## 5. Furniture / objects (38 images, 161 tile cells)

File: `art/objects/<object_id>__<state>.png` at `width_in_tiles*16 x height_in_tiles*16`. Doors have two states (`closed`, `open`), everything else has `idle`. The bottom edge of the image sits on the floor. Today 8 base drawings are re-tinted (iron/gold/mushroom/stone/blue variants); real art should be one file each so they can differ in shape.

| object id | size (tiles) | image size (px) | files | look |
|---|---|---|---|---|

| `workbench` | 2 x 1 | 32 x 16 | `workbench__idle.png` | Wooden crafting bench: thick light-wood top, two dark legs, a small iron vise on top. |
| `furnace` | 3 x 2 | 48 x 32 | `furnace__idle.png` | Grey stone furnace with a glowing fire opening (orange/yellow) and a small chimney. |
| `anvil` | 2 x 1 | 32 x 16 | `anvil__idle.png` | Dark iron anvil on a squat base, light top edge. |
| `chest` | 2 x 2 | 32 x 32 | `chest__idle.png` | Wooden chest with iron corner bands and a gold latch. Closed. |
| `table` | 3 x 2 | 48 x 32 | `table__idle.png` | Wooden table, thick top, two legs. |
| `chair` | 1 x 2 | 16 x 32 | `chair__idle.png` | Simple wooden chair, tall back, faces right. |
| `bed` | 4 x 2 | 64 x 32 | `bed__idle.png` | Bed with wooden frame, red blanket, white pillow on the left. |
| `door` | 1 x 3 | 16 x 48 | `door__closed.png`, `door__open.png` | Wooden door with panels and a gold knob. (Closed: fills the cell column. Open: a thin door edge seen from the side, left of the cell.) |
| `alchemy_table` | 3 x 2 | 48 x 32 | `alchemy_table__idle.png` | Table (same shape as the table) with glass flasks of green liquid on top, mint-green tint. |
| `cooking_pot` | 2 x 2 | 32 x 32 | `cooking_pot__idle.png` | Iron pot hanging over a small fire (same shape as furnace). Warm stone-beige tint. |
| `sawmill` | 3 x 2 | 48 x 32 | `sawmill__idle.png` | Workbench-shaped saw station with a round saw blade on top, pale-wood tint. |
| `iron_chest` | 2 x 2 | 32 x 32 | `iron_chest__idle.png` | Chest with grey iron body. |
| `gold_chest` | 2 x 2 | 32 x 32 | `gold_chest__idle.png` | Chest with golden body and bright gold trim. |
| `mushroom_chest` | 2 x 2 | 32 x 32 | `mushroom_chest__idle.png` | Chest in mushroom-teal wood with a small violet-spotted cap on the lid. |
| `iron_door` | 1 x 3 | 16 x 48 | `iron_door__closed.png`, `iron_door__open.png` | Door in riveted iron plates. |
| `gold_door` | 1 x 3 | 16 x 48 | `gold_door__closed.png`, `gold_door__open.png` | Door in gold with panels. |
| `mushroom_door` | 1 x 3 | 16 x 48 | `mushroom_door__closed.png`, `mushroom_door__open.png` | Door made of teal mushroom wood. |
| `stone_table` | 3 x 2 | 48 x 32 | `stone_table__idle.png` | Table carved from grey stone. |
| `mushroom_table` | 3 x 2 | 48 x 32 | `mushroom_table__idle.png` | Table in teal mushroom wood. |
| `stone_chair` | 1 x 2 | 16 x 32 | `stone_chair__idle.png` | Chair carved from grey stone. |
| `mushroom_chair` | 1 x 2 | 16 x 32 | `mushroom_chair__idle.png` | Chair in teal mushroom wood. |
| `blue_bed` | 4 x 2 | 64 x 32 | `blue_bed__idle.png` | Same as bed but blue blanket. |
| `bookcase` | 3 x 4 | 48 x 64 | `bookcase__idle.png` | Tall wooden bookcase, 4 shelves filled with colourful books. |
| `dresser` | 3 x 2 | 48 x 32 | `dresser__idle.png` | Wooden dresser, 3 drawers with round gold knobs. |
| `grandfather_clock` | 2 x 4 | 32 x 64 | `grandfather_clock__idle.png` | Tall clock in dark wood with a round gold-rimmed face and pendulum. |
| `piano` | 3 x 2 | 48 x 32 | `piano__idle.png` | Black upright piano with white keys and a small stool-less front. |
| `sofa` | 3 x 2 | 48 x 32 | `sofa__idle.png` | Red cushioned sofa with wooden feet. |
| `bench` | 3 x 1 | 48 x 16 | `bench__idle.png` | Long simple wooden bench. |
| `stool` | 1 x 1 | 16 x 16 | `stool__idle.png` | Small round-top wooden stool. |
| `candelabra` | 1 x 2 | 16 x 32 | `candelabra__idle.png` | Gold candelabra with 3 lit candles. Gives light. |
| `lamp_post` | 1 x 4 | 16 x 64 | `lamp_post__idle.png` | Iron lamp post with a glowing warm-yellow lamp on top. Gives light. |
| `glow_lantern` | 1 x 2 | 16 x 32 | `glow_lantern__idle.png` | Teal glowing mushroom lantern. Gives light. |
| `campfire` | 3 x 1 | 48 x 16 | `campfire__idle.png` | Small campfire: crossed logs and a lively orange flame. Gives light. |
| `amber_lamp` | 1 x 2 | 16 x 32 | `amber_lamp__idle.png` | Hanging amber glass lamp with a warm glow. Gives light. |

The furniture that gives light (candelabra, lamp post, glow lantern, campfire, amber lamp) gets its light from the data (`light` per state), not from the picture.

## 6. Characters

### 6.1 Player

Hitbox is **20 x 42** (`data/player.json: size`). Placeholder art is drawn in a 14 x 38 design space and stretched to fit. Real art:

- **Sheet** `art/player/player.png`, frame **32 x 48**, grid 6 columns x 5 rows = 192 x 240 px. The character is centred in the frame; the **soles of the feet end on row 44** (the frame's last 3 rows are empty) and the head top is at row 3, so the 20 x 42 hitbox (3 px margin top and bottom, 6 px each side) lines up with the frame centre. Body is **without the arm** (the arm is separate so it can swing and aim).
  - Row 0: idle, 2 frames (breathing)
  - Row 1: run, 6 frames
  - Row 2: jump (rising), 1 frame
  - Row 3: fall, 1 frame
  - Row 4: hurt, 1 frame
- **Arm** `art/player/arm.png`, 16 x 8, arm pointing **right**, shoulder pivot at pixel (3, 4), hand at the right end. The code rotates it toward the cursor/swing and attaches the held item at the hand (`player_view.gd` already does this with a 10 px arm).
- **Colour per player.** Four players have shirts `#3a7bd5, #d5503a, #3ad56b, #d5b23a`. Paint the shirt in **neutral greys** (3 shades, `#e0e0e0 #b0b0b0 #808080`); the code multiplies by the player colour.
- Unchanged colours worth keeping: skin `#f1c27d`, hair `#4a2e17`, trousers `#33384a`, shoes `#241a14`.
- Armor is **not drawn on the character today** (armor only has an inventory icon and gives stats). Optional extension: 24 armor overlay sheets of the same frame size (section 7.4).
- Name tag text is drawn above remote players by code.

### 6.2 NPC: Warden Elm (the guide)

`art/npc/warden_elm.png`, frame **32 x 56**, 4 frames in a row (128 x 56): 2 idle + 2 talking. Bottom-centre of the frame sits on the ground. Old forest keeper: moss-green hooded robe `#4c6a3a`, hood `#3b5530`, tan face `#d9b48a`, white beard `#e8e4dc`, tall wooden staff `#7a5230` with a bright green leaf `#7ccf5a` on top. His campfire is drawn separately in code today; use the `campfire` furniture art.

### 6.3 Monsters (12) and their variants

Hitbox sizes come from `data/creatures.json`. **All sprites are centred horizontally on the hitbox and sit with their feet (or, for flyers, their lowest pixel) on the bottom edge of the hitbox**, so the art can be bigger than the hitbox (tails, antlers, wings). Sheets use a fixed grid of **6 columns x 4 rows** of frames:

| row | animation | frames used |
|---|---|---|
| 0 | idle | 4 |
| 1 | move (walk / flap / hop) | 6 |
| 2 | attack (frames 1-2 wind-up, 3-4 strike) | 4 |
| 3 | special (creature specific, listed below) | 4 |

Unused cells stay fully transparent. Code frame counts go in `creatures.json` (`art.sheet`, `art.frame`, `art.frames`), so a sheet with only 1 idle frame also works (code then bobs it). The 12 "poses" and the white hit flash stay code-driven.

| creature id | name | hitbox (px) | frame size | sheet size (6x4) | capturable | placeholder palette (kept as a guide) |
|---|---|---|---|---|---|---|

| `ember_fox` | Ember Fox | 26 x 18 | 48 x 32 | 288 x 128 | yes | body #e8782a belly #f6e3c4 tail_tip #fff2dc dark #6b3416 |
| `slime` | Green Slime | 24 x 16 | 32 x 24 | 192 x 96 | yes | body #4fc46a shine #a6f0b0 dark #2a7a3e |
| `hollow_husk` | Hollow Husk | 20 x 40 | 40 x 48 | 240 x 192 | no | body #6b7a5a dark #3d4733 eye #ffd24a |
| `cave_bat` | Cave Bat | 18 x 12 | 40 x 32 | 240 x 128 | no | body #55496b wing #3a3050 eye #ff5a5a |
| `moss_crawler` | Moss Crawler | 28 x 16 | 40 x 24 | 240 x 96 | no | body #5a7a3a dark #35491f eye #e8ff6a |
| `burrow_mole` | Burrow Mole | 22 x 14 | 40 x 24 | 240 x 96 | yes | body #6b5445 belly #a98a73 nose #e58a9a claw #e8e0c8 dark #3d2f26 |
| `glow_moth` | Glow Moth | 16 x 14 | 32 x 32 | 192 x 128 | yes | body #e8e4c8 wing #9fe8ff wing_edge #d8f8ff glow #bff6ff dark #5a6a7a |
| `moss_elk` | Moss Elk | 44 x 34 | 64 x 56 | 384 x 224 | yes | body #8a6a45 belly #c8a878 moss #5aa046 moss_dark #3b7a32 antler #d8c8a0 dark #4a3826 |
| `root_crawler` | Root Crawler | 30 x 18 | 40 x 32 | 240 x 128 | yes | body #7a5a3a dark #4a3420 root #a8c850 eye #fff08a shell #8a6a45 |
| `shell_boar` | Shell Boar | 38 x 26 | 56 x 32 | 336 x 128 | yes | body #8a6a58 shell #5a8a5a shell_dark #3a6040 tusk #f4efd8 snout #c8908a dark #4a3830 |
| `spore_toad` | Spore Toad | 26 x 20 | 32 x 24 | 192 x 96 | yes | body #7a9a4a belly #d8e8a0 spot #c8507a eye #ffe05a dark #3a5a28 spore #e8a0f0 |
| `crystal_bat` | Crystal Bat | 20 x 16 | 40 x 32 | 240 x 128 | yes | body #5a5aa8 wing #7a6ad0 crystal #7ff0ff eye #fff08a dark #2e2a5a |
| `grove_sapling` | Guardian Sapling | 26 x 30 | 32 x 40 | 192 x 160 | yes | bark #6b5236 moss #6fbf4a glow #ffc060 eye #fff0b0 |

File name: `art/creatures/<creature_id>.png`.

**Rare variants (8)** are colour/pattern changes of the same body (same shape, same frames, same size). File name `art/creatures/<creature_id>__<variant_id>.png`. If a variant file is missing the game falls back to the base sheet plus a code tint, so these can come last.

| creature | variant id | name | changed colours (from `creatures.json`) |
|---|---|---|---|

| `ember_fox` | `sun` | Sun Fox | body #f2c230 belly #fff5cf tail_tip #ffffff dark #8a5a12 |
| `burrow_mole` | `gilded` | Gilded Mole | body #d9b23a belly #fff0b0 nose #ff9aaa dark #7a5b12 |
| `glow_moth` | `aurora` | Aurora Moth | wing #ff9ae8 wing_edge #ffe0f8 glow #ffc8f4 body #f6e8ff |
| `moss_elk` | `moonlit` | Moonlit Elk | body #aab8e0 belly #e8f0ff moss #8ad0ff moss_dark #5a9ad8 antler #ffffff dark #4a5a88 |
| `root_crawler` | `crimson` | Crimson Crawler | body #9a3a3a dark #5a1e1e root #ff9a6a shell #b85a4a |
| `shell_boar` | `crystal` | Crystal Boar | shell #7ae0ff shell_dark #3a90c8 body #7a7a98 |
| `spore_toad` | `rainbow` | Rainbow Toad | body #e86aa8 belly #fff0b0 spot #6ad8ff spore #fff070 |
| `crystal_bat` | `prism` | Prism Bat | body #a85a98 wing #d07ac0 crystal #ffd86a |

Rare variants also get 3 orbiting gold sparkles from code.

**Hollowed variants (4)** appear near Blight Hearts. Same body as the normal monster, but drained and grey, **hostile, cannot be captured**. File `art/creatures/<creature_id>__hollowed.png` for `slime`, `hollow_husk`, `moss_crawler`, `cave_bat`. Colours (`data/blight.json`):

| creature | colours |
|---|---|

| `slime` | body #8a8580 shine #d0c8bc dark #4a4440 |
| `hollow_husk` | body #7a7670 dark #3e3a36 eye #ffa630 |
| `moss_crawler` | body #7a746c dark #45403a eye #ffa630 |
| `cave_bat` | body #7a7470 wing #4e4844 eye #ffa630 |

(All four Hollowed use dull ash greys with **orange `#ffa630` eyes**.)

Per-creature **special row** content and the full look/personality text for each monster are in the ChatGPT guide (`CHATGPT_ART_SOUND_GUIDE.md`, batches 7-10). The capture orb and the party-token icon are described in sections 7 and 10.

### 6.4 Grove Guardian (boss) and Sapling

- **Hitbox 160 x 200**; the placeholder is drawn 1.9x bigger than its original 46-wide drawing (`art.draw_scale: 1.9`). It **floats and passes through walls**; its "legs" are trailing roots.
- **Native size frame: 288 x 288**. Anchor: bottom-centre of the **hitbox** is at pixel (144, 272) in the frame (16 empty rows below). Sheets: `art/boss/grove_guardian_p1.png`, `_p2.png`, `_p3.png` (one per phase: Awakened / Overgrowth / Amber Rage; phase 2 has more glowing amber cracks, phase 3 is blazing). Each sheet is **4 columns x 4 rows** of poses = 1152 x 1152:

| row | frame 1 | frame 2 | frame 3 | frame 4 |
|---|---|---|---|---|
| 0 | float A | float B | float C | float D (roots sway cycle) |
| 1 | windup: root slam (arms raised high) | strike: root slam (arms down) | windup: vine sweep (right arm out, left low) | windup: summon / root eruption (arms spread, raised) |
| 2 | windup: seed volley (right arm up, palm open) | roar (arms up, mouth open) | charge (arms forward, rams head first) | exposed / kneeling (heart open, glowing) |
| 3 | staggered (grey eyes, slumped) | burrow windup (arms down, sinking) | intro rising A | intro rising B |

- If 288 px native is too big for the art tool, the **fallback** is 144 x 144 frames drawn chunkier and shown at 2x (`draw_scale 2.0`). Boss pixels would be twice the size of everything else; acceptable but less consistent.
- `art/boss/grove_sapling` follows the normal monster sheet (it is in the creature table, frame 32 x 40, file `art/creatures/grove_sapling.png`).
- **Sleeping Guardian mound** (the arena before the fight): `art/world/guardian_mound.png`, **224 x 160**, bottom-centre on the arena floor: a moss-covered bark mound with two faint amber slits for eyes and 3 small branches with leaf clumps. ("Zzz" text is code.)
- Telegraph shapes (warning lines, circles, rumble bars) stay **code-drawn on purpose**: they must always read clearly. Boss attack hazards (root spikes, vines, seeds, spore cloud) have optional sprites in section 10.

## 7. Item icons (125 files)

**File: `art/items/<item_id>.png`, 32 x 32**, transparent. Drawn in the inventory slot (currently drawn about 30 px inside a 44 px slot; I will enlarge the slot to 48 px so a 32 px icon is shown 1:1). The same file is used (a) in hotbar/inventory/crafting/chests, (b) as the **dropped item** in the world, shrunk to 12 x 12, and (c) as the **held item** for weapons, tools and staffs: the code rotates it at the hand. So for **tools, weapons, staffs**: draw them **diagonally, handle at the bottom-left, blade/head/tip at the top-right at 45 degrees**, filling the corners of the 32 x 32 cell (about 28 px long).

Items that do NOT need a file: **34 furniture items** (use the object art, section 5) and **24 block items** (use the tile art, section 4): `dirt`, `stone`, `copper_ore`, `iron_ore`, `gold_ore`, `torch`, `plank`, `spore_stone`, `stone_brick`, `mossy_brick`, `copper_brick`, `iron_brick`, `silver_brick`, `gold_brick`, `dark_plank`, `pale_plank`, `glow_plank`, `amber_block`, `lumen_brick`, `slime_block`, `spore_brick`, `sunstone_block`, `obsidian_brick`, `bone_brick`.
The `monster_token` is drawn live from the monster's sprite.

| group | count | ids |
|---|---|---|

| Pickaxes and axes | 10 | `copper_pickaxe`, `copper_axe`, `iron_pickaxe`, `iron_axe`, `gold_pickaxe`, `gold_axe`, `silver_pickaxe`, `silver_axe`, `mushroom_pickaxe`, `mushroom_axe` |
| Melee weapons (swords, spears, daggers, broadswords) | 21 | `copper_sword`, `wooden_spear`, `thornroot_blade`, `iron_sword`, `gold_sword`, `iron_spear`, `gold_spear`, `wood_sword`, `copper_dagger`, `iron_dagger`, `silver_dagger`, `gold_dagger`, `silver_sword`, `iron_broadsword`, `silver_broadsword`, `gold_broadsword`, `mushroom_blade`, `ember_blade`, `copper_spear`, `silver_spear`, `mushroom_spear` |
| Staffs and wands | 9 | `ember_staff`, `spore_staff`, `magma_staff`, `copper_wand`, `iron_wand`, `silver_staff`, `mushroom_staff`, `ember_wand`, `gold_staff` |
| Capture charms (thrown) | 5 | `seed_charm`, `guardian_charm`, `vine_charm`, `silver_charm`, `gold_charm` |
| Potions, salves, food | 13 | `sap_salve`, `glow_berry`, `glow_tonic`, `minor_potion`, `health_potion`, `greater_potion`, `super_potion`, `mushroom_stew`, `slime_jelly`, `bat_stew`, `hearty_meal`, `greater_salve`, `elder_salve` |
| Materials, quest items, odd accessories | 8 | `gel`, `bat_wing`, `heartwood_ember`, `guardian_bark`, `note_oath`, `note_ledger`, `note_memory`, `silver_ore` |
| Wood | 1 | `wood` |
| Metal bars | 4 | `copper_bar`, `iron_bar`, `gold_bar`, `silver_bar` |
| Glow mushroom | 1 | `glow_mushroom` |
| Helmets | 8 | `copper_helmet`, `iron_helmet`, `gold_helmet`, `wood_helmet`, `slime_helmet`, `bat_helmet`, `silver_helmet`, `mushroom_helmet` |
| Chestplates | 8 | `copper_chestplate`, `iron_chestplate`, `gold_chestplate`, `wood_chestplate`, `slime_chestplate`, `bat_chestplate`, `silver_chestplate`, `mushroom_chestplate` |
| Greaves | 8 | `copper_greaves`, `iron_greaves`, `gold_greaves`, `wood_greaves`, `slime_greaves`, `bat_greaves`, `silver_greaves`, `mushroom_greaves` |
| Boots (accessory) | 2 | `speed_boots`, `wind_boots` |
| Charms (accessory) | 3 | `jump_charm`, `mana_charm`, `glow_cap_charm` |
| Rings, pendants, emblems, bands (accessory) | 12 | `health_ring`, `mining_ring`, `silver_ring`, `gold_ring`, `star_pendant`, `warrior_emblem`, `mage_emblem`, `tamer_emblem`, `spore_pendant`, `regen_band`, `mana_band`, `stone_ring` |
| Pouches/charms/whistles (accessory) | 6 | `torch_pouch`, `cloud_charm`, `feather_charm`, `pack_whistle`, `lantern_charm`, `miner_charm` |
| Hearts (accessory) | 3 | `wild_heart`, `heart_pendant`, `life_crystal` |
| Gloves (accessory) | 3 | `capture_gloves`, `quick_gloves`, `fire_gauntlet` |

Every item has a main colour in its data (`"color"`); the full table with the colour of each file is in the ChatGPT guide so each icon matches the colour the game already uses in menus and tooltips.

### 7.4 Optional: armor on the character

Not in the game today. If wanted, 3 overlay sheets per set (helmet, chest, legs) in the player's sheet layout (192 x 240) for 8 sets = 24 more files, plus a small code change to draw them over the body. I recommend **skipping it for the demo** and keeping armor as icons and stats.

## 8. User interface

Everything is flat rectangles today. Real art is optional but is a large part of the "feel". The UI is laid out in screen pixels at 1280 x 720 (and scaled 1.2x on phones); UI textures are drawn nearest-filtered. Slots are 44 px with a 4 px gap, 10 per row. The HUD already draws text with the built-in font; a pixel font file (`.ttf`, free licence, e.g. a CC0/OFL one) is the one thing to *choose* rather than draw.

| asset | file | size | notes |
|---|---|---|---|
| Item slot, 4 states | `art/ui/slot.png` | 4 frames of 44 x 44 in a row = 176 x 44 | normal, selected (gold), picked (green), active pet (green-tinted) |
| Panel frame (9-slice) | `art/ui/panel.png` | 24 x 24, 8 px corners | dark translucent window with a light border; used for inventory, crafting, chest, skills, tooltip |
| Button, 2 states | `art/ui/button.png` | 2 frames of 48 x 20 = 96 x 20, 9-slice (6 px corners) | normal, hot |
| Bar frame (9-slice) | `art/ui/bar_frame.png` | 24 x 12, 4 px corners | around HP / MP / Wild Energy bars (bars are 130 x 17 px) |
| Bar fills | `art/ui/bar_hp.png`, `bar_mp.png`, `bar_energy.png`, `bar_form.png` | 16 x 8 each, tileable | red, blue, green-gold, pet-green. The code stretches a slice for the fill |
| Player tag | `art/ui/tag.png` | 40 x 40 | the portrait box next to the bars (4 colour variants, or grey + tint) |
| Minimap frame | `art/ui/minimap_frame.png` | 9-slice 24 x 24 | around the 192 x 108 minimap |
| Quest tracker panel | uses `panel.png` | | |
| Skill node frame, 4 states | `art/ui/skill_node.png` | 4 frames of 32 x 22 = 128 x 22 | locked, available, owned, maxed |
| Touch buttons | `art/ui/touch_left.png`, `touch_right.png`, `touch_jump.png`, `touch_bag.png` | 96 x 96 (jump 120 x 120, bag 72 x 56), each 2 frames (up / pressed) side by side | phone controls |
| Cursor reticle | `art/ui/cursor.png` | 16 x 16 | optional |
| Quest "!" marker | `art/ui/exclaim.png` | 8 x 16 | over the guide |
| Small icons | `art/ui/icons.png` | 16 x 16 cells, row: heart, mana drop, sword, shield, map pin, quest scroll, key, skull, paw (pet), lock, star | 11 cells = 176 x 16; used in menus later |
| Boss HP bar | `art/ui/boss_bar.png` | 9-slice 200 x 16 | optional; today the boss bar is a code rectangle |
| Game logo | `art/ui/logo.png` | 512 x 192 | title/pause screen + itch.io page. No title screen exists yet |
| App icon | `icon.png` | 256 x 256 | replaces `icon.svg` |
| itch.io cover | `art/marketing/cover.png` | 630 x 500 | store page only, not in game |

## 9. Backgrounds (parallax, new system)

None exists. The plan: a `ParallaxBackground` behind the world, in front of the sky gradient (which stays code, because it follows day and night). Every layer is **transparent above its skyline**, **tiles seamlessly left to right**, is **1920 x 720** and is anchored to the bottom of the screen. Draw the **sunset-day** look only; night is the same picture darkened by code. Layer scroll speed is code (far slow, near faster).

| file | speed | content |
|---|---|---|
| `art/bg/surface_far.png` | 0.05 | distant violet-blue mountains and hazy hills under the sunset, a few tiny birds optional |
| `art/bg/surface_mid.png` | 0.15 | rolling hills with a far forest line, warm rim light |
| `art/bg/surface_trees_back.png` | 0.3 | dark teal tree trunks and canopy silhouettes with orange sun-rays between them |
| `art/bg/surface_trees_front.png` | 0.5 | closer, larger trunks and hanging leaves, very dark, mostly at left/right edges so the middle stays readable |
| `art/bg/cave_far.png` | 0.1 | dark blue-brown rock wall with faint stalactites (underground) |
| `art/bg/cave_near.png` | 0.25 | closer stalactites / rock shelves, darker |
| `art/bg/mushroom_far.png` | 0.1 | giant glowing mushroom silhouettes in teal/violet haze |
| `art/bg/mushroom_near.png` | 0.25 | closer mushrooms, spore dots |
| `art/bg/arena_ruin.png` | 0.2 | ancient ruined arches and roots, amber torch light, for the Guardian arena |
| `art/sky/sun.png` | - | 64 x 64 sun disc (glow is code) |
| `art/sky/moon.png` | - | 48 x 48 moon, crescent shaded |
| `art/sky/clouds.png` | - | 4 cloud shapes in one 256 x 64 strip, warm-lit undersides |
| `art/sky/stars.png` | - | 3 star sizes (3 x 3, 5 x 5, 7 x 7) in a 24 x 8 strip |

Which one is shown follows the player's depth/biome (data to be added; the world generator already knows surface, caves, and the mushroom caverns).

## 10. Effects and projectiles (optional sprites)

Today these are drawn by code as circles, rings and sparks. **Recommendation: keep the particles and rings (sparks, puffs, damage numbers, capture rings, tree-fall chips) in code**, and only replace the items below with sprites. All frames in a row, transparent, no glow baked beyond what is painted in the shape.

| file | frame size | frames | what |
|---|---|---|---|
| `art/fx/ember_bolt.png` | 16 x 16 | 4 | flying fire bolt (Ember Staff, fox spit) |
| `art/fx/spore_bolt.png` | 16 x 16 | 4 | violet spore orb (Spore Staff) |
| `art/fx/flame_puff.png` | 16 x 16 | 4 | fire breath cloud, grows and fades |
| `art/fx/hit_spark.png` | 16 x 16 | 4 | impact burst |
| `art/fx/capture_charm.png` | 16 x 16 | 4 | thrown Seed Charm spinning |
| `art/fx/capture_orb.png` | 24 x 24 | 3 | the green orb the monster shrinks into: closed, wobble left, wobble right |
| `art/fx/capture_burst.png` | 48 x 48 | 6 | success sparkle burst |
| `art/fx/guardian_seed.png` | 16 x 16 | 2 | Guardian's seed shot |
| `art/fx/root_spike.png` | 24 x 48 | 4 | root spike erupting from the ground (grow, hold, hold, retract) |
| `art/fx/vine_sweep.png` | 64 x 16 | 4 | horizontal thorny vine |
| `art/fx/spore_cloud.png` | 64 x 64 | 4 | toxic spore cloud, soft round puffs |
| `art/fx/cleanse_burst.png` | 48 x 48 | 6 | Heartwood Ember cleanse (gold flames and green leaves) |
| `art/fx/heart_aura.png` | 48 x 48 | 4 | Blight Heart pulse ring |
| `art/fx/mine_crack.png` | 16 x 16 | 5 | crack overlay, stages 1 to 5 (dark lines on transparent) |
| `art/fx/dust.png` | 8 x 8 | 4 | landing/mining dust puff |
| `art/fx/star.png` | 8 x 8 | 4 | small sparkle (levelling, rare variant, sparkles) |
| `art/fx/dig_dirt.png` | 8 x 8 | 4 | dirt chips |

Light glows around torches, the Glow Moth halo and the Guardian's glow are produced by the **lighting system and code**, not by sprites.

## 11. Counting it up

| group | files |
|---|---|
| Tiles | 42 |
| Furniture | 38 |
| Item icons | 125 |
| Player | 2 |
| NPC | 1 |
| Monsters (12 base + sapling) | 13 |
| Rare variants | 8 |
| Hollowed variants | 4 |
| Guardian sheets + mound | 4 |
| UI | about 20 |
| Backgrounds + sky | 13 |
| Effects | 17 |
| **Total** | **about 287** |

## 12. Code changes needed (small, and each has a safe fallback)

Nothing needs to change in the data files except adding sheet/frame fields to `creatures.json`. All loaders use `ResourceLoader.exists()`/`FileAccess.file_exists()` first, so a missing file keeps the placeholder.

1. `tile_atlas.gd` `_make_tile` / `object_image`: load tile and object PNGs (about 25 lines).
2. `item_info.gd` + `hud.gd` `_draw_item` + `world_overlay.gd`: load item icons; enlarge slots 44 to 48 px; drop sprite size (about 30 lines).
3. `player_view.gd`: sprite sheet body + rotating arm sprite + held item sprite (about 80 lines).
4. `creature_art.gd`: sheet drawing with the existing pose transforms, plus per-creature special-row triggers (`act` names already exist: breath, dig, flare, charge, squish, puff, ping...) (about 90 lines).
5. `boss_art.gd`: sheet pose picker from `mode`/`act`/`phase` (the same values the code drawing already reads) (about 60 lines).
6. UI 9-slice drawing helpers in `hud.gd`/`screens.gd` (about 60 lines).
7. New `game/background_view.gd` (parallax layers chosen by depth/biome) and sun/moon sprites in `sky_view.gd` (about 120 lines).
8. New `game/audio_manager.gd` + `data/audio.json` (event name to file map) + hooks on the existing simulation signals (`damage_dealt`, `creature_died`, `capture_resolved`, `tile_changed`, `ability_event`, `healed`, ...). Music layers by biome and boss phase (about 250 lines). There is **no existing audio code to replace**.

I would also add `tools/import_art.py`, a script that takes the sheets ChatGPT makes (any size), removes a solid background colour, cuts the grid, scales it down with nearest-neighbour to the exact sizes above, snaps colours to the style palette and writes the final files into `art/`. That removes the need for ChatGPT to be pixel-exact.

## 13. What can go wrong (honest list)

- **Chat image generators are not pixel-exact.** They draw "pixel-art-looking" pictures with soft or inconsistent pixels, they often cannot make real transparent backgrounds in chat, and they drift between frames. The guide asks for a solid `#FF00FF` background, a strict grid, big canvases and chunky pixels, and the import script does the exact sizing. Expect to re-roll some sheets, especially animation frames. A fallback for any creature is a **single idle frame** and the code animates it.
- **Style consistency** across ~15 conversations is the real risk. The style bible is pasted at the start of each batch for that reason, and each batch should be done in **one chat** where the earlier sheets are visible.
- **Audio** cannot come from image tools. See the guide for the options.
