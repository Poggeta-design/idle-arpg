class_name GameData
extends RefCounted
## Loads every data file from res://data once.
##
## JSON files hold nested data (skills, passive tree, zones). CSV files hold flat
## tables that are easiest to edit in a spreadsheet (affixes, monsters).
## Keys that start with "_" (like "_notes") are comments and are skipped.

const DATA_DIR := "res://data/"

var classes: Dictionary = {}
var skills: Dictionary = {}
var supports: Dictionary = {}
var passives: Dictionary = {}
var zones: Dictionary = {}
var rarities: Dictionary = {}
var loot: Dictionary = {}
var monsters: Dictionary = {}
var affixes: Dictionary = {}
var errors: Array[String] = []

static var _shared: GameData = null


## The one shared copy, loaded on first use.
static func get_shared() -> GameData:
	if _shared == null:
		_shared = GameData.new()
		_shared.load_all()
	return _shared


func load_all(dir: String = DATA_DIR) -> void:
	errors.clear()
	classes = _load_json(dir + "classes.json")
	skills = _load_json(dir + "skills.json")
	supports = _load_json(dir + "supports.json")
	passives = _load_json(dir + "passives.json")
	zones = _load_json(dir + "zones.json")
	rarities = _load_json(dir + "rarities.json")
	loot = _load_json(dir + "loot.json")
	monsters = _rows_by_id(_load_csv(dir + "monsters.csv"))
	affixes = _rows_by_id(_load_csv(dir + "affixes.csv"))
	_check_references()
	for e in errors:
		push_error("Data: " + e)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("missing file %s" % path)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("could not parse %s" % path)
		return {}
	var out := {}
	for key in parsed:
		if not String(key).begins_with("_"):
			out[key] = parsed[key]
	return out


## Reads a CSV with a header row. Numbers become floats; everything else stays text.
func _load_csv(path: String) -> Array:
	var rows: Array = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("missing file %s" % path)
		return rows
	var header := file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() == 1 and line[0].strip_edges() == "":
			continue
		if line.size() != header.size():
			errors.append("%s: row has %d columns, header has %d" % [path, line.size(), header.size()])
			continue
		var row := {}
		for i in header.size():
			var cell := line[i].strip_edges()
			row[header[i].strip_edges()] = float(cell) if cell.is_valid_float() else cell
		rows.append(row)
	return rows


func _rows_by_id(rows: Array) -> Dictionary:
	var out := {}
	for row in rows:
		out[row["id"]] = row
	return out


## Catches typos such as a zone naming a monster that doesn't exist.
func _check_references() -> void:
	for zone_id in zones:
		var zone: Dictionary = zones[zone_id]
		for m in zone.get("monsters", []):
			if not monsters.has(m):
				errors.append("zone %s uses unknown monster %s" % [zone_id, m])
		var boss: String = zone.get("boss", "")
		if boss != "" and not monsters.has(boss):
			errors.append("zone %s uses unknown boss %s" % [zone_id, boss])
	for node_id in passives:
		for link in passives[node_id].get("links", []):
			if not passives.has(link):
				errors.append("passive %s links to unknown node %s" % [node_id, link])
			elif not passives[link].get("links", []).has(node_id):
				errors.append("passive link %s -> %s is one-way" % [node_id, link])
	for class_id in classes:
		var start: String = classes[class_id].get("start_node", "")
		if not passives.has(start):
			errors.append("class %s has unknown start node %s" % [class_id, start])


## Zone ids sorted by their unlock order.
func zone_order() -> Array:
	var ids := zones.keys()
	ids.sort_custom(func(a, b): return int(zones[a].get("order", 0)) < int(zones[b].get("order", 0)))
	return ids


## Affix rows turned into a modifier, with a rolled or chosen value.
func affix_modifier(affix_id: String, value: float, source: String) -> Modifier:
	var row: Dictionary = affixes[affix_id]
	return Modifier.create(
		String(row["stat"]),
		Modifier.parse_kind(String(row["kind"])),
		value,
		Modifier.parse_tags(String(row["tags"])),
		source
	)
