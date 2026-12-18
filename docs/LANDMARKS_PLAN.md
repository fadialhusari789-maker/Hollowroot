# Landmarks plan (technical companion to FOR_CHATGPT_NEW_CONTENT.md)

Status: design for later implementation. No game code yet. World is 1024 x 320 blocks, surface near y = 90, mushroom caverns at x = 22 % and 78 %. All sizes below are in blocks (1 block = 16 px). Build each landmark from a stamp file (`data/landmarks/<id>.json`: tile grid, back-wall grid, objects, spawn points, loot tables), placed during worldgen the same way the loot chests are (cell scan, deterministic from the seed). Interiors use back walls (`wall_*` tiles) so the player reads as "inside".

| Landmark | Where | Size (w x h) | Spacing | Boss |
|---|---|---|---|---|
| Ruined Library | forest surface, flat ground, away from spawn (min 120 blocks) | 30 x 18 (2 floors, roof half collapsed) | 1 per ~350 blocks, 2 to 3 per world | Archive Warden (mini-boss) |
| Warden's Cabin | forest surface, near trees | 14 x 9 | 1 per ~300 blocks | none (safe, bed sets respawn) |
| Sunken Shrine | surface pond, building sunk 12 blocks below ground, entry stairs on one side | 26 x 16 (flooded lower half) | 1 per ~500 blocks | Tide Guardian (mini-boss) |
| Dungeon | underground stone layer, depth 40 to 75 below surface | 36 x 20 | 1 per ~450 blocks | none (traps, skeletons) |
| Treasure Vault | deep, depth 90 to 140 | 20 x 14 | 1 to 2 per world | none (puzzle and traps) |
| Mushroom Hut | inside the Glow Mushroom Caverns on a ledge | 12 x 8 | 1 per cavern | none (safe, hermit's alchemy) |

Mix: 2 mini-boss, 2 trap-heavy, 2 safe/lore. Above ground: library, cabin, shrine (sunk). Underground: dungeon, vault, hut.

## Layouts and contents

**Ruined Library.** Ground floor: entry hall (cobweb corners, 2 bookshelf walls, reading desk, rubble pile), side room with `library_chest`. Stairs/rolling ladder up. Upper floor: shelf maze, `book_pedestal` with the Archive Ledger note, boss room 16 x 9 at the top (shelves lining the walls, chandelier, locked bookshelf door that slides open after the Warden dies). Hazards: crumble floor on the upper balcony, falling `rubble`, cobwebs (slow the player 50 %, destroyed by a swing), Dust Spiders (3 to 5). Loot: 2 `library_chest` (scrolls, mana items, notes, silver/gold bars), boss drops Warden's Tome plus Archivist's Lens (accessory, shows chests on the minimap), lore Note: Archive Ledger.

**Warden's Cabin.** One room plus loft: `bed_cabin` (sets spawn), `cabin_fireplace` (light, heals slowly while standing near), `wardens_desk` with `lore_journal` (Note: Warden's Journal), `wall_map` (reveals nearby landmarks on the minimap when read), `weapon_rack`, `rug`, `stag_trophy`. Hidden trapdoor to a 6 x 4 cellar with a chest (potions, torches). No hostile spawns inside. Loot: starter-plus table.

**Sunken Shrine.** Stairs down into a dry antechamber (carved shrine stone, `seaglass_lantern`), then a flooded main hall (water tiles from `water_still`, needs the swim and shallow-water rules, see Implementation notes), side vault with `shrine_chest`, central boss pool with `tide_statue` and `shrine_altar`. Hazards: pressure plate that floods a corridor, spike pit under water, Dust Spiders do not appear (no cobwebs). Loot: `shrine_chest` (pearls, coral, silver), boss drops Tide Staff and Tide Pearl, Note: Tide Carving, Shrine Charm.

**Dungeon.** A long corridor with 6 to 8 cells (`cell_door`, `iron_bars`, `shackles`, `straw_bed`, `skull_pile`, `hanging_cage`), a guard room, a trap corridor (`floor_spikes` on a timer, `pressure_plate` triggering `dart_trap`, `crumble_floor` over a pit), a torch every 6 blocks (`wall_torch`). Skeleton and husk spawns reuse `hollow_husk` and the hollowed variants. Loot: 3 `dungeon_chest`, one cell holds the **Vault Key** (guarded by the trap corridor), Note: Prisoner's Scratches, Jailer's Ring. Dungeon Key opens one locked cell with an extra chest.

**Treasure Vault.** Entrance corridor with 3 `rune_pillar` and 3 floor `vault_rune` tiles: step on the runes in the order shown by a wall carving (puzzle), solving it or using the Vault Key opens `vault_door` (2.5 s animation and sound). Inside: `treasure_pile`, 2 `vault_chest`, `gem_pedestal`, `crumble_floor` walkway over a spike pit, dart traps. Loot: best accessories (Vault Ring), gold bars, Vault Gem, Ancient Coin, Note: Vault Inscription. No monsters, only traps.

**Mushroom Hut.** `hut_plank` walls on a giant stalk platform, `mushroom_hut_door`, `mushroom_bed`, `cauldron` (acts as an alchemy station), `jar_shelf`, `hanging_herbs`, `spore_lamp`, `spore_vent` traps (harmless puffs that slow). Loot: `mushroom_chest` with potions, capture charms, Spore Jar, Herb Bundle, Hermit's Charm, Note: Hermit's Recipe.

## Mini-boss specs (data-driven, in `data/boss.json` style)

| | Archive Warden | Tide Guardian |
|---|---|---|
| HP | 600 (scale +50 % per extra player) | 750 |
| Phases | 2: at 50 % starts the Page Storm | 2: at 50 % the room floods higher |
| Attacks | melee slam (`fx_swing`/shockwave), Page Storm (4 `flying_pages` in a fan), summons 2 Dust Spiders once | tide slam (`tide_ring`), bolt cast (`tide_bolt`, 3 in a row), pulls the player with a current at phase 2 |
| Arena | 16 x 9 top room, doors lock until defeat | flooded hall, platforms |
| Drops | Warden's Tome, Archivist's Lens, 40 to 80 gold-value loot | Tide Staff, Tide Pearl, Shrine Charm |
| Music | `music_miniboss` | `music_miniboss` |

## Implementation notes

- New tiles go in `data/tiles_landmarks.json`, objects in `data/objects_landmarks.json`, items in `data/items_landmarks.json`, creatures in `data/creatures_*.json`, sprites mapped in `data/sprites.json` (cell sizes in FOR_CHATGPT_NEW_CONTENT.md). Import with `tools/import_art.py` (add the new batches; scale 4 for creature sheets, 6 for objects, 8 for tiles).
- New simulation features needed: back-wall layer drawing (check if present), traps (timer/plate/lever/dart), water tiles with shallow-water movement (slow, splash sound, optional swim), crumbling floor, cobweb slow, keys and locked doors, lore notes, secret doors, mini-boss arena lock.
- Multiplayer: traps and boss state must live in the shared simulation (server authority), not in client-only code.
- Admin/test menu (requested separately): teleport to nearest landmark of each type, fly, god mode, give all weapons.

## Coverage checklist (what the ChatGPT brief covers)

Requested content and where it is in `FOR_CHATGPT_NEW_CONTENT.md` (batches A1 to A24):

- [x] Landmark blocks, cracked variants, cobwebs, bookshelves, wall torches, bars, rubble, spikes, crumble, water, vault runes and plates: A2
- [x] Interior back walls for all six landmarks and the three biomes: A3, A8, A12, A16
- [x] Landmark furniture, props, chests (library, dungeon, vault, shrine, marsh, autumn, brass), doors (cabin, cell, vault, hut, crypt, gate, paper, gear), traps (plate, dart, lever, spikes, spore vent), lanterns, chandelier, statues: A4, A9, A13, A17
- [x] Mini-bosses Archive Warden, Tide Guardian (6 x 6 sheets), Dust Spider, their projectiles and trap effects: A5
- [x] Optional biome mini-bosses (Gravedigger, Lantern Keeper, Brass Overseer): A10, A14, A18
- [x] Distinct pickaxe and axe icons for all 5 tiers, distinct armour for 8 sets x 3 pieces: A6; armour worn on the character (4 files per set): A24
- [x] 3 biomes: blocks and plants, ores, props, particles, 4 monsters each (plus rare variants, projectiles), parallax backgrounds, walls: A8 to A19
- [x] New item icons (48) for landmark and biome loot, keys, notes, accessories: A20
- [x] Weapons for the 3 demo classes (melee: swords, daggers, broadswords, spears, hammers; elemental: staffs and wands; capture: charms), swing trails, cast flares, bolts, impacts, capture effects: A23
- [x] Sounds: landmarks and traps, landmark mini-bosses, ambience, mini-boss music (A7); biome music, ambience, footsteps, block sounds, world and monster sounds (A21); weapon and capture sounds (A23)
- [x] STEP6_GAPS items: rusty UI frames with roots and a skill-node/link set suited to the zoomed skill tree, player shirt colours x4, Ember Fox special row, thicker open doors, icon and store cover: A22
- [x] Controls help screen: key caps and mouse icons: A22
- [ ] Already in the first pack and only needs **wiring** in code (no new art): Warden Elm (`warden_elm.png`), Grove Guardian mound (`guardian_mound.png`), effects root_spike, vine_sweep, spore_cloud, cleanse_burst, heart_aura, mine_crack, dust, touch buttons (`ui_touch.png`), unused sounds (ability_ready, ui_hover, bed sleeping)
- [ ] Block and furniture inventory icons are drawn from the tile/object art by the game (`TileAtlas.object_icon`), so no separate icons are listed for them
- [ ] Not covered by design: ranged and magic/tome weapon art (not in the demo classes, Fadi's decision), real Grove Guardian re-skin, biome-specific variants of Hollowed monsters, player skins
- Note: the Warden's Tome icon (A20) is a lore/loot item for the Archive Warden drop; if the demo has no tome class it can be shown as a plain accessory or dropped.
