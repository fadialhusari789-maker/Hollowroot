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
