# Hollowroot (demo, step 2: combat and monster capture)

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

## Run from source

1. Install Godot 4.3 (standard build): https://godotengine.org/download
2. `godot --path .` (or open the folder in the editor and press F5).

Useful options (after `--` when using the editor's run arguments): `--seed=123 --width=2048 --height=600 --new --no-save --touch --time=0.5 --zoom=3`.

## Tests

```
godot --headless --path . --script tests/run_tests.gd          # game logic, 290+ checks (incl. combat, capture, party)
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/input_check.tscn -- --no-save   # real keyboard/mouse/touch path
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/shot_runner.tscn -- --no-save   # screenshots to /tmp/shots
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
