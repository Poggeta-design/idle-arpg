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
        ("a_notable", "Butcher's Rhythm", "notable", [m("damage", "increased", 25, ["Melee"]), m("speed", "increased", 8, ["Attack"]), m("life_on_kill", "flat", 4)]),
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
    ("a", 0, "b", "Bulwark", [m("armour", "flat", 20)], "Unbroken", [m("armour", "increased", 40), m("life", "increased", 6), m("block_chance", "flat", 3)]),
    ("a", 2, "c", "Bloodletting", [m("damage", "increased", 10, ["Physical"])], "Red Harvest", [m("damage", "increased", 30, ["Physical"]), m("speed", "increased", 6, ["Attack"]), m("life_leech", "flat", 0.6)]),
    ("a", 4, "c", "Whirling Steel", [m("area", "increased", 6)], "Reaping Arc", [m("area", "increased", 20), m("damage", "increased", 20, ["Area"])]),
    ("b", 0, "a", "Embers", [m("damage", "increased", 8, ["Spell"])], "Ashen Litany", [m("speed", "increased", 10, ["Spell"]), m("damage", "increased", 15, ["Spell"])]),
    ("b", 2, "c", "Conflagration", [m("damage", "increased", 10, ["Fire"])], "Funeral Pyre", [m("damage", "increased", 30, ["Fire"]), m("added_fire", "flat", 4), m("ignite_chance", "flat", 8)]),
    ("b", 4, "c", "Hollow Prayer", [m("mana_regen", "flat", 1)], "Bottomless Chalice", [m("mana", "increased", 25), m("mana_regen", "increased", 30)]),
    ("c", 0, "b", "Thunderhead", [m("damage", "increased", 10, ["Lightning"])], "Stormcaller's Oath", [m("damage", "increased", 25, ["Lightning"]), m("speed", "increased", 5, ["Spell"]), m("shock_chance", "flat", 8)]),
    ("c", 2, "a", "Cruel Edge", [m("crit_chance", "increased", 15)], "Executioner", [m("crit_multiplier", "flat", 30), m("crit_chance", "increased", 25), m("cull", "flat", 4)]),
    ("c", 4, "a", "Rime", [m("damage", "increased", 10, ["Cold"])], "Winter's Hand", [m("damage", "increased", 25, ["Cold"]), m("area", "increased", 10), m("chill_chance", "flat", 12)]),
    # Second wave: the new mechanics.
    ("a", 1, "b", "Gorging", [m("life_leech", "flat", 0.3)], "Blood Drinker", [m("life_leech", "flat", 1.2), m("damage", "increased", 10, ["Physical"])]),
    ("a", 3, "b", "Bastion", [m("block_chance", "flat", 2)], "Shieldwall Oath", [m("block_chance", "flat", 6), m("armour", "increased", 20)]),
    ("b", 1, "a", "Kindling", [m("ignite_chance", "flat", 4)], "Everburning", [m("ignite_chance", "flat", 10), m("burn_damage", "increased", 40)]),
    ("b", 3, "a", "Soul Siphon", [m("mana_on_kill", "flat", 1)], "Feeding Pyre", [m("mana_on_kill", "flat", 4), m("damage", "increased", 15, ["Spell"])]),
    ("c", 1, "b", "Galvanic", [m("shock_chance", "flat", 4)], "Thunderstruck", [m("shock_chance", "flat", 10), m("damage", "increased", 15, ["Lightning"])]),
    ("c", 3, "b", "Frostbite", [m("chill_chance", "flat", 5)], "Hoarfrost Grip", [m("chill_chance", "flat", 12), m("damage", "increased", 20, ["Cold"])]),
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

# Wedges: big regions in the gaps between arms, reached from a ring path.
# Each has a spoke, a hub notable, two clusters and a keystone path.
WEDGES = [
    {"ring": 0, "angle": 270, "id": "w0",
     "spoke": ("Scavenger's Path", [m("life_on_kill", "flat", 2)]),
     "hub": ("Scavenger's Due", [m("life_on_kill", "flat", 8), m("mana_on_kill", "flat", 3)]),
     "left": ("Ravening", [m("speed_on_kill", "flat", 3)], "Bloodrush", [m("speed_on_kill", "flat", 12), m("move_speed", "increased", 6)]),
     "right": ("Pyre-Corpse", [m("corpse_explode", "flat", 1)], "Funeral Rites", [m("corpse_explode", "flat", 4), m("area", "increased", 10)]),
     "key_path": ("Carrion Road", [m("damage", "increased", 8)]),
     "key": ("Carrion Feast", [m("corpse_explode", "flat", 12), m("damage", "more", -10)], "Enemies you kill explode for 12% of their Life as Fire Damage. 10% less damage."),
    },
    {"ring": 1, "angle": 30, "id": "w1",
     "spoke": ("Elemental Thread", [m("damage", "increased", 6, ["Spell"])]),
     "hub": ("Confluence", [m("ignite_chance", "flat", 5), m("chill_chance", "flat", 5), m("shock_chance", "flat", 5)]),
     "left": ("Cascade", [m("area", "increased", 6)], "Cataclysm", [m("area", "increased", 20), m("damage", "increased", 15, ["Area"])]),
     "right": ("Arcane Well", [m("mana", "increased", 5)], "Font of Ruin", [m("mana_regen", "increased", 30), m("speed", "increased", 6, ["Spell"])]),
     "key_path": ("Smouldering Way", [m("damage", "increased", 8, ["Fire"])]),
     "key": ("Pyre Sovereign", [m("ignite_chance", "flat", 100), m("burn_damage", "increased", 50), m("damage", "more", -30, ["Cold"]), m("damage", "more", -30, ["Lightning"])], "Fire hits always Ignite. 50% increased Burning Damage. 30% less Cold and Lightning Damage."),
    },
    {"ring": 2, "angle": 150, "id": "w2",
     "spoke": ("Headsman's Path", [m("damage_vs_unique", "flat", 3)]),
     "hub": ("Headsman's Eye", [m("cull", "flat", 6), m("damage_vs_unique", "flat", 8)]),
     "left": ("Steadfast", [m("damage_reduction", "flat", 1)], "Iron Hide", [m("damage_reduction", "flat", 4), m("life", "increased", 6)]),
     "right": ("Sanguine", [m("life_leech", "flat", 0.3)], "Red Communion", [m("life_leech", "flat", 1.0), m("life_regen", "flat", 3)]),
     "key_path": ("Warden's Way", [m("life", "increased", 5)]),
     "key": ("Iron Vigil", [m("block_chance", "flat", 25), m("speed", "more", -15)], "+25% chance to Block hits. 15% less Attack and Cast Speed."),
     "extra_key": ("right", "Hollow Crown", [m("life_leech", "more", 100), m("flag_no_life_regen", "flat", 1)], "Life Leech is twice as effective. You have no Life Regeneration."),
    },
]

def rot(v, deg):
    r = math.radians(deg)
    return (v[0] * math.cos(r) - v[1] * math.sin(r), v[0] * math.sin(r) + v[1] * math.cos(r))

def along(origin, direction, dist):
    return (origin[0] + direction[0] * dist, origin[1] + direction[1] * dist)

for w in WEDGES:
    wid = w["id"]
    r0 = nodes[f"ring{w['ring']}_0"]["position"]
    r1 = nodes[f"ring{w['ring']}_1"]["position"]
    mid = ((r0[0] + r1[0]) / 2, (r0[1] + r1[1]) / 2)
    d = unit(w["angle"])
    prev = None
    for k in range(3):
        nid = f"{wid}_s{k}"
        add(nid, f"{w['spoke'][0]} {'I' * (k + 1)}", "small", along(mid, d, 1.3 * (k + 1)), w["spoke"][1])
        if prev is None:
            link(f"ring{w['ring']}_0", nid)
            link(f"ring{w['ring']}_1", nid)
        else:
            link(prev, nid)
        prev = nid
    hub_pos = along(mid, d, 1.3 * 4)
    hub = f"{wid}_hub"
    add(hub, w["hub"][0], "notable", hub_pos, w["hub"][1])
    link(prev, hub)
    branch_end = {}
    for side, turn in (("left", -55), ("right", 55)):
        cname, smods, nname, nmods = w[side]
        bd = rot(d, turn)
        prev = hub
        for k in range(4):
            nid = f"{wid}_{side[0]}{k}"
            pos = along(hub_pos, bd, 1.25 * (k + 1))
            if k == 2:
                add(nid, nname, "notable", pos, nmods)
            else:
                add(nid, f"{cname} {['I', 'II', '', 'III'][k]}", "small", pos, smods)
            link(prev, nid)
            prev = nid
        branch_end[side] = (prev, bd, nodes[prev]["position"])
    prev = hub
    for k in range(2):
        nid = f"{wid}_k{k}"
        add(nid, f"{w['key_path'][0]} {'I' * (k + 1)}", "small", along(hub_pos, d, 1.25 * (k + 1)), w["key_path"][1])
        link(prev, nid)
        prev = nid
    kname, kmods, kdesc = w["key"]
    add(f"{wid}_key", kname, "keystone", along(hub_pos, d, 1.25 * 3), kmods, kdesc)
    link(prev, f"{wid}_key")
    if "extra_key" in w:
        side, kname, kmods, kdesc = w["extra_key"]
        end_id, bd, end_pos = branch_end[side]
        add(f"{wid}_x0", "Hollow Path", "small", along(end_pos, bd, 1.25), [m("life", "flat", 10)])
        link(end_id, f"{wid}_x0")
        add(f"{wid}_xkey", kname, "keystone", along(end_pos, bd, 2.5), kmods, kdesc)
        link(f"{wid}_x0", f"{wid}_xkey")

# Counts links that cross each other (should stay 0 so the tree reads cleanly).
def crossings():
    ids = list(nodes)
    edges = [(a, b) for a in ids for b in nodes[a]["links"] if a < b]
    def ccw(p, q, r):
        return (r[1] - p[1]) * (q[0] - p[0]) > (q[1] - p[1]) * (r[0] - p[0])
    n = 0
    for i, (a, b) in enumerate(edges):
        for c, d in edges[i + 1:]:
            if len({a, b, c, d}) < 4:
                continue
            A, B, C, D = (nodes[x]["position"] for x in (a, b, c, d))
            if ccw(A, C, D) != ccw(B, C, D) and ccw(A, B, C) != ccw(A, B, D):
                n += 1
    return n

# Spread everything out a little so clusters have room to breathe.
for node in nodes.values():
    node["position"] = [round(node["position"][0] * 1.3, 2), round(node["position"][1] * 1.3, 2)]
print("crossing links:", crossings())

out = {"_notes": "Generated by tools/gen_tree.py. type is small, notable, keystone or start. links are two-way. Allocated nodes must connect back to the class's start node. position is in tree units for drawing."}
out.update(nodes)
path = os.path.join(os.path.dirname(__file__), "..", "data", "passives.json")
with open(path, "w") as f:
    json.dump(out, f, indent="\t")
ids = list(nodes)
closest = min((math.dist(nodes[a]["position"], nodes[b]["position"]), a, b) for i, a in enumerate(ids) for b in ids[i + 1:])
print(len(nodes), "nodes, closest pair", closest)
