# Hollowroot architecture (step 1)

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

## Known limits / next steps

* Lighting recomputes the visible region on change (about 4-8 ms in GDScript). Fine now; move to a thread or incremental update if big dynamic scenes need it.
* No sprites/animation yet: placeholder shapes (step 6).
* Tile cells already reserve upper bits for walls/liquids, but there are no walls or liquids yet.
* Drops are plain dictionaries (cheap to serialise); monsters should follow the same pattern: state in `core/`, node in `game/`.
* Step 2 hook points: `Simulation._update_tools` (add weapon/capture items as data with a `tool.type`), `PlayerState` (health), new entity dictionary next to `drops`.
