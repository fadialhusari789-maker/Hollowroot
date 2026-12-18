# Gemini round 2 + 3 art (step 8)

Source: `/mnt/project-files/hollowroot/gemini_round2/` (JPG sheets with a magenta background).
Tool: `python3 tools/import_gemini_round2.py [source dir] [repo root] [--only=tiles,creatures,objects,items,fx,bg]`
(needs numpy, scipy, Pillow). Re-run it after replacing a sheet. Mapping of cell -> id: the tables at the top of the tool
(same as `GEMINI_ROUND23_MAPPING.md` in the project files). Output list: `data/gemini_round2_report.json`.

## What the tool does
- Keys out magenta with JPG tolerance, calibrates each sheet's real grid (Gemini's pitch is never exact), cuts, box-downscales.
- Tiles: 16x16, written as a 64x16 strip (mirrored variants for plain blocks). Conveyor/dart traps get their mirrored pair.
- Creatures: one scale per creature, frames anchored on the median foot/centre so animation does not jitter. Layout rows: idle 2, move 4, attack windup 2, attack action 2 (Overseer 4/4/4/4). Frame size is set by the hitbox (data/sprites.json "creatures").
- Objects: cropped and fitted to tiles x 16. Items: 32x32 icons. FX: 4-frame strips. Backgrounds: 720 high, mirrored, magenta sky transparent.
- Placeable-block items that had no icon get their tile art scaled 2x.

## Wired into the game
83 tile strips, 12 wild monsters, 3 mini-bosses (Gravedigger, Lantern Keeper, Brass Overseer), 25 objects (chests, doors closed state,
furniture, statues, gate, engine), about 60 item icons, trap dart, backgrounds `g_marsh_mid`, `g_autumn_mid`, `g_clockwork`.
New background option `"lift"` (px) raises a layer whose ground line is near its bottom edge (used by the marsh).

## Still code-drawn (fallback kept)
- Tiles: bookshelf, floor_spikes, spike_timed, wall_torch (no art in the sheets).
- Door open states (only closed art exists), objects not in the sheets (desk, fireplace, map, lever, cages, cauldron, urns, lectern, vault door).
- Mini-bosses Archive Warden, Tide Guardian; monsters Dust Spider, Dungeon Skeleton.
- FX strips saved in `art/fx/` but not drawn by the game yet: steam_puff, spore_cloud_g, rune_glow, dust_poof, ghost_flame, leaf_blade_fx, saw_disc.
- Optional sheets R25 to R27 (tools/armour/charms) not used: the step 6d icons stay.
- Round 1 extras (`extra_root_tiles`, `extra_library_props`, `extra_dungeon_props`) not used.
- Rare variants use the base sheet plus sparkles.
