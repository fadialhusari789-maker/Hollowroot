# Biomes plan (technical companion to FOR_CHATGPT_NEW_CONTENT.md)

Status: design for later implementation. World is 1024 x 320 blocks (data/worldgen.json), surface about y = 90. Existing: forest surface, stone caves, Glow Mushroom Caverns (zones at x = 22 % and 78 %, depth 38 to 115). Biome ids: `marsh`, `autumn`, `clockwork`. Add `data/biomes.json` (id, x ranges or noise, depth band, tiles, background set, music, ambient particles, monster spawn tables, light/tint) and make worldgen read it. Backgrounds go in `data/backgrounds.json` as new sets (`marsh`, `autumn`, `clockwork`).

## Overview

| | Haunted Graveyard Marsh | Spiritfall Forest | Clockwork Ruins |
|---|---|---|---|
| Layer | surface, low wet land | surface, forest variant | underground, deep |
| Placement | x band around 6 % to 14 % and 90 % to 96 % of the width (low-lying ends) | x band 40 % to 60 % (centre, a forest ring around the spawn side) | depth 100 to 175 below surface, a cavern ring around x = 50 % |
| Width / size | about 110 blocks per patch | about 140 blocks | about 160 x 60 blocks |
| Rarity | uncommon (2 patches) | common (1 large patch) | rare (1 ring, entered through a shaft or the dungeon) |
| Light/tint | night-tinted all day (`#3a4a5a`), fog layer, light radius 0.8 | day sunset kept, warmer (`#ffc890`), lanterns light up | dark, steam and lamps, light radius 1.0 |
| Unlocks | after the Grove Guardian is defeated: Blight spreads fastest here, hearts spawn more | open from the start, hosts the shrine landmark's fox statues | needs iron tier pickaxe (cogstone) and aether needs silver pickaxe |

## Terrain generation

- **Marsh:** surface noise flattened to y = 92 to 96, top tile `marsh_grass`, below it `marsh_mud` (6 to 10 deep) then `peat`, then stone. Water pools: carve 3 to 6 deep basins of `bog_water` (top row `bog_surface`) where noise > 0.55. Graveyard patches: 12 x 6 rectangles of `grave_soil` with gravestone objects and `iron_fence`. Dead trees: `dead_log` (6 to 14 tall) with `dead_branches`, `hanging_willow`. Crypts: use the landmark stamp system (`crypt_entrance`, 5 x 4) leading to a small underground crypt (8 x 5) with a `marsh_chest` and `wisp_crystal_ore` veins. Ore: `wisp_crystal_ore` from depth 8, rare.
- **Spiritfall:** top tile `autumn_grass`, subsurface `leaf_dirt` 3 deep then dirt. Trees: `autumn_log` and `birch_log` with `leaves_orange`, `leaves_red`, `leaves_gold`, `leaves_spirit` (rare, 1 in 8 trees); density higher than the forest (cell 6). Decor: `fallen_leaves`, `autumn_tall_grass`, `red_lily`. Features every ~35 blocks: `spirit_lantern` posts, `fox_statue` pairs, `stone_lantern`, 1 `spirit_gate` per 120 blocks. Mini shrine stamp (`small_shrine` 3 x 3 on `stone_path`) with an `autumn_chest`. Ore: `spirit_amber_ore` from depth 10 under the biome.
- **Clockwork:** carve large halls (30 x 14) joined by tunnels, walls and floors `riveted_wall`, `rust_plate`, `brass_plate`; fill 1 in 6 floor tiles with `conveyor` or `steam_vent`, hang `pipe_*` along ceilings, `gear_block` columns, `glass_pane` windows into the back wall. Ores: `cogstone_ore` (depth 100+), `aether_ore` (depth 140+). Decor: `giant_gear`, `wall_clock`, `steam_engine`, `broken_automaton`, `brass_lamp`.

## Hazards

- Marsh: `bog_water` slows and drains 1 HP/s if the player stays in for 3 s without a boat or the swim skill (optional); fog (visibility 70 %); wisps that lure (harmless lights unless hostile ones); grave soil collapses (small crumble). Blight hearts appear here more often.
- Spiritfall: spirit gate curse (night only: Scarecrow Stalkers wake up); leaf piles hide Chestnut Beetles; low hazard, wide open.
- Clockwork: `steam_vent` bursts (3 damage, timer 4 s), `conveyor` pushes, `piston` crushers (timer, 10 damage), `saw_disc` gear mites, `spring_pad` launches, electric aether? (none in demo). Needs torches or `brass_lamp` for light.

## Monsters and spawns

| Biome | Monster | Role | Spawn | Capturable |
|---|---|---|---|---|
| Marsh | Marsh Wisp | floating light, shoots ghost flame | night, over water | yes (rare variant: Frost) |
| Marsh | Grave Hound | fast melee, howl buff | graveyard patches | yes (rare: Ember) |
| Marsh | Bone Heron | tall stabber, wades | in water edges | no |
| Marsh | Peat Lurker | ambusher from pools | `bog_water` surface | no |
| Autumn | Spirit Fox | agile flame whip | night, near statues | yes (rare: Blossom) |
| Autumn | Chestnut Beetle | tank, rolls | under leaf piles | yes (rare: Golden) |
| Autumn | Leaf Whirl | ranged leaf blades | day, drifting | no |
| Autumn | Scarecrow Stalker | night ambusher | near gates and fields | no |
| Clockwork | Cog Beetle | small wind-up fighter | halls | yes (rare: Silver) |
| Clockwork | Kettle Drone | flyer, steam jet | halls | yes (rare: Copper) |
| Clockwork | Rust Automaton | slow heavy, tough | near broken automata | no |
| Clockwork | Gear Mite | rolling saw | corridors | no |

Stats follow the existing creature data (`data/creatures.json`): tier them above their depth peers (marsh about like caves, clockwork like deep caves plus 25 %). Capturable ones get abilities (F/G keys): Wisp `flare` (light, blind 1 s), Hound `howl` (speed buff for the party), Spirit Fox `tail flare` (area fire), Chestnut Beetle `roll` (damage dash), Cog Beetle `wind-up` (attack speed), Kettle Drone `whistle` (stun cone). Shapeshift forms follow the existing energy rules. Optional mini-bosses (Gravedigger in a marsh crypt, Lantern Keeper at the spirit gate shrine, Brass Overseer in the largest clockwork hall) reuse the mini-boss framework from the landmarks plan; drops: biome armour or accessory (`wisp_lantern`, `spirit_lantern_charm`, `pocket_watch`).

## Loot, items and crafting

- New materials: `ectoplasm`, `wisp_crystal`, `wisp_bar`, `grave_dust`, `heron_feather`, `peat_clump`; `spirit_amber`, `spirit_bar`, `gold_maple_leaf`, `straw_bundle`, `chestnut`; `brass_cog`, `brass_bar`, `aether_shard`, `windup_key`, `steam_core`, `rust_scrap`. Weapons: `bone_blade`, `leaf_blade`, `cog_sword`. Accessories: `wisp_lantern`, `spirit_lantern_charm`, `fox_tail_charm`, `pocket_watch`.
- Chest tables: marsh chest = bones, grave dust, wisp crystal, potions, silver bars; autumn chest = spirit amber, charms, food, maple leaves; brass chest = cogs, brass bars, aether, steam cores, gold bars.
- Crafting: Wisp Bar (wisp crystal at furnace), Spirit Bar, Brass Bar; bars make the biome tier gear and the three weapons above. Armour sets for the biomes are not in the ChatGPT brief (not requested): re-use the existing 8 sets until asked.
- Music, ambience and sfx names are listed in FOR_CHATGPT_NEW_CONTENT.md, batch A21 (`music_marsh`, `music_autumn`, `music_clockwork`, `amb_*`, `sfx_step_*`, `sfx_mine_*`, monster sounds).

## Implementation notes

- Background sets: `marsh` (far, mid, trees_back, trees_front, fog drifting in front, `marsh_moon`), `autumn` (far, mid, trees_back, trees_front, `autumn_clouds`), `clockwork` (far, mid, near, no sky).
- Ambient particles are drawn by a small emitter system: `fog_puff`, `wisp_glow`, `firefly_green`, `bog_bubble`, `grave_mist` (marsh), `leaf_fall_*`, `spirit_orb`, `spirit_trail`, `petal_drift` (autumn), `steam_puff`, `spark`, `oil_drip`, `cog_debris` (clockwork).
- Animated tiles (`gear_block`, `conveyor`, `steam_vent`, `bog_water`) need tile-frame animation support in `TileAtlas` (4 frames at 4 fps).
- Multiplayer: biome selection must come from world seed only; particles are client-side only.
