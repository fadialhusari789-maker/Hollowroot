# Sounds that exist but are not played yet (no game event for them)

These play from the F2 Sounds tab, and are registered in data/audio.json, but need the area or object that makes them:
- Marsh, Spiritfall, Clockwork music + ambience, and the library, dungeon, vault, shrine, cabin, hut ambience: wired to area ids `marsh`, `autumn`, `clockwork`, `library`, `dungeon`, `vault`, `shrine`, `cabin`, `hut` (data/audio.json maps.areas). They switch on as soon as `biome_at` or `structures.landmark_at` returns those ids.
- Mini-boss music (`miniboss`), Archive Warden and Tide Guardian sounds (warden_*, tide_*).
- Traps, levers, valves, bookshelf/vault/crypt/cell doors, rune puzzle, spring pad, steam, conveyor, gear, piston, urns, jars, cobwebs, glass, gravestones, water (drip, splash, wade), wisps, wind chimes, spirit gate, secret found.
  Future objects or story events can name them with an `"sfx": "<key>"` field and they play with no code change.
- The 12 new monsters (idle/attack/hurt/die): play automatically as `<monster_id>_<event>` once the monsters exist.
- Not available at all: UI hover sound on menu buttons, separate ambience volume (ambience follows Sound volume), sounds for guide NPC speech, sleeping, and Blight cleansing beyond the existing ones.
