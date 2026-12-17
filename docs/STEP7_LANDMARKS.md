# Step 7: 6 landmarks, 3 biomes, 5 mini-bosses

Everything is data-driven. The code in `core/` does not know a single landmark, biome or monster by name.

| What | Where |
|---|---|
| Biome layout and numbers | `data/biomes.json` |
| Landmark stamps (ASCII room maps) and where they spawn | `data/landmarks.json` |
| Tiles, objects, items, monsters, loot, notes | `data/*_step7.json` |
| The generators that write all of the above | `tools/step7/` (`python3 tools/step7/make_data.py`) |
| Art file names to fill | `docs/STEP7_ART_SLOTS.md` |

## Landmarks (the 6 requested, plus 3 small biome ones)

| Landmark | Where | What is inside |
|---|---|---|
| Ruined Library | above ground, forest or Spiritfall | two floors, stairs, cobwebs, collapsing floor, Dust Spiders, chests, **Archive Warden** behind a gate |
| Warden's Cabin | above ground, near trees | lived-in room, cellar behind a trapdoor, chest, desk with a note, fireplace |
| Sunken Shrine | above ground | flooded hall (swim), gates, **Tide Guardian**, shrine chest |
| Dungeon | underground (depth 42 to 70) | shaft entrance, skeletons, dart traps, spike traps, pressure plate, cell block with a locked cell (needs the Dungeon Key), a chest that holds the Vault Key |
| Treasure Vault | deep underground (depth 90 to 130) | rune puzzle (step on the runes in the carved order a, b, c) or use the Vault Key, spike room, several chests |
| Mushroom Hut | inside each Glow Mushroom Cavern | cauldron, bed, jar shelf, chest, spore vent |
| Graveyard Crypt | Haunted Graveyard Marsh | **The Gravedigger** |
| Spirit Gate Shrine | Spiritfall Forest | **The Lantern Keeper** |
| Brass Overseer's Hall | Clockwork Ruins (centre hall) | **The Brass Overseer** |

Placement is a pure function of the world seed, so every machine (and every co-op player) gets the same landmarks. Count scales with world width. Landmarks never overlap each other, the spawn point or the Grove Guardian arena.

## Mini-bosses

Defined in `data/creatures_step7.json` (block `miniboss`): phases at health fractions, weighted attacks, wind-up times and cooldowns. Attack types are `ring`, `fan`, `aimed`, `summon`, `pull`. A red ring or line shows each wind-up. When nobody is fighting one for about 8 seconds it heals to full. Boss gates are mineable, so nobody can get locked in. Defeat is stored as a world flag so a boss stays dead. Each one drops loot, XP and plays the `miniboss` music while the fight is on.

## Biomes

- **Haunted Graveyard Marsh** (two bands of the surface): mud, peat, bog pools (swim, slow), graveyards, dead trees, reeds. Monsters: Marsh Wisp, Grave Hound, Bone Heron, Peat Lurker.
- **Spiritfall Forest** (one band): orange and red leaves, leaf litter, lantern posts, spirit gates. Monsters: Spirit Fox, Chestnut Beetle, Leaf Whirl, Scarecrow Stalker.
- **Clockwork Ruins** (underground, east of the middle): brass halls linked by shafts, conveyors, steam vents, spring pads, crumbling floors. Monsters: Cog Beetle, Kettle Drone, Rust Automaton, Gear Mite.

## New mechanics

- **Hazards** (`core/hazards.gd`, set per tile in the tile data): slow (webs, mud), liquid (swim, jump to rise), hurt (spikes), timed spikes, steam bursts, pressure plates (fire every dart trap in the landmark), crumbling floor, conveyors, springs, rune puzzle, spore vents.
- **Locks and levers** (`core/world_objects.gd`): a locked door names its key item in data and says whether the key is used up.
- **Back walls** so rooms look like rooms (drawn darker, behind tiles).
- **Monster abilities**: `buff` (Grave Hound howl, Cog Beetle wind-up) and `stun` (Kettle Drone whistle).
- **Spawn zones**: marsh, Spiritfall and Clockwork have their own monster lists; forest monsters still wander in less often.
- **Sounds**: every area id already in `audio.json` is now live (library, dungeon, vault, shrine, hut, cabin, marsh, autumn, clockwork), plus mini-boss music and the new monster sounds. Monsters without their own sounds borrow close ones (listed in `audio.json` under `maps.creatures`).

## Testing helpers

F2 test panel, "Teleport" tab: every landmark and biome has an entry (Ruined Library 1..n, Dungeon, Treasure Vault, Mushroom Hut, Haunted Graveyard Marsh, Spiritfall Forest, Clockwork Ruins entry hall, Brass Overseer's Hall...). Test mode makes you invulnerable if you turn on God mode.

## Automated tests

`tests/run_tests_7.gd` (in CI): data is consistent, biomes exist, all 9 landmarks place, deterministic by seed, every chest holds loot and can be walked to, hazards work (webs, water, spikes, crumble, darts, plate), locks and keys, all 5 mini-bosses wake, attack, change phase and reset, the new abilities, spawn zones, every landmark has an F2 teleport that works.

## Known gaps

- All new art is code-drawn placeholder (see `docs/STEP7_ART_SLOTS.md`).
- Light: the Clockwork halls are dark by design, bring torches.
- No one has played the mini-boss fights by hand yet, only the automated test. The numbers (damage, HP, cooldowns) are guesses in the data file.
- Co-op: all new logic runs in the simulation, so it should work online, but the online test is step 5.
