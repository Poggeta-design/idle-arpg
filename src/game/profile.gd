class_name Profile
extends RefCounted
## The player's saved character: level, XP, gear, inventory, passives, skills,
## behavior rules and unlocked zones. Saved to user://profile.json after every
## run and every change, so progress carries over between sessions.

const SAVE_PATH := "user://profile.json"
const SAVE_VERSION := 1
const MAX_LEVEL := 60
const MAX_ACTIVE_SKILLS := 3

var data: GameData
var d: Dictionary = {}


static func load_or_create(p_data: GameData = null, path: String = SAVE_PATH) -> Profile:
	var p := Profile.new()
	p.data = p_data if p_data != null else GameData.get_shared()
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and int(parsed.get("version", 0)) == SAVE_VERSION:
			p.d = parsed
			p._repair()
			return p
	p.d = p.new_character()
	return p


func new_character() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"name": "Revenant",
		"class": "revenant",
		"level": 1,
		"xp": 0.0,
		"passives": [],
		"skills": [{"id": "strike", "supports": []}],
		"owned_supports": [],
		"rules": [
			{"if": "life_below", "value": 40, "do": "flask"},
			{"if": "always", "do": "skill", "skill": "strike"},
		],
		"target_priority": "nearest",
		"equipped": {
			"weapon": {"uid": 1, "slot": "weapon", "name": "Rusted Sword", "base": "Notched Blade", "rarity": "magic", "item_level": 1, "affixes": [{"id": "phys_1", "value": 18}]},
		},
		"inventory": [],
		"next_uid": 2,
		"unlocked_zones": [data.zone_order()[0]],
		"cleared_zones": [],
		"zone": data.zone_order()[0],
		"push_forward": true,
		"loot_filter": "upgrades",
		"totals": {"runs": 0, "kills": 0, "deaths": 0, "items_found": 0},
	}


## Fixes saves from older versions of the data (removed skills, nodes, zones).
func _repair() -> void:
	var fresh := new_character()
	for key in fresh:
		if not d.has(key):
			d[key] = fresh[key]
	d["passives"] = d["passives"].filter(func(n): return data.passives.has(n))
	d["skills"] = d["skills"].filter(func(s): return data.skills.has(s["id"]))
	if d["skills"].is_empty():
		d["skills"] = fresh["skills"]
	d["unlocked_zones"] = d["unlocked_zones"].filter(func(z): return data.zones.has(z))
	if d["unlocked_zones"].is_empty():
		d["unlocked_zones"] = fresh["unlocked_zones"]
	if not data.zones.has(d["zone"]):
		d["zone"] = d["unlocked_zones"][0]


func save(path: String = SAVE_PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "\t"))


func reset() -> void:
	d = new_character()
	save()


# --- Build ------------------------------------------------------------------

func to_build_dict() -> Dictionary:
	return {
		"name": d["name"],
		"class": d["class"],
		"level": level(),
		"passives": d["passives"],
		"skills": d["skills"],
		"rules": d["rules"],
		"target_priority": d["target_priority"],
		"items": d["equipped"].values(),
	}


func build() -> CharacterBuild:
	return CharacterBuild.from_dict(to_build_dict(), data)


## A build with one change applied, for "what if" comparisons in the UI.
func build_with(changes: Dictionary) -> CharacterBuild:
	var bd := to_build_dict().duplicate(true)
	for key in changes:
		bd[key] = changes[key]
	return CharacterBuild.from_dict(bd, data)


# --- Levels -----------------------------------------------------------------

func level() -> int:
	return int(d["level"])


static func xp_to_next(lvl: int) -> float:
	return roundf(80.0 * lvl * pow(1.12, lvl))


func passive_points_total() -> int:
	return level() - 1


func passive_points_free() -> int:
	return passive_points_total() - d["passives"].size()


## Adds XP and returns how many levels were gained.
func add_xp(amount: float) -> int:
	var gained := 0
	d["xp"] = float(d["xp"]) + amount
	while level() < MAX_LEVEL and float(d["xp"]) >= xp_to_next(level()):
		d["xp"] = float(d["xp"]) - xp_to_next(level())
		d["level"] = level() + 1
		gained += 1
	if level() >= MAX_LEVEL:
		d["xp"] = 0.0
	return gained


func unlocked_skills() -> Array:
	var out: Array = []
	for id in data.skills:
		if int(data.skills[id].get("unlock_level", 1)) <= level():
			out.append(id)
	return out


func max_rules() -> int:
	return 3 + level() / 8


# --- Passive tree -----------------------------------------------------------

func start_node() -> String:
	return data.classes[d["class"]]["start_node"]


func can_allocate(node_id: String) -> bool:
	if passive_points_free() <= 0 or d["passives"].has(node_id) or node_id == start_node():
		return false
	for link in data.passives[node_id].get("links", []):
		if link == start_node() or d["passives"].has(link):
			return true
	return false


func allocate(node_id: String) -> bool:
	if not can_allocate(node_id):
		return false
	d["passives"].append(node_id)
	save()
	return true


## A node can be refunded if everything else still connects to the start.
func can_refund(node_id: String) -> bool:
	if not d["passives"].has(node_id):
		return false
	var rest: Array = d["passives"].duplicate()
	rest.erase(node_id)
	return _all_connected(rest)


func refund(node_id: String) -> bool:
	if not can_refund(node_id):
		return false
	d["passives"].erase(node_id)
	save()
	return true


func reset_passives() -> void:
	d["passives"] = []
	save()


func _all_connected(nodes: Array) -> bool:
	var reached := {start_node(): true}
	var frontier: Array = [start_node()]
	while not frontier.is_empty():
		var current = frontier.pop_back()
		for link in data.passives[current].get("links", []):
			if nodes.has(link) and not reached.has(link):
				reached[link] = true
				frontier.append(link)
	for n in nodes:
		if not reached.has(n):
			return false
	return true


# --- Items ------------------------------------------------------------------

func inventory() -> Array:
	return d["inventory"]


func inventory_full() -> bool:
	return d["inventory"].size() >= int(data.loot.get("inventory_size", 60))


func add_item(item: Dictionary) -> bool:
	if inventory_full():
		return false
	item["uid"] = int(d["next_uid"])
	d["next_uid"] = int(d["next_uid"]) + 1
	d["inventory"].append(item)
	return true


func find_inventory_index(uid: int) -> int:
	for i in d["inventory"].size():
		if int(d["inventory"][i]["uid"]) == uid:
			return i
	return -1


func equip(uid: int) -> void:
	var i := find_inventory_index(uid)
	if i < 0:
		return
	var item: Dictionary = d["inventory"][i]
	d["inventory"].remove_at(i)
	var slot: String = item["slot"]
	if d["equipped"].has(slot):
		d["inventory"].insert(i, d["equipped"][slot])
	d["equipped"][slot] = item
	save()


func unequip(slot: String) -> void:
	if d["equipped"].has(slot) and not inventory_full():
		d["inventory"].append(d["equipped"][slot])
		d["equipped"].erase(slot)
		save()


func discard(uid: int) -> void:
	var i := find_inventory_index(uid)
	if i >= 0:
		d["inventory"].remove_at(i)
		save()


## Loot filter choices, in the order the UI shows them.
const LOOT_FILTERS := {
	"all": "Keep everything",
	"smart": "Keep rares and upgrades",
	"upgrades": "Keep upgrades only",
}

## Combat stats that don't show in the headline numbers but still make an
## item better, with how many "percent of DPS" one point is worth.
const EXTRA_STAT_WEIGHTS := {
	"life_leech": 3.0, "life_on_kill": 0.15, "mana_on_kill": 0.3, "damage_vs_unique": 0.4,
	"ignite_chance": 0.2, "chill_chance": 0.15, "shock_chance": 0.25, "block_chance": 1.2,
	"damage_reduction": 1.5, "life_regen": 0.3, "mana_regen": 0.4,
}


## How an item compares with what's equipped in its slot. `score` is roughly
## "percent better overall"; `upgrade` is true when it's clearly better.
func evaluate_item(item: Dictionary, before: CharacterBuild = null) -> Dictionary:
	if before == null:
		before = build()
	var eq: Dictionary = d["equipped"].duplicate()
	eq[item["slot"]] = item
	var after := build_with({"items": eq.values()})
	var a := TextFormat.key_numbers(before)
	var b := TextFormat.key_numbers(after)
	var dps_pct: float = (b["DPS"] - a["DPS"]) / maxf(1.0, a["DPS"]) * 100.0
	var life_pct: float = (b["Life"] - a["Life"]) / maxf(1.0, a["Life"]) * 100.0
	var score := dps_pct + life_pct * 0.7
	for res in ["Fire res", "Cold res", "Lightning res"]:
		score += (b[res] - a[res]) * 0.15
	score += (b["Armour"] - a["Armour"]) / maxf(50.0, a["Armour"]) * 100.0 * 0.1
	score += (b["Move speed"] - a["Move speed"]) * 4.0
	for stat in EXTRA_STAT_WEIGHTS:
		score += (after.stats.compute(stat) - before.stats.compute(stat)) * EXTRA_STAT_WEIGHTS[stat]
	var empty_slot: bool = not d["equipped"].has(item["slot"])
	return {
		"dps_pct": dps_pct,
		"life_pct": life_pct,
		"score": score,
		"upgrade": empty_slot or (score >= 2.0 and dps_pct > -6.0 and life_pct > -10.0),
	}


func loot_filter() -> String:
	return String(d.get("loot_filter", "upgrades"))


func set_loot_filter(f: String) -> void:
	if LOOT_FILTERS.has(f):
		d["loot_filter"] = f
		save()


func keeps(item: Dictionary, upgrade: bool) -> bool:
	match loot_filter():
		"smart":
			return upgrade or item.get("rarity", "") == "rare"
		"upgrades":
			return upgrade
	return true


func new_item_count() -> int:
	return d["inventory"].filter(func(it): return it.get("new", false)).size()


func upgrade_item_count() -> int:
	return d["inventory"].filter(func(it): return it.get("new", false) and it.get("upgrade", false)).size()


func mark_items_seen() -> void:
	for it in d["inventory"]:
		it.erase("new")
	save()


func discard_all(rarity: String) -> int:
	var before: int = d["inventory"].size()
	d["inventory"] = d["inventory"].filter(func(it): return it["rarity"] != rarity)
	save()
	return before - d["inventory"].size()


# --- Skills and rules -------------------------------------------------------

func set_skills(skill_list: Array) -> void:
	d["skills"] = skill_list
	# Drop rules that point at skills no longer equipped.
	var ids := skill_list.map(func(s): return s["id"])
	d["rules"] = d["rules"].filter(func(r): return r.get("do", "") != "skill" or ids.has(r.get("skill", "")))
	if not d["rules"].any(func(r): return r.get("do", "") == "skill"):
		d["rules"].append({"if": "always", "do": "skill", "skill": ids[0]})
	save()


func set_rules(rules: Array) -> void:
	d["rules"] = rules
	save()


# --- Zones and runs ---------------------------------------------------------

func zone() -> String:
	return d["zone"]


func set_zone(zone_id: String) -> void:
	if d["unlocked_zones"].has(zone_id):
		d["zone"] = zone_id
		save()


## Applies a finished run: XP, loot, gems, zone unlocks. Returns a summary.
func apply_run(r: Dictionary) -> Dictionary:
	var summary := {"levels": 0, "items": 0, "lost_items": 0, "filtered": 0, "upgrades": 0, "found": [], "gems": [], "unlocked": "", "moved_to": ""}
	var before := build()
	d["totals"]["runs"] += 1
	d["totals"]["kills"] += r["kills"]
	if r["died"]:
		d["totals"]["deaths"] += 1
	summary["levels"] = add_xp(r["xp"])
	for item in r.get("loot", []):
		var ev := evaluate_item(item, before)
		item["upgrade"] = ev["upgrade"]
		var kept := keeps(item, ev["upgrade"])
		summary["found"].append({"item": item, "eval": ev, "kept": kept})
		d["totals"]["items_found"] += 1
		if not kept:
			summary["filtered"] += 1
			continue
		item["new"] = true
		if ev["upgrade"]:
			summary["upgrades"] += 1
		if inventory_full():
			# Make room by dropping the oldest blue item, or else the oldest item.
			var i := -1
			for j in d["inventory"].size():
				if d["inventory"][j]["rarity"] == "magic":
					i = j
					break
			d["inventory"].remove_at(maxi(i, 0))
			summary["lost_items"] += 1
		add_item(item)
		summary["items"] += 1
	for g in r.get("gems", []):
		if not d["owned_supports"].has(g):
			d["owned_supports"].append(g)
			summary["gems"].append(g)
	if r["cleared"]:
		var zone_id: String = r["zone"]
		if not d["cleared_zones"].has(zone_id):
			d["cleared_zones"].append(zone_id)
		var order := data.zone_order()
		var i := order.find(zone_id)
		if i >= 0 and i + 1 < order.size():
			var next: String = order[i + 1]
			if not d["unlocked_zones"].has(next):
				d["unlocked_zones"].append(next)
				summary["unlocked"] = next
			if d["push_forward"] and d["zone"] == zone_id:
				d["zone"] = next
				summary["moved_to"] = next
	elif r["died"] and d["push_forward"]:
		# Step back one zone after a death so the character keeps earning.
		var order := data.zone_order()
		var i := order.find(String(d["zone"]))
		if i > 0:
			var count := int(d.get("deaths_in_zone", 0)) + 1
			d["deaths_in_zone"] = count
			if count >= 2:
				d["zone"] = order[i - 1]
				d["deaths_in_zone"] = 0
				summary["moved_to"] = order[i - 1]
	if r["cleared"]:
		d["deaths_in_zone"] = 0
	save()
	return summary
