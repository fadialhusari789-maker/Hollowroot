# Hollowroot (demo, step 3: eight monsters, abilities, shapeshifting)

2D side-view sandbox in Godot 4.3 (GDScript). This step: a chunked, procedurally generated tile world with run/jump platforming, Terraria-style hold-to-mine, block placing, drops, hotbar + inventory, torches and day/night lighting. Step 2 adds health/mana, a sword, a fire staff, hostile and wild monsters, Seed Charm capture, a monster party you can summon, healing items, minimap and quest tracker. Placeholder art. See `ARCHITECTURE.md` for how it is built and how co-op plugs in.

## Controls

| Action | Keyboard / mouse | Touch (auto-enabled on first touch) |
|---|---|---|
| Move | A / D or arrows | on-screen < > |
| Jump | Space / W / Up | JUMP button |
| Use the selected item | hold Left mouse: mine (pickaxe), swing (sword), cast (Ember Staff), throw (Seed Charm), heal (Sap Salve / Glow Berry), summon/recall (monster slot) | touch and hold the world |
| Place blocks | Left or Right mouse with a block selected | touch and hold the world |
| Summon / recall monster | Q (active monster), or use its hotbar slot | tap its slot, then touch the world |
| Next monster | R | |
| Become the active monster / change back (shapeshift) | T (Q also changes back) | |
| Monster ability 1 / 2 (summoned or shapeshifted) | F / G | |
| Ride / get off a Moss Elk (also any friend's elk) | E | |
| Down (fly down, slide down a wall, drop from a ceiling) | S or Down arrow | |
| Debug: spawn next monster / rare variant | F6 / Shift+F6 | |
| Debug: add next monster / rare variant to your party | F7 / Shift+F7 | |
| Debug: add all 8 monsters / full heal + energy | F8 / F9 | |
| Select item | 1-0 or mouse wheel, or click the hotbar | tap the hotbar |
| Inventory | Tab or I. Drag an item onto another slot (or click a slot, then another) to move/merge; right-click drops one | BAG button, drag with a finger |
| Zoom | + / - | |
| Debug info | F3 | |
| Skip to night / back to morning (testing) | F4 / F5 | |
| Pause | Esc | |

The world is shown at Terraria proportions (16 px tiles, player 20 x 42 px, so you need a 2-wide, 3-tall gap) and the default view shows about 100 x 56 tiles; zoom with + / -. A full day is 10 minutes: about 4 minutes of real darkness plus about 50 seconds of dusk and dawn each (roughly 5.5 minutes of night). Press F4 to jump to night. You always respawn at the spawn point when you load a save; the world, inventory and time are kept.

Mining speed depends on the block (dirt fast, stone slower, ores slower, bedrock cannot be mined). Torches need a solid block next to them and pop off when it is mined. Lumen Crystal (cyan ore deep underground) drops torches. The game saves automatically (every 45 s and on quit) to the user data folder; start a fresh world with `--new`.

## Combat and capture (step 2)

* You have 100 HP and 40 MP. Hits knock you back and give about 1 s of invulnerability (you blink). At 0 HP you respawn at the spawn point after 3 s with full HP/MP. HP regenerates slowly when you have not been hurt for a while; MP regenerates after a short pause.
* Hotbar: 1 Copper Pickaxe, 2 Torches, 3 Dirt, 4 Copper Sword, 5 Ember Staff (fire bolt, 6 MP), 6 Seed Charms, 7 Sap Salve. Captured monsters appear as a hotbar item with an HP bar.
* **Capturing:** hit a wild monster until its health is at or below its capture threshold (the bar shows a yellow tick and the monster gets a green seed marker; Ember Fox 40%, Green Slime 45%). Select Seed Charms and click on it: the charm arcs to the cursor. The chance starts at the monster's base value at the threshold and rises as its health falls (Ember Fox 35% at 40%, 95% at 0 HP). The monster shakes the charm up to three times; if it breaks free it is angry and the charm is spent. A charm that misses or hits a monster that is too healthy drops back as a pickup.
* The Ember Fox is immune to fire, so use the sword on it. Slimes and Cave Bats can be hurt by fire (bats take 1.5x).
* Your monster follows you, fights enemies and breathes fire (Ember Fox). It holds back on weakened wild monsters you could still capture, unless they attack it. At 0 HP it faints (KO) and stays in your party; any Sap Salve revives and heals it. Salves heal the active monster (R cycles), Glow Berries heal you.
* Wild monsters: Ember Fox (day or night, passive until hit, a few tiles from the start so the first capture is quick), Green Slime (day, hops), Hollow Husk (night, walks), Cave Bat (caves, flies), Moss Crawler (caves). New monsters are entries in `data/creatures.json`.
* Co-op rules are already in the core: every monster belongs to one player id, follows and fights for that player only, and each player has their own HP/MP, party and hotbar. Up to 4 players are supported by the simulation (online play comes in the co-op step).

## The eight monsters (step 3)

Every captured monster can be used two ways: **summon** it (Q, it follows and fights, F/G use its ability) or **become** it (T, you play as the monster, it has its own body, speed, jump, click-attack and the same F/G abilities). Wild versions run their own AI; all of them are caught with the normal weaken-then-Seed-Charm system. Each one has a rare variant (about 4-5% of wild spawns, sparkles, a star in its name, stronger).

| Monster | Where | Ability (summoned or shapeshifted) | Wild behaviour | Rare variant |
|---|---|---|---|---|
| Ember Fox | forest, near the start | F Fire Breath: cone of fire where you aim (fire immune itself) | passive, retaliates, breathes fire | Sun Fox: 7 flames, faster recharge |
| Burrow Mole | caves (a few on the surface) | F Tunnel Dig: 3-tall tunnel in the aimed direction (8 directions, 10 tiles, copper/iron ore ok, gold too hard) | runs away; when hit it burrows down and escapes | Gilded Mole: digs through gold, 14 tiles |
| Glow Moth | forest at night, caves, mushroom caverns | passive: lights up caves around you; F Lantern Flare: brighter for 6 s | flutters away, glows dimly | Aurora Moth: brighter, longer flare |
| Moss Elk | forest by day | F or E: ride it (fast, high jump; low ceilings knock you off). Friends can ride your elk | skittish, runs away, kicks when hit | Moonlit Elk: faster, jumps higher |
| Root Crawler | caves | F Wall Cling: climb walls (push into a wall, hold up/down) and hang from ceilings (hold up under one, S drops) | slow, climbs walls on its own | Crimson Crawler: climbs faster |
| Shell Boar | forest by day | F Shell Shield (4 s, blocks 85% damage for you and friends nearby), G Boar Charge | paws the ground, charges, gets dizzy | Crystal Boar: 95% block, stronger charge |
| Spore Toad | forest, mushroom caverns | F Spore Launch: shoots you and nearby players high; passive: land on it to bounce (works for any player) | hops about, harmless unless hit | Rainbow Toad: much higher launch |
| Crystal Bat | caves, mushroom caverns | passive: shows ore through the rock; F Crystal Ping: huge range for 5 s | flies away from you | Prism Bat: sees farther |

* **Shapeshift rules:** costs Wild Energy (100 max; 25 needed to start; drains about 4.5/s, so about 22 s; refills about 9/s a moment after you change back). Running out of energy, pressing T or Q, or the monster's HP reaching 0 changes you back. While transformed the monster's HP is your HP (your human HP is untouched), left click is the monster's own attack (a fox spits flames, a mole claws, an elk kicks...), you cannot mine or place blocks. Your own summoned monster is put away when you transform. Bats and moths fly (Space up, S down).
* **Personality:** each monster has idle quirks (fox sneezes embers, chases its tail; mole sniffs and peeks; moth loops and bonks; elk grazes, yawns, naps; crawler flips over; boar paws the ground; toad croaks; bat hangs upside down), speech bubbles and reactions (yelps when hit, shouts when using its ability).
* **Co-op rules in the core:** abilities are commands owned by a player id (nobody can fire someone else's monster) and their effects are rules, so combos just work: a boar shield covers friends near it, a toad launches whoever stands next to it and bounces any player, friends can ride your elk, a mole tunnel is world state everyone can walk through.
* **Debug keys** (switch off with `"debug_commands": false` in `data/game.json`): F6 spawns the next monster in front of you (Shift = its rare variant), F7 puts the next one straight into your party (Shift = rare), F8 adds all eight, F9 heals everything and refills Wild Energy. The party now holds 8 monsters.
* **Glow Mushroom Cavern:** monsters already list `mushroom` as a habitat and spawning asks `WorldGen.biome_at(x, y)`, but the cavern itself is not generated yet: that belongs to step 4.

## Boss, Blight and story (step 4b)

* **Keys:** E talks to Warden Elm (the guide by the campfire near the spawn), touches the Root Stone in the ruin or wakes the Guardian when you stand next to them (anywhere else E still rides an elk). E/Space next line, Esc skips a cutscene. J quest log (click to pin), M world map (left click marker, right click removes yours, wheel zooms), N marker where you stand. Notes and the Heartwood Ember are used with the left mouse button. Debug: F10 teleport to the arena (Shift: the ruin), F11 wake the Guardian / next phase / rematch, F12 spread the Blight now + 3 embers.
* **Grove Guardian** (clearing about 115 tiles east of the spawn): three phases (Awakened, Overgrowth at 70%, Amber Rage at 35%), seven telegraphed attacks (Root Slam + shockwaves, Root Spikes, Seed Volley, Vine Sweep, Spore Clouds, Hollowed minions, Root Eruption), exposed-heart windows for bonus damage, health x1.7 / x2.4 / x3.1 for 2-4 players. Fire burns spores, a Glow Moth flare interrupts it, a Shell Boar shield blocks it, platforms dodge shockwaves. Loot for every participant plus a capturable Guardian Sapling.
* **Blight:** after the Guardian falls, three Blight Hearts spread grey roots; Hollowed monsters spawn near them; standing on Blight slows you; Heartwood Embers cleanse it.
* **Quests:** 7 data-driven quests in any order, with markers on the minimap and the world map. The story is told by the intro, Warden Elm, notes, the Root Stone and the Hollow King after the boss. The King's name is one string in `data/story.json`.
* Full walkthrough: `docs/STEP4B_TEST_SCRIPT.md`.

## Run from source

1. Install Godot 4.3 (standard build): https://godotengine.org/download
2. `godot --path .` (or open the folder in the editor and press F5).

Useful options (after `--` when using the editor's run arguments): `--seed=123 --width=2048 --height=600 --new --no-save --touch --time=0.5 --zoom=3`.

## Tests

```
godot --headless --path . --script tests/run_tests_4a.gd       # step 4a: trees, objects, chests, crafting, equipment, skills, caverns, loot
godot --headless --path . --script tests/run_tests.gd          # game logic, 830+ checks (combat, capture, party, monsters, abilities, shapeshift)
godot --headless --path . --script tests/run_tests_4b.gd       # boss, Blight, quests, story, markers (200+ checks)
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/story_shots.tscn -- --no-save --new --out=/tmp/sshots   # step 4b screenshots
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/input_check.tscn -- --no-save   # real keyboard/mouse/touch path
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/shot_runner.tscn -- --no-save   # screenshots to /tmp/shots
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/monster_shots.tscn -- --no-save --out=/tmp/mshots   # all 8 monsters, quirks, shapeshift screenshots
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/combat_shots.tscn -- --no-save --zoom=2.2   # combat/capture screenshots to /tmp/cshots
godot --headless --path . --script tools/worldgen_preview.gd -- out.png 1337   # world overview image
```

## Export

Presets for Web, Linux, Windows and Android are in `export_presets.cfg`. Install the 4.3 export templates (Editor > Manage Export Templates), then e.g.:

```
godot --headless --path . --export-release "Linux"
godot --headless --path . --export-release "Windows Desktop"
godot --headless --path . --export-release "Web"          # needs an https/localhost server to run
godot --headless --path . --export-debug "Android"        # needs Android SDK + JDK 17 configured in Editor Settings
```

Output goes to `build/`. Web: serve the folder (`python3 -m http.server -d build/web`) and open it in a browser; on a phone it works in Chrome once hosted over https (e.g. itch.io HTML upload). Windows builds are unsigned, so SmartScreen shows a warning (More info > Run anyway).

### Automatic builds (recommended for the Android APK)

`.github/workflows/export.yml` builds Linux, Windows, Web and a debug-signed Android APK in GitHub Actions (Actions tab > latest run > Artifacts; run it manually with "Run workflow"). Install the APK on a phone by opening the downloaded file (allow "install unknown apps" for your browser once).

**Getting the builds:** the zipped Windows, Linux and Web builds are shared in the Hollowroot project files (they are not committed to git). The Web build also appears as an artifact on each GitHub Actions run (Actions tab > "Export builds" > latest run > Artifacts > `hollowroot-Web`), and the Android APK as `hollowroot-android-apk` on the same page (the APK workflow has not been tested yet).
