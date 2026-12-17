# Hollowroot: instructions for ChatGPT (art and sound)

*For Fadi. You paste parts of this file into ChatGPT, one **batch** per message, and give me (Claude) the files it makes. Everything is written so you do not have to understand it. The grey "paste this" blocks are for ChatGPT, the plain text around them is for you.*

---

## Part A. How to do this (read this first, it takes 3 minutes)

**What you are doing.** The game currently draws all of its pictures with code (coloured boxes and shapes). These instructions make ChatGPT draw the real pixel art. I turn what it gives me into the exact sizes the game needs and plug it in.

**Be honest about expectations.**
- ChatGPT's image maker is good at pretty pixel-art pictures but **bad at exact sizes, perfect pixels, and keeping the same character identical across animation frames**. That is why every batch asks for big images with a flat magenta background and a strict grid. I do the exact sizing, cutting and cleaning afterwards with a script. Some batches will need a retry. That is normal.
- **ChatGPT cannot reliably make music or sound files.** The two audio batches at the end are written so you can try, but if ChatGPT says it cannot produce audio files, do not fight it. Tell me and I will make the sound effects here with our sound tools, and we can pick a music tool for the soundtrack. Also check the licence of anything an AI music tool makes before you sell the game.
- Everything must be original. The instructions tell ChatGPT that. If it ever gives you something that looks like a famous character or game, tell me and re-roll it.

**How to work, step by step**
1. Open a **new chat** in ChatGPT for each batch group (or keep one chat per group, see the table below). **Use the same chat for all batches of one group** so ChatGPT can see its earlier pictures and keep the style.
2. In the first message of each chat, paste the **Style Bible** (Part B). Then paste the batch text. Send.
3. When pictures come back, look at them with the **"What to check"** list under the batch. If something is wrong, reply to ChatGPT with the fix in plain words ("the tail is too small", "make the pixels chunkier", "background must be flat pink #FF00FF"). It will redo it.
4. When a picture is good, **download it** (click the picture, then the download button) and **rename the file** exactly as the batch says (for example `tiles_nature_1.png`).
5. **Give me the files:** drop them in this project chat (or in this thread), a whole batch in one message, and write "batch 4 files". I put them in `/art/...`, cut and scale them, drop them into the game, and send you a new test build. I will tell you if something needs a redo.
6. Do the batches **in order** the first time (batch 1 is a small test so we find problems cheaply). After batch 1 come back to me before doing the rest.

**The chats**

| Chat | Batches | Why together |
|---|---|---|
| Chat 1 | 1 | Test |
| Chat 2 | 2, 3, 4 | World blocks and furniture |
| Chat 3 | 5, 6, 7, 8, 9, 10, 11 | Characters, monsters, boss (these must match) |
| Chat 4 | 12, 13, 14 | Item icons |
| Chat 5 | 15, 16, 17 | Interface, effects, backgrounds |
| Chat 6 | 18, 19 | Sound |

**Rough amount of work:** about 19 batches, around 60 to 90 generated sheets, with retries more. It is a lot. If you want to stop early, the order is by importance: 1-4 (blocks and furniture), 5-8 (player and monsters), 11 (boss), 12-14 (icons) give the game a real look. Interface, effects, backgrounds and sound can wait or come later.

**Everything the game needs is listed in `ART_ASSET_INVENTORY.md`** (the technical list). This guide is the version for ChatGPT.

---

## Part B. The Style Bible (paste at the top of every new chat)


### HOLLOWROOT STYLE BIBLE (paste this at the top of every new chat)

You are the art department for a 2D side-view sandbox adventure game called **Hollowroot**. Everything you make must be **completely original**: do not copy, imitate or reference any existing game, character, creature, logo or franchise, and do not use any real brand. Invent the designs from the descriptions I give you.

**The world.** A warm, slightly melancholy fairy-tale forest world at **sunset**. Think: low golden sun, long violet shadows, glowing amber windows of light between huge ancient trees, teal-green leaves, mossy old wood, cosy and a little mysterious. Underground it turns into blue-violet caves with glowing crystals and bioluminescent teal mushrooms. A creeping grey-violet "Blight" (dead, ashy roots) is the threat, and a giant ancient tree-spirit, the Grove Guardian, is the first boss. The mood is "adventure and cosy wonder with a hint of sadness", not horror and not grimdark.

**Pixel-art rules (follow strictly):**
1. **Real pixel art look.** Chunky, clearly visible square pixels. Hard edges. **No anti-aliasing, no blur, no smooth gradients, no soft glows, no painterly brush strokes, no photo or 3D look, no noise texture.** Colour changes happen in clean steps (shading bands of 3 to 5 tones). Dithering only if I ask for it.
2. **Small palette.** Each sprite uses at most about 12 colours, each tile at most about 8, all taken from the palette below (slight shifts are fine). Every material has 4 tones: shadow, base, light, highlight.
3. **Light comes from the top-left.** Top and left edges are lighter, bottom and right edges are darker.
4. **Outlines.** Characters, monsters, items and furniture have a **1-pixel dark outline** that is NOT pure black: use a very dark version of the object's own colour (for example dark brown around an orange fox). Tiles (blocks) have **no outline**, only the lighter top-left edge and darker bottom-right edge.
5. **Silhouette first.** Every creature must be recognisable as a solid black silhouette. Exaggerate the one or two key features (the fox's tail, the elk's antlers).
6. **Cute-but-sturdy proportions.** Characters and monsters have slightly big heads and eyes (about one third of the body height for people), simple shapes, friendly faces even on enemies. No gore, no blood.
7. **Everything faces RIGHT** (side view), unless I say otherwise. The game mirrors it for left.
8. **Backgrounds of the pictures you give me.** Always a **flat solid pure magenta `#FF00FF`** background (not transparent, not a checkerboard, no shadow on the floor, no gradient). I will remove the magenta myself. Never use magenta `#FF00FF` inside the artwork.
9. **Grid layout.** When I ask for a sheet, make equal-size cells in rows and columns with **no grid lines, no labels, no text, no borders, no numbers, no signature** in the image. Each sprite sits **centred in its cell with the same baseline** (feet or bottom of the object at the same height in every cell), and no part of a sprite may cross into the next cell.
10. **Size.** The exact pixel size is not important to you, I will scale your image down with nearest-neighbour. What matters: **equal cells, chunky pixels (each pixel is a clear block), crisp edges, consistent style between sheets.** If you can run Python, build the sheet by placing each frame in exact equal cells.
11. **No lighting effects in the art.** Do not paint night versions, cast shadows on the ground, glow halos, light rays or vignettes, unless the asset description says so. The game does lighting itself.

**Colour palette (use these, mix as needed):**

| Role | Hex colours (dark to light) |
|---|---|
| Outline darks | `#1b1420` `#2a2030` `#3a2a2a` |
| Earth / dirt | `#4a2f20` `#6a4329` `#80553a` `#9c6a47` |
| Stone | `#4c4f58` `#6a6e76` `#80848c` `#a0a4ac` |
| Grass and leaves | `#1f5f2e` `#2f8f3a` `#4fb43c` `#7ccf5a` |
| Wood | `#4a2f1c` `#6b4a2b` `#a8763a` `#e0b070` |
| Sunset sky | `#3f4a8a` `#6a4a8a` `#d9507a` `#ff6a5a` `#ff8a50` `#ffcf6a` `#fff1a0` |
| Cave blues and violets | `#0d1330` `#1d2350` `#3c4a8a` `#5a5f8c` |
| Skin | `#c8956a` `#f1c27d` `#ffe0b0` |
| Ember fire | `#c8401a` `#ff8a2a` `#ffcf3a` `#fff1a0` |
| Mushroom glow | `#35d8b8` `#6ff2d8` `#c870f0` `#c9b8e8` |
| Crystal | `#3a90c8` `#7ff0ff` `#d8f8ff` |
| Amber / ancient magic | `#8a5a12` `#ffb040` `#ffd27a` |
| Metals | copper `#d9803a`, iron `#a8a8b0` / `#c9b8a8`, silver `#cfe6f2`, gold `#f2d338` |
| The Blight (dead) | `#3e3640` `#5d5650` `#6e6a66` `#8f8a84` vein `#8c7aa0` pulse `#b06cff` core `#ff6a3a` |

Keep to this style so that sheets from different messages look like one game.


---

## Part C. The batches

Each batch has: (1) a plain note for you, (2) **PASTE TO CHATGPT** text, (3) the file names to save as, (4) a checklist.

**Reading the sheet sizes.** "Cell" = the box one sprite sits in. "Game size" = what the final sprite will be in the game (in pixels). You can tell ChatGPT to make cells any big size as long as they are all equal, and the **proportions** of a cell must match the game size (for example a 16 x 16 tile means square cells; a 48 x 32 fox cell means 3 : 2). I give a "suggested canvas" for each sheet.


### Batch 1. Test batch (do this alone, then come back to me)

*Plain note:* a small test to see how well ChatGPT follows the rules. 3 blocks and 1 fox. If this works we continue; if not I adjust the instructions. Takes 10 minutes.

**PASTE TO CHATGPT**

> Make **two** images following the style bible above.
>
> **Image 1, file name `test_tiles.png`:** a sheet of 3 rows x 4 columns of square cells (each cell one block tile, game size 16 x 16 pixels; suggested canvas 512 x 384, cell 128 x 128, so every game pixel is an 8 x 8 block). Each row is one material shown as **4 variations** (small differences, same material). Blocks fill the whole cell completely and must look seamless when repeated next to each other. Row 1: **dirt**, warm brown packed earth, small darker clods and a few pebbles. Row 2: **grass block**, the same dirt body, with the top 4 pixel rows being bright leafy grass whose ragged blades hang over the dirt. Row 3: **stone**, cool grey rock with a few darker cracks and lighter chips. No outlines on blocks, only a lighter top-left edge and a darker bottom-right edge. Background not needed: blocks fill their cells.
>
> **Image 2, file name `test_fox.png`:** a sprite sheet of one animal, **4 columns x 2 rows**, cell game size 48 x 32 pixels (suggested canvas 768 x 256, cell 192 x 128, solid magenta #FF00FF background). The creature is the **Ember Fox**: a small side-view fox facing right, orange body `#e8782a`, cream belly and muzzle `#f6e3c4`, a big bushy tail with a cream-white tip `#fff2dc`, dark brown legs `#6b3416`, pointy ears, small black eye and nose, a couple of tiny ember sparks near the tail tip. Slightly big head, friendly face, 1-pixel dark brown outline. **Row 1:** 4 frames of an idle loop (standing, tail swaying, an ear twitch). **Row 2:** 4 frames of a trot cycle (legs move, same size and same ground line in every frame). The fox must look like the **same** fox in all 8 frames, with feet on the same baseline.

**Save as:** `test_tiles.png`, `test_fox.png`.

**What to check:** blocks fill their whole square and the 4 variations look like the same material; real chunky pixels, no blur; the fox is the same in every frame, faces right, has a white tail tip; background is flat pink-magenta.


### Batch 2. Natural blocks and ores (16 tiles)

*Plain note:* the ground, ores, the dead Blight blocks and the boss-arena blocks. Two sheets of 8 rows. Each row is one block with 4 small variations.

**PASTE TO CHATGPT**

> Make **two sheets**. Each sheet has **8 rows x 4 columns** of square cells (game size 16 x 16 pixels per cell, suggested canvas 512 x 1024, cell 128 x 128, each game pixel = 8 x 8 block). **Each row is one block type shown as 4 variations** (same material, small differences in specks, cracks and colour clusters; they must be able to sit randomly next to each other without looking wrong). Blocks fill their whole cell and **tile seamlessly** (left edge continues into the right edge, top into bottom) unless a note says they are see-through. No outlines on blocks; lighter top-left edge, darker bottom-right edge. **Blocks that are "see-through" (torch, lantern and similar) use a flat magenta #FF00FF background.** Rows from top to bottom:
>
> **Sheet 1 (file `tiles_natural_1.png`):**
> 1. **Dirt** (`dirt`): Warm brown packed earth with small darker clods and a few tiny pebbles. Plain, no outline.
> 2. **Grass** (`grass`): Same dirt body, but the top 3-5 pixel rows are bright leafy grass with uneven, ragged blades hanging a little over the dirt. Grass must start exactly at the top edge so it lines up with the grass next to it.
> 3. **Stone** (`stone`): Cool grey rock with a few darker cracks and lighter chips. Not too busy so ores read clearly on top of it.
> 4. **Copper Ore** (`copper_ore`): The stone tile with 4-6 small chunky clusters of orange-copper crystals.
> 5. **Iron Ore** (`iron_ore`): The stone tile with clusters of pale warm-grey/beige metal flecks.
> 6. **Gold Ore** (`gold_ore`): The stone tile with bright yellow gold nuggets, a couple of pixels of white shine.
> 7. **Lumen Crystal** (`lumen_ore`): The stone tile with glowing cyan crystal shards (this one gives light, so make the crystals bright and clean).
> 8. **Torch** (`torch`): A wall torch on a magenta #FF00FF (see-through) background: a short brown wooden stick in the lower half, a small teardrop flame on top (yellow centre, orange rim). Magenta (see-through) everywhere else. The 4 variants can be 4 flame shapes (they are used as animation-ready alternates).
>
> **Sheet 2 (file `tiles_natural_2.png`):**
> 1. **Bedrock** (`bedrock`): Almost black purple-grey rock, uneven, with faint lighter edges. Unbreakable bottom of the world.
> 2. **Blight Root** (`blight_root`): Dull grey, dead, root-tangled earth (colour #6e6a66) with thin grey-violet veins (#8c7aa0) running through it like roots. Sad and lifeless, NOT sparkly, no ore look.
> 3. **Blighted Grass** (`blight_grass`): Like grass but dead: ash-grey blades (#8f8a84) on a grey base (#5d5650).
> 4. **Blight Heart** (`blight_heart`): A knotted dark violet-grey growth with a glowing ring (#b06cff) around a hot orange-red core (#ff6a3a). Looks alive and slightly creepy. Fills the whole tile.
> 5. **Ancient Root** (`ancient_root`): Dark brown thick old tree roots crossing each other, mossy highlights. Used for the arena floor.
> 6. **Ruin Brick** (`ruin_brick`): Weathered green-grey stone bricks with moss in the cracks.
> 7. **Root Stone** (`root_stone`): Dark teal stone (#3c4a48) with glowing mint-green (#7ff0c8) root-like veins.
> 8. **Guardian Seal** (`guardian_seal`): Dark brown carved stone (#4e3a26) with a glowing amber (#ffb040) rune/circle in the middle.
>
> Keep the rock under all ores the **same grey stone** as the stone block so they read as "ore in rock".

**Save as:** `tiles_natural_1.png`, `tiles_natural_2.png`.

**What to check:** 8 rows x 4 columns; each ore is clearly the stone with coloured crystals; the Blight blocks look dead and grey (not sparkly); the torch is on magenta.


### Batch 3. Trees, mushroom cave and building blocks (26 tiles)

*Plain note:* tree parts (trunk, leaves), glowing mushroom cave blocks, and the 15 craftable building blocks. Three sheets (8, 8 and 10 rows).

**PASTE TO CHATGPT**

> Same rules as before (rows = block types with 4 variations each, 4 columns, cells game size 16 x 16, suggested cell 128 x 128, tile-able, no outlines, magenta background where see-through). Make **three sheets**. Rows from top to bottom:
>
> **Sheet 3 (file `tiles_nature_trees_mushroom.png`, 8 rows):**
> 1. **Amber Lantern** (`amber_lantern`): A hanging lantern: small dark iron cage with a glowing amber flame inside, tiny chain on top. Magenta (see-through) background.
> 2. **Tree Trunk** (`log`): A tree trunk piece, 10 pixels wide, centred in the tile (3 px magenta see-through on each side). Brown bark with vertical dark lines; lighter on the left, darker on the right. Must stack vertically without a seam.
> 3. **Leaves** (`leaves`): A bushy leaf block, fills the tile but with ragged edges and a few magenta see-through gaps. Mixed greens (#2f8f3a base, lighter and darker leaf clumps).
> 4. **Wood Block** (`plank`): Light warm wooden planks (#b8864e), horizontal boards with darker seams and tiny nail dots.
> 5. **Spore Stone** (`mush_stone`): Cool blue-violet stone (#5a5f8c) with tiny pale speckles.
> 6. **Glow Moss** (`mush_grass`): Mushroom-cave "grass": blue-violet stone (#4a4470) topped with 3-5 rows of glowing teal moss (#35d8b8), tiny bright spore dots. Gives a little light.
> 7. **Glow Mushroom** (`glow_mushroom`): A small glowing mushroom standing on the bottom of the tile: pale stem, round teal cap (#6ff2d8) with a few violet spots. Magenta (see-through) background.
> 8. **Giant Mushroom Stem** (`mush_stalk`): A giant mushroom stalk piece: pale lilac (#c9b8e8), 6 px wide, centred, soft vertical shading. Magenta (see-through) on both sides. Stacks vertically.
>
> **Sheet 4 (file `tiles_building_1.png`, 8 rows):**
> 1. **Giant Mushroom Cap** (`mush_cap`): A giant mushroom cap block that fills the tile: teal (#3ad0c8) with violet (#c870f0) spots.
> 2. **Silver Ore** (`silver_ore`): The stone tile with clusters of pale blue-white silver crystals.
> 3. **Stone Brick** (`stone_brick`): Grey brick wall block (#8a8e96), neat bricks with darker mortar.
> 4. **Mossy Stone Brick** (`mossy_brick`): Grey-green bricks (#6f8a6a) with moss patches.
> 5. **Copper Brick** (`copper_brick`): Orange-copper metal bricks (#d9803a) with shiny highlights.
> 6. **Iron Brick** (`iron_brick`): Cool grey steel bricks (#a8a8b0) with rivets.
> 7. **Silver Brick** (`silver_brick`): Pale blue-silver bricks (#cfe3ee), very clean and shiny.
> 8. **Gold Brick** (`gold_brick`): Golden yellow bricks (#f2d338) with white sparkle pixels.
>
> **Sheet 5 (file `tiles_building_2.png`, 10 rows):**
> 1. **Dark Wood Block** (`dark_plank`): Dark brown planks (#5a3a22).
> 2. **Pale Wood Block** (`pale_plank`): Pale sandy planks (#d8c090).
> 3. **Glow Wood Block** (`glow_plank`): Teal-green planks (#5ad8c0) that look softly luminous, light-teal grain.
> 4. **Amber Block** (`amber_block`): Solid amber/honey block (#e8a838), glossy, bright inner glow.
> 5. **Lumen Brick** (`lumen_brick`): Cyan glowing bricks (#5ad0e8).
> 6. **Slime Block** (`slime_block`): Bouncy green jelly cube (#6fd36f), glossy shine at top-left, slightly see-through look.
> 7. **Spore Brick** (`spore_brick`): Violet-grey bricks (#6a6fa0) with little spore dots.
> 8. **Sunstone Block** (`sunstone_block`): Warm yellow-white glowing stone (#ffe27a), like a sun-coloured gem block.
> 9. **Midnight Brick** (`obsidian_brick`): Near-black purple glassy bricks (#2a2438) with faint violet highlights.
> 10. **Pale Brick** (`bone_brick`): Off-white bone-coloured bricks (#e8e0d0), with tiny cracks.
>
> The tree trunk must connect vertically with itself with no visible seam. The leaves must look good when many are placed in a big clump. All planks follow the same wood-plank construction (boards with seams) in different colours; all bricks follow the same brick pattern in different colours, so a house built from several looks neat.

**Save as:** `tiles_nature_trees_mushroom.png`, `tiles_building_1.png`, `tiles_building_2.png`.

**What to check:** trunk 10 pixels wide and centred, leaves ragged on the edges, mushrooms see-through on magenta, bricks and planks clearly different from each other.


### Batch 4. Furniture and crafting stations (38 images)

*Plain note:* everything you can place in a house. Bigger things are several blocks wide and tall. Two sheets.

**PASTE TO CHATGPT**

> Make **two sheets** of furniture sprites, side view, facing right where it matters, on a flat magenta #FF00FF background. Each object sits **in its own cell, bottom-aligned on the same floor line, with a 1-pixel dark outline** (a dark version of its own colour). **Game size of an object = width x height in tiles, one tile = 16 pixels.** Draw each in a cell sized exactly that shape (suggested scale: 1 game pixel = 6 x 6 pixels). Cells in a row are separated by empty magenta space so nothing touches. Same wood, same style across the whole set: warm cosy forest-cabin furniture with chunky pixels.
>

> 1. **workbench__idle** = 2 x 1 tiles (32 x 16 game pixels): Wooden crafting bench: thick light-wood top, two dark legs, a small iron vise on top.
> 2. **furnace__idle** = 3 x 2 tiles (48 x 32 game pixels): Grey stone furnace with a glowing fire opening (orange/yellow) and a small chimney.
> 3. **anvil__idle** = 2 x 1 tiles (32 x 16 game pixels): Dark iron anvil on a squat base, light top edge.
> 4. **chest__idle** = 2 x 2 tiles (32 x 32 game pixels): Wooden chest with iron corner bands and a gold latch. Closed.
> 5. **table__idle** = 3 x 2 tiles (48 x 32 game pixels): Wooden table, thick top, two legs.
> 6. **chair__idle** = 1 x 2 tiles (16 x 32 game pixels): Simple wooden chair, tall back, faces right.
> 7. **bed__idle** = 4 x 2 tiles (64 x 32 game pixels): Bed with wooden frame, red blanket, white pillow on the left.
> 8. **door__closed** = 1 x 3 tiles (16 x 48 game pixels): Wooden door with panels and a gold knob. (Closed: fills the cell column. Open: a thin door edge seen from the side, left of the cell.)
> 9. **door__open** = 1 x 3 tiles (16 x 48 game pixels): OPEN state of the door above: the door swung open seen edge-on, a thin 3-pixel wooden edge on the left side of the cell, the rest magenta (see-through).
> 10. **alchemy_table__idle** = 3 x 2 tiles (48 x 32 game pixels): Table (same shape as the table) with glass flasks of green liquid on top, mint-green tint.
> 11. **cooking_pot__idle** = 2 x 2 tiles (32 x 32 game pixels): Iron pot hanging over a small fire (same shape as furnace). Warm stone-beige tint.
> 12. **sawmill__idle** = 3 x 2 tiles (48 x 32 game pixels): Workbench-shaped saw station with a round saw blade on top, pale-wood tint.
> 13. **iron_chest__idle** = 2 x 2 tiles (32 x 32 game pixels): Chest with grey iron body.
> 14. **gold_chest__idle** = 2 x 2 tiles (32 x 32 game pixels): Chest with golden body and bright gold trim.
> 15. **mushroom_chest__idle** = 2 x 2 tiles (32 x 32 game pixels): Chest in mushroom-teal wood with a small violet-spotted cap on the lid.
> 16. **iron_door__closed** = 1 x 3 tiles (16 x 48 game pixels): Door in riveted iron plates.
> 17. **iron_door__open** = 1 x 3 tiles (16 x 48 game pixels): OPEN state of the door above: the door swung open seen edge-on, a thin 3-pixel wooden edge on the left side of the cell, the rest magenta (see-through).
> 18. **gold_door__closed** = 1 x 3 tiles (16 x 48 game pixels): Door in gold with panels.
> 19. **gold_door__open** = 1 x 3 tiles (16 x 48 game pixels): OPEN state of the door above: the door swung open seen edge-on, a thin 3-pixel wooden edge on the left side of the cell, the rest magenta (see-through).
> 20. **mushroom_door__closed** = 1 x 3 tiles (16 x 48 game pixels): Door made of teal mushroom wood.
> 21. **mushroom_door__open** = 1 x 3 tiles (16 x 48 game pixels): OPEN state of the door above: the door swung open seen edge-on, a thin 3-pixel wooden edge on the left side of the cell, the rest magenta (see-through).
> 22. **stone_table__idle** = 3 x 2 tiles (48 x 32 game pixels): Table carved from grey stone.
> 23. **mushroom_table__idle** = 3 x 2 tiles (48 x 32 game pixels): Table in teal mushroom wood.
> 24. **stone_chair__idle** = 1 x 2 tiles (16 x 32 game pixels): Chair carved from grey stone.
> 25. **mushroom_chair__idle** = 1 x 2 tiles (16 x 32 game pixels): Chair in teal mushroom wood.
> 26. **blue_bed__idle** = 4 x 2 tiles (64 x 32 game pixels): Same as bed but blue blanket.
> 27. **bookcase__idle** = 3 x 4 tiles (48 x 64 game pixels): Tall wooden bookcase, 4 shelves filled with colourful books.
> 28. **dresser__idle** = 3 x 2 tiles (48 x 32 game pixels): Wooden dresser, 3 drawers with round gold knobs.
> 29. **grandfather_clock__idle** = 2 x 4 tiles (32 x 64 game pixels): Tall clock in dark wood with a round gold-rimmed face and pendulum.
> 30. **piano__idle** = 3 x 2 tiles (48 x 32 game pixels): Black upright piano with white keys and a small stool-less front.
> 31. **sofa__idle** = 3 x 2 tiles (48 x 32 game pixels): Red cushioned sofa with wooden feet.
> 32. **bench__idle** = 3 x 1 tiles (48 x 16 game pixels): Long simple wooden bench.
> 33. **stool__idle** = 1 x 1 tiles (16 x 16 game pixels): Small round-top wooden stool.
> 34. **candelabra__idle** = 1 x 2 tiles (16 x 32 game pixels): Gold candelabra with 3 lit candles. Gives light.
> 35. **lamp_post__idle** = 1 x 4 tiles (16 x 64 game pixels): Iron lamp post with a glowing warm-yellow lamp on top. Gives light.
> 36. **glow_lantern__idle** = 1 x 2 tiles (16 x 32 game pixels): Teal glowing mushroom lantern. Gives light.
> 37. **campfire__idle** = 3 x 1 tiles (48 x 16 game pixels): Small campfire: crossed logs and a lively orange flame. Gives light.
> 38. **amber_lamp__idle** = 1 x 2 tiles (16 x 32 game pixels): Hanging amber glass lamp with a warm glow. Gives light.
>
> Put objects **1 to 19 on sheet 1 (file `objects_1.png`)** and **20 to 38 on sheet 2 (file `objects_2.png`)**, in the order above, left to right in rows, one object per cell, each cell sized for the biggest object in that row. Also tell me the list of names in the order you drew them.

**Save as:** `objects_1.png`, `objects_2.png`.

**What to check:** every piece the right shape (the bed is 4 wide and 2 tall, the bookcase 3 wide and 4 tall), the tinted variants (iron chest, gold chest, mushroom door...) clearly look like the same family as their wooden originals, lit objects (campfire, lamp) look warm.


### Batch 5. The player character

*Plain note:* the hero. The body and the arm are separate pictures because the arm swings toward your mouse. The shirt is grey so the game can colour it differently for each of the 4 players.

**PASTE TO CHATGPT**

> Make **two images** (style bible above).
>
> **Image 1, file `player_body.png`:** a sprite sheet of a young explorer without the right arm, side view facing right, **6 columns x 5 rows**, each cell **32 x 48 game pixels** (suggested cell 192 x 288, canvas 1152 x 1440, solid magenta #FF00FF background). Design: a small adventurer with a **big round head (about one third of the height)**, messy dark-brown hair `#4a2e17` with one tuft sticking up, warm skin `#f1c27d`, big simple eyes (white with a dark pupil), a **leaf-green scarf** `#4fb43c`, a **grey shirt** painted in neutral greys only (`#e0e0e0` light, `#b0b0b0` base, `#808080` shadow; I recolour it per player), dark blue-grey trousers `#33384a`, brown boots `#241a14`, and a small tan satchel on the back. A friendly, curious look. Draw only the **left arm** hanging at the body (the other arm is a separate image). The character fills about 20 pixels of width and 42 pixels of height of the 32 x 48 cell: head top at pixel row 3 and boot soles at pixel row 44. Rows: **row 1: idle, 2 frames** (gentle breathing, cols 1-2); **row 2: run, 6 frames** (clear run cycle, arm swing, legs apart); **row 3: jump going up, 1 frame**; **row 4: falling, 1 frame**; **row 5: hurt, 1 frame** (eyes squeezed, leaning back). Unused cells stay magenta.
>
> **Image 2, file `player_arm.png`:** one arm, **16 x 8 game pixels** (draw it large, for example 256 x 128 on magenta), straight pointing **right**, sleeve in the same neutral grey `#b0b0b0` with a light skin hand `#f1c27d` at the right end, 1-pixel dark outline. The shoulder end is at the left, centred vertically.

**Save as:** `player_body.png`, `player_arm.png`.

**What to check:** the same character in all frames, feet on the same line, run cycle looks like running, shirt only grey.


### Batch 6. The guide NPC, Warden Elm

*Plain note:* the old forest keeper who teaches you the story.

**PASTE TO CHATGPT**

> One image, file `warden_elm.png`: **4 frames in one row**, each cell **32 x 56 game pixels** (suggested cell 192 x 336, canvas 768 x 336, magenta background), side view facing right. **Warden Elm** is a kind old forest keeper: tall hooded robe in mossy green `#4c6a3a` with a darker hood `#3b5530`, a gentle tan face `#d9b48a`, a long white beard `#e8e4dc`, wise small eyes, a tall wooden staff `#7a5230` held in the left hand with a bright green leaf `#7ccf5a` growing on top, and a little satchel. Feet in simple brown shoes. Frames 1-2: **idle** (slow breathing, the leaf on the staff sways a little). Frames 3-4: **talking** (head tilts, free hand raised, beard moves). Same character and same ground line in all 4 frames.

**Save as:** `warden_elm.png`.


### Batch 7. Hostile cave monsters (4)

*Plain note:* the four enemies you meet that cannot be captured. They are not scary, just pests.

**PASTE TO CHATGPT**

> Make **one sprite sheet image per creature** (style bible above), each with **6 columns x 4 rows** of equal cells, solid magenta #FF00FF background, creature facing right, **feet (or lowest point for flyers) on the same baseline near the bottom of the cell and horizontally centred in every frame**, same design in every frame. Suggested size: cell = game size x 4 (so every game pixel is a 4 x 4 block). The creature fills most of the cell but never touches the cell edges. Unused cells stay magenta. The 4 rows are: **row 1 idle (4 frames), row 2 move (6 frames), row 3 attack (4 frames: frames 1-2 wind-up, frames 3-4 strike), row 4 special (4 frames, may be empty if "none")**. Name each image `<creature id>.png` as given. Do each creature as a separate image, one after another. If you can not manage all frames, do at least row 1 frame 1 (idle) and row 3 (attack) first and tell me.
>
> **Green Slime** (`slime`), cell **32 x 24 game pixels**, hitbox 24 x 16.
> Look: Facing right (but nearly symmetric). A dome-shaped jelly blob, green #4fc46a, darker green outline/bottom #2a7a3e, a glossy light-green shine spot #a6f0b0 on the top-left, two small dark eyes with white glints.
> Personality: Hostile, simple, bouncy. Not cute-evil, just a pest.
> Row 1 (idle, 4 frames): gentle squish breathing, 4 frames. Row 2 (move, 6 frames): hop cycle: crouch, stretch up in air, land squash, 6 frames. Row 3 (attack, 4 frames): frames 1-2: crouch/lean back; 3-4: lunge forward stretched. Row 4 (special, 4 frames): none (leave empty).
>
> **Hollow Husk** (`hollow_husk`), cell **40 x 48 game pixels**, hitbox 20 x 40.
> Look: Facing right. A tall hunched humanoid made of dry bark and moss-green hollow husk (#6b7a5a, dark #3d4733), arms stretched forward like it is sleepwalking, a dark hollow gap in the chest, two small glowing yellow eyes #ffd24a. Ragged. Legs thick and stumpy.
> Personality: Hostile, slow, relentless, sad rather than evil (it is a hollowed-out forest spirit).
> Row 1 (idle, 4 frames): swaying slightly, 4 frames. Row 2 (move, 6 frames): shuffling walk cycle, 6 frames. Row 3 (attack, 4 frames): frames 1-2: arms pull back; 3-4: arms swipe forward. Row 4 (special, 4 frames): none.
>
> **Cave Bat** (`cave_bat`), cell **40 x 32 game pixels**, hitbox 18 x 12.
> Look: Facing right. A small bat, body purple-grey #55496b, wings darker #3a3050 with finger bones visible, pointed ears, tiny red eyes #ff5a5a.
> Personality: Hostile, jittery, fast.
> Row 1 (idle, 4 frames): hovering with slow flaps, 4 frames. Row 2 (move, 6 frames): fast flapping flight, 6 frames (wings up, mid, down, mid...). Row 3 (attack, 4 frames): frames 1-2: wings pulled back, fangs out; 3-4: dive-bite forward. Row 4 (special, 4 frames): none.
>
> **Moss Crawler** (`moss_crawler`), cell **40 x 24 game pixels**, hitbox 28 x 16.
> Look: Facing right. A flat beetle-like crawler, body moss green #5a7a3a, darker stripes #35491f across the back, 3 thin legs per side, small dark head at the front with a yellow-green eye #e8ff6a.
> Personality: Hostile, slow, lurks on the ground.
> Row 1 (idle, 4 frames): legs twitch, 4 frames. Row 2 (move, 6 frames): crawl cycle, 6 frames. Row 3 (attack, 4 frames): frames 1-2: rears front end up; 3-4: lunge forward. Row 4 (special, 4 frames): none.
>

**Save as:** `slime.png`, `hollow_husk.png`, `cave_bat.png`, `moss_crawler.png`.

**What to check:** same creature in all frames; silhouette readable; colours match the description; the special row shows the named action; magenta background; nothing cut off at the cell edges.


### Batch 8. Capturable monsters, part 1 (4)

*Plain note:* the first four you can capture and keep. These are the stars of the game, so make them charming.

**PASTE TO CHATGPT**

> Make **one sprite sheet image per creature** (style bible above), each with **6 columns x 4 rows** of equal cells, solid magenta #FF00FF background, creature facing right, **feet (or lowest point for flyers) on the same baseline near the bottom of the cell and horizontally centred in every frame**, same design in every frame. Suggested size: cell = game size x 4 (so every game pixel is a 4 x 4 block). The creature fills most of the cell but never touches the cell edges. Unused cells stay magenta. The 4 rows are: **row 1 idle (4 frames), row 2 move (6 frames), row 3 attack (4 frames: frames 1-2 wind-up, frames 3-4 strike), row 4 special (4 frames, may be empty if "none")**. Name each image `<creature id>.png` as given. Do each creature as a separate image, one after another. If you can not manage all frames, do at least row 1 frame 1 (idle) and row 3 (attack) first and tell me.
>
> **Ember Fox** (`ember_fox`), cell **48 x 32 game pixels**, hitbox 26 x 18.
> Look: Side view facing RIGHT. A small fox, orange body #e8782a, cream belly and muzzle #f6e3c4, a big bushy tail with a cream-white tip #fff2dc, dark brown legs #6b3416, pointy ears, tiny black eye and nose. Little ember glints near the tail.
> Personality: Playful, a bit sleepy. Sneezes embers, chases its own tail, pounces.
> Row 1 (idle, 4 frames): sits/stands, tail sways, ears twitch (4 frames). Row 2 (move, 6 frames): trot cycle, 6 frames. Row 3 (attack, 4 frames): frames 1-2: mouth opens and a fire glow builds in front of the mouth; frames 3-4: fire breath spraying forward (fire effect can be part of the frame). Row 4 (special, 4 frames): sneeze (head jerks, tiny sparks), 4 frames.
>
> **Burrow Mole** (`burrow_mole`), cell **40 x 24 game pixels**, hitbox 22 x 14.
> Look: Facing right. A chubby mole, brown fur #6b5445, lighter belly #a98a73, pink star-less snout #e58a9a, huge pale digging claws #e8e0c8, tiny eyes.
> Personality: Curious, hardworking, a little grumpy. Sniffs the air, peeks out of the ground.
> Row 1 (idle, 4 frames): nose sniffing, 4 frames. Row 2 (move, 6 frames): waddle walk, 6 frames. Row 3 (attack, 4 frames): frames 1-2: claws raised; 3-4: claw swipe forward. Row 4 (special, 4 frames): digging: claws scooping and dirt flying, 4 frames (loops).
>
> **Glow Moth** (`glow_moth`), cell **32 x 32 game pixels**, hitbox 16 x 14.
> Look: Facing right, flying. Soft cream furry body #e8e4c8, big pale-cyan wings #9fe8ff with light edges #d8f8ff, two antennae ending in small glowing dots #bff6ff. Do NOT draw the big halo glow, the game adds that.
> Personality: Dreamy and shy. Loops through the air, bonks into lamps.
> Row 1 (idle, 4 frames): hovering, wings slowly beating, 4 frames. Row 2 (move, 6 frames): flying flap cycle, 6 frames. Row 3 (attack, 4 frames): wings fanned out bright, 2 frames (then 2 empty). Row 4 (special, 4 frames): flare: wings wide open and body bright white-cyan, 4 frames.
>
> **Moss Elk** (`moss_elk`), cell **64 x 56 game pixels**, hitbox 44 x 34.
> Look: Facing right. A large gentle elk. Brown body #8a6a45, cream belly #c8a878, thick moss growing on its back and shoulders (greens #5aa046 and #3b7a32), long neck, bone-white antlers #d8c8a0 with moss tufts on them, small dark eye, cream muzzle. Leave a flat spot on the back middle where a rider can sit.
> Personality: Calm, friendly, a bit sleepy. Grazes, yawns, naps. A mount.
> Row 1 (idle, 4 frames): standing, breathing, ear flick, 4 frames. Row 2 (move, 6 frames): walk cycle, 6 frames (it also runs fast, so make a clear gallop-ish walk). Row 3 (attack, 4 frames): kick: frames 1-2 front rears back; 3-4 kicks forward. Row 4 (special, 4 frames): graze: head lowers to the grass and rises, 4 frames.
>

**Save as:** `ember_fox.png`, `burrow_mole.png`, `glow_moth.png`, `moss_elk.png`.

**What to check:** same creature in all frames; silhouette readable; colours match the description; the special row shows the named action; magenta background; nothing cut off at the cell edges.


### Batch 9. Capturable monsters, part 2 (4) and the Sapling

*Plain note:* the other four capturable monsters, plus the small tree minion that the boss summons.

**PASTE TO CHATGPT**

> Make **one sprite sheet image per creature** (style bible above), each with **6 columns x 4 rows** of equal cells, solid magenta #FF00FF background, creature facing right, **feet (or lowest point for flyers) on the same baseline near the bottom of the cell and horizontally centred in every frame**, same design in every frame. Suggested size: cell = game size x 4 (so every game pixel is a 4 x 4 block). The creature fills most of the cell but never touches the cell edges. Unused cells stay magenta. The 4 rows are: **row 1 idle (4 frames), row 2 move (6 frames), row 3 attack (4 frames: frames 1-2 wind-up, frames 3-4 strike), row 4 special (4 frames, may be empty if "none")**. Name each image `<creature id>.png` as given. Do each creature as a separate image, one after another. If you can not manage all frames, do at least row 1 frame 1 (idle) and row 3 (attack) first and tell me.
>
> **Root Crawler** (`root_crawler`), cell **40 x 32 game pixels**, hitbox 30 x 18.
> Look: Facing right. A crab-like creature with a brown-orange domed shell #8a6a45, dark body #7a5a3a / #4a3420, five thin root-like legs in lime green #a8c850, a small sprout with two leaves growing from the top of the shell, one eyestalk at the front with a yellow eye #fff08a.
> Personality: Odd and playful. Flips over, wiggles, naps on ceilings. Can climb walls.
> Row 1 (idle, 4 frames): legs twitch, sprout wobbles, 4 frames. Row 2 (move, 6 frames): scuttle cycle, 6 frames. Row 3 (attack, 4 frames): frames 1-2: claws raised; 3-4: snap forward. Row 4 (special, 4 frames): climbing a wall (drawn as if on a vertical wall, facing up), 4 frames.
>
> **Shell Boar** (`shell_boar`), cell **56 x 32 game pixels**, hitbox 38 x 26.
> Look: Facing right. A stout boar, brown body #8a6a58, a mossy green shell on its back #5a8a5a with darker ridges #3a6040, cream tusks #f4efd8, pink snout #c8908a, small black eye, short legs.
> Personality: Stubborn, loud, protective. Paws the ground, snorts, rolls into its shell.
> Row 1 (idle, 4 frames): breathing, snout twitch, 4 frames. Row 2 (move, 6 frames): trot cycle, 6 frames. Row 3 (attack, 4 frames): charge: head down, legs stretched, 4 frames. Row 4 (special, 4 frames): shield: crouched under the shell, shell glowing a light cyan, 4 frames.
>
> **Spore Toad** (`spore_toad`), cell **32 x 24 game pixels**, hitbox 26 x 20.
> Look: Facing right. A round olive-green toad #7a9a4a, cream belly #d8e8a0, magenta-pink spots #c8507a on the back, two big yellow eyes #ffe05a sticking up on top of its head, wide mouth line.
> Personality: Goofy, bouncy. Croaks, hops in little dances. Landing on its back bounces you high.
> Row 1 (idle, 4 frames): breathing / throat puffing, 4 frames. Row 2 (move, 6 frames): hop cycle (crouch, jump, fall, land), 6 frames. Row 3 (attack, 4 frames): tongue lash forward, 4 frames. Row 4 (special, 4 frames): puff: body squashed flat, violet spore dots floating out, 4 frames.
>
> **Crystal Bat** (`crystal_bat`), cell **40 x 32 game pixels**, hitbox 20 x 16.
> Look: Facing right. A bat with an indigo body #5a5aa8 and purple wings #7a6ad0; cyan crystals #7ff0ff grow on its head, back and wing tips; yellow eyes #fff08a; one tiny white glint.
> Personality: Shy and sparkly. Hangs upside down, preens, makes little chime sounds. Senses ore.
> Row 1 (idle, 4 frames): hovering with slow flaps, 4 frames. Row 2 (move, 6 frames): flapping flight, 6 frames. Row 3 (attack, 4 frames): bite lunge, 4 frames. Row 4 (special, 4 frames): ping: wings wide, crystals flaring bright, 4 frames.
>
> **Guardian Sapling** (`grove_sapling`), cell **32 x 40 game pixels**, hitbox 26 x 30.
> Look: Facing right. A baby tree-spirit, a squat bark body #6b5236 with a glowing amber core in the belly #ffc060, two pale eyes #fff0b0, two small stubby root feet, three round leaf clumps on top #6fbf4a.
> Personality: Minion of the Grove Guardian. Hostile, determined, tiny.
> Row 1 (idle, 4 frames): swaying, 4 frames. Row 2 (move, 6 frames): toddle cycle, 6 frames. Row 3 (attack, 4 frames): frames 1-2: leans back; 3-4: head-butt forward. Row 4 (special, 4 frames): none.
>

**Save as:** `root_crawler.png`, `shell_boar.png`, `spore_toad.png`, `crystal_bat.png`, `grove_sapling.png`.

**What to check:** same creature in all frames; silhouette readable; colours match the description; the special row shows the named action; magenta background; nothing cut off at the cell edges.


### Batch 10. Rare variants (8) and Hollowed variants (4)

*Plain note:* rare colour versions you sometimes find in the wild, and grey "Hollowed" versions of the four enemies that appear near the Blight. Same drawings, new colours and a few new details, so use the images from batches 7 to 9 in the same chat and ask for a recolour.

**PASTE TO CHATGPT**

> For each item below, take the **exact same sprite sheet** you made earlier for that creature (same cells, same poses, same size, same frames) and **recolour it** with the new colours, keeping outline, shading steps and shapes. Return each as a new image with the file name given, same layout, flat magenta background.
>
> **Rare variants** (make them look special, a little shinier, one extra detail allowed):
> - `ember_fox__sun.png` (Sun Fox, from `ember_fox`): colours body #f2c230, belly #fff5cf, tail_tip #ffffff, dark #8a5a12. Detail: golden-yellow fox with a small sun-shaped glint on the forehead.
> - `burrow_mole__gilded.png` (Gilded Mole, from `burrow_mole`): colours body #d9b23a, belly #fff0b0, nose #ff9aaa, dark #7a5b12. Detail: gold-plated fur with shiny highlights.
> - `glow_moth__aurora.png` (Aurora Moth, from `glow_moth`): colours wing #ff9ae8, wing_edge #ffe0f8, glow #ffc8f4, body #f6e8ff. Detail: pink-violet glowing wings with sparkles.
> - `moss_elk__moonlit.png` (Moonlit Elk, from `moss_elk`): colours body #aab8e0, belly #e8f0ff, moss #8ad0ff, moss_dark #5a9ad8, antler #ffffff, dark #4a5a88. Detail: pale blue-silver elk with glowing light-blue moss, a faint crescent mark on the shoulder.
> - `root_crawler__crimson.png` (Crimson Crawler, from `root_crawler`): colours body #9a3a3a, dark #5a1e1e, root #ff9a6a, shell #b85a4a. Detail: deep red shell and bright orange roots.
> - `shell_boar__crystal.png` (Crystal Boar, from `shell_boar`): colours shell #7ae0ff, shell_dark #3a90c8, body #7a7a98. Detail: shell turned into cyan crystal facets.
> - `spore_toad__rainbow.png` (Rainbow Toad, from `spore_toad`): colours body #e86aa8, belly #fff0b0, spot #6ad8ff, spore #fff070. Detail: pink body with rainbow-coloured spots.
> - `crystal_bat__prism.png` (Prism Bat, from `crystal_bat`): colours body #a85a98, wing #d07ac0, crystal #ffd86a. Detail: purple-pink bat with golden crystals.
>
> **Hollowed variants** (the creature has been drained by the Blight: **dull ash-grey bodies, dark shadows, glowing orange eyes `#ffa630`, a few thin grey-violet root veins `#8c7aa0` crossing the body, slightly more tattered and gloomy, still not gory**):
> - `slime__hollowed.png` (Hollowed Green Slime, from `slime`): body #8a8580, shine #d0c8bc, dark #4a4440.
> - `hollow_husk__hollowed.png` (Hollowed Hollow Husk, from `hollow_husk`): body #7a7670, dark #3e3a36, eye #ffa630.
> - `moss_crawler__hollowed.png` (Hollowed Moss Crawler, from `moss_crawler`): body #7a746c, dark #45403a, eye #ffa630.
> - `cave_bat__hollowed.png` (Hollowed Cave Bat, from `cave_bat`): body #7a7470, wing #4e4844, eye #ffa630.

**Save as:** the file names above (12 files).

**What to check:** the shapes are identical to the originals; only colours and the listed details changed.


### Batch 11. The Grove Guardian (boss) and its sleeping mound

*Plain note:* the most important picture in the demo. It is a giant tree spirit that gets angrier in 3 phases. Do the easy mound first, then the 3 phase sheets. This one may need several tries. It is allowed to take longer.

**PASTE TO CHATGPT**

> **The Grove Guardian**: a colossal ancient tree-spirit, the first boss of the game. It floats; it has no legs, only a skirt of long trailing roots under the body. Design (original, do not copy any existing character): a broad **trunk body** of dark bark `#5b4630` with vertical darker grooves `#2e2418`; a **mossy green mantle** `#4f8a3a` draped over the shoulders with hanging moss strands; a **wide head** like a carved wooden mask with a **crown of branches** (4 branches, each ending in a clump of leaves `#4f8a3a`/`#6fbf4a`), two glowing **amber-yellow eyes** `#ffd27a`; a **glowing amber heart** `#ffb040` in the chest (a round glowing knot) with **cracks of amber light** `#ffb040` in the bark; two huge **root arms** with three claw-like finger roots each. Majestic, sad and angry, not a monster-movie horror. Wise old face.
>
> **Image A, file `guardian_mound.png`:** its sleeping form: a **moss-covered bark mound** (like a hill with a face hidden in it), two faint amber slits as closed eyes, 3 small branches with leaf clumps growing out of the top. Game size **224 x 160 pixels**, canvas 448 x 320 magenta background, flat bottom, side view.
>
> **Images B, C, D, files `guardian_p1.png`, `guardian_p2.png`, `guardian_p3.png`:** sprite sheets of the Guardian, each **4 columns x 4 rows** of equal square cells, cell game size **288 x 288 pixels** (suggested canvas 2048 x 2048, cell 512 x 512; chunky pixel blocks of about 2 x 2 pixels are fine for this giant), solid magenta background. The figure's body centre is in the middle of the cell and its trailing roots end about 16 cells-rows above the bottom of the cell. **P1 = "Awakened"** (calm, a few faint amber cracks, heart dim). **P2 = "Overgrowth"** (more branches and leaves, many amber cracks, heart glowing, eyes bright). **P3 = "Amber Rage"** (cracks blazing, heart blazing, eyes burning white-amber, bark scorched at the edges, small embers around). Same pose list in each sheet, **row by row**:
> - **Row 1:** four frames floating idle (roots sway left, centre, right, centre; slight bob).
> - **Row 2:** frame 1 **wind-up root slam** (both arms raised high above the head); frame 2 **slam strike** (both arms smashing down to the ground at the sides); frame 3 **wind-up vine sweep** (right arm stretched out to the right at chest level, left arm low); frame 4 **wind-up summon** (both arms spread wide and slightly raised, hands glowing amber).
> - **Row 3:** frame 1 **wind-up seed volley** (right arm raised, open palm glowing); frame 2 **roar** (arms up and out, mouth open as a dark hole, leaning back); frame 3 **charge** (leaning forward, both arms forward, rushing head first); frame 4 **exposed / kneeling** (sunk lower, chest opened to show the large glowing heart, head bowed).
> - **Row 4:** frame 1 **staggered** (slumped, eyes grey, arms hanging, cracks dim); frame 2 **burrow wind-up** (arms down and body sinking, roots spread); frames 3-4 **intro rising** (rising up out of the ground, dirt and leaves falling, eyes just waking).
> Facing right in all frames. The same design in every frame; the crown and the face must look the same everywhere.

**Save as:** `guardian_mound.png`, `guardian_p1.png`, `guardian_p2.png`, `guardian_p3.png`.

**What to check:** it is clearly the same boss in all 16 poses; phases 2 and 3 are clearly angrier (more amber light); the heart and eyes glow; arms clearly show each attack pose.


### Batches 12 to 14. Item icons (125)

*Plain note:* every item in your bag. 125 small pictures, in 6 sheets of up to 24. Each icon is 32 x 32 game pixels, so they are small, simple and very readable. Tools, weapons and staffs are drawn diagonally because the game also rotates them in your character's hand.

**PASTE TO CHATGPT (once, at the start of the item chat, after the style bible)**

> Make **icon sheets**. Each icon sits in its own **square cell** (game size 32 x 32 pixels, suggested cell 128 x 128, so every game pixel is a 4 x 4 block), on a flat magenta #FF00FF background, in rows of **6 columns x 4 rows (24 icons per sheet)**, filled row by row left to right in the order of my list. 1-pixel dark outline (a dark version of the icon's own colour), strong simple shapes that read at a glance even when small, a bright highlight pixel or two, top-left light. **Tools, melee weapons and staffs are drawn diagonally at 45 degrees: handle in the lower-left corner, blade/head/tip pointing to the upper-right corner, filling the cell about 28 pixels long.** Armor icons are shown front-facing, centred. Everything else is centred. Material tiers always keep the same colour language: **wood = warm brown `#a8763a`, copper = orange `#d9803a`, iron = pale grey `#c9b8a8`, silver = pale blue-white `#cfe6f2`, gold = yellow `#f2d338`, mushroom = teal `#6ff2d8` with violet spots, slime = green `#6fd36f`, bat = purple `#55496b`**. Items of the same type (all swords, all helmets) must share the same silhouette shape and differ in colour and a small detail, so a set looks like a family. Every icon must be clearly different from the ones next to it.
>
> Give each sheet the file name I write above its list, and **repeat the list of names in order** when you hand it over.


**Batch 12, sheet 1: file `items_1.png`** (24 icons)

> **Sheet `items_1.png`, row by row:**
> 1. `copper_pickaxe` **Copper Pickaxe**, main colour `#d9803a`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 2. `copper_axe` **Copper Axe**, main colour `#d9803a`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 3. `iron_pickaxe` **Iron Pickaxe**, main colour `#c9b8a8`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 4. `iron_axe` **Iron Axe**, main colour `#c9b8a8`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 5. `gold_pickaxe` **Gold Pickaxe**, main colour `#f2d338`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 6. `gold_axe` **Gold Axe**, main colour `#f2d338`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 7. `silver_pickaxe` **Silver Pickaxe**, main colour `#d8ecf6`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 8. `silver_axe` **Silver Axe**, main colour `#d8ecf6`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 9. `mushroom_pickaxe` **Glowcap Pickaxe**, main colour `#6ff2d8`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 10. `mushroom_axe` **Glowcap Axe**, main colour `#6ff2d8`: pickaxe or axe diagonal (pickaxes have a pointed curved head, axes a broad blade); the head colour is the item colour, wooden handle.
> 11. `copper_sword` **Copper Sword**, main colour `#d9a066`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 12. `wooden_spear` **Wooden Spear**, main colour `#c9b48a`: plain wooden spear with a sharpened tip.
> 13. `thornroot_blade` **Thornroot Blade**, main colour `#c98a3a`: a sword grown from a twisting root with thorns. Effect flavour: A blade of living root
> 14. `iron_sword` **Iron Sword**, main colour `#c9b8a8`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 15. `gold_sword` **Gold Sword**, main colour `#f2d338`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 16. `iron_spear` **Iron Spear**, main colour `#c9b8a8`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 17. `gold_spear` **Gold Spear**, main colour `#f2d338`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 18. `wood_sword` **Wooden Sword**, main colour `#c9a066`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 19. `copper_dagger` **Copper Dagger**, main colour `#d9803a`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Fast, short reach
> 20. `iron_dagger` **Iron Dagger**, main colour `#c9b8a8`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Fast, short reach
> 21. `silver_dagger` **Silver Dagger**, main colour `#d8ecf6`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Fast, short reach
> 22. `gold_dagger` **Gold Dagger**, main colour `#f2d338`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Very fast, short reach
> 23. `silver_sword` **Silver Sword**, main colour `#d8ecf6`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 24. `iron_broadsword` **Iron Broadsword**, main colour `#c9b8a8`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Slow, wide, heavy


**Batch 12, sheet 2: file `items_2.png`** (24 icons)

> **Sheet `items_2.png`, row by row:**
> 1. `silver_broadsword` **Silver Broadsword**, main colour `#d8ecf6`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Slow, wide, heavy
> 2. `gold_broadsword` **Gold Broadsword**, main colour `#f2d338`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft. Effect flavour: Slow, wide, heavy
> 3. `mushroom_blade` **Glowcap Blade**, main colour `#6ff2d8`: blade with teal mushroom glow. Effect flavour: Glows faintly
> 4. `ember_blade` **Ember Blade**, main colour `#ff8a2a`: gold blade with orange ember glow along the edge. Effect flavour: Gold steel warmed by a Heartwood Ember
> 5. `copper_spear` **Copper Spear**, main colour `#d9803a`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 6. `silver_spear` **Silver Spear**, main colour `#d8ecf6`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 7. `mushroom_spear` **Glowcap Spear**, main colour `#6ff2d8`: diagonal melee weapon: swords have a cross guard, daggers are short, broadswords wide and long, spears have a pointed leaf-shaped tip on a long thin shaft.
> 8. `ember_staff` **Ember Staff**, main colour `#ff8a2a`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour.
> 9. `spore_staff` **Spore Staff**, main colour `#9be36b`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour.
> 10. `magma_staff` **Magma Staff**, main colour `#ff5a1a`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour.
> 11. `copper_wand` **Copper Wand**, main colour `#d9803a`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: Cheap arcane bolts
> 12. `iron_wand` **Iron Wand**, main colour `#c9b8a8`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: Arcane bolts
> 13. `silver_staff` **Silver Staff**, main colour `#d8ecf6`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: Fast arcane bolts
> 14. `mushroom_staff` **Glowcap Staff**, main colour `#6ff2d8`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: Spore bolts that glow
> 15. `ember_wand` **Ember Wand**, main colour `#ff7a2a`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: Fire bolts
> 16. `gold_staff` **Gold Staff**, main colour `#f2d338`: diagonal magic staff or wand with a glowing orb or crystal on top in the item colour. Effect flavour: The best arcane staff before the Grove
> 17. `seed_charm` **Seed Charm**, main colour `#5fd06a`: a small round seed-pod capture charm, the item colour, with a little leaf and a loop of vine.
> 18. `guardian_charm` **Guardian Seed Charm**, main colour `#e8b84a`: a small round seed-pod capture charm, the item colour, with a little leaf and a loop of vine. Effect flavour: An upgraded Seed Charm grown from the Guardian's heartwood
> 19. `vine_charm` **Vine Charm**, main colour `#2fa04a`: a small round seed-pod capture charm, the item colour, with a little leaf and a loop of vine.
> 20. `silver_charm` **Silver Seed Charm**, main colour `#d8ecf6`: a small round seed-pod capture charm, the item colour, with a little leaf and a loop of vine. Effect flavour: A sturdier charm
> 21. `gold_charm` **Gold Seed Charm**, main colour `#f2d338`: a small round seed-pod capture charm, the item colour, with a little leaf and a loop of vine. Effect flavour: The strongest charm you can make before the Guardian
> 22. `sap_salve` **Sap Salve**, main colour `#e8c84a`: a potion bottle, salve jar, berry or food item in the item colour.
> 23. `glow_berry` **Glow Berry**, main colour `#c05adf`: a potion bottle, salve jar, berry or food item in the item colour.
> 24. `glow_tonic` **Glow Tonic**, main colour `#6ff2d8`: a potion bottle, salve jar, berry or food item in the item colour.


**Batch 12, sheet 3: file `items_3.png`** (24 icons)

> **Sheet `items_3.png`, row by row:**
> 1. `minor_potion` **Minor Health Potion**, main colour `#ff8a8a`: a potion bottle, salve jar, berry or food item in the item colour.
> 2. `health_potion` **Health Potion**, main colour `#ff5a5a`: a potion bottle, salve jar, berry or food item in the item colour.
> 3. `greater_potion` **Greater Health Potion**, main colour `#e03a3a`: a potion bottle, salve jar, berry or food item in the item colour.
> 4. `super_potion` **Super Health Potion**, main colour `#c02020`: a potion bottle, salve jar, berry or food item in the item colour.
> 5. `mushroom_stew` **Mushroom Stew**, main colour `#c8a070`: a potion bottle, salve jar, berry or food item in the item colour.
> 6. `slime_jelly` **Slime Jelly**, main colour `#8fe08f`: a potion bottle, salve jar, berry or food item in the item colour.
> 7. `bat_stew` **Bat Wing Stew**, main colour `#9a7ab8`: a potion bottle, salve jar, berry or food item in the item colour.
> 8. `hearty_meal` **Hearty Meal**, main colour `#d89a5a`: a potion bottle, salve jar, berry or food item in the item colour.
> 9. `greater_salve` **Greater Sap Salve**, main colour `#f0d85a`: a potion bottle, salve jar, berry or food item in the item colour.
> 10. `elder_salve` **Elder Sap Salve**, main colour `#ffe27a`: a potion bottle, salve jar, berry or food item in the item colour.
> 11. `gel` **Slime Gel**, main colour `#6fd36f`: a blob of green slime gel.
> 12. `bat_wing` **Bat Wing**, main colour `#55496b`: a single purple bat wing.
> 13. `heartwood_ember` **Heartwood Ember**, main colour `#ffb347`: a glowing orange-gold ember coal on a tiny leaf. Effect flavour: Burns the Blight out of the ground around where you aim
> 14. `guardian_bark` **Guardian's Bark**, main colour `#8a6a3a`: a chunk of dark bark with a tiny amber crack, on a cord. Effect flavour: Accessory: +20 max health, +2 defense
> 15. `note_oath` **Note: The Rootwarden Oath**, main colour `#e8dcb0`: a rolled old paper scroll with a green wax seal.
> 16. `note_ledger` **Note: Sap Tithe Ledger**, main colour `#e8dcb0`: a small folded ledger book, dark red.
> 17. `note_memory` **Note: The Guardian's Memory**, main colour `#f0c070`: a folded note tied with a thread, pale.
> 18. `silver_ore` **Silver Ore**, main colour `#cfe6f2`: a chunk of silver ore, grey rock with pale blue-white crystals.
> 19. `wood` **Wood**, main colour `#b8864e`: two small logs.
> 20. `copper_bar` **Copper Bar**, main colour `#d9803a`: a metal bar (ingot), trapezoid, shiny top.
> 21. `iron_bar` **Iron Bar**, main colour `#c9b8a8`: a metal bar (ingot), trapezoid, shiny top.
> 22. `gold_bar` **Gold Bar**, main colour `#f2d338`: a metal bar (ingot), trapezoid, shiny top.
> 23. `silver_bar` **Silver Bar**, main colour `#d8ecf6`: a metal bar (ingot), trapezoid, shiny top.
> 24. `glow_mushroom` **Glow Mushroom**, main colour `#6ff2d8`: a small glowing mushroom, teal cap with violet spots.


**Batch 13, sheet 4: file `items_4.png`** (24 icons)

> **Sheet `items_4.png`, row by row:**
> 1. `copper_helmet` **Copper Helmet**, main colour `#d9803a`: a front-facing helmet.
> 2. `iron_helmet` **Iron Helmet**, main colour `#c9b8a8`: a front-facing helmet.
> 3. `gold_helmet` **Gold Helmet**, main colour `#f2d338`: a front-facing helmet.
> 4. `wood_helmet` **Wooden Helmet**, main colour `#b8864e`: a front-facing helmet.
> 5. `slime_helmet` **Slime Helmet**, main colour `#6fd36f`: a front-facing helmet.
> 6. `bat_helmet` **Bat Helmet**, main colour `#7a5aa8`: a front-facing helmet.
> 7. `silver_helmet` **Silver Helmet**, main colour `#d8ecf6`: a front-facing helmet.
> 8. `mushroom_helmet` **Glowcap Helmet**, main colour `#6ff2d8`: a front-facing helmet.
> 9. `copper_chestplate` **Copper Chestplate**, main colour `#d9803a`: a front-facing chestplate with shoulder plates.
> 10. `iron_chestplate` **Iron Chestplate**, main colour `#c9b8a8`: a front-facing chestplate with shoulder plates.
> 11. `gold_chestplate` **Gold Chestplate**, main colour `#f2d338`: a front-facing chestplate with shoulder plates.
> 12. `wood_chestplate` **Wooden Chestplate**, main colour `#b8864e`: a front-facing chestplate with shoulder plates.
> 13. `slime_chestplate` **Slime Chestplate**, main colour `#6fd36f`: a front-facing chestplate with shoulder plates.
> 14. `bat_chestplate` **Bat Chestplate**, main colour `#7a5aa8`: a front-facing chestplate with shoulder plates.
> 15. `silver_chestplate` **Silver Chestplate**, main colour `#d8ecf6`: a front-facing chestplate with shoulder plates.
> 16. `mushroom_chestplate` **Glowcap Chestplate**, main colour `#6ff2d8`: a front-facing chestplate with shoulder plates.
> 17. `copper_greaves` **Copper Greaves**, main colour `#d9803a`: front-facing leg armor (greaves, two legs).
> 18. `iron_greaves` **Iron Greaves**, main colour `#c9b8a8`: front-facing leg armor (greaves, two legs).
> 19. `gold_greaves` **Gold Greaves**, main colour `#f2d338`: front-facing leg armor (greaves, two legs).
> 20. `wood_greaves` **Wooden Greaves**, main colour `#b8864e`: front-facing leg armor (greaves, two legs).
> 21. `slime_greaves` **Slime Greaves**, main colour `#6fd36f`: front-facing leg armor (greaves, two legs).
> 22. `bat_greaves` **Bat Greaves**, main colour `#7a5aa8`: front-facing leg armor (greaves, two legs).
> 23. `silver_greaves` **Silver Greaves**, main colour `#d8ecf6`: front-facing leg armor (greaves, two legs).
> 24. `mushroom_greaves` **Glowcap Greaves**, main colour `#6ff2d8`: front-facing leg armor (greaves, two legs).


**Batch 13, sheet 5: file `items_5.png`** (24 icons)

> **Sheet `items_5.png`, row by row:**
> 1. `speed_boots` **Swift Boots**, main colour `#4ab0ff`: a pair of boots with a small wing or speed streak.
> 2. `wind_boots` **Wind Boots**, main colour `#9fe0ff`: a pair of boots with a small wing or speed streak.
> 3. `jump_charm` **Spring Charm**, main colour `#7ce08a`: a charm: a small pendant or gem on a cord.
> 4. `mana_charm` **Mana Charm**, main colour `#4a7bff`: a charm: a small pendant or gem on a cord.
> 5. `glow_cap_charm` **Glow Cap Charm**, main colour `#6ff2d8`: a charm: a small pendant or gem on a cord.
> 6. `health_ring` **Health Ring**, main colour `#e04a4a`: a ring, pendant, emblem or band with a small gem.
> 7. `mining_ring` **Miner's Ring**, main colour `#d9a066`: a ring, pendant, emblem or band with a small gem.
> 8. `silver_ring` **Silver Ring**, main colour `#d8ecf6`: a ring, pendant, emblem or band with a small gem.
> 9. `gold_ring` **Gold Ring**, main colour `#f2d338`: a ring, pendant, emblem or band with a small gem.
> 10. `star_pendant` **Star Pendant**, main colour `#ffe27a`: a ring, pendant, emblem or band with a small gem.
> 11. `warrior_emblem` **Warrior Emblem**, main colour `#e0904a`: a ring, pendant, emblem or band with a small gem.
> 12. `mage_emblem` **Mage Emblem**, main colour `#6fb0ff`: a ring, pendant, emblem or band with a small gem.
> 13. `tamer_emblem` **Tamer Emblem**, main colour `#5fd06a`: a ring, pendant, emblem or band with a small gem.
> 14. `spore_pendant` **Spore Pendant**, main colour `#9be36b`: a ring, pendant, emblem or band with a small gem.
> 15. `regen_band` **Regen Band**, main colour `#e8a0a0`: a ring, pendant, emblem or band with a small gem.
> 16. `mana_band` **Mana Band**, main colour `#a0b8ff`: a ring, pendant, emblem or band with a small gem.
> 17. `stone_ring` **Stone Ring**, main colour `#a0a4ac`: a ring, pendant, emblem or band with a small gem.
> 18. `torch_pouch` **Torch Pouch**, main colour `#ffb23a`: a small pouch, charm or whistle.
> 19. `cloud_charm` **Cloud Charm**, main colour `#e8f4ff`: a small pouch, charm or whistle.
> 20. `feather_charm` **Feather Charm**, main colour `#f0e0ff`: a small pouch, charm or whistle.
> 21. `pack_whistle` **Pack Whistle**, main colour `#c8e8a0`: a small bone whistle on a cord.
> 22. `lantern_charm` **Lantern Charm**, main colour `#ffd27a`: a small pouch, charm or whistle.
> 23. `miner_charm` **Miner Charm**, main colour `#c8b090`: a small pouch, charm or whistle.
> 24. `wild_heart` **Wild Heart**, main colour `#e04ab0`: a heart-shaped or crystal charm.


**Batch 13, sheet 6: file `items_6.png`** (5 icons)

> **Sheet `items_6.png`, row by row:**
> 1. `heart_pendant` **Heart Pendant**, main colour `#ff5a6a`: a heart-shaped or crystal charm.
> 2. `life_crystal` **Life Crystal**, main colour `#ff3a5a`: a heart-shaped or crystal charm.
> 3. `capture_gloves` **Tamer's Gloves**, main colour `#c9a05a`: a pair of gloves, fingers visible.
> 4. `quick_gloves` **Quick Gloves**, main colour `#e8c890`: a pair of gloves, fingers visible.
> 5. `fire_gauntlet` **Fire Gauntlet**, main colour `#ff8a2a`: a pair of gloves, fingers visible.


**Save as:** `items_1.png` ... `items_6.png`. (Sheets 1-2 are batch 12, 3-4 batch 13, 5-6 batch 14. Do them in the same chat.)

**What to check:** every cell has exactly one icon; the diagonal items point to the upper right; items of one family look like relatives (all gold things gold, all swords share the same silhouette); nothing is cut off at the cell edges. If a few icons are bad, ask for just those again and tell me their numbers.


### Batch 15. User interface

*Plain note:* the frames and buttons around the game screen. Pixel-art wooden-and-leaf menus match the forest mood. These are small, easy and make a big difference in how finished it looks.

**PASTE TO CHATGPT**

> Make a **UI kit** in the pixel-art style, on flat magenta #FF00FF background, **three images**. Theme: a dark translucent forest-night window frame with a thin hand-carved wooden border in warm brown `#6b4a2b` / `#a8763a`, tiny leaf and root details in the corners, small amber `#ffb040` gem accents. Fill of windows: very dark blue-violet `#0d1330` (flat). Corners must be exactly symmetrical and the straight edges repeatable, because the game stretches the middle of each frame.
>
> **Image 1, file `ui_frames.png`** (pieces in a row on a magenta background, game sizes shown, scale every game pixel to 4 x 4):
> 1. **panel frame**, 24 x 24 game pixels, a window with 8-pixel corners (the 9-slice base for menus);
> 2. **button frame**, two states side by side, each 48 x 20: normal (brown wood) and hot (lit amber edge);
> 3. **bar frame**, 24 x 12 with 4-pixel ends, an empty horizontal bar container;
> 4. **minimap frame**, 24 x 24 with 8-pixel corners, round-ish carved wooden frame with a leaf in each corner;
> 5. **item slot**, four states side by side, each 44 x 44: normal, selected (gold glowing border), picked (green border), pet-active (green tint);
> 6. **skill node**, four states, each 32 x 22: locked (grey, chain), available (amber glow), owned (green), maxed (gold, star);
> 7. **portrait tag** 40 x 40: square frame for a player's face (grey frame, I tint it);
> 8. **boss bar** frame 200 x 16: ornate bar with a small leaf skull-less emblem at the left.
>
> **Image 2, file `ui_bars_and_icons.png`:** (a) four bar fills, each 16 x 8 game pixels, horizontal gradients made of 3 clean steps: **red** (health), **blue** (mana), **green-gold** (wild energy), **pet green**; (b) a row of **12 small icons, 16 x 16 each**: heart, mana drop, sword, shield, map pin, quest scroll, key, skull, paw print, lock, star, gem; (c) a **cursor reticle** 16 x 16 and a yellow **exclamation mark** 8 x 16.
>
> **Image 3, file `ui_touch.png`:** phone buttons, each shown in 2 states (up, pressed) side by side on one row: **left arrow** 96 x 96, **right arrow** 96 x 96, **jump** 120 x 120 (a round leaf-shaped button with an upward arrow), **bag** 72 x 56 (a satchel icon). Round, chunky, easy to see, wooden with amber arrows.
>
> **Image 4, file `logo.png`:** the game logo **"HOLLOWROOT"** for the title screen, size 512 x 192 game pixels (canvas 1024 x 384, magenta background): the word in big carved-wood pixel letters with moss and glowing amber cracks, a twisted root forming the "O" or running under the word, small leaves; no other text. Original lettering.

**Save as:** `ui_frames.png`, `ui_bars_and_icons.png`, `ui_touch.png`, `logo.png`.

**Also a font:** the game needs one pixel font. I will pick a free-licence one (no action from you).


### Batch 16. Effects and projectiles

*Plain note:* magic bolts, fire, bursts and the boss attacks. The small sparkles and dust stay in code. This is the last art for gameplay.

**PASTE TO CHATGPT**

> Make **one sheet per effect line below** (or group several lines on one sheet if the cells are equal), on flat magenta #FF00FF background. Each effect is an **animation strip: frames left to right in a single row, equal cells**, game size per frame as given (suggested canvas: every game pixel as a 6 x 6 block). Bright cores and clean 3-step colour shading, **no blur and no soft glow** (the glow is added by the game). The effect is centred in its cell. Style as before.
>
> 1. `ember_bolt.png`: **4 frames, 16 x 16**: a fireball flying to the right with a short flame tail, orange `#ff8a2a` rim, yellow core `#ffcf3a`, white centre.
> 2. `spore_bolt.png`: **4 frames, 16 x 16**: a violet `#c870f0` spore orb with a trail of small dots.
> 3. `flame_puff.png`: **4 frames, 16 x 16**: a cloud of fire that grows and fades (fire breath).
> 4. `hit_spark.png`: **4 frames, 16 x 16**: a white-yellow impact burst.
> 5. `capture_charm.png`: **4 frames, 16 x 16**: a small green seed pod spinning.
> 6. `capture_orb.png`: **3 frames, 24 x 24**: a glossy green orb (the capture bubble): closed, wobble left, wobble right.
> 7. `capture_burst.png`: **6 frames, 48 x 48**: a celebratory burst of yellow-green stars and leaves.
> 8. `guardian_seed.png`: **2 frames, 16 x 16**: an amber glowing seed projectile.
> 9. `root_spike.png`: **4 frames, 24 x 48**: a sharp dark-bark root spike erupting from the ground: growing, full height, full height, retracting; amber tip. Bottom of the cell is the ground.
> 10. `vine_sweep.png`: **4 frames, 64 x 16**: a thorny green vine whipping horizontally to the right.
> 11. `spore_cloud.png`: **4 frames, 64 x 64**: a poisonous cloud of teal-green round puffs with violet dots.
> 12. `cleanse_burst.png`: **6 frames, 48 x 48**: gold fire and green leaves blooming outward (cleansing the Blight).
> 13. `heart_aura.png`: **4 frames, 48 x 48**: a pulsing violet `#b06cff` ring of energy.
> 14. `mine_crack.png`: **5 frames, 16 x 16**: crack overlays, from a few thin cracks to a heavily cracked block, dark lines on transparent (magenta here).
> 15. `dust.png`: **4 frames, 8 x 8**: a small dust puff, grey-brown. 16. `star.png`: **4 frames, 8 x 8**: a small four-point sparkle. 17. `dig_dirt.png`: **4 frames, 8 x 8**: dirt chips.

**Save as:** the names above (you may keep them in 2 or 3 sheets, tell me the order).

**What to check:** every strip is a clean loop or a clear start-to-end motion; crisp pixels; the colours match the description.


### Batch 17. Backgrounds and sky

*Plain note:* the scenery behind the world. These are wide and painterly but still pixel art. They are layered so they can scroll at different speeds (parallax). They can be a bit dreamier than the blocks, but keep chunky pixels and flat steps of colour, no blur. This gives the game its sunset-forest look.

**PASTE TO CHATGPT**

> Make **layered parallax backgrounds** in the pixel-art style. Each layer is an image **1920 x 720 game pixels** (canvas 1920 x 720; if you cannot go that large use 1536 x 576 with the same proportions). **Each layer must tile seamlessly left to right** (the right edge continues into the left edge) and **the area above the skyline is flat magenta #FF00FF** (it will become transparent so the sky shows through). Nothing at the very bottom needs to be empty: the layer continues down to the bottom edge. Warm **sunset** colours (golden `#ffcf6a`, orange `#ff8a50`, rose `#d9507a`, violet `#6a4a8a`, dusk blue `#3f4a8a`), the further layers are lighter and hazier (less contrast, more violet-blue), the nearer layers darker with more saturated teal greens. All original scenery.
>
> 1. `bg_surface_far.png`: **distant jagged mountains and hazy hills** in dusk violet and blue, with a faint warm rim, a few tiny birds.
> 2. `bg_surface_mid.png`: **rolling hills with a far forest line**, teal and violet greens, warm orange rim light on the left sides of the hills.
> 3. `bg_surface_trees_back.png`: **dark teal tree trunks and canopy silhouettes** with soft orange sun-rays slanting through the gaps (flat-colour rays, no blur).
> 4. `bg_surface_trees_front.png`: **close, large, very dark tree trunks and hanging leaves**, mostly on the far left and right sides of the image so the middle stays open.
> 5. `bg_cave_far.png`: **a dark blue-brown cave wall** with faint stalactites and small teal crystal glints.
> 6. `bg_cave_near.png`: **closer stalactites and rock shelves**, darker, mostly at the top, sides and bottom of the image.
> 7. `bg_mushroom_far.png`: **giant glowing mushrooms** in teal and violet haze, silhouettes, a few spore dots.
> 8. `bg_mushroom_near.png`: **closer big mushrooms** with glowing caps, spore dots, darker.
> 9. `bg_arena_ruin.png`: **ancient ruined stone arches covered in roots and moss**, lit by amber torches, dark and dramatic, the area the boss fight takes place in.
>
> Then make small sky sprites on magenta: **`sun.png`** 64 x 64 game pixels (a clean sun disc, warm yellow-white with a darker orange rim; no glow), **`moon.png`** 48 x 48 (a pale crescent-shaded moon with a few craters), **`clouds.png`** 256 x 64 (4 different cloud shapes in one row, warm-lit undersides in `#ff8a50`/`#d9507a`, top `#fff1a0`), **`stars.png`** 24 x 8 (three star sizes: 3 x 3, 5 x 5 and 7 x 7 pixels, white plus-shaped).

**Save as:** the names above.

**What to check:** each layer repeats without a visible seam (you can place two copies side by side to check), the furthest layers are the hazier, magenta above the skyline.


---

## Part D. Sound

**Honest note first.** The game has **no sound at all** right now; this is all new. ChatGPT's normal chat cannot reliably create music or sound-effect files. Some versions can write and run Python code that makes simple synthesised sounds (beeps, chiptune-like). That is fine for small effects, weak for music. So:
1. Try the batches below. If ChatGPT produces real files, save and give them to me.
2. If it says it cannot, **do not argue**. Tell me. I will make the **sound effects here** with our sound tools (procedural sound design, free CC0 libraries, hosted sound generators), and for **music** we choose a tool together (an AI music app or a royalty-free pack). Whatever tool is used, **check that its licence allows selling a game** before the demo goes public. I keep a record of the source and licence of every sound file in the repo.
3. Either way the sounds below are the list I will implement. It is a list of names plus a sound description; I add the playback code.

**Technical rules for every sound file (tell ChatGPT)**
- Format **OGG Vorbis** if possible, otherwise **WAV 44.1 kHz 16-bit**. Sound effects **mono**, music **stereo**.
- **Loudness:** sound effects peak at about -3 dB, no clipping, no clicks at start or end. Music about -14 LUFS (quiet enough to hear effects on top).
- **Short:** most effects 0.1 to 1.5 seconds; the boss ones up to 4 seconds. No long silence at the start or end (trim).
- **Variations:** where it says "x3", make 3 slightly different takes (different pitch or timing) named `_1`, `_2`, `_3`.
- **Loops** (marked LOOP) must loop **seamlessly** with no click and no gap: the end flows into the start. Give the exact loop length in seconds.
- Everything **original**. No samples or melodies from existing games, films or songs, no copyrighted tunes. Style: warm acoustic forest fantasy (see below).
- Audio file budget for the web build: about 10 MB total, so music at about 96 to 128 kbps, effects very short.

**Music style (describe to ChatGPT):** warm, folk-fantasy, acoustic and gently magical. Instruments: soft nylon guitar, light hand drums, flute and wooden recorder, warm strings, celesta, a low cello, harp, and subtle choir pads for the boss. Slightly melancholy melodies in minor and Dorian modes that resolve hopefully, like sunset in an old forest. Caves are calm and mysterious (low drones, glassy tones, water drops). The boss is dramatic but not scary: big drums, driving strings, wooden percussion, the same theme as the forest but angry. **Original melodies only.**

### Batch 18. Music (10 tracks, ogg, stereo)

**PASTE TO CHATGPT** (after the music style paragraph above)

> Create the following original music tracks. For each: file name, length, loop yes/no, tempo, mood. Output each as an OGG or WAV file.
>
> 1. `music_title.ogg`: **title / menu**, 70 s, LOOP, 80 BPM. A gentle nylon-guitar and flute theme introducing the main melody of the game (a simple 8-bar hopeful melody that I can recognise later). Wonder and a little sadness.
> 2. `music_forest_day.ogg`: **forest by day / sunset exploring**, 150 s, LOOP, 90 BPM. Warm, relaxed, walking pace; guitar arpeggios, flute, soft hand drum; the title melody in a relaxed variation.
> 3. `music_forest_night.ogg`: **forest at night**, 120 s, LOOP, 70 BPM. Same melody, slower and quieter, celesta and soft strings, crickets feeling.
> 4. `music_caves.ogg`: **caves**, 120 s, LOOP, 60 BPM. Mysterious and calm: low drones, glassy tones, water drops, sparse harp notes.
> 5. `music_mushroom.ogg`: **glow mushroom caverns**, 120 s, LOOP, 76 BPM. Dreamy and magical: bell-like tones, shimmering pads, wobbly flute, a playful bass.
> 6. `music_guide.ogg`: **Warden Elm's campfire**, 60 s, LOOP, 66 BPM. Cosy, solo guitar and soft flute, crackling-fire feeling.
> 7. `music_boss_intro.ogg`: **boss awakening sting**, 8 s, NO loop: deep rumble, a low drum hit, a rising choir pad, ends on a held tense chord.
> 8. `music_boss_1.ogg`: **boss fight, phases 1 and 2**, 100 s, LOOP, 128 BPM. Big drums, driving strings, wooden percussion, the forest melody played boldly in minor.
> 9. `music_boss_2.ogg`: **boss fight phase 3 (Amber Rage)**, 100 s, LOOP, 150 BPM. Faster and more intense version of the same theme, choir, urgent strings, ascending lines.
> 10. `music_victory.ogg`: **victory sting**, 10 s, NO loop: the main melody played triumphantly and warmly, resolving to a major chord.
>
> Also `music_blight.ogg`: **Blight ambience**, 60 s, LOOP, no tempo: low unsettling pads, whispering airy tones, dissonant but quiet, played under the other music near Blight hearts. (11th track, stereo.)

**Save as:** the names above.

### Batch 19. Sound effects (about 110, ogg, mono)

*Plain note:* the full list. If ChatGPT can do them, great; it can be done in 3 or 4 messages of about 30 each. **Priority 1 (P1)** sounds are the ones the demo cannot feel good without (about 45); P2 are polish. If ChatGPT can only do some, do P1 first.

**PASTE TO CHATGPT** (include the technical rules above)

> Create these original sound effects. Naming: `sfx_<name>.ogg`. Description in the right column. "x3" means make 3 variations `_1 _2 _3`.


> Sound list (name, length, description). One file per line (or per variation):
> - `sfx_jump` (P1, 0.2s): short soft whoosh with a tiny upward chirp.
> - `sfx_land` (P1, 0.15s): soft thud, cloth and boots on earth.
> - `sfx_step_grass (x3)` (P1, 0.1s): soft footstep on grass.
> - `sfx_step_stone (x3)` (P1, 0.1s): footstep on stone, a little click.
> - `sfx_step_dirt (x3)` (P2, 0.1s): dull soft footstep on dirt.
> - `sfx_hurt_player` (P1, 0.35s): short friendly grunt/oof, not scary, stylised.
> - `sfx_die_player` (P1, 0.8s): a sad falling "whoop" and a soft poof.
> - `sfx_respawn` (P2, 0.8s): magical rising twinkle.
> - `sfx_mine_dirt (x3)` (P1, 0.15s): pick hitting dirt, dull crunch.
> - `sfx_mine_stone (x3)` (P1, 0.15s): pick on stone, a sharp tink.
> - `sfx_mine_ore (x3)` (P1, 0.2s): pick on ore, bright metallic ping with a tiny sparkle.
> - `sfx_mine_wood (x3)` (P1, 0.15s): axe chop on wood, woody knock.
> - `sfx_break_block (x2)` (P1, 0.25s): crumble of a block breaking (earthy).
> - `sfx_break_stone` (P1, 0.3s): stone block breaking, crack and rumble.
> - `sfx_place_block (x2)` (P1, 0.15s): block placed: a solid knock.
> - `sfx_place_torch` (P1, 0.25s): a match-strike whoosh and a short flame ignite.
> - `sfx_pickup_item` (P1, 0.2s): cheerful short pop and blip going up.
> - `sfx_inventory_open` (P1, 0.2s): wooden creak and a soft shuffle.
> - `sfx_inventory_close` (P2, 0.15s): soft shuffle and click.
> - `sfx_slot_select` (P2, 0.05s): tiny soft click.
> - `sfx_item_drop` (P2, 0.15s): small whoosh and thud.
> - `sfx_ui_click` (P1, 0.08s): clean soft wooden click.
> - `sfx_ui_hover` (P2, 0.05s): very light tick.
> - `sfx_ui_error` (P1, 0.25s): gentle low "nope" buzz.
> - `sfx_craft_success` (P1, 0.5s): a hammer tap and a bright cheerful chime.
> - `sfx_equip` (P2, 0.25s): cloth and metal fitting sound.
> - `sfx_level_up` (P1, 1.5s): a rising magical arpeggio, warm and triumphant, harp and celesta.
> - `sfx_skill_unlock` (P1, 0.6s): a gentle glowing "ting" rising.
> - `sfx_quest_new` (P2, 0.8s): scroll unrolling with a soft two-note chime.
> - `sfx_quest_done` (P1, 1.2s): a satisfying three-note fanfare, flute and harp.
> - `sfx_notice` (P2, 0.4s): soft informative bell.
> - `sfx_door_open` (P2, 0.4s): wooden door creak open.
> - `sfx_door_close` (P2, 0.3s): wooden door close thud.
> - `sfx_chest_open` (P1, 0.5s): wooden lid creak and a coin-jingle sparkle.
> - `sfx_chest_close` (P2, 0.3s): wooden thud.
> - `sfx_sleep_bed` (P2, 1.0s): soft yawn-like descending tone and a blanket rustle.
> - `sfx_heal` (P1, 0.6s): a warm bubbling sparkle (drinking a potion).
> - `sfx_eat` (P2, 0.4s): crunchy bite and gulp.
> - `sfx_sword_swing (x2)` (P1, 0.25s): a light whoosh of a blade through air.
> - `sfx_spear_thrust` (P1, 0.25s): a quick sharp air stab.
> - `sfx_hit_flesh (x3)` (P1, 0.15s): soft thump impact of a hit on a creature, not violent.
> - `sfx_hit_crit` (P2, 0.3s): a bigger punchy hit with a bright ting.
> - `sfx_hit_wood` (P2, 0.15s): hollow knock on wood.
> - `sfx_staff_ember` (P1, 0.4s): a fire spell cast: whoosh and crackle.
> - `sfx_staff_spore` (P1, 0.4s): a soft "pwumf" spore spell, squishy.
> - `sfx_projectile_hit` (P1, 0.3s): a small burst of fire/impact.
> - `sfx_fire_breath` (P1, 0.6s): a gentle sustained fire exhale, whoosh.
> - `sfx_capture_throw` (P1, 0.25s): a toss: whoosh and a tiny rattle.
> - `sfx_capture_orb_close` (P1, 0.4s): the orb closing, a soft glassy "plink" and a click.
> - `sfx_capture_shake` (P1, 0.3s): the orb wobbling, a hollow rattle, x3 slightly different.
> - `sfx_capture_success` (P1, 1.4s): a joyful sparkling jingle, a happy resolved fanfare.
> - `sfx_capture_fail` (P1, 0.6s): a pop and a comical "boing" as the monster breaks free.
> - `sfx_summon` (P1, 0.6s): a bright magical whoosh, sparkles upwards.
> - `sfx_recall` (P2, 0.5s): a reverse whoosh, sparkles drawing in.
> - `sfx_shapeshift` (P1, 0.8s): a magical swirling transformation, rising shimmer then a pop.
> - `sfx_shapeshift_end` (P2, 0.5s): a descending shimmer and a soft pop.
> - `sfx_mount` (P2, 0.4s): a leather saddle creak and a happy "hup".
> - `sfx_creature_die` (P1, 0.5s): a cute pop and a descending squeak, not scary.
> - `sfx_ability_ready` (P2, 0.2s): a tiny bright tick.
> - `sfx_fox_idle` (P2, 0.4s): a small playful yip.
> - `sfx_fox_hurt` (P2, 0.3s): a tiny yelp.
> - `sfx_slime_hop` (P1, 0.25s): a wet squish-boing.
> - `sfx_slime_die` (P2, 0.4s): a splat and pop.
> - `sfx_husk_idle` (P2, 0.9s): a hollow wooden groan, low and sad.
> - `sfx_bat_flap` (P2, 0.3s): fast leathery flaps (loopable x1).
> - `sfx_bat_screech` (P2, 0.4s): a high squeak.
> - `sfx_crawler_skitter` (P2, 0.4s): light scuttling clicks.
> - `sfx_mole_dig` (P1, 0.5s): a quick scratchy dig, dirt scattering (loops x1).
> - `sfx_mole_squeak` (P2, 0.3s): a grumbly squeak.
> - `sfx_moth_flutter` (P2, 0.4s): soft powdery wings and a faint chime.
> - `sfx_moth_flare` (P2, 0.8s): a bright glassy swell, light-blooming.
> - `sfx_elk_snort` (P2, 0.5s): a big gentle snort.
> - `sfx_elk_gallop` (P2, 0.5s): a clip-clop hoof loop.
> - `sfx_crawler_climb` (P2, 0.4s): light clicky scrabbling on wood.
> - `sfx_boar_charge` (P1, 0.8s): a snorting charge and heavy rushing hoofs.
> - `sfx_boar_shield` (P1, 0.6s): a glassy shield-up hum with a resonant ring.
> - `sfx_boar_snort` (P2, 0.4s): a loud snort.
> - `sfx_toad_croak` (P2, 0.5s): a rubbery croak.
> - `sfx_toad_bounce` (P1, 0.35s): a bouncy rubbery "boing".
> - `sfx_toad_launch` (P1, 0.6s): a spore burst: a big pop and a rising whoosh.
> - `sfx_crystal_chime` (P2, 0.5s): a crystal glass chime.
> - `sfx_crystal_ping` (P1, 1.2s): a sonar ping with a long glassy tail.
> - `sfx_tree_creak` (P1, 0.9s): a long wooden creak as a tree begins to fall.
> - `sfx_tree_fall` (P1, 1.0s): a rushing leaf rustle and a branch crack.
> - `sfx_tree_thud` (P1, 0.6s): a huge heavy thud as the tree hits the ground, leaves settle.
> - `sfx_boss_intro_roar` (P1, 3.0s): a deep rumble and a wooden roar of an ancient tree waking: groaning timber, low resonant voice.
> - `sfx_boss_roar` (P1, 1.8s): a bellowing wooden roar.
> - `sfx_boss_slam` (P1, 1.0s): a massive impact thud and a shockwave rumble, earth cracks.
> - `sfx_boss_spikes` (P1, 0.7s): wooden spikes erupting: sharp crackling wood.
> - `sfx_boss_seed` (P1, 0.4s): a quick spit of seeds, small whips.
> - `sfx_boss_vine` (P1, 0.6s): a whip-crack of a heavy vine.
> - `sfx_boss_spore` (P2, 1.0s): a poisonous hiss and soft puff.
> - `sfx_boss_summon` (P2, 1.0s): a magical earthy swell with small wooden knocks.
> - `sfx_boss_eruption` (P2, 1.2s): roots erupting in a chain of crackles and rumbles.
> - `sfx_boss_burrow` (P1, 1.0s): a heavy digging rumble as it sinks into the earth.
> - `sfx_boss_charge` (P1, 1.0s): a rushing windy charge, rising whoosh.
> - `sfx_boss_phase` (P1, 2.0s): a thundering magical phase change: a swell and a crack of amber energy.
> - `sfx_boss_stagger` (P1, 1.2s): a heavy groan and a tumble, crumbling bark.
> - `sfx_boss_defeat` (P1, 4.0s): a long sorrowful wooden groan, collapsing, then a warm release of sparkles and a calm resolving chord.
> - `sfx_blight_heart_beat` (P2, 1.0s): a deep slow pulsing heartbeat, loopable.
> - `sfx_blight_burn` (P1, 1.2s): a cleansing fire whoosh and a relieved chiming sparkle.
> - `sfx_blight_step` (P2, 0.3s): a heavy sticky step in dead roots.
>
> **Ambient loops (LOOP, stereo, 30 s each, seamless):**
> - `amb_forest_day.ogg`: gentle wind in leaves, distant birds, a creaking branch, warm.
> - `amb_forest_night.ogg`: crickets, a faint owl, soft wind.
> - `amb_cave.ogg`: deep air hum, slow drips with reverb, distant rumble.
> - `amb_mushroom.ogg`: airy bubbling hum, glassy bell shimmers, soft spore pops.
> - `amb_arena.ogg`: heavy still air, low timber creaks, a faint amber humming, tension.

**Save as:** the file names above. Put the sound effects in a folder or zip named `sfx`, music in `music`, ambience in `ambient`.

**What to check (listen!):** no clicks at start or end; loops repeat without a gap; effects are short and not harsh; nothing sounds like a known game or song. Tell me which ones you like less and which are missing.

---

## Part E. How the files will be used (for reference)

| Final location in the game project | Created from |
|---|---|
| `art/tiles/<tile_id>.png` (64 x 16 each) | batches 2 and 3 |
| `art/objects/<object_id>__<state>.png` | batch 4 |
| `art/player/player.png`, `arm.png` | batch 5 |
| `art/npc/warden_elm.png` | batch 6 |
| `art/creatures/<id>.png`, `<id>__<variant>.png`, `<id>__hollowed.png` | batches 7 to 10 |
| `art/boss/grove_guardian_p1..p3.png`, `art/world/guardian_mound.png` | batch 11 |
| `art/items/<item_id>.png` (32 x 32 each) | batches 12 to 14 |
| `art/ui/...`, `art/fx/...` | batches 15, 16 |
| `art/bg/...`, `art/sky/...` | batch 17 |
| `audio/music/*.ogg`, `audio/sfx/*.ogg`, `audio/ambient/*.ogg` | batches 18, 19 |

I cut your sheets into those files with a script, so you never rename or crop anything yourself except the names given under each batch. Anything missing keeps the current placeholder, so we can add the art piece by piece and you can test builds in between.

*Total sheets: tiles 5, furniture 2, player 2, NPC 1, monsters 13 + 12 variants, boss 4, item sheets 6, UI 4, effects 3 to 17, backgrounds 9 + 4, music 11, sound about 110 to 130 files.*
