# Step 4a test script: world and progression

Build: `hollowroot-step4a-windows.zip` (unzip, run `Hollowroot.exe`; Windows may warn because the exe is unsigned: More info > Run anyway). Press **New World** in the pause menu (Esc) first, so you get the new trees, caverns and chests. Old saves still load (they get the axe), but the old world has none of the new terrain.

## New controls (plain words)

| Key / mouse | What it does |
|---|---|
| Tab or I | Inventory. Now also shows the crafting menu on the left, equipment and the material bag on the right |
| Left mouse with an axe | Chop trees (a pickaxe cannot chop wood, an axe cannot mine rock) |
| Right mouse on a chest / door / bed | Open the chest / open or close the door / set your spawn point |
| Right mouse in the inventory | Armor and accessories: equip it. Anything else: drop one |
| Click a recipe | Craft one. Hold Shift to craft ten |
| X | Sort the inventory (the hotbar row is not touched) |
| Z | Quick stack: items you already have in a nearby chest go into that chest |
| K | Skill tree |
| Shift-click a chest item | Moves it straight to your inventory |

Hotbar now also has a Copper Axe in slot 8. Ores, bars, wood, gel and wings go into the **material bag** automatically.

## Test script

1. **Trees.** New World. Walk left or right a little. Select the Copper Axe (8), hold the mouse on the bottom of a tree. The whole tree falls and drops wood. Check the wood is in the material bag (right side of the inventory, Tab).
2. **Wrong tool.** Try the pickaxe on a trunk and the axe on stone. You get a hint and nothing breaks.
3. **Workbench.** Tab. In Crafting (left) click *Workbench* (10 wood). Put it in your hotbar and place it with right mouse (a green box shows where it fits). Stand within a few tiles: the list now shows *Nearby: Workbench*.
4. **Chest and furniture.** Craft Chest, Table, Chair, Door, Bed at the workbench. Place them. Right-click the bed: "Spawn point set". Walk into the door: it opens. Right-click it to close.
5. **Chest storage.** Right-click the chest, drag items in and out, try *Loot all* / *Deposit all*. Try mining the chest while it has items: it refuses. Empty it, then mine it: it drops once.
6. **Quick stack.** Put 1 torch in a chest. Close it. Pick up or craft more torches, press Z: they jump into the chest.
7. **Crafting from a chest.** Put wood in a chest next to the bench, keep none yourself, craft a Table. The wood comes from the chest.
8. **Almost craftable.** Look at the yellow box at the bottom of the crafting list: it names what is nearly possible ("needs 3 more Iron Bar", "needs an Anvil").
9. **Furnace, anvil, ores.** Mine copper and iron (dig down a bit, ore is orange / grey-pink). Craft a Furnace (20 stone, 4 wood, 3 torches), smelt bars, craft an Anvil (5 iron bars) and then an Iron Pickaxe / Iron Sword / armor. Armor and accessories are right-clicked to equip. Check *Defense* on the right.
10. **Armor set.** Equip Copper Helmet, Chestplate and Greaves: the right panel shows "Copper set 3/3  +3 defense". Take a hit from a monster and see the damage is smaller.
11. **Accessories.** Open the starter chest (a few steps right of the spawn point, on the grass) and some cave chests (dark caves, many are deep). Accessories give: Swift Boots (run faster), Spring Charm (jump higher), Health Ring (+25 HP), Mana Charm, Miner's Ring (mine faster), Torch Pouch (torches are free), Wild Heart (more Wild Energy), Glow Cap Charm (you glow), Tamer's Gloves (stronger Seed Charms). Hover an item for its description.
12. **Sort.** Mess up the inventory, press X (or the Sort button). Press it twice: nothing changes the second time.
13. **Drag and drop.** Drag items between the inventory, the bag (materials only), the chest and the equipment slots.
14. **Skills.** Kill a monster, capture one, mine ore, craft new things: you gain XP and levels (message "Level 2!"). Press K, click a skill to spend a point. Check the effect (Sharp Edge = more melee damage, Gentle Hands = stronger charms). Respec refunds all points for 5 copper ore.
15. **Glow Mushroom Caverns.** There are two, roughly 300 tiles left and right of the spawn, 40 to 110 tiles deep. Look for a narrow dark shaft in the grass; it winds down to a big cavern with blue-purple Spore Stone, glowing moss, glowing mushrooms and giant mushrooms. Chop a giant mushroom with the axe for Glow Mushrooms. Glow Moths, Spore Toads and Crystal Bats live there. Chests in the caverns hold the glow items.
16. **Craft the cavern gear.** Spore Staff (workbench), Glow Tonic, Vine Charm, Glow Cap Charm (anvil).
17. **Old save.** Quit with a save from step 3 and start the new build: it loads, you get a Copper Axe.

## What I could not check

- Touch / phone: the new menus are mouse-first. They draw correctly but I did not test touch controls for them.
- Online co-op: everything goes through commands and events (so it is co-op safe) but only local multi-player in tests was exercised.
- Balance numbers (recipe costs, XP, damage) are first guesses and need your play feel.
- Placeholder art only: furniture, armor and accessory icons are simple shapes.

## Notes
- Debug keys from step 3 still work (F3 info, F4 night, F6-F9 monsters and heal).
- Tests: `godot --headless --path . --script tests/run_tests.gd` and `tests/run_tests_4a.gd`.
