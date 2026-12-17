#!/usr/bin/env python3
"""Regenerates the step 7 data files under data/ (run from the repo root:
python3 tools/step7/make_data.py). The generated JSON is what the game reads."""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import content as C  # noqa: E402
import landmarks as L  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "data")


def dump(name, obj):
    with open(os.path.join(OUT, name), "w") as f:
        json.dump(obj, f, indent=1)
        f.write("\n")


BIOMES = {
    "_doc": "Step 7 biomes. Surface biomes are x bands (fractions of the world width, jittered by noise); Clockwork Ruins is an underground region. Everything is read by core/world_gen.gd.",
    "edge_noise": 9.0,
    "surface_bands": [
        {"id": "marsh", "center": 0.10, "half": 0.055},
        {"id": "marsh", "center": 0.935, "half": 0.04},
        {"id": "autumn", "center": 0.34, "half": 0.07},
    ],
    "marsh": {
        "surface_y": 0.29, "flatten": 0.9, "noise": 1.4,
        "mud_depth": 5, "peat_depth": 4,
        "pool_noise_freq": 0.05, "pool_threshold": 0.35, "pool_max_depth": 5,
        "graveyard": {"cell": 46, "chance": 55, "width": 12, "fence_every": 5},
        "reeds_chance": 9, "willow_chance": 7,
        "tree": {"density": 26, "min_height": 6, "max_height": 14},
        "ore": {"tile": "wisp_crystal_ore", "min_depth": 8, "frequency": 0.11, "threshold": 0.8},
        "tint": "#3a4a5a", "fog": 0.3,
    },
    "autumn": {
        "leaf_dirt_depth": 3,
        "tree": {"density": 84, "min_height": 7, "max_height": 13, "canopy_rx": 4, "canopy_ry": 3},
        "leaf_tiles": ["leaves_orange", "leaves_red", "leaves_gold"], "spirit_leaf_every": 8,
        "litter_chance": 5, "tall_grass_chance": 7, "lantern_every": 36, "gate_every": 120,
        "ore": {"tile": "spirit_amber_ore", "min_depth": 10, "frequency": 0.1, "threshold": 0.78},
        "tint": "#ffc890",
    },
    "clockwork": {
        "center": 0.72, "half": 0.09, "min_depth": 100, "max_depth": 168, "edge_noise": 6.0,
        "cell_w": 40, "cell_h": 26, "hall_w": [22, 32], "hall_h": [11, 14], "tunnel_h": 4,
        "floor_vent_chance": 12, "floor_conveyor_chance": 14, "lamp_every": 9,
        "ores": [
            {"tile": "cogstone_ore", "min_depth": 100, "frequency": 0.09, "threshold": 0.7},
            {"tile": "aether_ore", "min_depth": 140, "frequency": 0.1, "threshold": 0.78},
        ],
        "shaft": {"dx": -0.62, "half_width": 2, "ledge_every": 4},
        "tint": "#d8b890",
    },
}

BACKGROUND_SETS = {
    "marsh": {"layers": [
        {"file": "g_marsh_far", "fallback": "g_surface_far", "speed": 0.05, "dip": 0.1},
        {"file": "g_marsh_mid", "fallback": "g_deep_canopy", "speed": 0.2, "dip": 0.0, "alpha": 0.6}],
        "night_tint": "#2a3a4a", "day_tint": "#9ab0b8"},
    "autumn": {"layers": [
        {"file": "g_autumn_far", "fallback": "g_surface_far", "speed": 0.05, "dip": 0.1},
        {"file": "g_autumn_mid", "fallback": "g_surface_mid", "speed": 0.15, "dip": 0.14},
        {"file": "g_autumn_trees", "fallback": "g_deep_canopy", "speed": 0.3, "dip": 0.2, "alpha": 0.5}],
        "night_tint": "#3a2a40", "day_tint": "#ffc890"},
    "clockwork": {"layers": [
        {"file": "g_clockwork", "fallback": "g_cave", "speed": 0.12, "dip": 0.0}],
        "night_tint": "#ffffff", "day_tint": "#d8a870"},
}


def main():
    dump("tiles_step7.json", {"tiles": C.TILES})
    dump("objects_step7.json", {"objects": C.OBJECTS})
    items = []
    seen = set()
    for it in C.ITEMS:
        if it["id"] in seen:
            continue
        seen.add(it["id"])
        items.append(it)
    dump("items_step7.json", {"items": items})
    dump("creatures_step7.json", {"creatures": C.CREATURES})
    dump("loot_step7.json", {"tables": C.LOOT})
    dump("notes_step7.json", {"notes": C.NOTES})
    dump("biomes.json", BIOMES)
    lms = L.all_landmarks()
    dump("landmarks.json", {"_doc": "Landmark stamps (ASCII grids). Authoring tool: tools/step7/landmarks.py. See docs/STEP7_LANDMARKS.md.", "landmarks": lms})
    # patches to shared files
    p = os.path.join(OUT, "combat.json")
    combat = json.load(open(p))
    combat["elements"].setdefault("frost", {"color": "#7fd0ff", "burn": {"dps": 1.5, "time": 2.0}})
    json.dump(combat, open(p, "w"), indent=1)
    p = os.path.join(OUT, "backgrounds.json")
    bg = json.load(open(p))
    for k, v in BACKGROUND_SETS.items():
        bg["sets"][k] = v
    json.dump(bg, open(p, "w"), indent=2)
    print("tiles", len(C.TILES), "objects", len(C.OBJECTS), "items", len(items), "creatures", len(C.CREATURES), "landmarks", len(lms))


if __name__ == "__main__":
    main()
