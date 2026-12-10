"""Generates data/passives.json: three arms from the start node, each with a
main chain ending in a keystone and three side clusters, plus ring paths that
join neighbouring arms. Edit the tables below and re-run: python tools/gen_tree.py
"""
import json, math, os

def m(stat, kind, value, tags=None):
    d = {"stat": stat, "kind": kind, "value": value}
    if tags:
        d["tags"] = tags
    return d

ARMS = {
    "a": {"angle": 210, "chain": [
        ("a1", "Thick Hide", "small", [m("life", "flat", 15)]),
        ("a2", "Heavy Blows", "small", [m("damage", "increased", 12, ["Physical"])]),
        ("a_notable", "Butcher's Rhythm", "notable", [m("damage", "increased", 25, ["Melee"]), m("speed", "increased", 8, ["Attack"])]),
        ("a3", "Iron Skin", "small", [m("armour", "increased", 30)]),
        ("a4", "Grave Vigour", "small", [m("life", "increased", 10)]),
        ("a_key", "Measured Hand", "keystone", [m("flag_no_crit", "flat", 1), m("damage", "more", 25)], "Your hits can never be critical. 25% more damage."),
    ]},
    "b": {"angle": 330, "chain": [
        ("b1", "Deep Well", "small", [m("mana", "flat", 15)]),
        ("b2", "Cinders", "small", [m("damage", "increased", 12, ["Fire"])]),
        ("b3", "Quick Tongue", "small", [m("speed", "increased", 8, ["Spell"])]),
        ("b_notable", "Pyre Heart", "notable", [m("damage", "increased", 25, ["Fire"]), m("area", "increased", 12)]),
        ("b4", "Wellspring", "small", [m("mana_regen", "flat", 2)]),
        ("b_key", "Blood Pact", "keystone", [m("flag_blood_magic", "flat", 1), m("life", "more", 20)], "Skills cost life instead of mana. 20% more maximum life."),
    ]},
    "c": {"angle": 90, "chain": [
        ("c1", "Static", "small", [m("damage", "increased", 12, ["Lightning"])]),
        ("c2", "Keen Eye", "small", [m("crit_chance", "increased", 25)]),
        ("c_notable", "Storm Vein", "notable", [m("damage", "increased", 20, ["Lightning"]), m("projectiles", "flat", 1, ["Projectile"])]),
        ("c3", "Cruelty", "small", [m("crit_multiplier", "flat", 20)]),
        ("c4", "Warded", "small", [m("fire_res", "flat", 10), m("cold_res", "flat", 10), m("lightning_res", "flat", 10)]),
        ("c_key", "Withered Heart", "keystone", [m("damage", "more", 40), m("life", "more", -40)], "40% more damage. 40% less maximum life."),
    ]},
}

# Side clusters: (arm, anchor index in chain, toward which neighbour arm, name, small node mods, notable name, notable mods)
CLUSTERS = [
    ("a", 0, "b", "Bulwark", [m("armour", "flat", 20)], "Unbroken", [m("armour", "increased", 40), m("life", "increased", 6)]),
    ("a", 2, "c", "Bloodletting", [m("damage", "increased", 10, ["Physical"])], "Red Harvest", [m("damage", "increased", 30, ["Physical"]), m("speed", "increased", 6, ["Attack"])]),
    ("a", 4, "c", "Whirling Steel", [m("area", "increased", 6)], "Reaping Arc", [m("area", "increased", 20), m("damage", "increased", 20, ["Area"])]),
    ("b", 0, "a", "Embers", [m("damage", "increased", 8, ["Spell"])], "Ashen Litany", [m("speed", "increased", 10, ["Spell"]), m("damage", "increased", 15, ["Spell"])]),
    ("b", 2, "c", "Conflagration", [m("damage", "increased", 10, ["Fire"])], "Funeral Pyre", [m("damage", "increased", 30, ["Fire"]), m("added_fire", "flat", 4)]),
    ("b", 4, "c", "Hollow Prayer", [m("mana_regen", "flat", 1)], "Bottomless Chalice", [m("mana", "increased", 25), m("mana_regen", "increased", 30)]),
    ("c", 0, "b", "Thunderhead", [m("damage", "increased", 10, ["Lightning"])], "Stormcaller's Oath", [m("damage", "increased", 25, ["Lightning"]), m("speed", "increased", 5, ["Spell"])]),
    ("c", 2, "a", "Cruel Edge", [m("crit_chance", "increased", 15)], "Executioner", [m("crit_multiplier", "flat", 30), m("crit_chance", "increased", 25)]),
    ("c", 4, "a", "Rime", [m("damage", "increased", 10, ["Cold"])], "Winter's Hand", [m("damage", "increased", 25, ["Cold"]), m("area", "increased", 10)]),
]

# Ring paths join the last node of two clusters: (cluster index, cluster index, node mods)
RINGS = [
    (0, 3, [m("life", "flat", 12), m("fire_res", "flat", 8)]),
    (5, 6, [m("life", "flat", 12), m("lightning_res", "flat", 8)]),
    (7, 2, [m("life", "flat", 12), m("cold_res", "flat", 8)]),
]

def unit(deg):
    r = math.radians(deg)
    return (math.cos(r), math.sin(r))

nodes = {"start_revenant": {"name": "Revenant's Grave", "type": "start", "position": [0, 0], "links": [], "modifiers": []}}

def link(a, b):
    if b not in nodes[a]["links"]:
        nodes[a]["links"].append(b)
    if a not in nodes[b]["links"]:
        nodes[b]["links"].append(a)

def add(node_id, name, kind, pos, mods, desc=None):
    nodes[node_id] = {"name": name, "type": kind, "position": [round(pos[0], 2), round(pos[1], 2)], "links": [], "modifiers": mods}
    if desc:
        nodes[node_id]["description"] = desc

chain_pos = {}
for arm, info in ARMS.items():
    d = unit(info["angle"])
    prev = "start_revenant"
    for i, entry in enumerate(info["chain"]):
        node_id, name, kind, mods = entry[:4]
        desc = entry[4] if len(entry) > 4 else None
        pos = (d[0] * 1.6 * (i + 1), d[1] * 1.6 * (i + 1))
        add(node_id, name, kind, pos, mods, desc)
        link(prev, node_id)
        prev = node_id
        chain_pos[(arm, i)] = (node_id, pos)

cluster_ends = []
for ci, (arm, idx, toward, cname, small_mods, nname, nmods) in enumerate(CLUSTERS):
    d = unit(ARMS[arm]["angle"])
    t = unit(ARMS[toward]["angle"])
    side = (-d[1], d[0])
    if side[0] * t[0] + side[1] * t[1] < 0:
        side = (-side[0], -side[1])
    # Lean clusters outward so neighbouring arms don't run into each other.
    side = (side[0] + d[0] * 0.9, side[1] + d[1] * 0.9)
    norm = math.hypot(side[0], side[1])
    side = (side[0] / norm, side[1] / norm)
    anchor_id, anchor_pos = chain_pos[(arm, idx)]
    prev = anchor_id
    names = [f"{cname} I", f"{cname} II", nname, f"{cname} III", f"{cname} IV"]
    for k in range(5):
        node_id = f"{arm}_c{ci}_{k}"
        pos = (anchor_pos[0] + side[0] * 1.25 * (k + 1),
               anchor_pos[1] + side[1] * 1.25 * (k + 1))
        if k == 2:
            add(node_id, nname, "notable", pos, nmods)
        else:
            add(node_id, names[k], "small", pos, small_mods)
        link(prev, node_id)
        prev = node_id
    cluster_ends.append((prev, nodes[prev]["position"]))

for ri, (c1, c2, mods) in enumerate(RINGS):
    a_id, a_pos = cluster_ends[c1]
    b_id, b_pos = cluster_ends[c2]
    prev = a_id
    for k in range(2):
        f = (k + 1) / 3
        pos = (a_pos[0] + (b_pos[0] - a_pos[0]) * f, a_pos[1] + (b_pos[1] - a_pos[1]) * f)
        node_id = f"ring{ri}_{k}"
        add(node_id, "Wayfarer's Scar", "small", pos, mods)
        link(prev, node_id)
        prev = node_id
    link(prev, b_id)

out = {"_notes": "Generated by tools/gen_tree.py. type is small, notable, keystone or start. links are two-way. Allocated nodes must connect back to the class's start node. position is in tree units for drawing."}
out.update(nodes)
path = os.path.join(os.path.dirname(__file__), "..", "data", "passives.json")
with open(path, "w") as f:
    json.dump(out, f, indent="\t")
ids = list(nodes)
closest = min((math.dist(nodes[a]["position"], nodes[b]["position"]), a, b) for i, a in enumerate(ids) for b in ids[i + 1:])
print(len(nodes), "nodes, closest pair", closest)
