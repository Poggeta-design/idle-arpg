class_name ItemGenerator
extends RefCounted
## Rolls random items from the affix table in data/affixes.csv.
## Magic items get 1 to 2 affixes, rare items 3 to 6, with at most 3 prefixes
## and 3 suffixes and never two affixes from the same group.

const SLOT_BASES := {
	"weapon": "Notched Blade",
	"helmet": "Rusted Helm",
	"body": "Gravecloth Hauberk",
	"gloves": "Bonewrap Gloves",
	"boots": "Mire Boots",
	"amulet": "Tarnished Amulet",
}
const RARE_FIRST := ["Grim", "Dusk", "Hollow", "Ash", "Carrion", "Woe", "Pale", "Bleak", "Rot", "Gloom"]
const RARE_SECOND := ["Bane", "Wail", "Shroud", "Grasp", "Mark", "Coil", "Ward", "Knell", "Thorn", "Veil"]


static func roll(data: GameData, rng: RandomNumberGenerator, slot: String, item_level: int, rarity: String) -> Dictionary:
	var count := 0
	var max_prefix := 1
	var max_suffix := 1
	match rarity:
		"magic":
			count = rng.randi_range(1, 2)
		"rare":
			count = rng.randi_range(3, 6)
			max_prefix = 3
			max_suffix = 3
	var affixes: Array = []
	var used_groups := {}
	var prefixes := 0
	var suffixes := 0
	for i in count:
		var candidates: Array = []
		var total_weight := 0.0
		for affix_id in data.affixes:
			var row: Dictionary = data.affixes[affix_id]
			if not String(row["slots"]).split("|").has(slot):
				continue
			if int(row["level"]) > item_level or used_groups.has(row["group"]):
				continue
			if row["affix"] == "prefix" and prefixes >= max_prefix:
				continue
			if row["affix"] == "suffix" and suffixes >= max_suffix:
				continue
			candidates.append(row)
			total_weight += float(row["weight"])
		if candidates.is_empty():
			break
		var pick := rng.randf() * total_weight
		var chosen: Dictionary = candidates[-1]
		for row in candidates:
			pick -= float(row["weight"])
			if pick <= 0.0:
				chosen = row
				break
		used_groups[chosen["group"]] = true
		if chosen["affix"] == "prefix":
			prefixes += 1
		else:
			suffixes += 1
		affixes.append({"id": chosen["id"], "value": rng.randi_range(int(chosen["min"]), int(chosen["max"]))})

	var item_name: String = SLOT_BASES.get(slot, slot)
	if rarity == "rare":
		item_name = "%s %s" % [RARE_FIRST[rng.randi() % RARE_FIRST.size()], RARE_SECOND[rng.randi() % RARE_SECOND.size()]]
	return {"slot": slot, "name": item_name, "base": SLOT_BASES.get(slot, slot), "rarity": rarity, "item_level": item_level, "affixes": affixes}
