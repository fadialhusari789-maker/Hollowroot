#!/usr/bin/env python3
"""Step 6d: cut the Gemini item / equipment / UI sheets into 32x32 icons and HUD pieces.
Usage: python3 tools/import_gemini_gear.py <hollowroot_sprites dir> [out_root]
Writes art/items/g2_<name>.png, art/gemini/status/*.png, art/ui/g_*.png (+ portrait),
and data/items_step6d.json (item id -> icon). Needs numpy + PIL."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gemini_lib import key_magenta, icon32, downscale, bbox
from import_gemini_player import frames_of

SRC = sys.argv[1]
ROOT = sys.argv[2] if len(sys.argv) > 2 else "."
CACHE = {}


def sheet(n):
    if n not in CACHE:
        f = [x for x in os.listdir(SRC) if x.startswith(n + "_")][0]
        CACHE[n] = key_magenta(os.path.join(SRC, f))
    return CACHE[n]


def cell(n, r, c, cols=6, rows=4):
    a = sheet(n)
    H, W = a.shape[:2]
    ch, cw = H // rows, W // cols
    return a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw]


def save_icon(name, rgba, out="art/items", prefix="g2_"):
    im = icon32(rgba)
    if im is None:
        print("EMPTY", name)
        return None
    d = os.path.join(ROOT, out)
    os.makedirs(d, exist_ok=True)
    im.save(os.path.join(d, prefix + name + ".png"))
    return prefix + name


TIERS16 = ["wood", "stone", "copper", "iron", "gold", "crystal"]
TIERS21 = ["leather", "copper", "iron", "gold", "crystal", "mushroom"]
saved = {}
for r, kind in enumerate(["pickaxe", "axe", "sword", "shovel"]):
    for c, t in enumerate(TIERS16):
        saved[f"{kind}_{t}"] = save_icon(f"{kind}_{t}", cell("16", r, c))
for r, kind in enumerate(["helm", "chest", "boots", "shield"]):
    for c, t in enumerate(TIERS21):
        saved[f"{kind}_{t}"] = save_icon(f"{kind}_{t}", cell("21", r, c))
names17 = [["log", "stonecube", "bar_copper", "bar_iron", "bar_gold", "crystal"],
           ["flask_red", "flask_blue", "flask_green", "honey_jar", "vial_purple", "flask_gold"],
           ["apple", "bread", "drumstick", "grapes", "mushroom", "pie"],
           ["pouch", "rope", "key_iron", "key_gold", "scroll", "bone"]]
for r in range(4):
    for c in range(6):
        saved[names17[r][c]] = save_icon(names17[r][c], cell("17", r, c))
names36 = [["gem_ruby", "gem_sapphire", "gem_emerald", "gem_topaz", "gem_amethyst", "gem_diamond"],
           ["rune_fire", "rune_frost", "rune_lightning", "rune_leaf", "rune_spiral", "rune_sun"],
           ["ring_ruby", "pendant_sapphire", "brooch_leaf", "circlet", "crown", "medallion_star"],
           ["goblet", "hourglass", "crystal_ball", "compass", "horn", "quill"]]
for r in range(4):
    for c in range(6):
        saved[names36[r][c]] = save_icon(names36[r][c], cell("36", r, c))
names44 = [["buff_attack", "buff_shield", "buff_speed", "buff_regen", "buff_mana", "buff_focus"],
           ["debuff_poison", "debuff_burn", "debuff_freeze", "debuff_dizzy", "debuff_chain", "debuff_silence"],
           ["enchant_fire", "enchant_ice", "enchant_lightning", "enchant_poison", "buff_holy", "debuff_curse"],
           ["buff_warm", "debuff_cold", "buff_fed", "debuff_tired", "buff_stealth", "buff_sight"]]
for r in range(4):
    for c in range(6):
        save_icon(names44[r][c], cell("44", r, c), "art/gemini/status", "")

# --- UI (sheet 19) ---
a19 = sheet("19")
fr = frames_of(a19)


def crop19(ri, ci):
    y0, y1, x0, x1 = fr[ri][ci]
    return a19[y0:y1, x0:x1]


ui = os.path.join(ROOT, "art/ui")
os.makedirs(ui, exist_ok=True)
for nm, (ri, ci) in {"heart_full": (0, 0), "heart_half": (0, 1), "heart_empty": (0, 2), "star_full": (0, 3), "star_empty": (0, 4),
                     "coin_gold": (1, 0), "coin_silver": (1, 1), "coin_bronze": (1, 2), "compass": (3, 2), "pause": (3, 3), "gear": (3, 4)}.items():
    save_icon(nm, crop19(ri, ci), "art/ui", "g_")
# 16x16 HUD icons used next to the HP / MP bars
for nm, (ri, ci) in {"hp": (0, 0), "mp": (0, 3)}.items():
    im = icon32(crop19(ri, ci), 16, 0)
    im.save(os.path.join(ui, f"g_icon_{nm}.png"))
# slot frames: dark wood = normal, gold = selected / picked (22 x 22 like the rusty skin slots)
for nm, (ri, ci) in {"slot": (1, 3), "slot_selected": (1, 4)}.items():
    c = crop19(ri, ci)
    bb = bbox(c)
    c = c[bb[1]:bb[3], bb[0]:bb[2]]
    downscale(c, 22, 22).save(os.path.join(ui, f"skin_g_{nm}.png"))

# --- player portrait: head crop of the first idle frame ---
a9 = sheet("09")
y0, y1, x0, x1 = frames_of(a9)[0][0]
head = a9[y0:y0 + int((y1 - y0) * 0.56), x0:x1]
bb = bbox(head)
head = head[bb[1]:bb[3], bb[0]:bb[2]]
h, w = head.shape[:2]
k = 30.0 / max(h, w)
small = downscale(head, max(1, round(w * k)), max(1, round(h * k)))
por = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
por.paste(small, ((32 - small.width) // 2, 32 - small.height - 1))
por.save(os.path.join(ui, "g_portrait_player.png"))

# --- item mapping ---
M = {}
tier16 = {"copper": "copper", "silver": "stone", "iron": "iron", "gold": "gold", "mushroom": "crystal"}
for t, g in tier16.items():
    M[f"{t}_pickaxe"] = f"pickaxe_{g}"
    M[f"{t}_axe"] = f"axe_{g}"
M.update({"wood_sword": "sword_wood", "copper_sword": "sword_copper", "silver_sword": "sword_stone",
          "iron_sword": "sword_iron", "gold_sword": "sword_gold", "mushroom_blade": "sword_crystal"})
tier21 = {"wood": "leather", "copper": "copper", "iron": "iron", "gold": "gold", "silver": "crystal", "mushroom": "mushroom"}
for t, g in tier21.items():
    M[f"{t}_helmet"] = f"helm_{g}"
    M[f"{t}_chestplate"] = f"chest_{g}"
    M[f"{t}_greaves"] = f"boots_{g}"
M.update({"copper_bar": "bar_copper", "iron_bar": "bar_iron", "gold_bar": "bar_gold", "wood": "log",
          "health_potion": "flask_red", "super_potion": "flask_blue", "glow_tonic": "flask_green",
          "greater_potion": "vial_purple", "sap_salve": "honey_jar", "greater_salve": "flask_gold",
          "hearty_meal": "bread", "bat_stew": "drumstick", "glow_berry": "grapes", "torch_pouch": "pouch",
          "note_oath": "scroll", "note_ledger": "scroll", "note_memory": "scroll",
          "gold_ring": "ring_ruby", "heart_pendant": "pendant_sapphire", "vine_charm": "brooch_leaf",
          "silver_ring": "circlet", "star_pendant": "medallion_star", "pack_whistle": "horn",
          "life_crystal": "gem_diamond", "spore_pendant": "rune_spiral", "warrior_emblem": "rune_fire",
          "mage_emblem": "rune_lightning", "tamer_emblem": "rune_leaf", "mining_ring": "gem_topaz",
          "mana_charm": "gem_sapphire", "health_ring": "gem_ruby", "glow_cap_charm": "gem_emerald"})
out = {"_doc": "Step 6d: Gemini sheet icons (g2_*.png, made by tools/import_gemini_gear.py). Patches the 'sprite' key; delete an entry to fall back to the older icon.",
       "items": [{"id": k, "patch": True, "sprite": saved[v]} for k, v in M.items()]}
json.dump(out, open(os.path.join(ROOT, "data/items_step6d.json"), "w"), indent=1)
print("icons", len([v for v in saved.values() if v]), "mapped", len(M))
