class_name CharacterBuild
extends RefCounted
## A full character: class, level, passives, gear, skills and behavior rules.
## Builds are plain dictionaries (see res://builds/*.json) so they can be saved,
## shared and loaded without code.

var name := "Unnamed"
var class_id := ""
var level := 1
var allocated: Array[String] = []
var items: Array = []
var skills: Array[SkillInstance] = []
var rules: Array = []
var target_priority := "nearest"
var stats: StatBlock
var errors: Array[String] = []


static func load_file(path: String, data: GameData = null) -> CharacterBuild:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		var bad := CharacterBuild.new()
		bad.errors.append("could not read build file %s" % path)
		return bad
	return from_dict(parsed, data)


static func from_dict(d: Dictionary, data: GameData = null) -> CharacterBuild:
	if data == null:
		data = GameData.get_shared()
	var b := CharacterBuild.new()
	b.name = String(d.get("name", "Unnamed"))
	b.class_id = String(d.get("class", ""))
	b.level = int(d.get("level", 1))
	b.rules = d.get("rules", [])
	b.target_priority = String(d.get("target_priority", "nearest"))
	b.stats = StatBlock.new()
	b.stats.set_base("level", b.level)

	if not data.classes.has(b.class_id):
		b.errors.append("unknown class %s" % b.class_id)
		return b
	var cls: Dictionary = data.classes[b.class_id]
	var base: Dictionary = cls.get("base", {})
	var per_level: Dictionary = cls.get("per_level", {})
	for stat in base:
		b.stats.set_base(stat, float(base[stat]) + float(per_level.get(stat, 0)) * (b.level - 1))

	b._apply_passives(d.get("passives", []), cls, data)
	b._apply_items(d.get("items", []), data)
	b._add_skills(d.get("skills", []), data)
	b._check_rules()
	return b


func _apply_passives(ids: Array, cls: Dictionary, data: GameData) -> void:
	var start: String = cls["start_node"]
	for node_id in ids:
		if not data.passives.has(node_id):
			errors.append("unknown passive %s" % node_id)
			continue
		allocated.append(String(node_id))
	var points := level - 1
	if allocated.size() > points:
		errors.append("%d passives allocated but only %d points at level %d" % [allocated.size(), points, level])
	# Every allocated node must connect back to the start node.
	var reached := {start: true}
	var frontier: Array = [start]
	while not frontier.is_empty():
		var current = frontier.pop_back()
		for link in data.passives[current].get("links", []):
			if allocated.has(link) and not reached.has(link):
				reached[link] = true
				frontier.append(link)
	for node_id in allocated:
		if not reached.has(node_id):
			errors.append("passive %s is not connected to the start" % node_id)
			continue
		var node: Dictionary = data.passives[node_id]
		for m in node.get("modifiers", []):
			stats.add(Modifier.from_dict(m, "Passive: " + String(node["name"])))


func _apply_items(item_list: Array, data: GameData) -> void:
	var used_slots := {}
	for item in item_list:
		var slot := String(item.get("slot", ""))
		if used_slots.has(slot):
			errors.append("two items in slot %s" % slot)
		used_slots[slot] = true
		items.append(item)
		var label := "Item: %s" % item.get("name", slot)
		for affix in item.get("affixes", []):
			var affix_id := String(affix["id"])
			if not data.affixes.has(affix_id):
				errors.append("unknown affix %s" % affix_id)
				continue
			var row: Dictionary = data.affixes[affix_id]
			if not String(row["slots"]).split("|").has(slot):
				errors.append("affix %s can't roll on %s" % [affix_id, slot])
			var value := float(affix["value"])
			if value < float(row["min"]) or value > float(row["max"]):
				errors.append("affix %s value %g is outside %g to %g" % [affix_id, value, row["min"], row["max"]])
			stats.add(data.affix_modifier(affix_id, value, label))


func _add_skills(skill_list: Array, data: GameData) -> void:
	for entry in skill_list:
		var skill_id := String(entry.get("id", ""))
		if not data.skills.has(skill_id):
			errors.append("unknown skill %s" % skill_id)
			continue
		var def: Dictionary = data.skills[skill_id]
		var sups: Array = entry.get("supports", [])
		if sups.size() > int(def.get("support_slots", 0)):
			errors.append("%s has %d supports but only %d slots" % [skill_id, sups.size(), def["support_slots"]])
		var valid: Array = []
		for sup_id in sups:
			if not data.supports.has(sup_id):
				errors.append("unknown support %s" % sup_id)
				continue
			var requires: Array = data.supports[sup_id].get("requires", [])
			var ok := requires.is_empty()
			for t in requires:
				if def.get("tags", []).has(t):
					ok = true
			if not ok:
				errors.append("support %s doesn't work with %s" % [sup_id, skill_id])
				continue
			valid.append(sup_id)
		skills.append(SkillInstance.create(skill_id, valid, stats, data))


func _check_rules() -> void:
	for rule in rules:
		if rule.get("do", "") == "skill" and get_skill(String(rule.get("skill", ""))) == null:
			errors.append("rule uses skill %s, which isn't equipped" % rule.get("skill", ""))


func get_skill(skill_id: String) -> SkillInstance:
	for s in skills:
		if s.id == skill_id:
			return s
	return null


func is_valid() -> bool:
	return errors.is_empty()


func max_life() -> float:
	return stats.compute("life")


func max_mana() -> float:
	return stats.compute("mana")


func resistance(damage_type: String) -> float:
	return minf(75.0, stats.compute(damage_type + "_res"))


## A short summary of the main numbers, for reports and the character sheet.
func summary() -> Dictionary:
	var out := {
		"life": max_life(),
		"mana": max_mana(),
		"armour": stats.compute("armour"),
		"life_regen": stats.compute("life_regen"),
		"mana_regen": stats.compute("mana_regen"),
		"move_speed": stats.compute("move_speed"),
		"fire_res": resistance("fire"),
		"cold_res": resistance("cold"),
		"lightning_res": resistance("lightning"),
		"skills": {},
	}
	for s in skills:
		out["skills"][s.id] = {
			"dps": s.tooltip_dps(),
			"avg_hit": s.average_hit()["total"],
			"uses_per_sec": s.uses_per_second(),
			"crit_chance": s.crit_chance(),
			"mana_cost": s.mana_cost(),
		}
	return out
