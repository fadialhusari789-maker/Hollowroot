# Gemini player, gear and UI (step 6d_player)

Tools (need numpy + PIL): `python3 tools/import_gemini_player.py <hollowroot_sprites>` (sheets 09, 10 -> art/player/body.png, arm.png),
`python3 tools/import_gemini_gear.py <hollowroot_sprites>` (sheets 16, 17, 19, 21, 36, 44, 09 head -> icons, UI pieces, data/items_step6d.json).
Everything falls back to the older art when a file or mapping is missing (delete an entry in data/items_step6d.json).

## Used in the game
| What | Source | Where |
|---|---|---|
| Player idle x2, run x6, jump, fall, hurt/dead | sheet 09 | art/player/body.png (32x48 cells, same layout, character about 44 px tall) |
| Arm (right pose, 15x4) | sheet 10 | art/player/arm.png |
| Pickaxes, axes (copper, silver=stone, iron, gold, glowcap=crystal), swords | sheet 16 | art/items/g2_*.png, data/items_step6d.json |
| Helmets, chestplates, greaves: wooden=leather, copper, iron, gold, silver=crystal, glowcap=mushroom | sheet 21 | same |
| Copper/iron/gold bars, log, potions, salves, bread, drumstick, grapes, pouch, scroll notes | sheet 17 | same |
| Rings, pendants, brooch, circlet, medallion, horn, emblems (rune stones), gems, life crystal | sheet 36 | same |
| Hotbar / inventory slot frames (wood normal, gold selected) | sheet 19 | art/ui/skin_g_slot*.png, UiSkin.slot |
| Heart on the HP bar, star on the MP bar | sheet 19 | art/ui/g_icon_hp/mp.png, hud.gd |
| Player portrait (head of idle frame) | sheet 09 | art/ui/g_portrait_player.png, hud.gd |

## Cut and saved, not wired
Shields (6), shovels (6), tier icons for all 4 tool rows, keys, rope, bone, fruit, pie, runes (frost, sun), goblet, hourglass, crystal ball,
compass, crown, quill, hearts (full/half/empty), stars, coins, compass, pause, gear (art/ui/g_*.png), 24 status/buff icons (art/gemini/status/).
Sheet 45 (instruments, tomes, desk) is props for the library landmark; left to the props thread.

## Problems / gaps
- Worn armour overlays: no clean match (the sheet is front-view icons, not frames), so worn armour is still the ChatGPT overlay on the new body and may not fit the new body shape. Needs per-frame armour art.
- The explorer is wider than 32 px in run/jump frames; the scarf tip / raised hand is clipped by 1-3 px at the cell edge.
- Gemini bars and frames are full pieces with the fill drawn in; the game draws its own fills, so only the slot frames, heart and star were used. Rusty panels/buttons stay.
- Daggers, broadswords, spears, wands/staffs, charms and several accessories have no Gemini match and keep their older icon. No game item for shields, shovels, keys or coins yet.
- No status effects on the player exist in the game, so the status icons are cut but unused.
- Only one explorer look; the four player colours only tint the portrait border.
