# Gemini sprites: what is used where (step 6c)

Source: `Sprite_Asset_Catalog.pdf` (33 pages). Tool: `python3 tools/import_gemini.py <pdf>`.
The PDF only contains 20 real images. Pages 12-16 (Tome Guardian, Coral Golem, Spider boss/creature sheets)
and pages 20-33 (arrow, water orb, rune seal, parchment, smoke, web, wave strips) are **empty in the PDF**:
only a title was printed. Those need to be exported again from Gemini.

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
