"""Landmark stamps (data/landmarks.json). Each stamp is an ASCII grid plus a legend.

Legend meaning: {"tile": id} sets the tile, {"wall": id} sets the back wall, {"obj": id, "state": s}
places a multi-tile object whose top-left cell is this cell (other cells of it are written as air
interior), {"spawn": kind} marks a monster spawn point, {"boss": 1} the mini-boss spot, {"gate": 1}
a mini-boss gate cell (open air until the fight). A space = leave the terrain alone.
"""
import json


class G:
    def __init__(self, w, h, wall):
        self.w, self.h, self.wall = w, h, wall
        self.g = [[" "] * w for _ in range(h)]
        self.legend = {}
        self.pool = list("#=ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789@$%&*+~:;!?^<>|/\\-_`")
        self.pool = [c for c in self.pool if c not in "#="]
        self.by_spec = {}
        self.sym({"tile": "air", "wall": wall}, ".")
        self.sym({"tile": "air"}, ",")

    def sym(self, spec, ch=None):
        key = json.dumps(spec, sort_keys=True)
        if key in self.by_spec:
            return self.by_spec[key]
        ch = ch or self.pool.pop(0)
        self.by_spec[key] = ch
        self.legend[ch] = spec
        return ch

    def T(self, tile, wall=True):
        s = {"tile": tile}
        if wall:
            s["wall"] = self.wall
        return self.sym(s)

    def put(self, x, y, ch):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = ch

    def fill(self, x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, ch)

    def tile(self, x, y, tile, wall=True):
        self.put(x, y, self.T(tile, wall))

    def tfill(self, x0, y0, x1, y1, tile, wall=True):
        self.fill(x0, y0, x1, y1, self.T(tile, wall))

    def obj(self, x, y, name, state="idle", **kw):
        spec = {"obj": name, "state": state, "wall": self.wall}
        spec.update(kw)
        self.put(x, y, self.sym(spec))

    def mark(self, x, y, **kw):
        spec = {"tile": "air", "wall": self.wall}
        spec.update(kw)
        self.put(x, y, self.sym(spec))

    def air(self, x0, y0, x1, y1, wall=True):
        self.fill(x0, y0, x1, y1, "." if wall else ",")

    def stairs_up_right(self, x, y_bottom, n, tile, wall=True):
        """Floor tiles climbing one row per column to the right, starting at (x, y_bottom)."""
        for i in range(n):
            self.tile(x + i, y_bottom - i, tile, wall)

    def stairs_up_left(self, x, y_bottom, n, tile, wall=True):
        for i in range(n):
            self.tile(x - i, y_bottom - i, tile, wall)

    def rows(self):
        return ["".join(r) for r in self.g]

    def show(self):
        print("\n".join("%2d %s" % (i, r) for i, r in enumerate(self.rows())))


def finish(g, id, name, kind, area, ground_row, place, extra=None):
    d = {"id": id, "name": name, "kind": kind, "area": area, "w": g.w, "h": g.h, "ground_row": ground_row,
         "rows": g.rows(), "legend": g.legend, "place": place}
    if extra:
        d.update(extra)
    return d


# -------------------------------------------------------------------------------------- library
def library():
    g = G(30, 20, "wall_library")
    B, P = "library_brick", "library_plank"
    g.fill(0, 0, 29, 17, ",")  # sky above the building
    g.tfill(0, 18, 29, 19, B, False)  # foundation (row 18 is the ground line)
    g.tfill(0, 3, 0, 17, B, False)
    g.tfill(29, 3, 29, 17, B, False)
    g.air(1, 11, 28, 17)  # ground floor
    g.air(1, 3, 28, 9)  # upper floor
    g.tfill(0, 10, 29, 10, P, False)  # slab between the floors
    g.air(7, 10, 9, 10)  # stairwell hole (only the top of the stair needs head room)
    g.tfill(0, 2, 14, 2, B, False)  # roof, half collapsed
    g.tfill(15, 2, 29, 2, B, False)
    for x in (5, 6, 7, 8, 16, 17, 20, 21, 22, 25):
        g.put(x, 2, ",")
    for x in (18, 19, 23, 24):
        g.put(x, 3, ",")
    g.tfill(24, 1, 29, 1, B, False)
    # doorway into the hall (left) and the broken right wall
    g.fill(0, 14, 0, 17, ".")
    g.fill(29, 12, 29, 13, ",")
    g.fill(29, 14, 29, 17, ".")  # second doorway on the right (the stairs cut the hall in two)
    # stairs up to the landing
    g.stairs_up_right(3, 17, 7, P)
    g.tfill(1, 10, 2, 10, P)
    g.tile(2, 10, "crumble_floor")
    # wall between hall and side room
    g.tfill(16, 11, 16, 14, B)
    g.air(16, 15, 16, 17)
    for x in range(18, 28, 2):
        g.tile(x, 12, "bookshelf")
        g.tile(x, 13, "bookshelf")
    for x in (3, 4, 12, 13, 14):
        g.tile(x, 12, "bookshelf")
    g.obj(12, 16, "reading_desk")
    g.obj(18, 16, "library_chest", table="library")
    g.obj(25, 16, "library_chest", table="library")
    g.tile(11, 17, "rubble")
    g.tile(12, 17, "rubble")
    g.tile(14, 17, "rubble")
    g.tile(27, 17, "rubble")
    for p in ((1, 11), (2, 11), (15, 11), (17, 11), (28, 11), (27, 11)):
        g.tile(p[0], p[1], "cobweb")
    g.tile(1, 3, "cobweb")
    g.tile(2, 3, "cobweb")
    g.tile(9, 17, "cobweb")
    # upper floor: pedestal, chest, boss room behind the gate
    g.tfill(11, 3, 11, 6, B)
    g.tfill(11, 7, 11, 9, "boss_gate")
    g.obj(1, 8, "library_chest", table="library")
    g.obj(10, 8, "book_pedestal")
    for x in (2, 3, 4):
        g.tile(x, 4, "bookshelf")
        g.tile(x, 5, "bookshelf")
    g.tile(1, 4, "bookshelf")
    for x in (12, 13, 14, 25, 26, 27):
        g.tile(x, 4, "bookshelf")
        g.tile(x, 5, "bookshelf")
    g.obj(19, 3, "chandelier")
    g.tile(17, 9, "cobweb")
    g.mark(20, 9, boss=1)
    g.mark(7, 17, spawn="dust_spider")
    g.mark(13, 17, spawn="dust_spider")
    g.mark(22, 17, spawn="dust_spider")
    g.mark(5, 9, spawn="dust_spider")
    g.mark(22, 11, sfx="landmark_discovered")
    gates = [[11, 7], [11, 8], [11, 9]]
    return finish(g, "library", "Ruined Library", "surface", "library", 18,
                  {"start": 150, "spacing": 330, "count": 3, "min_spawn": 120, "biomes": ["", "autumn"], "jitter": 60},
                  {"gates": gates, "boss": "archive_warden", "arena": [11, 2, 29, 10],
                   "ambient_sfx": "bookshelf_slide", "spawn_cd": 120,
                   "puzzle": None, "discover": "Ruined Library"})


# -------------------------------------------------------------------------------------- cabin
def cabin():
    g = G(14, 16, "wall_cabin")
    P = "dark_plank"
    g.fill(0, 0, 13, 8, ",")
    g.tfill(0, 9, 13, 9, P, False)  # floor (ground line)
    g.tfill(0, 2, 0, 8, P, False)
    g.tfill(13, 2, 13, 8, P, False)
    g.air(1, 2, 12, 8)
    g.tfill(0, 1, 13, 1, P, False)
    g.tfill(2, 0, 11, 0, P, False)
    g.tfill(5, 5, 12, 5, P)  # loft
    g.stairs_up_right(2, 8, 3, P)
    g.fill(0, 6, 0, 8, ".")  # doorway (door object goes in)
    g.obj(0, 6, "cabin_door", "closed")
    g.obj(8, 3, "bed", "idle")
    g.obj(5, 3, "weapon_rack")
    g.obj(1, 2, "stag_trophy")
    g.obj(10, 6, "cabin_fireplace")
    g.obj(5, 7, "wardens_desk")
    g.obj(8, 6, "wall_map")
    g.tile(12, 3, "wall_torch")
    g.tile(4, 3, "wall_torch")
    g.tfill(8, 9, 9, 9, "trapdoor", False)
    g.fill(8, 10, 9, 10, ".")
    g.tfill(2, 10, 7, 10, P, False)
    g.tfill(10, 10, 10, 15, P, False)
    g.tfill(2, 10, 2, 15, P, False)
    g.tfill(2, 15, 10, 15, P, False)
    g.air(3, 11, 9, 14)
    g.fill(8, 10, 9, 10, ".")
    g.obj(4, 13, "cabin_chest", table="cabin")
    g.tile(7, 12, "wall_torch")
    g.tile(3, 11, "cobweb")
    g.mark(6, 8, sfx="landmark_discovered")
    return finish(g, "cabin", "Warden's Cabin", "surface", "cabin", 9,
                  {"start": 90, "spacing": 280, "count": 4, "min_spawn": 40, "biomes": ["", "autumn"], "jitter": 50, "near_trees": True},
                  {"gates": [], "boss": "", "spawn_cd": 0, "discover": "Warden's Cabin", "bed": True})


# -------------------------------------------------------------------------------------- shrine
def shrine():
    g = G(26, 17, "wall_shrine")
    S = "shrine_stone"
    g.fill(0, 0, 25, 1, ",")
    g.tfill(0, 2, 25, 16, S, False)  # solid block; row 2 is the ground line
    # entry stairs on the left, descending to the right (one row per column)
    for i in range(9):
        x, fy = 1 + i, 3 + i
        for y in range(fy - 3, fy):
            g.put(x, y, "," if y <= 2 else ".")
        g.tile(x, fy, S)
    g.fill(0, 0, 0, 1, ",")
    g.put(0, 2, " ")
    # dry antechamber: floor row 11 continues the last step
    g.air(10, 8, 15, 10)
    g.tfill(10, 11, 15, 11, S)
    g.tile(11, 8, "wall_torch")
    g.obj(12, 9, "seaglass_lantern")
    g.tile(14, 10, "pressure_plate")
    # doorway into the flooded hall
    g.fill(16, 8, 16, 10, ".")
    g.mark(16, 8, gate=1)
    g.mark(16, 9, gate=1)
    g.mark(16, 10, gate=1)
    # flooded main hall: water fills rows 8..13
    g.air(17, 4, 24, 13)
    w = g.T("water_still")
    g.fill(17, 8, 24, 13, w)
    g.tfill(17, 14, 24, 15, S)
    g.tfill(19, 13, 21, 13, "floor_spikes")
    g.tfill(18, 7, 21, 7, S)  # platforms with the altar
    g.obj(19, 5, "shrine_altar")
    g.tfill(23, 7, 24, 7, S)
    g.obj(23, 5, "shrine_chest", table="shrine")
    g.tile(25, 10, "dart_trap_left")
    g.tile(25, 6, "dart_trap_left")
    g.mark(21, 13, boss=1)
    g.mark(4, 4, sfx="landmark_discovered")
    g.fill(17, 4, 17, 4, g.T("wall_torch"))
    return finish(g, "shrine", "Sunken Shrine", "surface", "shrine", 2,
                  {"start": 220, "spacing": 480, "count": 2, "min_spawn": 130, "biomes": ["", "autumn"], "jitter": 60},
                  {"gates": [[16, 8], [16, 9], [16, 10]], "boss": "tide_guardian", "arena": [16, 3, 25, 15],
                   "spawn_cd": 0, "discover": "Sunken Shrine"})


# -------------------------------------------------------------------------------------- dungeon
def dungeon_final():
    g = G(36, 20, "wall_dungeon")
    D = "dungeon_brick"
    g.tfill(0, 0, 35, 19, D, False)
    g.air(1, 5, 34, 9)  # upper floor: trap corridor and guard room, floor row 10
    g.tfill(1, 10, 34, 13, D)
    g.air(1, 14, 34, 17)  # lower floor: cell block, floor row 18
    g.tfill(1, 18, 34, 18, D)
    # stairs from the lower floor up through a hole in the slab (steps climb to the right)
    g.air(3, 10, 9, 13)
    for i in range(7):
        g.tile(3 + i, 17 - i, D)
    # cell block: three cells joined by doorways (bars on top), a locked cell at the end
    for x in (15, 21, 27):
        g.tile(x, 14, "iron_bars")
    g.obj(27, 15, "cell_door", "closed", locked=1)
    for x in (11, 17, 23, 30):
        g.tile(x, 14, "shackles")
        g.tile(12, 17, "skull_pile")
    g.tile(13, 17, "straw")
    g.tile(19, 17, "skull_pile")
    g.tile(25, 17, "straw")
    g.obj(17, 16, "dungeon_chest", table="dungeon_key")
    g.obj(23, 16, "dungeon_chest", table="dungeon")
    g.obj(30, 16, "dungeon_chest", table="dungeon")
    g.tile(13, 14, "wall_torch")
    g.tile(19, 14, "wall_torch")
    g.tile(25, 14, "wall_torch")
    g.tile(32, 14, "wall_torch")
    g.mark(12, 17, spawn="dungeon_skeleton")
    g.mark(20, 17, spawn="dungeon_skeleton")
    g.mark(24, 17, spawn="dungeon_skeleton")
    # upper floor: trap corridor (x 10..23) then the guard room (x 25..34) behind a doorway
    g.tfill(24, 5, 24, 6, D)
    g.tfill(11, 9, 14, 9, "spike_timed")
    g.tile(15, 9, "pressure_plate")
    g.tfill(17, 10, 20, 10, "crumble_floor", False)
    g.air(17, 11, 20, 13)
    g.tfill(17, 13, 20, 13, "floor_spikes")
    g.tile(21, 9, "pressure_plate")
    g.tile(0, 8, "dart_trap_right", False)
    g.tile(35, 8, "dart_trap_left", False)
    g.tile(35, 6, "dart_trap_left", False)
    g.obj(28, 8, "dungeon_chest", table="dungeon_vault_key")
    g.obj(31, 8, "dungeon_chest", table="dungeon")
    g.tile(26, 5, "wall_torch")
    g.tile(32, 5, "wall_torch")
    for x in (10, 16, 22):
        g.tile(x, 5, "wall_torch")
    g.tile(6, 5, "wall_torch")
    g.mark(30, 9, spawn="dungeon_skeleton")
    g.mark(26, 9, spawn="dungeon_skeleton")
    g.mark(16, 9, spawn="dungeon_skeleton")
    g.mark(6, 9, sfx="landmark_discovered")
    return finish(g, "dungeon", "Dungeon", "underground", "dungeon", 0,
                  {"start": 200, "spacing": 440, "count": 2, "min_spawn": 60, "depth": [42, 70], "jitter": 70},
                  {"gates": [], "boss": "", "spawn_cd": 90, "discover": "Dungeon", "shaft": {"x": 4, "width": 3},
                   "spawn_radius": 34})


# -------------------------------------------------------------------------------------- vault
def vault():
    g = G(20, 14, "wall_vault")
    V = "vault_brick"
    g.tfill(0, 0, 19, 13, V, False)
    g.air(1, 7, 18, 12)  # entrance corridor (left) + chamber
    g.tfill(1, 13, 18, 13, V)
    # entrance corridor x 1..7, door at x=8..9 rows 9..12 (vault_door is 2x4, rows 9..12)
    g.obj(8, 9, "vault_door", "closed")
    g.tfill(8, 7, 9, 8, V)
    # puzzle room: three runes on the floor, hints carved above in the solution order
    g.tile(2, 12, "vault_rune_c")
    g.tile(4, 12, "vault_rune_a")
    g.tile(6, 12, "vault_rune_b")
    for x, r in ((2, "a"), (4, "b"), (6, "c")):
        g.tile(x, 8, "rune_hint_" + r)
    g.tile(1, 9, "wall_torch")
    g.tile(7, 9, "wall_torch")
    # treasure chamber x 10..18
    g.air(10, 7, 18, 12)
    g.tfill(10, 12, 18, 12, V)
    g.obj(11, 10, "vault_chest", table="vault")
    g.obj(16, 10, "vault_chest", table="vault")
    g.obj(14, 10, "vault_pedestal")
    g.tile(13, 11, "treasure_pile")
    g.tile(12, 11, "treasure_pile")
    g.tile(15, 11, "treasure_pile")
    g.tile(18, 11, "treasure_pile")
    # crumble walkway over a spike pit at the far end
    g.tfill(10, 12, 18, 12, "vault_brick", False)
    g.tfill(11, 12, 13, 12, "crumble_floor")
    g.tfill(11, 13, 13, 13, "floor_spikes")
    g.tile(18, 8, "dart_trap_left")
    g.tile(18, 10, "dart_trap_left")
    g.tile(14, 11, "pressure_plate")
    g.tile(10, 7, "wall_torch")
    g.tile(17, 7, "wall_torch")
    g.mark(1, 12, sfx="landmark_discovered")
    # the corridor must be reachable: tunnel stub through the rock to the left edge
    g.fill(0, 10, 0, 12, ".")
    return finish(g, "vault", "Treasure Vault", "underground", "vault", 0,
                  {"start": 260, "spacing": 380, "count": 2, "min_spawn": 80, "depth": [90, 130], "jitter": 90},
                  {"gates": [], "boss": "", "spawn_cd": 0, "discover": "Treasure Vault",
                   "puzzle": {"order": ["a", "b", "c"], "door": [8, 9], "linked": "vault_door"},
                   "tunnel": {"x": -1, "len": 14}})


# -------------------------------------------------------------------------------------- hut
def hut():
    g = G(14, 12, "wall_hut")
    H = "hut_plank"
    g.fill(0, 0, 13, 6, ",")
    g.tfill(0, 7, 13, 7, H, False)  # floor
    g.tfill(0, 1, 0, 6, H, False)
    g.tfill(13, 1, 13, 6, H, False)
    g.tfill(1, 0, 12, 0, H, False)
    g.air(1, 1, 12, 6)
    g.tfill(5, 8, 8, 11, "mush_stalk", False)  # giant stalk under the floor
    g.fill(0, 4, 0, 6, ".")
    g.obj(0, 4, "hut_door", "closed")
    g.obj(1, 5, "cauldron")
    g.obj(3, 5, "jar_shelf")
    g.obj(8, 6, "mushroom_bed")
    g.obj(11, 5, "mushroom_chest", table="hut")
    g.tile(4, 1, "hanging_herbs")
    g.tile(7, 1, "hanging_herbs")
    g.tile(7, 6, "spore_vent")
    g.mark(6, 3, sfx="landmark_discovered")
    return finish(g, "hut", "Mushroom Hut", "cavern", "hut", 7,
                  {"per_cavern": 1, "jitter": 20},
                  {"gates": [], "boss": "", "spawn_cd": 0, "discover": "Mushroom Hut"})


# -------------------------------------------------------------------------------------- biome minis
def crypt():
    g = G(16, 14, "wall_crypt")
    C = "crypt_brick"
    g.fill(0, 0, 15, 3, ",")
    g.tfill(0, 4, 15, 13, "grave_soil", False)  # row 4 is the ground line
    g.tfill(3, 0, 7, 0, C, False)
    g.tfill(3, 1, 3, 3, C, False)
    for i in range(5):  # stairs descending to the right
        x, fy = 4 + i, 4 + i
        for y in range(fy - 3, fy):
            g.put(x, y, "," if y <= 3 else ".")
        g.tile(x, fy, C)
    g.air(9, 5, 14, 8)  # chamber (4 tall) with floor row 9
    g.tfill(9, 9, 14, 9, C)
    g.tfill(0, 10, 15, 13, "grave_soil", False)
    g.obj(12, 7, "marsh_chest", table="marsh")
    g.tile(10, 8, "skull_pile")
    g.tile(9, 5, "wall_torch")
    g.tile(14, 5, "wall_torch")
    g.mark(11, 8, boss=1)
    g.mark(5, 3, sfx="landmark_discovered")
    return finish(g, "crypt", "Marsh Crypt", "surface", "crypt", 4,
                  {"biomes": ["marsh"], "per_biome": 2, "jitter": 15},
                  {"gates": [], "boss": "gravedigger", "arena": [8, 4, 15, 13], "spawn_cd": 0, "discover": "Marsh Crypt"})


def spirit_shrine():
    g = G(16, 12, "wall_spirit")
    g.fill(0, 0, 15, 8, ",")
    g.tfill(0, 9, 15, 11, "stone_path", False)
    g.obj(5, 7, "autumn_shrine_altar")
    g.obj(1, 7, "fox_statue")
    g.obj(13, 7, "fox_statue")
    g.obj(9, 7, "autumn_chest", table="autumn")
    g.tile(0, 8, "stone_lantern", False)
    g.tile(15, 8, "stone_lantern", False)
    g.tfill(3, 3, 12, 3, "shrine_wood", False)
    g.tfill(3, 4, 3, 8, "shrine_wood", False)
    g.tfill(12, 4, 12, 8, "shrine_wood", False)
    g.fill(3, 6, 3, 8, ",")  # the pavilion is open at both ends
    g.fill(12, 6, 12, 8, ",")
    g.mark(7, 8, boss=1)
    g.mark(7, 5, sfx="landmark_discovered")
    return finish(g, "spirit_shrine", "Spirit Gate Shrine", "surface", "spirit_shrine", 9,
                  {"biomes": ["autumn"], "per_biome": 2, "jitter": 15},
                  {"gates": [], "boss": "lantern_keeper", "arena": [0, 0, 15, 11], "spawn_cd": 0, "discover": "Spirit Gate Shrine"})


def brass_hall():
    g = G(30, 14, "wall_clockwork")
    B = "brass_plate"
    g.tfill(0, 0, 29, 13, "riveted_wall", False)
    g.air(1, 1, 28, 11)
    g.tfill(1, 12, 28, 12, B)
    for x in (4, 10, 20, 26):
        g.tile(x, 2, "brass_lamp")
    g.obj(2, 8, "broken_automaton")
    g.obj(24, 9, "steam_engine")
    g.obj(12, 10, "brass_chest", table="brass")
    g.obj(16, 10, "brass_chest", table="brass")
    g.tile(8, 12, "steam_vent", False)
    g.tile(21, 12, "steam_vent", False)
    g.tfill(5, 7, 7, 7, B)
    g.tfill(22, 7, 26, 7, B)
    g.mark(14, 11, boss=1)
    g.mark(10, 11, sfx="landmark_discovered")
    g.fill(0, 8, 0, 11, ".")
    g.fill(29, 8, 29, 11, ".")
    return finish(g, "brass_hall", "Brass Overseer's Hall", "hall", "clockwork", 0,
                  {"biomes": ["clockwork"], "per_biome": 1, "jitter": 0},
                  {"gates": [], "boss": "brass_overseer", "arena": [1, 1, 28, 12], "spawn_cd": 0, "discover": "Brass Overseer's Hall"})


def all_landmarks():
    return [library(), cabin(), shrine(), dungeon_final(), vault(), hut(), crypt(), spirit_shrine(), brass_hall()]


if __name__ == "__main__":
    import sys
    for lm in all_landmarks():
        print("==", lm["id"], lm["w"], lm["h"])
        for i, r in enumerate(lm["rows"]):
            print("%2d %s" % (i, r))
        print({k: v for k, v in lm["legend"].items()})
