# Step 3 test script (Windows laptop)

Unzip `hollowroot-step3-windows.zip`, run `Hollowroot.exe` (Windows warns because it is unsigned: More info > Run anyway). Start a fresh world once: Esc, then New World (click twice). Steps 2 follow-ups are included, so also check them (A).

## Controls in plain words
A/D move, Space jump, Shift sprint, S down. Mouse: left = use item / attack, right = place block. 1-0 select item. Q summon/put away the active monster, R switch active monster, **T become the monster / change back**, **F and G = the monster's two abilities**, **E ride/get off an elk**. Tab inventory. F3 info, F4 night, F5 day. **F6 spawn next monster, Shift+F6 its rare variant, F7 add next monster to your party, Shift+F7 rare variant, F8 add all 8 monsters, F9 full heal + energy.**

## A. Step 2 follow-ups
1. Hold Shift while running: you go faster.
2. Swing the sword at a slime from about 3 tiles away: it reaches that far.
3. Walk up and down hills and stairs: no sinking into the ground, no clipping.
4. Look at the minimap while running: it scrolls smoothly.
5. Esc: there is a New World button (first click asks to confirm).

## B. Get every monster fast
6. Press F8. Notice: all 8 monsters are in your party (check the hotbar/inventory, each has an HP bar).
7. Press F6 a few times: wild monsters appear in front of you, one new kind each press. Press Shift+F6 a few times: the rare versions (sparkles, star, different colours).

## C. Summoned abilities (Q to summon, F/G to use)
8. Press R until Ember Fox is active, Q to summon. Aim at an enemy (F6 a slime or just a monster) and press F: cone of fire. Press F again at once: "ready in 1.x s". The bottom ability line shows cooldowns.
9. Mole: summon, stand at a dirt/stone wall, aim at it, F: a 3-tall tunnel appears, drops ore. Aim downwards (a 3-wide shaft) and diagonally. Try gold ore: normal mole says "too hard", the rare Gilded Mole digs it.
10. Moth: go underground (or press F4 for night), summon: it lights the cave. F = brighter flare.
11. Elk: summon, stand next to it, press E (or F): you ride it: faster, jumps much higher. Ride into a low tunnel: "Bonk" knocks you off. E again gets off.
12. Root Crawler: summon, F turns Wall Cling on. Run into a wall and hold Space (up): you climb. Let go of up: you hang. S slides down. Under a ceiling hold Space: you hang on it, A/D shuffle along, S drops you. Q turns it off.
13. Boar: F raises a shield (blue bubble). Let a monster hit you: damage is mostly blocked. G = charge forward into monsters.
14. Toad: stand next to it, F: you are launched high. Also jump down on its back: you bounce (hold Space for more).
15. Bat: summon it in a cave: gold/iron/copper ore glints through the rock (yellow diamonds). F = ping with a much larger range.

## D. Shapeshift (the big new thing)
16. Make the Ember Fox active (R), press T. You turn into the fox (puff, "You" marker). The HP bar becomes the fox's HP, a yellow Wild Energy bar drains. Left click = flame spit, F = full fire breath. T changes you back; the energy bar refills.
17. Let your energy run out (about 22 s): you change back automatically.
18. Be the fox and let a monster hit you: the fox's HP drops, your human HP does not. Take enough hits: the fox faints and you change back (heal it with a Sap Salve, F9 also heals).
19. Become each of the others: Mole (F digs and you tunnel along), Moth (fly with Space/S, light around you), Elk (very fast and high), Crawler (push into a wall and hold Space to climb), Boar (F shield on yourself, G charge), Toad (F launches you), Bat (fly, F ping).
20. You cannot mine or place blocks while transformed, and Q also changes you back.

## E. Wild monsters, quirks, capture, rare variants
21. Watch wild monsters idle: fox sneezes embers, mole peeks, moth loops, elk naps, toad croaks. They shout when hit.
22. Walk toward a wild elk: it runs away. Hit a wild mole: it digs down and escapes. A wild boar you hit paws the ground, charges, then gets dizzy. Wild crawlers climb walls.
23. Weaken any wild monster and catch it with a Seed Charm (green marker = ready). Catch a rare one (Shift+F6): it stays rare (name in the hotbar label has a star).

## F. Co-op rules (needs a second player, so only the automatic tests cover this)
The test suite checks: another player riding your elk, your boar shield covering a friend, your toad launching a friend and bouncing them, a tunnel you dig that a friend walks through, and a transformed player not touching anyone else's monsters. Online play comes in a later step.

## What to tell me
Anything that feels wrong: too short/long energy, ability too weak/strong, monsters too rare/common, confusing keys, ugly effects.
