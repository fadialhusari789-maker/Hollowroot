"""Step 7 content tables (tiles, objects, items, creatures, loot, notes).

Run `python3 tools/step7/make_data.py` to regenerate the JSON files under data/. The JSON is
the source of truth at runtime; this script only exists so the big tables stay readable.
"""

TILES = []
OBJECTS = []
ITEMS = []
CREATURES = []
LOOT = {}
NOTES = {}


def tile(id, name, color, solid=True, hardness=1.0, drops=None, speck=None, style="block", **kw):
    t = {"id": id, "name": name, "solid": solid, "hardness": hardness, "color": color, "style": style}
    if speck:
        t["speck"] = speck
    if drops:
        t["drops"] = drops
    t.update(kw)
    TILES.append(t)
    return t


def block_item(id, name, color, places=None):
    ITEMS.append({"id": id, "name": name, "max_stack": 999, "color": color, "places": places or id})


def block(id, name, color, hardness=1.0, speck=None, **kw):
    """A solid block that drops itself and can be placed again."""
    tile(id, name, color, True, hardness, drops=id, speck=speck, **kw)
    block_item(id, name, color, id)


def wall(id, color):
    """Back wall (drawn behind everything, never solid, not placeable)."""
    tile(id, id.replace("_", " ").title(), color, False, -1, style="block", wall=True)


def obj(id, name, size, color, item=True, interact=None, states=None, support="floor", **kw):
    o = {"id": id, "name": name, "size": size, "item": id, "hardness": kw.pop("hardness", 0.6), "support": support,
         "art": kw.pop("art", id), "color": color, "states": states or {"idle": {}}}
    if interact:
        o["interact"] = interact
    o.update(kw)
    OBJECTS.append(o)
    ITEMS.append({"id": id, "name": name, "max_stack": 99, "color": color, "places_object": id, **({} if item else {"hidden": True})})


def item(id, name, color, **kw):
    d = {"id": id, "name": name, "max_stack": kw.pop("max_stack", 99), "color": color}
    d.update(kw)
    ITEMS.append(d)


def material(id, name, color, desc=""):
    item(id, name, color, max_stack=999, material=True, **({"desc": desc} if desc else {}))


def melee(id, name, color, dmg, cd, reach, shape="arc", **kw):
    w = {"type": "melee", "damage": dmg, "knockback": kw.pop("kb", 160), "cooldown": cd, "duration": round(cd * 0.65, 2),
         "hit_start": 0.3, "reach": reach, "shape": shape}
    if shape == "arc":
        w["arc_deg"] = kw.pop("arc", 110)
    else:
        w["width"] = kw.pop("width", 12)
    item(id, name, color, max_stack=1, weapon=w, **kw)


def accessory(id, name, color, text, mods, icon="pouch"):
    item(id, name, color, max_stack=1, icon=icon, accessory={"text": text, "modifiers": mods})


def note_item(id, name, note_id, title, text):
    item(id, "Note: " + name, "#e8dcb0", max_stack=1, use={"type": "read", "note": note_id})
    NOTES[note_id] = {"title": title, "text": text}


# ------------------------------------------------------------------ tiles: Haunted Graveyard Marsh
block("marsh_grass", "Marsh Grass", "#4a5a3c", 0.5, "#38462c", style="grass", top_color="#6a8a4c")
block("marsh_mud", "Marsh Mud", "#4a3d30", 0.5, "#382e24", hazard={"kind": "slow", "mul": 0.8})
block("peat", "Peat", "#33271d", 0.6, "#241a12")
block("grave_soil", "Grave Soil", "#5a4a48", 0.6, "#463836")
tile("bog_water", "Bog Water", "#2f5a4cb8", False, -1, style="water", hazard={"kind": "liquid", "mul": 0.55, "drain": 1.0, "drain_after": 3.0}, liquid=True)
block("wisp_crystal_ore", "Wisp Crystal Ore", "#3a4a48", 1.4, "#7fe8d0", style="ore", light=4)
tile("iron_fence", "Iron Fence", "#3a3f4a", False, 0.4, drops="iron_fence", style="fence", tool="any")
block_item("iron_fence", "Iron Fence", "#3a3f4a")
tile("gravestone", "Gravestone", "#8a8e96", False, 0.8, drops="gravestone", style="gravestone", needs_support=True)
block_item("gravestone", "Gravestone", "#8a8e96")
tile("dead_log", "Dead Trunk", "#4a3e36", False, 1.0, drops="dead_wood", style="log", tool="axe", tree="trunk", speck="#30281f")
tile("dead_branch", "Dead Branches", "#3a312b", False, 0.2, style="branches", tool="any", tree="canopy")
tile("hanging_willow", "Hanging Willow", "#6a8a5a", False, 0.1, style="leaves", tool="any", tree="canopy")
tile("marsh_reeds", "Marsh Reeds", "#7a9a5a", False, 0.0, style="reeds", tool="any", needs_support=True)
tile("crypt_brick", "Crypt Brick", "#5a5f6a", True, 1.2, drops="crypt_brick", speck="#454a54")
block_item("crypt_brick", "Crypt Brick", "#5a5f6a")
tile("crypt_slab", "Crypt Slab", "#7a7f8a", True, 1.2, drops="crypt_brick", speck="#5a5f6a")
material("dead_wood", "Dead Wood", "#6a5a4a")
wall("wall_crypt", "#2a2d36")

# ------------------------------------------------------------------ tiles: Spiritfall Forest
block("autumn_grass", "Autumn Grass", "#8a5a2a", 0.5, "#6a4220", style="grass", top_color="#e0802a")
block("leaf_dirt", "Leaf Dirt", "#6a4326", 0.5, "#4f311c")
tile("autumn_log", "Autumn Trunk", "#6a4426", False, 1.2, drops="wood", style="log", tool="axe", tree="trunk", speck="#4a2e18")
tile("birch_log", "Birch Trunk", "#d8d4c8", False, 1.2, drops="wood", style="log", tool="axe", tree="trunk", speck="#8a8678")
tile("leaves_orange", "Orange Leaves", "#e0802a", False, 0.12, style="leaves", tool="any", tree="canopy")
tile("leaves_red", "Red Leaves", "#c4402a", False, 0.12, style="leaves", tool="any", tree="canopy")
tile("leaves_gold", "Golden Leaves", "#e8b830", False, 0.12, style="leaves", tool="any", tree="canopy")
tile("leaves_spirit", "Spirit Leaves", "#7fe0d8", False, 0.12, style="leaves", tool="any", tree="canopy", light=7)
tile("fallen_leaves", "Fallen Leaves", "#c8702a", False, 0.0, style="litter", tool="any", needs_support=True)
tile("autumn_grass_tall", "Tall Autumn Grass", "#d49a3a", False, 0.0, style="reeds", tool="any", needs_support=True)
block("spirit_amber_ore", "Spirit Amber Ore", "#6a4a30", 1.4, "#ffb03a", style="ore", light=5)
block("stone_path", "Stone Path", "#8a8478", 1.0, "#6a6458")
tile("stone_lantern", "Stone Lantern", "#9a9488", False, 0.5, drops="stone_lantern", style="lantern", light=12, needs_support=True, tool="any")
block_item("stone_lantern", "Stone Lantern", "#9a9488")
tile("spirit_lantern_post", "Spirit Lantern", "#7fe0d8", False, 0.5, style="lantern", light=13, needs_support=True, tool="any")
block("shrine_wood", "Shrine Wood", "#a8362a", 0.9, "#7a2418")
wall("wall_spirit", "#3a2a2a")
material("gold_maple_leaf", "Gold Maple Leaf", "#e8b830")
material("straw_bundle", "Straw Bundle", "#d8b860")
material("chestnut", "Chestnut", "#7a4a2a")
material("spirit_amber", "Spirit Amber", "#ffb03a")
material("spirit_bar", "Spirit Bar", "#ffc860")

# ------------------------------------------------------------------ tiles: Clockwork Ruins
block("riveted_wall", "Riveted Wall", "#5a4a42", 1.6, "#3e322c")
block("rust_plate", "Rust Plate", "#8a5638", 1.5, "#5e3a24")
block("brass_plate", "Brass Plate", "#c4a044", 1.5, "#8a6a28")
block("gear_block", "Gear Block", "#b08a3a", 1.5, "#6a4e18", style="gear", animate=4)
tile("glass_pane", "Glass Pane", "#9fd8e8a0", False, 0.3, drops="glass_pane", style="glass", tool="any")
block_item("glass_pane", "Glass Pane", "#9fd8e8")
tile("conveyor_right", "Conveyor (right)", "#6a6a74", True, 1.5, drops="conveyor_right", style="conveyor", hazard={"kind": "conveyor", "push": 60})
block_item("conveyor_right", "Conveyor (right)", "#6a6a74")
tile("conveyor_left", "Conveyor (left)", "#6a6a74", True, 1.5, drops="conveyor_left", style="conveyor", flip=True, hazard={"kind": "conveyor", "push": -60})
block_item("conveyor_left", "Conveyor (left)", "#6a6a74")
tile("steam_vent", "Steam Vent", "#7a7a84", True, 1.5, drops="steam_vent", style="vent", hazard={"kind": "steam", "period": 4.0, "burst": 1.0, "damage": 3, "height": 4})
block_item("steam_vent", "Steam Vent", "#7a7a84")
tile("spring_pad", "Spring Pad", "#d8884a", True, 1.0, drops="spring_pad", style="spring", hazard={"kind": "spring", "speed": 480})
block_item("spring_pad", "Spring Pad", "#d8884a")
block("cogstone_ore", "Cogstone Ore", "#5a4a42", 1.8, "#d0a860", style="ore", light=3)
block("aether_ore", "Aether Ore", "#3a3a54", 2.2, "#7fd0ff", style="ore", light=7)
tile("brass_lamp", "Brass Lamp", "#e8c860", False, 0.4, drops="brass_lamp", style="lantern", light=13, needs_support=True, tool="any")
block_item("brass_lamp", "Brass Lamp", "#e8c860")
tile("pipe", "Pipe", "#7a6a5a", False, 0.6, drops="pipe", style="pipe", tool="any")
block_item("pipe", "Pipe", "#7a6a5a")
wall("wall_clockwork", "#2e2622")
material("brass_cog", "Brass Cog", "#d8b050")
material("brass_bar", "Brass Bar", "#e0c060")
material("aether_shard", "Aether Shard", "#7fd0ff")
material("windup_key", "Wind-up Key", "#c8b070")
material("steam_core", "Steam Core", "#e8e8f0")
material("rust_scrap", "Rust Scrap", "#9a6a4a")
material("ectoplasm", "Ectoplasm", "#a8f0e0")
material("wisp_crystal", "Wisp Crystal", "#7fe8d0")
material("wisp_bar", "Wisp Bar", "#a0f0e0")
material("grave_dust", "Grave Dust", "#b8b0a8")
material("heron_feather", "Heron Feather", "#e8e8e0")
material("peat_clump", "Peat Clump", "#5a4634")

# ------------------------------------------------------------------ tiles: landmarks
block("library_brick", "Library Brick", "#7a6048", 1.2, "#5a4632")
block("library_plank", "Library Plank", "#8a6a44", 0.8, "#6a4e2e")
tile("bookshelf", "Bookshelf", "#6a4426", False, 0.5, drops="old_book", style="bookshelf", tool="any")
item("old_book", "Old Book", "#a86a4a", max_stack=99, desc="A crumbling book. Sells for little; reads like gossip.")
tile("rubble", "Rubble", "#7a7468", False, 0.4, style="rubble", tool="any", drops="stone")
tile("cobweb", "Cobweb", "#e8e8ece0", False, 0.05, style="cobweb", tool="any", hazard={"kind": "slow", "mul": 0.5}, drops="cobweb_silk")
material("cobweb_silk", "Cobweb Silk", "#e8e8ec")
tile("crumble_floor", "Crumbling Floor", "#8a7658", True, 0.8, style="crumble", hazard={"kind": "crumble", "delay": 0.7})
tile("floor_spikes", "Floor Spikes", "#9aa0a8", False, 0.0, style="spikes", hazard={"kind": "hurt", "damage": 14})
tile("spike_timed", "Spike Trap", "#a8aeb8", False, 0.0, style="spikes", hazard={"kind": "timed_hurt", "damage": 14, "period": 3.0, "active": 1.2})
tile("pressure_plate", "Pressure Plate", "#9a9488", False, 0.0, style="plate", hazard={"kind": "plate"})
tile("dart_trap_left", "Dart Trap (left)", "#6a6a72", True, 2.0, style="dart", hazard={"kind": "dart", "dir": -1, "damage": 12, "speed": 260})
tile("dart_trap_right", "Dart Trap (right)", "#6a6a72", True, 2.0, style="dart", flip=True, hazard={"kind": "dart", "dir": 1, "damage": 12, "speed": 260})
tile("wall_torch", "Wall Torch", "#ffb23a", False, 0.2, drops="torch", style="torch", light=12, needs_support=True, tool="any")
block("iron_bars", "Iron Bars", "#6a707a", 2.0, "#4a4f58", style="bars")
block("dungeon_brick", "Dungeon Brick", "#4a4d5a", 1.6, "#34363f")
tile("skull_pile", "Skull Pile", "#e0dccc", False, 0.3, style="skulls", tool="any")
tile("shackles", "Shackles", "#5a5f68", False, 0.3, style="shackles", tool="any")
tile("straw", "Straw", "#d0b058", False, 0.1, style="litter", tool="any")
block("vault_brick", "Vault Brick", "#8a7a52", 2.5, "#6a5a38")
block("rune_pillar", "Rune Pillar", "#6a6a80", 3.0, "#8a8ab0", style="pillar")
for r, col in (("a", "#ff6a4a"), ("b", "#4ac8ff"), ("c", "#ffe24a")):
    tile("vault_rune_" + r, "Vault Rune " + r.upper(), col, False, 0.0, style="rune", hazard={"kind": "rune", "rune": r}, light=5)
    tile("rune_hint_" + r, "Carved Rune " + r.upper(), col, False, -1, style="rune", light=5)
tile("treasure_pile", "Treasure Pile", "#f2d338", False, 1.0, style="treasure", light=6, tool="any", drops="ancient_coin")
item("ancient_coin", "Ancient Coin", "#f2d338", desc="Old currency of the Rootwardens. Worth keeping.")
block("shrine_stone", "Shrine Stone", "#7a8fa0", 1.4, "#5a6f80")
tile("water_still", "Still Water", "#3a78c8a8", False, -1, style="water", hazard={"kind": "liquid", "mul": 0.55}, liquid=True)
tile("seaglass", "Seaglass", "#7fe8e0c0", False, 0.4, style="glass", light=9, tool="any", drops="seaglass")
block_item("seaglass", "Seaglass", "#7fe8e0")
block("hut_plank", "Hut Plank", "#9a6a8a", 0.8, "#7a4e6a")
tile("spore_vent", "Spore Vent", "#8a7ab0", False, 0.0, style="vent", hazard={"kind": "timed_slow", "period": 5.0, "active": 1.6, "mul": 0.6}, light=5)
tile("boss_gate", "Sealed Gate", "#6a5a48", True, 3.5, style="bars")
tile("hanging_herbs", "Hanging Herbs", "#7aa860", False, 0.0, style="reeds", tool="any")
tile("hay", "Hay", "#d8b860", False, 0.1, style="litter", tool="any")
wall("wall_library", "#3e2e22")
wall("wall_cabin", "#4a3622")
wall("wall_dungeon", "#26282e")
wall("wall_vault", "#3a3322")
wall("wall_shrine", "#2e3c48")
wall("wall_hut", "#4a3458")

# ------------------------------------------------------------------ objects
obj("library_chest", "Library Chest", [2, 2], "#7a5a3a", interact="chest", art="chest", tint="#d8b890", sfx="chest_creak_old")
obj("dungeon_chest", "Dungeon Chest", [2, 2], "#5a5f6a", interact="chest", art="chest", tint="#9aa0b0", sfx="chest_creak_old")
obj("vault_chest", "Vault Chest", [2, 2], "#c8a838", interact="chest", art="chest", tint="#ffe090", sfx="chest_vault_open")
obj("shrine_chest", "Shrine Chest", [2, 2], "#4a8aa0", interact="chest", art="chest", tint="#a0e0f0")
obj("marsh_chest", "Marsh Chest", [2, 2], "#4a5a48", interact="chest", art="chest", tint="#a0b8a0", sfx="chest_creak_old")
obj("autumn_chest", "Autumn Chest", [2, 2], "#c8602a", interact="chest", art="chest", tint="#f0a060")
obj("brass_chest", "Brass Chest", [2, 2], "#c4a044", interact="chest", art="chest", tint="#f0d070")
obj("cabin_chest", "Cabin Chest", [2, 2], "#8a6a3a", interact="chest", art="chest")
obj("vault_door", "Vault Door", [2, 4], "#8a7a52", item=False, interact="lock", key="vault_key", consume_key=True, art="door",
    states={"closed": {"solid": True}, "open": {"solid": False}}, hardness=99, sfx_open="vault_door_open", locked_msg="Sealed. Step the runes in order, or find a Vault Key.", tint="#c8b070")
obj("cell_door", "Cell Door", [1, 3], "#6a707a", item=False, interact="lock", key="dungeon_key", consume_key=False, art="door",
    states={"closed": {"solid": True}, "open": {"solid": False}}, hardness=99, sfx_open="cell_door_creak", locked_msg="Locked. Maybe a Dungeon Key opens it.", tint="#9aa0b0", locked=True)
obj("cabin_door", "Cabin Door", [1, 3], "#8a5a2e", item=False, interact="door", art="door", states={"closed": {"solid": True}, "open": {"solid": False}}, hardness=0.6)
obj("hut_door", "Hut Door", [1, 3], "#9a6a8a", item=False, interact="door", art="door", states={"closed": {"solid": True}, "open": {"solid": False}}, hardness=0.6, tint="#d8a0c8")
obj("crypt_door", "Crypt Door", [1, 3], "#5a5f6a", item=False, interact="door", art="door", states={"closed": {"solid": True}, "open": {"solid": False}}, tint="#9aa0b0")
obj("lever", "Lever", [1, 1], "#8a8e96", item=False, interact="lever", art="stool", states={"off": {}, "on": {}}, hardness=99, tint="#c8a050")
obj("weapon_rack", "Weapon Rack", [3, 2], "#7a5230", art="table", tint="#a08060")
obj("wardens_desk", "Warden's Desk", [3, 2], "#6a4426", art="table", tint="#a88060")
obj("wall_map", "Wall Map", [2, 2], "#d8c898", art="table", tint="#e8d8a8", support="wall")
obj("stag_trophy", "Stag Trophy", [2, 2], "#8a6a4a", art="table", tint="#b89870", support="wall")
obj("cabin_fireplace", "Fireplace", [3, 3], "#8a8e96", art="furnace", states={"idle": {"light": 12}}, tint="#d0c0b0")
obj("rug", "Rug", [4, 1], "#a83a3a", art="bench", tint="#c05050", support="floor")
obj("reading_desk", "Reading Desk", [3, 2], "#6a4426", art="table", tint="#a88060")
obj("book_pedestal", "Book Pedestal", [1, 2], "#8a8e96", art="chair", tint="#b8b0a0")
obj("chandelier", "Chandelier", [3, 2], "#d8b040", art="candelabra", states={"idle": {"light": 12}}, support="none", tint="#e8c860")
obj("seaglass_lantern", "Seaglass Lantern", [1, 2], "#7fe8e0", art="glow_lantern", states={"idle": {"light": 12}}, tint="#a0f0e8")
obj("tide_statue", "Tide Statue", [2, 4], "#7a8fa0", art="grandfather_clock", tint="#a0c0d0")
obj("shrine_altar", "Shrine Altar", [3, 2], "#7a8fa0", art="table", tint="#a0c0d0")
obj("cell_bed", "Straw Bed", [3, 1], "#b09850", art="bench", tint="#d0b860", support="floor")
obj("hanging_cage", "Hanging Cage", [1, 2], "#6a707a", art="glow_lantern", states={"idle": {}}, support="none", tint="#90989a")
obj("vault_pedestal", "Gem Pedestal", [1, 2], "#8a7a52", art="chair", tint="#c8b070")
obj("mushroom_bed", "Mushroom Bed", [3, 1], "#b080c0", art="bench", tint="#c898d8")
obj("cauldron", "Cauldron", [2, 2], "#4a4a58", art="cooking_pot", states={"idle": {"light": 6}}, station="alchemy_table", tint="#8a8aa0")
obj("jar_shelf", "Jar Shelf", [3, 2], "#7a5a8a", art="dresser", tint="#b090c0")
obj("spore_lamp", "Spore Lamp", [1, 2], "#a888e0", art="glow_lantern", states={"idle": {"light": 11}}, tint="#c8a8f8")
obj("fox_statue", "Fox Statue", [2, 2], "#8a8478", art="table", tint="#b0aa9c")
obj("spirit_gate", "Spirit Gate", [6, 5], "#c4402a", art="grandfather_clock", item=False, hardness=99, support="floor", tint="#e07050")
obj("autumn_shrine_altar", "Spirit Altar", [3, 2], "#c4402a", art="table", tint="#e08060")
obj("grave_urn", "Burial Urn", [1, 2], "#7a6a5a", art="chair", tint="#a09080", sfx="urn_break")
obj("broken_automaton", "Broken Automaton", [3, 4], "#8a6a4a", art="grandfather_clock", item=False, hardness=2.0, tint="#a08060")
obj("giant_gear", "Giant Gear", [4, 4], "#b08a3a", art="grandfather_clock", item=False, hardness=2.0, tint="#d0a850")
obj("wall_clock", "Wall Clock", [2, 2], "#c4a044", art="table", support="wall", tint="#e0c070")
obj("steam_engine", "Steam Engine", [4, 3], "#6a5a4a", art="furnace", states={"idle": {"light": 6}}, tint="#9a8a7a")
obj("tome_lectern", "Lectern", [1, 2], "#6a4426", art="chair", tint="#a88060")

# ------------------------------------------------------------------ items: weapons and accessories
melee("bone_blade", "Bone Blade", "#e8e0d0", 17, 0.38, 54)
melee("leaf_blade", "Leaf Blade", "#e0802a", 21, 0.34, 56, kb=140)
melee("cog_sword", "Cog Sword", "#d8b050", 29, 0.36, 60, kb=200)
melee("jailers_dagger", "Jailer's Dagger", "#9aa0a8", 14, 0.26, 40, kb=100)
melee("vault_broadsword", "Vault Broadsword", "#e8c860", 32, 0.5, 66, kb=260, arc=130)
melee("rusty_spear", "Rusty Spear", "#9a6a4a", 15, 0.46, 76, shape="thrust", width=12)
melee("heron_spear", "Heron Spear", "#e8e8e0", 20, 0.42, 82, shape="thrust", width=12)
melee("gravediggers_shovel", "Gravedigger's Shovel", "#8a8e96", 24, 0.55, 58, kb=300)
item("tide_staff", "Tide Staff", "#4ac8ff", max_stack=1, spell={"mana": 7, "damage": 22, "speed": 360, "cooldown": 0.36, "element": "frost", "ttl": 1.2, "radius": 6, "knockback": 90})
item("wisp_wand", "Wisp Wand", "#7fe8d0", max_stack=1, spell={"mana": 4, "damage": 11, "speed": 300, "cooldown": 0.3, "element": "spore", "ttl": 1.2, "radius": 5, "knockback": 50})
item("amber_staff", "Amber Staff", "#ffb03a", max_stack=1, spell={"mana": 8, "damage": 26, "speed": 360, "cooldown": 0.4, "element": "fire", "ttl": 1.2, "radius": 6, "knockback": 110})
item("brass_charm", "Brass Charm", "#e0c060", max_stack=99, capture={"power": 2.0, "speed": 340, "cooldown": 0.5, "range": 16}, desc="A clockwork charm. Strong capture power.")
item("wisp_charm", "Wisp Charm", "#7fe8d0", max_stack=99, capture={"power": 1.7, "speed": 340, "cooldown": 0.5, "range": 15})
accessory("archivists_lens", "Archivist's Lens", "#c8e8ff", "Lights the way and sharpens aim: +1 light, +8% melee damage", [{"stat": "light", "add": 1}, {"stat": "melee_damage", "mul": 1.08}], "ring")
accessory("warden_tome", "Warden's Tome", "#a86a4a", "+30 mana, +12% spell damage", [{"stat": "mp", "add": 30}, {"stat": "magic_damage", "mul": 1.12}], "pouch")
accessory("tide_pearl", "Tide Pearl", "#d8f0ff", "+15% mana regeneration, +20 mana", [{"stat": "mp_regen", "mul": 1.15}, {"stat": "mp", "add": 20}], "ring")
accessory("shrine_charm", "Shrine Charm", "#4a8aa0", "Fall gently and heal faster", [{"stat": "fall_gravity_mult", "mul": 0.85}, {"stat": "hp_regen", "mul": 1.3}], "pouch")
accessory("jailers_ring", "Jailer's Ring", "#8a8e96", "+4 defense", [{"stat": "defense", "add": 4}], "ring")
accessory("vault_ring", "Vault Ring", "#f2d338", "+12% damage, +20 HP", [{"stat": "melee_damage", "mul": 1.12}, {"stat": "magic_damage", "mul": 1.12}, {"stat": "hp", "add": 20}], "ring")
accessory("hermits_charm", "Hermit's Charm", "#b080c0", "Capture power +20%, energy +20", [{"stat": "capture_power", "mul": 1.2}, {"stat": "energy_max", "add": 20}], "pouch")
accessory("wisp_lantern", "Wisp Lantern", "#7fe8d0", "Glows (+2 light), +10 HP", [{"stat": "light", "add": 2}, {"stat": "hp", "add": 10}], "pouch")
accessory("spirit_lantern_charm", "Spirit Lantern Charm", "#7fe0d8", "+12% fire damage, +1 light", [{"stat": "fire_damage", "mul": 1.12}, {"stat": "light", "add": 1}], "pouch")
accessory("fox_tail_charm", "Fox Tail Charm", "#e8782a", "Run 12% faster, jump a bit longer", [{"stat": "max_speed", "mul": 1.12}, {"stat": "jump_hold_time", "mul": 1.12}], "pouch")
accessory("pocket_watch", "Pocket Watch", "#d8b050", "+12% attack speed, +8% mine speed", [{"stat": "melee_speed", "mul": 1.12}, {"stat": "mine_speed", "mul": 1.08}], "ring")
item("vault_key", "Vault Key", "#e8c860", max_stack=9, desc="Opens a Treasure Vault door.")
item("dungeon_key", "Dungeon Key", "#9aa0a8", max_stack=9, desc="Opens a locked dungeon cell.")
item("vault_gem", "Vault Gem", "#ff6a9a", max_stack=99, desc="A flawless gem from a Treasure Vault.")
item("spore_jar", "Spore Jar", "#b080c0", max_stack=99, desc="A jar of drifting spores.")
item("herb_bundle", "Herb Bundle", "#7aa860", max_stack=99, material=True)
item("tide_scale", "Tide Scale", "#7fd0ff", max_stack=99, material=True)
note_item("note_archive_ledger", "Archive Ledger", "archive_ledger", "The Archive Ledger",
          "Lent out: 4,112 volumes. Returned: 11. The Warden has stopped counting and started guarding. Shh. It can hear you reading.")
note_item("note_warden_journal", "Warden's Journal", "warden_journal", "The Warden's Journal",
          "Day 40: the roots are quiet. Day 41: the roots are very quiet. Day 42: I have moved the bed away from the north wall, just in case.")
note_item("note_tide_carving", "Tide Carving", "tide_carving", "Tide Carving",
          "Where the water rises, the guardian wakes. Where the guardian sleeps, the shrine remembers every name that was ever said into the pool.")
note_item("note_prisoner", "Prisoner's Scratches", "prisoner_scratches", "Prisoner's Scratches",
          "Forty-one scratches on the wall. The jailer's ring is in the guard room. The key hides where the floor spits fire. I think the walls are listening.")
note_item("note_vault_inscription", "Vault Inscription", "vault_inscription", "Vault Inscription",
          "Three runes, three steps. The sun first, then the sky, then the ember. Step wrong and the stones forget you.")
note_item("note_hermit_recipe", "Hermit's Recipe", "hermit_recipe", "Hermit's Recipe",
          "Glow tonic: two spore jars, one herb bundle, a pinch of patience. If it smells like regret you have added too much patience.")
note_item("note_gravedigger", "Gravedigger's Log", "gravedigger_log", "Gravedigger's Log",
          "Dug nineteen holes this week. Filled eleven. The rest got up on their own and went for a walk.")
note_item("note_keeper", "Lantern Keeper's Note", "keeper_note", "Lantern Keeper's Note",
          "The lanterns only burn for those who remember the foxes. I light them every dusk. Nobody asks why. That is the point.")
note_item("note_overseer", "Overseer's Memo", "overseer_memo", "Overseer's Memo",
          "Production is up 300 percent. Staff are down 100 percent. Efficiency is perfect. Please stop sending the maintenance requests.")

# ------------------------------------------------------------------ loot tables
def rolls(*e):
    return [dict(zip(("id", "min", "max", "chance"), x)) if len(x) == 4 else dict(zip(("id", "min", "max"), x)) for x in e]


LOOT["library"] = {"rolls": rolls(("torch", 6, 12), ("old_book", 2, 5), ("silver_bar", 2, 5, 0.6), ("minor_potion", 1, 2, 0.6), ("note_archive_ledger", 1, 1, 0.5), ("gold_bar", 1, 3, 0.3)),
                    "pick_one": [{"id": "warden_tome", "w": 1}, {"id": "stone_ring", "w": 2}, {"id": "heart_pendant", "w": 2}, {"id": "lantern_charm", "w": 2}]}
LOOT["cabin"] = {"rolls": rolls(("torch", 10, 20), ("sap_salve", 2, 4), ("minor_potion", 2, 4), ("wood", 10, 20), ("copper_bar", 2, 5, 0.7), ("seed_charm", 3, 6))}
LOOT["shrine"] = {"rolls": rolls(("silver_bar", 3, 6), ("seaglass", 3, 8), ("tide_scale", 2, 4), ("minor_potion", 1, 3), ("note_tide_carving", 1, 1, 0.5)),
                  "pick_one": [{"id": "shrine_charm", "w": 1}, {"id": "tide_pearl", "w": 1}, {"id": "feather_charm", "w": 2}]}
LOOT["dungeon"] = {"rolls": rolls(("torch", 8, 14), ("iron_bar", 3, 7), ("silver_bar", 2, 4, 0.6), ("minor_potion", 1, 3), ("note_prisoner", 1, 1, 0.4)),
                   "pick_one": [{"id": "jailers_ring", "w": 2}, {"id": "jailers_dagger", "w": 2}, {"id": "rusty_spear", "w": 2}, {"id": "stone_ring", "w": 1}]}
LOOT["dungeon_key"] = {"rolls": rolls(("dungeon_key", 1, 1), ("iron_bar", 2, 4), ("torch", 6, 10))}
LOOT["dungeon_vault_key"] = {"rolls": rolls(("vault_key", 1, 1), ("silver_bar", 2, 4), ("minor_potion", 1, 2))}
LOOT["vault"] = {"rolls": rolls(("gold_bar", 4, 9), ("vault_gem", 1, 3), ("ancient_coin", 4, 12), ("glow_tonic", 1, 3), ("note_vault_inscription", 1, 1, 0.6)),
                 "pick_one": [{"id": "vault_ring", "w": 2}, {"id": "vault_broadsword", "w": 1}, {"id": "amber_staff", "w": 1}, {"id": "pocket_watch", "w": 1}]}
LOOT["hut"] = {"rolls": rolls(("glow_tonic", 1, 3), ("spore_jar", 2, 4), ("herb_bundle", 3, 6), ("wisp_charm", 2, 5, 0.6), ("note_hermit_recipe", 1, 1, 0.5)),
               "pick_one": [{"id": "hermits_charm", "w": 1}, {"id": "mining_ring", "w": 1}]}
LOOT["marsh"] = {"rolls": rolls(("grave_dust", 3, 8), ("wisp_crystal", 1, 4), ("minor_potion", 1, 2), ("silver_bar", 1, 4, 0.7), ("note_gravedigger", 1, 1, 0.4)),
                 "pick_one": [{"id": "wisp_lantern", "w": 1}, {"id": "bone_blade", "w": 2}, {"id": "wisp_wand", "w": 2}]}
LOOT["autumn"] = {"rolls": rolls(("spirit_amber", 2, 5), ("gold_maple_leaf", 3, 8), ("glow_berry", 2, 5), ("seed_charm", 3, 6), ("note_keeper", 1, 1, 0.4)),
                  "pick_one": [{"id": "spirit_lantern_charm", "w": 1}, {"id": "fox_tail_charm", "w": 1}, {"id": "leaf_blade", "w": 2}]}
LOOT["brass"] = {"rolls": rolls(("brass_cog", 3, 8), ("brass_bar", 2, 5), ("aether_shard", 1, 3), ("steam_core", 1, 2), ("gold_bar", 2, 5, 0.7), ("note_overseer", 1, 1, 0.4)),
                 "pick_one": [{"id": "cog_sword", "w": 2}, {"id": "pocket_watch", "w": 1}, {"id": "brass_charm", "w": 2}]}
LOOT["warden_drop"] = {"rolls": rolls(("gold_bar", 3, 6), ("old_book", 3, 6)), "pick_one": [{"id": "archivists_lens", "w": 1}]}
LOOT["tide_drop"] = {"rolls": rolls(("silver_bar", 5, 9), ("tide_scale", 3, 6)), "pick_one": [{"id": "tide_staff", "w": 1}]}

# ------------------------------------------------------------------ creatures
FORM_BASIC = {"speed": 170, "jump_speed": 300, "accel": 1200}


def creature(id, name, size, hp, art_kind, colors, move, attack, spawn, drops, ab=None, form_attack=None, personality="", defense=0,
             hostile=True, capture=None, variants=None, speed_form=170, quirks=None, reactions=None, ai=None, resist=None, rarity=""):
    c = {"id": id, "name": name, "size": size, "hp": hp, "defense": defense, "hostile": hostile, "kb_resist": 0.15,
         "move": move, "ai": ai or {"sight": 13}, "attack": attack, "art": {"kind": art_kind, "colors": colors},
         "drops": drops, "personality": personality}
    if spawn:
        c["spawn"] = spawn
    if resist:
        c["resist"] = resist
    if capture:
        c["capture"] = capture
        c["aggro_on_hit"] = True
    if ab:
        c["abilities"] = ab
    if capture:
        fa = form_attack or {"type": "melee", "name": "Strike", "damage": 8, "reach": 24, "knockback": 100, "cooldown": 0.5}
        c["form"] = {"speed": speed_form, "jump_speed": 320, "accel": 1200, "attack": fa}
        c["rarity"] = rarity or "uncommon"
    if variants:
        c["variants"] = variants
    if quirks:
        c["quirks"] = quirks
    if reactions:
        c["reactions"] = reactions
    return c


def walk(speed=40, chase=75, jump=300, accel=600):
    return {"type": "walk", "speed": speed, "chase_speed": chase, "accel": accel, "jump_speed": jump, "step": 16}


def fly(speed=34, chase=80, accel=300):
    return {"type": "fly", "speed": speed, "chase_speed": chase, "accel": accel}


def drop(i, lo=1, hi=1, ch=1.0):
    return {"item": i, "min": lo, "max": hi, "chance": ch}


def cap(th=0.4, base=0.3, mx=0.9):
    return {"threshold": th, "base": base, "max": mx, "shake_time": 0.7}


def var(id, name, chance, colors, hp_mult=1.3, extra=None):
    p = {"art": {"colors": colors}}
    if extra:
        p.update(extra)
    p["hp_mult"] = hp_mult
    return {"id": id, "name": name, "chance": chance, "patch": p}


# Marsh
CREATURES.append(creature("marsh_wisp", "Marsh Wisp", [18, 18], 34, "moth",
    {"body": "#bfeee0", "wing": "#7fe8d0", "wing_edge": "#d8fff4", "glow": "#9ff8e0", "dark": "#3a6a60"}, fly(30, 75, 280),
    {"type": "breath", "damage": 7, "range": 5.5, "cooldown": 2.4, "windup": 0.5, "element": "spore", "knockback": 60, "projectiles": 1, "spread": 0.0, "speed": 200, "ttl": 0.7, "radius": 6},
    {"habitats": ["marsh"], "weight": 1.0, "day": False, "night": True, "max_near": 3},
    [drop("ectoplasm", 1, 2, 0.6), drop("wisp_crystal", 1, 1, 0.2)],
    ab={"passive": {"type": "light", "name": "Wisp Glow", "desc": "A pale lantern that follows you", "level": 12, "wild_level": 8},
        "primary": {"type": "flare", "name": "Wisp Flare", "desc": "A bright flash that lights the dark", "level": 15, "time": 5.0, "cooldown": 9.0}},
    form_attack={"type": "breath", "name": "Ghost Flame", "damage": 5, "projectiles": 2, "spread": 0.2, "speed": 240, "ttl": 0.3, "radius": 5, "element": "spore", "knockback": 50, "cooldown": 0.5},
    personality="Curious, drifty, afraid of loud noises.", capture=cap(0.45, 0.3), speed_form=150,
    variants=[var("frost", "Frost Wisp", 0.05, {"body": "#d8f0ff", "wing": "#7fc8ff", "wing_edge": "#f0fbff", "glow": "#bfe8ff", "dark": "#3a5a78"}, 1.3, {"attack": {"element": "frost"}})]))
CREATURES.append(creature("grave_hound", "Grave Hound", [28, 20], 55, "fox",
    {"body": "#6a6e78", "belly": "#a8acb8", "tail_tip": "#d0d4e0", "dark": "#2e3038"}, walk(48, 120, 300, 800),
    {"type": "contact", "damage": 11, "cooldown": 1.0, "knockback": 170},
    {"habitats": ["marsh"], "weight": 1.0, "day": True, "night": True, "max_near": 2},
    [drop("grave_dust", 1, 3, 0.7), drop("bone_blade", 1, 1, 0.03)],
    ab={"primary": {"type": "buff", "name": "Howl", "desc": "A howl that makes you and nearby friends run faster", "stat": "max_speed", "mul": 1.3, "duration": 6.0, "radius": 9, "cooldown": 14.0}},
    form_attack={"type": "melee", "name": "Bite", "damage": 11, "reach": 24, "knockback": 130, "cooldown": 0.45},
    personality="Loyal once it stops growling.", capture=cap(0.4, 0.28), speed_form=230,
    variants=[var("ember", "Ember Hound", 0.05, {"body": "#8a4a3a", "belly": "#e0a070", "tail_tip": "#ffd8a0", "dark": "#3a1a14"}, 1.3, {"abilities": {"primary": {"stat": "melee_damage", "name": "Burning Howl", "mul": 1.3}}})]))
CREATURES.append(creature("bone_heron", "Bone Heron", [20, 44], 70, "biped",
    {"body": "#e8e4d4", "dark": "#8a8678", "eye": "#ff5a4a"}, walk(34, 70, 300, 500),
    {"type": "contact", "damage": 13, "cooldown": 1.2, "knockback": 180},
    {"habitats": ["marsh"], "weight": 0.9, "day": True, "night": True, "max_near": 2},
    [drop("heron_feather", 1, 2, 0.6), drop("heron_spear", 1, 1, 0.03)], ai={"sight": 14}))
CREATURES.append(creature("peat_lurker", "Peat Lurker", [26, 18], 60, "toad",
    {"body": "#4a3d30", "belly": "#7a6a50", "eye": "#ffd24a", "dark": "#241a12", "spot": "#6a5a40"}, walk(22, 55, 280, 500),
    {"type": "contact", "damage": 14, "cooldown": 1.3, "knockback": 200},
    {"habitats": ["marsh"], "weight": 0.9, "day": True, "night": True, "max_near": 2},
    [drop("peat_clump", 1, 3, 0.8)], ai={"sight": 9}))
# Spiritfall
CREATURES.append(creature("spirit_fox", "Spirit Fox", [26, 18], 48, "fox",
    {"body": "#f0e6d0", "belly": "#ffffff", "tail_tip": "#7fe8d8", "dark": "#a89878"}, walk(46, 115, 310, 800),
    {"type": "breath", "damage": 8, "range": 5.0, "cooldown": 2.2, "windup": 0.45, "element": "fire", "knockback": 100, "projectiles": 3, "spread": 0.5, "speed": 220, "ttl": 0.32, "radius": 6},
    {"habitats": ["autumn"], "weight": 1.0, "day": False, "night": True, "max_near": 2},
    [drop("spirit_amber", 1, 1, 0.3)],
    ab={"primary": {"type": "breath", "name": "Tail Flare", "desc": "A wide fan of spirit fire", "cooldown": 3.0, "damage": 11, "range": 5, "projectiles": 7, "spread": 0.9, "speed": 230, "ttl": 0.3, "radius": 6, "element": "fire", "knockback": 120}},
    form_attack={"type": "breath", "name": "Flame Whip", "damage": 6, "projectiles": 3, "spread": 0.35, "speed": 250, "ttl": 0.28, "radius": 5, "element": "fire", "knockback": 70, "cooldown": 0.45},
    personality="Playful. Leaves ember paw prints.", capture=cap(0.4, 0.3), speed_form=210,
    variants=[var("blossom", "Blossom Fox", 0.05, {"body": "#ffd8e8", "belly": "#ffffff", "tail_tip": "#ff7fb0", "dark": "#b87890"}, 1.3)]))
CREATURES.append(creature("chestnut_beetle", "Chestnut Beetle", [24, 16], 80, "boar",
    {"body": "#7a4a2a", "shell": "#8a5a30", "shell_dark": "#4a2e18", "tusk": "#d8c8a0", "snout": "#5a3a20", "dark": "#2e1c0e"}, walk(30, 70, 250, 500),
    {"type": "charge", "damage": 12, "windup": 0.7, "speed": 230, "duration": 0.8, "cooldown": 3.5, "recover": 1.2, "knockback": 220, "range": 8},
    {"habitats": ["autumn"], "weight": 1.0, "day": True, "night": True, "max_near": 2},
    [drop("chestnut", 1, 3, 0.8)], defense=3,
    ab={"primary": {"type": "charge", "name": "Chestnut Roll", "desc": "Curls up and rolls into enemies", "speed": 320, "distance": 7, "damage": 15, "cooldown": 5.0, "knockback": 240}},
    form_attack={"type": "melee", "name": "Shell Bump", "damage": 12, "reach": 22, "knockback": 220, "cooldown": 0.6},
    personality="Grumpy, but warms up with snacks.", capture=cap(0.45, 0.3), speed_form=160,
    variants=[var("golden", "Golden Beetle", 0.05, {"body": "#d8b030", "shell": "#f0d050", "shell_dark": "#a08020", "tusk": "#fff0c0", "snout": "#c09020", "dark": "#604810"}, 1.3)]))
CREATURES.append(creature("leaf_whirl", "Leaf Whirl", [20, 20], 40, "bat",
    {"body": "#c4602a", "wing": "#e0802a", "eye": "#fff0a0", "dark": "#7a3a18"}, fly(40, 85, 330),
    {"type": "breath", "damage": 8, "range": 6.0, "cooldown": 2.0, "windup": 0.4, "element": "", "knockback": 80, "projectiles": 3, "spread": 0.5, "speed": 240, "ttl": 0.4, "radius": 5},
    {"habitats": ["autumn"], "weight": 1.0, "day": True, "night": False, "max_near": 3},
    [drop("gold_maple_leaf", 1, 2, 0.5)]))
CREATURES.append(creature("scarecrow_stalker", "Scarecrow Stalker", [20, 44], 85, "biped",
    {"body": "#b89850", "dark": "#5a4220", "eye": "#ff6a2a"}, walk(30, 85, 320, 600),
    {"type": "contact", "damage": 15, "cooldown": 1.1, "knockback": 200},
    {"habitats": ["autumn"], "weight": 1.2, "day": False, "night": True, "max_near": 2},
    [drop("straw_bundle", 1, 3, 0.7)], defense=1, ai={"sight": 15}))
# Clockwork
CREATURES.append(creature("cog_beetle", "Cog Beetle", [22, 16], 75, "crawler",
    {"body": "#b08a3a", "dark": "#5a3e14", "leg": "#6a4e1a", "eye": "#ff4a3a"}, walk(34, 80, 250, 600),
    {"type": "contact", "damage": 14, "cooldown": 1.0, "knockback": 180},
    {"habitats": ["clockwork"], "weight": 1.0, "max_near": 3},
    [drop("brass_cog", 1, 2, 0.6), drop("windup_key", 1, 1, 0.1)], defense=2,
    ab={"primary": {"type": "buff", "name": "Wind-up", "desc": "Winds up your whole party: attacks come faster", "stat": "melee_speed", "mul": 1.3, "duration": 7.0, "radius": 9, "cooldown": 15.0}},
    form_attack={"type": "melee", "name": "Pincer", "damage": 11, "reach": 22, "knockback": 130, "cooldown": 0.45},
    personality="Ticks when it is happy. Stops ticking when it is sad.", capture=cap(0.4, 0.28), speed_form=165,
    variants=[var("silver", "Silver Cog Beetle", 0.05, {"body": "#c8ccd8", "dark": "#6a6e7a", "leg": "#8a8e9a", "eye": "#7fe8ff"}, 1.3)]))
CREATURES.append(creature("kettle_drone", "Kettle Drone", [22, 20], 50, "crystal_bat",
    {"body": "#c8a060", "wing": "#e8e8f0", "crystal": "#fff0c8", "eye": "#ff8a3a", "dark": "#5a4020"}, fly(48, 105, 380),
    {"type": "breath", "damage": 9, "range": 5.0, "cooldown": 2.4, "windup": 0.5, "element": "fire", "knockback": 90, "projectiles": 3, "spread": 0.4, "speed": 210, "ttl": 0.3, "radius": 6},
    {"habitats": ["clockwork"], "weight": 1.0, "max_near": 2},
    [drop("steam_core", 1, 1, 0.3), drop("brass_cog", 1, 1, 0.4)],
    ab={"primary": {"type": "stun", "name": "Whistle", "desc": "A shrill whistle that stuns enemies in front of it", "radius": 7, "time": 2.2, "cone": 0.9, "cooldown": 11.0}},
    form_attack={"type": "breath", "name": "Steam Jet", "damage": 5, "projectiles": 3, "spread": 0.3, "speed": 230, "ttl": 0.28, "radius": 5, "element": "fire", "knockback": 60, "cooldown": 0.5},
    personality="Whistles when excited. Everything is exciting.", capture=cap(0.45, 0.3), speed_form=190,
    variants=[var("copper", "Copper Drone", 0.05, {"body": "#d88a5a", "wing": "#f8e0c8", "crystal": "#ffd8b0", "eye": "#ffe24a", "dark": "#6a3a20"}, 1.3)]))
CREATURES.append(creature("rust_automaton", "Rust Automaton", [24, 46], 140, "biped",
    {"body": "#8a5a3a", "dark": "#3e2414", "eye": "#ff8a3a"}, walk(22, 48, 260, 400),
    {"type": "contact", "damage": 20, "cooldown": 1.4, "knockback": 260},
    {"habitats": ["clockwork"], "weight": 0.8, "max_near": 2},
    [drop("rust_scrap", 2, 4, 0.9), drop("brass_cog", 1, 2, 0.4)], defense=5, ai={"sight": 12}))
CREATURES.append(creature("gear_mite", "Gear Mite", [16, 16], 38, "blob",
    {"body": "#c8a050", "dark": "#6a4e1a", "eye": "#ff4a3a", "shine": "#fff0b0"}, {"type": "hop", "speed": 40, "chase_speed": 110, "accel": 700, "jump_speed": 260, "step": 16},
    {"type": "contact", "damage": 10, "cooldown": 0.8, "knockback": 150},
    {"habitats": ["clockwork"], "weight": 1.2, "max_near": 4},
    [drop("rust_scrap", 1, 1, 0.5)]))
# Landmark monsters
CREATURES.append(creature("dust_spider", "Dust Spider", [22, 12], 36, "crawler",
    {"body": "#6a6258", "dark": "#2e2a24", "leg": "#4a443c", "eye": "#ff4a4a"}, walk(40, 95, 280, 700),
    {"type": "contact", "damage": 9, "cooldown": 0.9, "knockback": 120},
    {}, [drop("cobweb_silk", 1, 2, 0.6)], ai={"sight": 12}))
CREATURES.append(creature("dungeon_skeleton", "Dungeon Skeleton", [20, 40], 52, "biped",
    {"body": "#e0dccc", "dark": "#8a8678", "eye": "#7fe8ff"}, walk(36, 70, 320, 600),
    {"type": "contact", "damage": 13, "cooldown": 1.1, "knockback": 190},
    {}, [drop("torch", 1, 3, 0.5), drop("bone_blade", 1, 1, 0.02)], defense=1))


def miniboss(id, name, size, hp, art_kind, colors, move, attack, mb, drops):
    c = creature(id, name, size, hp, art_kind, colors, move, attack, {}, drops, defense=3, ai={"sight": 18})
    c["kb_resist"] = 0.85
    c["miniboss"] = mb
    c["art"]["draw_scale"] = 1.6
    return c


CREATURES.append(miniboss("archive_warden", "Archive Warden", [40, 64], 600, "biped",
    {"body": "#6a5a7a", "dark": "#2e2638", "eye": "#ffd24a"}, walk(34, 78, 320, 700),
    {"type": "contact", "damage": 18, "cooldown": 1.2, "knockback": 240},
    {"loot": "warden_drop", "music": "miniboss", "hp_per_extra_player": 0.5,
     "phases": [{"from": 1.0, "attacks": {"slam": 3, "pages": 1, "summon_spiders": 0}},
                {"from": 0.5, "attacks": {"slam": 2, "pages": 3, "summon_spiders": 1}, "speed_mult": 1.25}],
     "attacks": {"slam": {"type": "ring", "radius": 5, "damage": 22, "windup": 0.9, "cooldown": 3.5, "knockback": 320},
                 "pages": {"type": "fan", "count": 4, "spread": 0.7, "speed": 220, "damage": 12, "ttl": 1.3, "radius": 6, "windup": 0.6, "cooldown": 4.0, "element": ""},
                 "summon_spiders": {"type": "summon", "kind": "dust_spider", "count": 2, "windup": 0.8, "cooldown": 30.0, "once": True}},
     "arena_range": 24},
    [drop("gold_bar", 3, 6)]))
CREATURES.append(miniboss("tide_guardian", "Tide Guardian", [44, 60], 750, "biped",
    {"body": "#5a8aa8", "dark": "#243a50", "eye": "#7fffe8"}, walk(30, 72, 320, 700),
    {"type": "contact", "damage": 18, "cooldown": 1.2, "knockback": 240},
    {"loot": "tide_drop", "music": "miniboss", "hp_per_extra_player": 0.5,
     "phases": [{"from": 1.0, "attacks": {"tide_slam": 3, "tide_bolt": 2}},
                {"from": 0.5, "attacks": {"tide_slam": 2, "tide_bolt": 3, "current": 2}, "speed_mult": 1.2}],
     "attacks": {"tide_slam": {"type": "ring", "radius": 5.5, "damage": 22, "windup": 1.0, "cooldown": 3.8, "knockback": 320},
                 "tide_bolt": {"type": "aimed", "count": 3, "gap": 0.28, "speed": 260, "damage": 14, "ttl": 1.6, "radius": 6, "windup": 0.6, "cooldown": 4.0, "element": "frost"},
                 "current": {"type": "pull", "radius": 14, "strength": 380, "duration": 2.0, "windup": 0.7, "cooldown": 9.0}},
     "arena_range": 24},
    [drop("silver_bar", 5, 9)]))
CREATURES.append(miniboss("gravedigger", "The Gravedigger", [34, 54], 420, "biped",
    {"body": "#5a4a3a", "dark": "#241a12", "eye": "#ff6a4a"}, walk(30, 70, 300, 600),
    {"type": "contact", "damage": 16, "cooldown": 1.2, "knockback": 220},
    {"loot": "marsh", "music": "miniboss", "hp_per_extra_player": 0.5,
     "phases": [{"from": 1.0, "attacks": {"slam": 3, "bones": 1}}, {"from": 0.5, "attacks": {"slam": 2, "bones": 2, "summon": 1}}],
     "attacks": {"slam": {"type": "ring", "radius": 4.5, "damage": 18, "windup": 0.9, "cooldown": 3.5, "knockback": 280},
                 "bones": {"type": "fan", "count": 3, "spread": 0.5, "speed": 210, "damage": 10, "ttl": 1.2, "radius": 6, "windup": 0.6, "cooldown": 4.0, "element": ""},
                 "summon": {"type": "summon", "kind": "grave_hound", "count": 2, "windup": 0.8, "cooldown": 30.0, "once": True}},
     "arena_range": 16},
    [drop("gravediggers_shovel", 1, 1, 0.5), drop("grave_dust", 3, 6)]))
CREATURES.append(miniboss("lantern_keeper", "The Lantern Keeper", [30, 56], 380, "biped",
    {"body": "#e8c070", "dark": "#7a4a20", "eye": "#7fffe8"}, walk(28, 68, 300, 600),
    {"type": "contact", "damage": 15, "cooldown": 1.2, "knockback": 220},
    {"loot": "autumn", "music": "miniboss", "hp_per_extra_player": 0.5,
     "phases": [{"from": 1.0, "attacks": {"slam": 2, "lanterns": 2}}, {"from": 0.5, "attacks": {"slam": 2, "lanterns": 3}}],
     "attacks": {"slam": {"type": "ring", "radius": 4.0, "damage": 16, "windup": 0.9, "cooldown": 3.5, "knockback": 260},
                 "lanterns": {"type": "fan", "count": 5, "spread": 0.9, "speed": 200, "damage": 9, "ttl": 1.4, "radius": 6, "windup": 0.6, "cooldown": 4.0, "element": "fire"}},
     "arena_range": 16},
    [drop("spirit_lantern_charm", 1, 1, 0.4), drop("spirit_amber", 2, 4)]))
CREATURES.append(miniboss("brass_overseer", "The Brass Overseer", [38, 60], 520, "biped",
    {"body": "#c4a044", "dark": "#5a4018", "eye": "#ff4a3a"}, walk(26, 62, 280, 600),
    {"type": "contact", "damage": 20, "cooldown": 1.2, "knockback": 260},
    {"loot": "brass", "music": "miniboss", "hp_per_extra_player": 0.5,
     "phases": [{"from": 1.0, "attacks": {"slam": 3, "steam": 1}}, {"from": 0.5, "attacks": {"slam": 2, "steam": 2, "summon": 1}, "speed_mult": 1.2}],
     "attacks": {"slam": {"type": "ring", "radius": 5.0, "damage": 22, "windup": 0.9, "cooldown": 3.5, "knockback": 300},
                 "steam": {"type": "fan", "count": 5, "spread": 0.8, "speed": 230, "damage": 11, "ttl": 1.1, "radius": 6, "windup": 0.6, "cooldown": 4.0, "element": "fire"},
                 "summon": {"type": "summon", "kind": "gear_mite", "count": 3, "windup": 0.8, "cooldown": 30.0, "once": True}},
     "arena_range": 20},
    [drop("pocket_watch", 1, 1, 0.3), drop("brass_bar", 3, 6)]))

tile("trapdoor", "Trapdoor", "#4a3a2c", True, 0.4, style="plank", tool="any")
