# Gemini world look (step 6d)

Tools: `python3 tools/import_gemini_world.py <pack>/hollowroot_sprites .` (tiles) and `tools/import_gemini_bg.py` (backgrounds).
Row -> tile id map is the `SHEETS` dict at the top of the tile tool. Tiles come as 4 columns x N rows; each is box-downscaled to 16 x 16
and saved as `art/tiles/<id>.png` (4 variants side by side). Magenta-keyed sheets (torch, lantern, trunk, leaves, mushrooms) are trimmed.

## Tiles (42 files, all game tiles covered)
- Sheet 02: dirt, grass, stone, copper/iron/gold/lumen ore, torch (4 flame frames, used as the 4 variants).
- Sheet 03: bedrock, blight root/grass/heart, ancient root, ruin brick, root stone, guardian seal.
- Sheet 04: amber lantern, log, leaves, wood block, spore stone, glow moss, glow mushroom, giant mushroom stem.
- Sheet 05: giant mushroom cap, silver ore, stone/mossy/copper/iron/silver/gold brick.
- Sheet 06: dark/pale/glow wood, amber, lumen brick, slime, spore brick, sunstone, midnight brick, pale brick.
- Trees are built from `log` and `leaves` tiles, so they use the new art automatically.

## Backgrounds (art/bg/g_*.png, data/backgrounds.json)
- surface: g_surface_far (mountain band cut from sheet 24), g_surface_mid (sheet 25 green hills), g_deep_canopy (sheet 48, 50 % alpha).
  The old blobby ChatGPT tree layers are no longer used. The sky stays game-drawn; `art/sky/clouds.png` is now a Gemini cloud cut.
- cave: g_cave (26). mushroom: g_mushroom_cavern (49). arena: far + g_ruins (39).
- New set `deep_forest` (far + canopy) is defined but no zone picks it yet (for Spiritfall / marsh).
- Layers can name a `fallback` (old art) and an `alpha`. All layers are mirrored so they tile without a seam.

## Not used / needs re-prompting
- Sheet 00 is a test of 02 (duplicate). Flora sheets 18 (crops) and 47 (glowing flora) are NOT wired: the game has no placed-flora or crop system yet (decor pass needed).
- Tiles are soft at 16 px because the sheets are blurry upscales; fine at zoom 1.5, a little muddy at zoom 3. Re-prompt for true 16 x 16 pixel-grid tiles if that bothers you.
- Missing tiles that the 3 new biomes will need (marsh mud, autumn leaf ground, clockwork brass plates), and a thick-edged grass top, were not in this pack.
- The two bats of the pack (ChatGPT clouds earlier, sun/moon/stars) still use the older art.
