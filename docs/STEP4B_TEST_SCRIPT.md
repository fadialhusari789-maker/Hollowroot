# Step 4B test script: Grove Guardian, Blight, quests, story (Windows laptop)

Unzip `hollowroot-step4b-windows.zip` and run `Hollowroot.exe` (Windows warns because it is unsigned: More info > Run anyway). Start a fresh world once: Esc, then New World (click twice), so you see the intro.

## Controls in plain words

Everything from step 3 still works (A/D move, Space jump, Shift sprint, mouse to use items, 1-0 hotbar, Q summon, R next monster, T shapeshift, F/G monster abilities, Tab inventory).

New in this step:

- **E** = talk to Warden Elm, touch the Root Stone, or wake the Guardian when you stand next to them. Anywhere else E still gets you on and off an elk.
- **E or Space** = next line in a conversation. **Esc** skips a cutscene.
- **J** = quest log. Click a quest to pin it to the top of the tracker.
- **M** = world map. Left click puts a marker there, right click removes one of yours, mouse wheel zooms.
- **N** = put a map marker where you stand.
- Notes (in your hotbar): select one and left click to read it.
- Heartwood Ember: select it and left click on grey Blight ground to burn it away.

Debug keys for testing:

- **F10** = teleport to the Grove Guardian arena. **Shift+F10** = teleport to the ruin.
- **F11** = wake the Guardian. Press again during the fight to jump to the next phase, and in the last phase it drops the Guardian to 4% health. After a win, F11 starts a rematch.
- **F12** = make the Blight spread now and give you 3 Heartwood Embers.
- F8 (all monsters) and F9 (full heal) from step 3 are very handy for the boss.

## A. Story start and the guide

1. New World: the intro cutscene plays (black bars, 4 story lines, then Warden Elm talks). E/Space moves on, Esc skips.
2. The tracker under the minimap now shows real quests. Warden Elm stands by a campfire a few steps to the left, with a "!" over his head.
3. Walk up to him: "E: Talk" appears over your head. Press E. He tells the story, gives you a note (The Rootwarden Oath), and the quest "An Old Friend" completes.
4. Talk again a few times: his hint changes with what you have not done yet (catch a monster, caves, ruin, mushrooms, boss). Every third time he adds a recipe hint.
5. Select the Oath note in your hotbar and left click: a parchment opens. E or a click closes it.

## B. Quest log, map and markers

6. Press J: 6 quests, none forced in order. Click "The Sunken Archive" to pin it, J again to close: it is first in the tracker.
7. Press M: the map shows where you have been, with diamond markers for Warden Elm, the Grove Guardian (east) and the Sunken Archive (west). The minimap shows the same markers; far ones stick to its edge and point the way.
8. Left click on the map: a white pin. Right click it: gone. Press N while walking: a pin where you stand.

## C. The ruin (Sunken Archive)

9. Walk west (or Shift+F10). Look for stone-brick stairs going down from the surface. Follow them into a room with two lanterns and a glowing green Root Stone.
10. Stand next to it and press E: 5 lines of history (the King's name is filled in from one data string). You get "Sap Tithe Ledger" and the quest completes.

## D. The Grove Guardian (the big one)

Tip for a real test: F8 (all monsters) and F9 (heal) first. Try it at least once WITHOUT F11 skipping, to feel the whole fight.

11. F10. You stand at the west edge of a flat clearing with lanterns on posts, root ledges and grey roots at the rim. A sleeping mossy mound with glowing eyes says "Zzz".
12. Walk toward the middle: "The Grove Guardian awakens!", a boss bar appears at the top (1800 health solo).
13. Watch for amber before every attack. Each one is readable and dodgeable:
    - **Root Slam**: both arms up and an orange box on the ground near it. Step out. Then two shockwaves run along the floor: jump over them, or stand on a ledge. Right after a slam it is briefly vulnerable.
    - **Root Spikes**: an orange column under your feet. Move away before the spikes come up.
    - **Seed Volley**: one arm up, then seeds lob at you. Blocks you place stop them.
    - **Vine Sweep** (phase 2+): an orange band across the arena that says JUMP! (low vine) or STAY LOW! (high vine).
    - **Spore Clouds** (phase 2+): green circles that hurt over time. Fire (Ember Staff, Ember Fox breath) burns them away, so does a Glow Moth flare.
    - **Summon** (phase 2+): grey "Hollowed" monsters climb out. They are tougher and cannot be captured.
    - **Root Eruption** (phase 3): rows of orange columns across the arena with gaps. Stand in a gap. Three waves. Afterwards the Guardian kneels and its heart is exposed for 3 seconds: "HEART EXPOSED +50% damage".
14. At 70% health it roars (pushes you back), turns to "Overgrowth". At 35% "Amber Rage": amber cracks blaze, it attacks faster.
15. Monster tricks worth trying: a Glow Moth flare (F) while the Guardian is winding up cancels the attack and staggers it. A Shell Boar shield blocks most boss damage. A Spore Toad launch or the Elk dodge shockwaves. Shapeshifting works: the Guardian hits your monster form, not you.
16. Building: place dirt platforms. Shockwaves only run along the floor and the Guardian cannot climb.
17. Walk far away (or die) for 8 seconds: "The Guardian sinks back into the roots" and the fight resets to full health.
18. Win: "GROVE GUARDIAN DEFEATED", a burst of light, and loot straight into your inventory: 5 Guardian Seed Charms, Thornroot Blade (big sword), Guardian's Bark (accessory, +20 health +2 defense), 4 Heartwood Embers, a note "The Guardian's Memory".
19. A small "Guardian Sapling" appears where it fell. It is already weak: throw a Seed Charm (or the new Guardian Seed Charm) to capture it. It has a bark shield (F) and a root rush (G), and you can shapeshift into it (T). It leaves after 90 seconds if you ignore it.
20. A few seconds after the win the Hollow King speaks for the first time (5 lines). New quest: Push Back the Blight.

## E. The Blight

21. After the win, 3 Blight Hearts appear (orange diamonds on the map: one east of the arena, one under the spawn, one near the ruin). Grey roots with amber specks slowly creep out from each heart. F12 makes it spread right away.
22. Walk on Blight: "The grey roots drag at your feet", you are a bit slower and jump a bit lower until you step off.
23. Monsters that appear near a heart are often Hollowed (grey, tougher).
24. Select a Heartwood Ember, aim at a heart (orange glowing block) and left click: a ring of light, the grey ground turns back to dirt and grass, "Blight Heart destroyed! (2 left)", the quest completes. Clicking where there is no Blight keeps your ember.

## F. Saving

25. Esc and close the game (it saves), start again: quests, markers, notes, defeated boss and the Blight are all as you left them. Old saves from step 3 still load (you get the intro once).

## G. Co-op (needs a second player, so only the automatic tests cover it)

The tests check: the Guardian gets more health for 2, 3 and 4 players (x1.7, x2.4, x3.1) and adds a little health when someone joins mid-fight, spikes and spores target every player, more minions per player, the fight goes on while anyone is alive, every participant gets their own loot and their own Sapling, quests are per player and markers are shared with the team. Online play comes in step 5.

## What to tell me

Is the fight too long, too short, too hard, too easy? Which attack felt unfair or unreadable? Did the story text land (serious with a little humour)? Is the Blight too slow or too fast? Anything confusing about E, J, M, N?
