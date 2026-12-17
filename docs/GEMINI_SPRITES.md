# Gemini sprites: what is used where (step 6c)

Source: `Sprite_Asset_Catalog.pdf` (33 pages). Tool: `python3 tools/import_gemini.py <pdf>`.
The PDF only contains 20 real images; the boss/spider/projectile pages are empty in it (also in the 14-page re-export).
Those sheets arrived later as loose images (`gemini_png_v2/`, 37 files, 21 duplicates of the PDF) and are cut by
`tools/import_gemini_png.py <dir> . --catalog <pdf>` (skips duplicates automatically; img_07 is a phone screenshot and is ignored).

## Used in the game (icons are 32 x 32, mapping in data/items_step6c.json)
| Game item | Gemini icon |
|---|---|
| Copper / Silver / Iron / Gold / Glowcap Pickaxe | wooden / stone / iron / gold / crystal pickaxe |
| Wooden / Copper / Iron / Gold / Silver Sword | rusty knife / stone sword / steel sword / gold sword / coral crystal sword |
| Wooden / Iron / Bat Helmet | leather cap / knight helm / hood |
| Wooden / Iron / Gold / Silver Chestplate | tunic / chainmail / scholar plate / coral plate |
| Wooden / Iron / Silver Greaves, Wind Boots | leather boots / steel greaves / coral boots / winged boots |
| Minor / Health / Greater / Super potion | pink-tinted red flask / red / purple / blue flask |
| Glow Tonic | green flask |
| Glow Lantern, Lantern Charm, Torch | rune lantern, iron lantern, torch |
| Warden Elm (guide NPC) | the Ranger, 4 idle frames (art/npc/warden_elm.png) |

Armour worn on the character is still the ChatGPT overlay, so a worn helmet can look different from its icon.

## Cut and saved, not used yet (art/gemini/, art/items/g_*.png)
- Icons: shields x4, coral crown, rusty/gold keys, wax seal, teal orb, gold medal, bows x2, crossbow, quiver,
  empty flask, coral lantern, stone/crystal-tier extras, coral sword.
- NPCs (art/gemini/npcs): Scholar, Blacksmith, Gatherer (4 frames each) for villages / landmarks.
- Creatures: Tome Mimic, Floating Spellbook (library landmark), Skeleton Swordsman, Viking Skeleton (dungeon),
  Water Wisp (shrine), Bat, Slime, Ant. Not used because the game already has its own bat and slime.
- Class sheets: Knight, Wizard, Archer, Archmage boss (frames only; the demo has no ranged/magic classes).
- Flora (mushrooms, ferns, vines, flowers, shrubs) and fx (fire, ice, lightning, light, slash, void) frames.
- HUD pieces (art/gemini/hud): bars, slots, equipment slots, dialogue frame, minimap frame, touch buttons, buff icons.
  Not wired, because the game's own UI skin is generated at a different pixel scale.

## Batch 2 (loose images, cut into art/gemini/, indexed in art/gemini/index.json)
- Props: dungeon (28: chests, cell doors, cage, coffins, altars, traps, levers), library (20: desk, ladder, globe,
  fireplace, map, door, bed...), shrine / mushroom hut / vault (24: vault door, hoard, rune pillars, sunken chest, cauldron...).
- Bosses: Tome Guardian (idle, walk, rage, cast, hurt, death) and Coral Golem (idle, swim, slam, cast, hurt, death), about 70-80 px tall.
- Spider (idle, walk, attack), orange Fox (idle, walk).
- Effect strips: water orb, arrow, web snare, rune coin pulse, smoke burst, floating pages, wave splash.
- Mushroom parallax background (sky transparent) and a grass/dirt/stone tile sample.
- Used in the game: the Ember Staff bolt (art/fx/ember_bolt.png) is now the Gemini fireball / comet. Nothing else had a clear
  match: the game has no bows, water or web abilities, and its own bat, slime and fox are kept (they have rare-variant
  recolours and attack rows that the Gemini sheets do not have).

---
# Step 6d: creatures, bosses, NPCs, props, effects (sheets 01, 07, 08, 11-15, 20, 22, 23, 27-35, 37, 38, 40-43, 45, 46)

Tool: `python3 tools/import_gemini_creatures.py [sheet_dir]` (default `/mnt/project-files/hollowroot/gemini_zip_v3/hollowroot_sprites/`).
Everything is switched by `"prefer_gemini": true` in `data/sprites.json`. Set it to `false` and the game falls back to the earlier ChatGPT / code art.
Every Gemini lookup returns nothing if the file is missing, so older art is always the fallback. The full list of cut files is in `data/gemini_assets.json`.

## Wired into the game
| Game thing | Gemini source | Notes |
|---|---|---|
| Grove Guardian (3 phases) | sheet 22 Ancient Treant, 6 poses | `art/gemini/boss/guardian_p1..3.png`, same 4x4 x 288 px layout. idle = idle with a bob; slam wind-up = arms raised; slam hit = hunched fists down; vine sweep / seed volley = swipe pose; summon, roar, intro = raised arms; charge = stride; exposed core = hunch + amber glow on the chest; staggered = hunch, greyed; burrow = hunch sinking. Phase 2 is warmer, phase 3 darker / purple (Blight). Frames are re-used, so some attacks share a pose |
| Slime (+ Hollowed) | sheet 11 green / purple slime | idle, squash, hop; no separate attack row |
| Cave Bat, Hollowed Bat | sheet 12 bat | Hollowed = hue shift |
| Crystal Bat, Prism Bat | sheet 12 bat | recoloured cyan / gold-pink |
| Ember Fox, Sun Fox | sheet 01 orange fox (idle + walk) | Sun = yellow recolour |
| Moss Elk, Moonlit Elk | sheet 38 saddled stag | green tint / blue-white recolour |
| Root Crawler, Crimson Crawler | spider (png_v2) | red recolour |
| Hollow Husk, Hollowed Husk | sheet 13 skeleton swordsman | stand-in for the zombie husk |
| Moss Crawler, Hollowed Crawler | sheet 13 stone beetle | green / purple tint |
| Grove Sapling (boss add) | sheet 40 stump with sprout | |
| 34 existing furniture objects (workbench, furnace, anvil, chests, doors, beds, tables, bookcase, clock, piano, sofa, lamps, campfire...) | sheets 07 + 08 | cut to each object's exact tile footprint (`art/gemini/objects/`). Doors are stretched to 1x3 tiles |
| 21 NEW decorations (`data/objects_step6d.json`) | sheets 28, 30, 33, 41, 46 | barrel, crate, signpost, well, scarecrow, firewood, fence, mailbox, flower box, clay pot, tent, crystal minecart, crystal altar (light), mine winch, wheelbarrow, ore crates, mining crane, grindstone, sluice box, tool rack, lantern post (light). Craft at a workbench (`data/recipes_step6d.json`), category Furniture |
| Projectiles | sheet 31 | Spore bolt = leaf swirl, flame puff = fire. New `frost_bolt`, `spark_bolt`, `fire_bolt` strips are picked automatically for projectiles with element ice/frost/water and lightning/electric/shock/spark |

## Cut and indexed for later (art/gemini/<group>/, listed in data/gemini_assets.json)
- **Mini-boss candidates** (single poses, no full animation): `boss_blight_golem`, `boss_brood_spider`, `boss_cave_troll`, `boss_blight_wyvern`, plus Tome Guardian / Coral Golem from step 6c. Landmarks: troll = dungeon or vault, golem = clockwork ruins, brood spider = cave or marsh.
- **Villagers**: `npcs/` merchant, blacksmith (x2), herbalist, wizard, ranger (x2), innkeeper, scholar, gatherer (4 frames each: 2 idle, 2 walk).
- **Wildlife / mounts**: bunny, robin, fawn, fish, turtle, jellyfish (`wildlife/`), horse, stag, bird mount (`mounts/`), fairy, crystal hedgehog (`creatures3/`).
- **Enemies not mapped**: red / teal walking mushrooms, blue slime, wraith (cloaked ghost, a marsh / graveyard candidate), stone beetle (also used for moss crawler).
- **Traps** (`traps/`): spike plate, pendulum blade, dart gargoyle, fire grate, each with 4 states. **Dungeon props**: doors with 4 open states, portcullis, torch, pressure plate, lever. **Camp / mining / machines / cave props / village props / chests and pots**: groups `props_*`.
- **VFX** (`vfx/`): slash arcs (3 sizes + fade), explosion, heal sparkles, fire / frost / lightning / nature (charge, small, big, impact).

## Not used, and why
- Shell Boar, Burrow Mole, Spore Toad and Glow Moth: nothing in the pack matches them, they keep the ChatGPT art.
- Cell border lines on a few sheets (40, 41, 32, 35, 37, 42, 43) are removed by the magenta key plus per-cell cropping. Check the edges of those sprites in game anyway.
- The Treant boss is 6 poses, not a full animation set. It looks good standing still and in the big poses, but walking is just the stride pose. Real hit-flash works.
- Monsters have 4 frames (the game's sheets allow 6), so move rows repeat frames and there is no wind-up pose, only a hold.
