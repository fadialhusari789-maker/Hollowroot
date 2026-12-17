# Hollowroot architecture (steps 1 and 2)

Goal: the demo is the foundation of the full game. Nothing here should need a rewrite to add monsters, biomes, bosses or online co-op.

## Layers

```
data/*.json        all content + tuning (tiles, items, worldgen, player, input defaults)
core/              game logic, NO nodes, NO rendering, NO devices   <- the "server"
game/              presentation + input, reads core, never changes it directly
tests/ tools/      headless test suite, screenshot + input drivers
```

* `Registry` (core/registry.gd) loads every JSON file. Tiles and items are **data**: add a tile = add a JSON entry (colour, hardness, light, drops, `needs_support`...). The placeholder art is generated from those colours (`game/tile_atlas.gd`); real art later swaps one function. Runtime uses numeric tile ids, saves and network messages use string ids, so reordering data never corrupts saves.
* `WorldData` stores the world in 32x32 chunks (`PackedInt32Array`, low 16 bits = tile id, upper bits reserved for walls/variants/liquids). Chunks are generated lazily, so world size is just a parameter (tested at 16800 x 4800). Only player edits are tracked, which makes saves tiny and network sync cheap.
* `WorldGen` is a pure function of (seed, size, x, y). Any chunk can be generated independently on any machine (a co-op client only needs the seed plus the edit list). It does not know about rendering. Biomes later = more data in `worldgen.json` plus another band function.
* `Simulation` (core/simulation.gd) is the authoritative game. Fixed 60 Hz `tick(dt)`. Everything a player can do goes through two entry points that validate input:
  * `submit_input(pid, {move, jump, primary, secondary, aim})` - the latest continuous input state
  * `submit_command(pid, {t: "select_slot" | "move_slot" | "drop_slot", ...})` - discrete actions
  It owns N `PlayerState`s (max 4, nothing assumes one player), drop entities, time of day, and emits signals for every outcome (`tile_changed`, `drop_spawned`, `drop_removed`, `item_picked_up`, `player_added`...).
* `Lighting` (core/lighting.gd) is pure logic: light levels 0-15 from sky + emitters, used by the view. Gameplay could query it later (monster spawning, plants).
* `game/` is presentation. `WorldView` mirrors `tile_changed` into per-chunk `TileMapLayer`s, `LightView` draws the darkness/warm glow from `Lighting`, `PlayerView` draws a `PlayerState`, `Hud` reads inventories and emits command dictionaries. `main.gd` is only the composition root.
* Input: `InputBindings` defines **actions** from `data/input_defaults.json` (+ `user://bindings.json` overrides, `InputBindings.rebind()` is the rebinding API). `InputCollector` is the only code that touches devices and turns keyboard, mouse and touch into the same input dictionary. `TouchControls` (on-screen arrows/jump, tap hotbar, touch-and-hold to mine/place) activates the first time a touch is seen. A gamepad = another event source for the same actions.

## Why this is co-op ready

* The simulation is deterministic (same seed + same inputs = same state, covered by a test) and has no dependency on nodes or the display.
* Host/client plan with Godot high-level multiplayer + a room-code relay:
  * **Host** runs the real `Simulation`, calls `submit_input` / `submit_command` for each remote peer from RPCs, and forwards the simulation signals (tile edits, drops, inventory changes) plus periodic player snapshots to clients.
  * **Client** runs no rules. It sends its `InputCollector` dictionary and HUD commands to the host (the seam is `main.gd::_send_command` and the `submit_input` call in `_physics_process`) and feeds the same views from received events. Late joiners get seed + edit list (`WorldData.edits_to_array()`), which regenerates the identical world.
* Per-player state (inventory, selected slot, mining progress, input) lives in `PlayerState`; the world never references "the" player.
* All world changes go through `WorldData.set_tile`, called only from `Simulation`, which announces them; there is no other write path.

## Step 2: combat, creatures, capture (all in core/, no nodes)

* `data/creatures.json` defines every monster (size, hp, `move.type` walk/hop/fly, `attack.type` contact/breath, `capture` {threshold, base, max}, element `resist`, loot `drops`, `spawn` rules, placeholder `art`). `data/combat.json` holds elements (fire burn), party size, ally behaviour, spawn tuning and view feel. Weapons, spells, charms and heals are ordinary items with a `weapon` / `spell` / `capture` / `heal` block in `items.json`; the player's HP/MP/iframes are in `player.json`. Adding a monster or weapon is data only (new art kinds or attack types need a few lines of code).
* `Combat` (core/combat.gd) is pure maths: damage, element multipliers, capture chance. `CombatSystem` owns creatures, projectiles, party, capture, spawning and player damage; `CreatureAI` is the brains and body physics. The `Simulation` owns one `CombatSystem` and re-emits its signals (`damage_dealt`, `creature_*`, `capture_*`, `party_changed`, `player_died`, `notice`...), so a network host forwards the same events a local view consumes.
* Everything is an input or a command: the primary button (`submit_input`) swings, casts, throws, heals or toggles a summon depending on the held item; `summon_toggle` and `cycle_monster` are commands. Every creature has `owner_pid` (0 = wild). A player's monsters live in `PlayerState.party` ({uid, kind, hp, hp_max}); a hotbar `monster_token` item points at a party uid. Summoning spawns an owned creature whose HP is mirrored into the party record, so recall/faint/save all agree.
* Wild creatures are not saved; the party, stats and tokens are. Creatures far from every player are removed; chunks that are not loaded freeze their creatures instead of generating terrain.
* Views: `CombatView` (two instances: creatures and fx), `CreatureArt` (placeholder drawings), HUD (player bars, minimap, tracker, monster slot, notices). They read state and signals only.
* Co-op notes for step 5: per-player HP/MP/party/hotbar already exist, hurt/knockback/death/respawn are per player, monsters follow their owner, and capture rolls use the simulation RNG (the host decides). Not yet done: creature snapshots for clients (`CreatureState.to_snapshot()` is the starting point), projectile interpolation, and client-side prediction.

## Step 3: monsters, abilities, shapeshift (all in core/, no nodes)

* **Data first.** Each monster in `data/creatures.json` has `abilities` (`primary` = F, `secondary` = G, `passive` = always on while out), `form` (shapeshift numbers + click attack), `ai.style` (skittish, neutral, climb_walls, escape: burrow), `quirks`, `reactions`, `capture`, `spawn.habitats` and `variants`. A variant is a `patch` deep-merged over the base (`Registry.creature_def_v`); creatures remember their `variant`, party records and saves keep it. Ability types are a small code list in `Abilities` (breath, dig, flare, mount, climb, shield, charge, launch, ore_ping + passives light, bounce, ore_sense); adding a monster that reuses them is data only.
* **Abilities are commands + events.** `submit_command(pid, {"t": "ability", "slot": ...})` goes through `Abilities.use`, which checks ownership (`owner_pid`), cooldown and state, changes plain state on `CreatureState`/`PlayerState` and emits `Simulation.ability_event` dictionaries (`breath`, `dig_step`, `mount`, `shield_block`, `launch`, `bounce`, `ore_ping`, `transform`, ...). Effects that touch other players are rules over positions, not special cases (shield radius, launch radius, bounce pads, shared mounts), which is what makes combos co-op safe.
* **Shapeshift = possession.** `Shapeshift` spawns a real owned creature, marks it `possessed`, and drives it from the player's input (`CreatureAI` calls `Shapeshift.drive` instead of the brain). The player body is synced to the creature body, so enemies, projectiles, shields, light, ore sense and bounce pads all work unchanged. HP is the party record's HP; KO or energy 0 reverts (`Shapeshift.revert`). Wild Energy lives on `PlayerState`.
* **Dynamic light** (`Lighting.compute_all(..., extra)`) takes non-tile emitters from `Simulation.dynamic_lights()`; spawn zones include `mushroom` through `WorldGen.biome_at` (step 4 fills it in).

## Step 4a: world and progression

* **Data files.** `tiles_step4a.json`, `items_step4a.json` (an entry with `"patch": true` edits an existing item, e.g. marks ores as `material`), `objects.json` (multi-tile furniture), `recipes.json`, `equipment.json` (slots, set bonuses), `skills.json`, `progression.json`, `loot.json`, `worldgen_step4a.json` (trees, Glow Mushroom Caverns, loot chests). `Registry` loads the tile/item file lists; `Content` loads the rest.
* **Objects are tiles.** `Registry` expands each object state into one tile id per cell (`chest.idle@1,0`), so chunks, edit lists, saves and net sync need nothing new. `WorldObjects` places/breaks/toggles whole objects (support, doors, beds), owns chest contents (Inventory instances keyed by origin tile, loot rolled deterministically from the seed on first open) and fells trees.
* **Everything is a command.** `craft`, `sort_inventory`, `quick_stack`, `equip`, `unequip`, `skill_buy`, `skill_respec`, `interact`, `chest_swap/quick/loot_all/deposit_all/close` go through `Simulation.submit_command` and are validated server-side (range, ownership).
* **Stats.** Equipment, set bonuses and skills all become `PlayerState.modifiers` (ids `eq:`/`sk:`) in `Equipment.recompute`; `player_stat()` reads them. New stats are used by mining, combat (`melee_damage`, `magic_damage`, `<element>_damage`, `capture_power`, `defense`, `mana_cost`), Wild Energy and lighting (`light`).
* **Inventory** has a material bag after the main slots (items with `material: true`); sorting, quick stack and drag-and-drop between inventory, chest, bag and equipment are plain `Inventory` functions.
* **UI.** `game/screens.gd` lays panels out into a rectangle list that is used both for drawing and for hit-testing; `game/item_info.gd` does tooltips and icons.
* **World gen.** `WorldGen` stays a pure function of (seed, x, y): trees, mushrooms and chests are anchored by hashes and stamped per chunk, so chunk order never matters (tested). `biome_at` returns "mushroom" inside cavern zones.

## Step 4b: boss, Blight, quests, story (all in core/, no nodes)

* **Campaign** (`core/campaign.gd`) is owned by the `Simulation` and holds the story layer: `Structures`, `BossSystem`, `Blight`, `Quests`, flags, notes, the guide NPC and map markers. Content: `data/boss.json`, `blight.json`, `quests.json`, `story.json`. Unknown commands fall through `Simulation.submit_command` to `Campaign.command` (`interact_nearby` = E, `quest_track`, `map_marker_add/remove`, story debug keys); items with a `use` block (notes, Heartwood Ember) call `Campaign.use_item`. Everything that happens is a `Campaign.story_event` dictionary with a `pid` (0 = everyone), so a co-op host forwards the same events the local `StoryHud`/`StoryView` show. Story text uses `{King}`-style placeholders from `story.json` `names`, so renaming the Hollow King is one edit.
* **Structures** (`core/structures.gd`): the boss arena and the ruin are a pure function of seed + world size (like `WorldGen`), registered in `WorldData.add_structure_tiles` and stamped when a chunk is generated. They are not edits (never saved, identical on every machine); `WorldData.base_tile` / `surface_override` keep cleansing and sky light correct. Worlds narrower than 480 tiles (unit tests) stamp nothing and the boss never wakes.
* **The boss is an ordinary wild `CreatureState`** (kind `grove_guardian`, `ai.style: "boss"`), so swords, spells, fire burn, monster abilities, allies and shapeshifted players hit it with no special cases. `CreatureAI` calls `BossSystem.drive` for movement; `BossSystem.tick` runs the fight: phases at health thresholds, weighted attack picks from data, wind-up -> active -> recover, telegraphs and hazards as plain dictionaries (`hazards`, drawn by `StoryView`), exposed windows (bonus damage through the `damage_dealt` signal), flare interrupts, spore burning, minions (Hollowed variants), reset when nobody is near, victory -> loot per participant, Saplings, world flag, Blight stage, post-boss cutscene. Health scales with the number of players in the arena (`scaling.hp_mult`), late joiners raise it keeping the fraction; spikes/spores/minions scale per player. Deterministic (uses the simulation RNG), covered by a test.
* **Blight** (`core/blight.gd`): stage + hearts; spread converts tiles next to existing Blight inside a growing radius (ordinary world edits = saved and synced). Heartwood Embers cleanse tiles (`cleanse_to` in tiles.json) and destroy hearts. Hollowed creatures are a data variant registered on the creature definitions at load time (same mechanism as rare variants). Standing on Blight adds speed/jump modifiers through `Simulation.add_modifier`.
* **Quests** (`core/quests.gd`): per player, no forced order; goal types `event`, `zone` (`CombatSystem.zone_of`), `flag` (per player) and `world` (completes for everyone). Rewards go straight into the inventory.
* **Views**: `StoryView` (world: guide NPC, sleeping Guardian; fx: telegraphs, hazards, seeds, prompts), `StoryHud` (boss bar, banners, dialogue/cutscene boxes, note reader, quest log J, world map M with markers, minimap markers), `BossArt` (placeholder Guardian and Sapling drawings, used by `CreatureArt`). While a box or panel is open `main.gd` holds the local gameplay input; the simulation never pauses (co-op safe).
* Tests: `tests/run_tests_4b.gd` (boss phases, scaling, every attack, counterplay, reset, victory, Sapling capture, Blight spread/cleanse/hollowed/effect, quests, guide, lore, markers, save, determinism, co-op). Screenshots: `tools/story_shots.tscn`.

## Known limits / next steps

* Lighting recomputes the visible region on change (about 4-8 ms in GDScript). Fine now; move to a thread or incremental update if big dynamic scenes need it.
* No sprites/animation yet: placeholder shapes (step 6).
* Tile cells already reserve upper bits for walls/liquids, but there are no walls or liquids yet.
* Drops are plain dictionaries (cheap to serialise); monsters should follow the same pattern: state in `core/`, node in `game/`.
* Step 2 hook points: `Simulation._update_tools` (add weapon/capture items as data with a `tool.type`), `PlayerState` (health), new entity dictionary next to `drops`.
