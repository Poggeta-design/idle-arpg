class_name TextFormat
extends RefCounted
## Turns modifiers, items and build differences into readable text (BBCode).

const RARITY_COLORS := {"normal": "#c8c8c8", "magic": "#7f9cff", "rare": "#f0d050", "unique": "#d07a2a", "gem": "#3fd0a0"}
const SLOT_NAMES := {"weapon": "Weapon", "helmet": "Helmet", "body": "Body Armour", "gloves": "Gloves", "boots": "Boots", "amulet": "Amulet"}

const STAT_NAMES := {
	"life": "maximum Life",
	"mana": "maximum Mana",
	"armour": "Armour",
	"life_regen": "Life Regeneration per second",
	"mana_regen": "Mana Regeneration per second",
	"move_speed": "Movement Speed",
	"crit_chance": "Critical Strike Chance",
	"crit_multiplier": "Critical Strike Multiplier",
	"area": "Area of Effect",
	"fire_res": "Fire Resistance",
	"cold_res": "Cold Resistance",
	"lightning_res": "Lightning Resistance",
	"chaos_res": "Chaos Resistance",
	"projectiles": "additional Projectiles",
	"life_leech": "of Damage Leeched as Life",
	"life_on_kill": "Life gained on Kill",
	"mana_on_kill": "Mana gained on Kill",
	"damage_vs_unique": "Damage against Rare and Boss monsters",
	"cull": "Culling: kill enemies below this % of Life",
	"speed_on_kill": "Attack and Cast Speed for 4 seconds after a Kill",
	"ignite_chance": "chance to Ignite with Fire Damage",
	"burn_damage": "Burning Damage",
	"chill_chance": "chance to Chill with Cold Damage",
	"shock_chance": "chance to Shock with Lightning Damage",
	"block_chance": "chance to Block hits",
	"damage_reduction": "less Damage taken",
	"corpse_explode": "of their Life: enemies you kill explode for that much Fire Damage",
}
## Short names for the combat mechanics, used in comparisons and totals.
const MECHANIC_NAMES := {
	"life_leech": "% Life Leech",
	"life_on_kill": " Life on Kill",
	"mana_on_kill": " Mana on Kill",
	"damage_vs_unique": "% more damage vs Rares and Bosses",
	"cull": "% Culling Strike",
	"speed_on_kill": "% speed after a Kill",
	"ignite_chance": "% Ignite chance",
	"burn_damage": "% Burning Damage",
	"chill_chance": "% Chill chance",
	"shock_chance": "% Shock chance",
	"block_chance": "% Block chance",
	"damage_reduction": "% less Damage taken",
	"corpse_explode": "% Corpse explosion",
}
## Flat stats shown as "+N% ...".
const PERCENT_FLAT := ["crit_multiplier", "fire_res", "cold_res", "lightning_res", "chaos_res"]
## Flat stats shown as "N% ..." (a chance or a share).
const PERCENT_PLAIN := ["life_leech", "ignite_chance", "chill_chance", "shock_chance", "block_chance", "damage_reduction", "corpse_explode", "speed_on_kill", "damage_vs_unique"]


static func modifier(m: Modifier) -> String:
	var v := m.value
	var tag_text := " ".join(m.tags)
	match m.stat:
		"damage":
			var what := ("%s Damage" % tag_text) if tag_text != "" else "Damage"
			return _kind_text(m, what)
		"speed":
			var what := "Attack Speed" if m.tags.has("Attack") else ("Cast Speed" if m.tags.has("Spell") else "Attack and Cast Speed")
			return _kind_text(m, what)
		"flag_no_crit":
			return "Your hits can never be critical"
		"flag_blood_magic":
			return "Skills cost Life instead of Mana"
		"flag_no_life_regen":
			return "You have no Life Regeneration"
		"cull":
			if m.kind == Modifier.Kind.FLAT:
				return "Culling Strike: enemies below %d%% Life die instantly" % roundi(v)
		"corpse_explode":
			if m.kind == Modifier.Kind.FLAT:
				return "Enemies you kill explode for %d%% of their Life as Fire Damage" % roundi(v)
		"speed_on_kill":
			if m.kind == Modifier.Kind.FLAT:
				return "%d%% more Attack and Cast Speed for 4 seconds after a Kill" % roundi(v)
		"damage_vs_unique":
			if m.kind == Modifier.Kind.FLAT:
				return "%d%% more Damage against Rare and Boss monsters" % roundi(v)
	if m.stat.begins_with("added_"):
		var dtype := m.stat.trim_prefix("added_").capitalize()
		var to := " to Attacks" if m.tags.has("Attack") else (" to Spells" if m.tags.has("Spell") else "")
		return "Adds %d %s Damage%s" % [roundi(v), dtype, to]
	var name: String = STAT_NAMES.get(m.stat, m.stat)
	if m.kind == Modifier.Kind.FLAT:
		if PERCENT_FLAT.has(m.stat):
			return "%+d%% to %s" % [roundi(v), name]
		if PERCENT_PLAIN.has(m.stat):
			return "%s%% %s" % [_num(v), name]
		if m.stat == "projectiles":
			return "%+d %s" % [roundi(v), name]
		if m.stat.ends_with("_regen"):
			return "%+.1f %s" % [v, name]
		return "%+d to %s" % [roundi(v), name]
	return _kind_text(m, name)


static func _num(v: float) -> String:
	return str(roundi(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


static func _kind_text(m: Modifier, what: String) -> String:
	if m.kind == Modifier.Kind.FLAT:
		return "%+d %s" % [roundi(m.value), what]
	var word := ""
	if m.kind == Modifier.Kind.INCREASED:
		word = "increased" if m.value >= 0 else "reduced"
	else:
		word = "more" if m.value >= 0 else "less"
	return "%d%% %s %s" % [roundi(absf(m.value)), word, what]


static func item_name(item: Dictionary) -> String:
	return "[color=%s]%s[/color]" % [RARITY_COLORS.get(item.get("rarity", "normal"), "#ffffff"), item.get("name", "?")]


static func item(item_dict: Dictionary, data: GameData) -> String:
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % item_name(item_dict))
	var base: String = item_dict.get("base", "")
	if base != "" and base != item_dict.get("name", ""):
		lines.append("[color=#9a8c78]%s[/color]" % base)
	lines.append("[color=#9a8c78]%s, item level %d[/color]" % [SLOT_NAMES.get(item_dict.get("slot", ""), "?"), int(item_dict.get("item_level", 1))])
	for a in item_dict.get("affixes", []):
		if data.affixes.has(a["id"]):
			lines.append("[color=#8fb0ff]%s[/color]" % modifier(data.affix_modifier(a["id"], float(a["value"]), "")))
	return "\n".join(lines)


## The tier of an affix roll: 1 is the best tier of its group.
static func affix_tier(affix_id: String, data: GameData) -> int:
	var row: Dictionary = data.affixes[affix_id]
	var better := 0
	for other_id in data.affixes:
		var other: Dictionary = data.affixes[other_id]
		if other["group"] == row["group"] and int(other["level"]) > int(row["level"]):
			better += 1
	return better + 1


## An item as a tooltip card: rarity header, slot and level, then each
## affix with its roll range and tier.
static func item_card(item_dict: Dictionary, data: GameData, tag := "") -> Dictionary:
	var rarity: String = item_dict.get("rarity", "normal")
	var lines: Array[String] = []
	var prefixes: Array[String] = []
	var suffixes: Array[String] = []
	for a in item_dict.get("affixes", []):
		if not data.affixes.has(a["id"]):
			continue
		var row: Dictionary = data.affixes[a["id"]]
		var text := modifier(data.affix_modifier(a["id"], float(a["value"]), ""))
		var line := "[color=#9fb6ff]%s[/color]  [color=#5e5548][font_size=13]%s-%s  T%d[/font_size][/color]" % [text, _num(float(row["min"])), _num(float(row["max"])), affix_tier(a["id"], data)]
		if row["affix"] == "prefix":
			prefixes.append(line)
		else:
			suffixes.append(line)
	lines.append_array(prefixes)
	lines.append_array(suffixes)
	if lines.is_empty():
		lines.append("[color=#6a5e50]No modifiers[/color]")
	var base: String = item_dict.get("base", "")
	var sub := "%s  ·  item level %d" % [SLOT_NAMES.get(item_dict.get("slot", ""), "?"), int(item_dict.get("item_level", 1))]
	if base != "" and base != item_dict.get("name", ""):
		sub = base + "  ·  " + sub
	return {
		"title": item_dict.get("name", "?"),
		"color": Color(RARITY_COLORS.get(rarity, "#ffffff")),
		"kind": rarity,
		"subtitle": sub,
		"body": "\n".join(lines),
		"tag": tag,
	}


static func passive_card(node_id: String, data: GameData) -> Dictionary:
	var node: Dictionary = data.passives[node_id]
	var colors := {"small": "#e8dcc0", "notable": "#f0d050", "keystone": "#ff7a50", "start": "#9a8c78"}
	var lines: Array[String] = []
	for md in node.get("modifiers", []):
		lines.append("[color=#9fb6ff]%s[/color]" % modifier(Modifier.from_dict(md)))
	if node.has("description"):
		lines.append("[i][color=#c8b8a0]%s[/color][/i]" % node["description"])
	var kind: String = node["type"]
	return {
		"title": node["name"],
		"color": Color(colors.get(kind, "#ffffff")),
		"kind": "passive" if kind == "small" or kind == "start" else kind,
		"subtitle": "" if kind == "small" else kind.capitalize(),
		"body": "\n".join(lines),
	}


static func passive(node_id: String, data: GameData) -> String:
	var node: Dictionary = data.passives[node_id]
	var colors := {"small": "#d8cfc0", "notable": "#f0d050", "keystone": "#e06040", "start": "#9a8c78"}
	var lines: Array[String] = ["[b][color=%s]%s[/color][/b]" % [colors.get(node["type"], "#ffffff"), node["name"]]]
	if node["type"] != "small":
		lines.append("[color=#9a8c78]%s[/color]" % String(node["type"]).capitalize())
	for md in node.get("modifiers", []):
		lines.append("[color=#8fb0ff]%s[/color]" % modifier(Modifier.from_dict(md)))
	return "\n".join(lines)


static func support_card(sup_id: String, data: GameData) -> Dictionary:
	var sup: Dictionary = data.supports[sup_id]
	var req: Array = sup.get("requires", [])
	var lines: Array[String] = []
	for md in sup.get("modifiers", []):
		lines.append("[color=#9fb6ff]%s[/color]" % modifier(Modifier.from_dict(md)))
	return {
		"title": sup["name"],
		"color": Color(RARITY_COLORS["gem"]),
		"kind": "gem",
		"subtitle": "Support gem  ·  %s skills  ·  cost x%.2f" % ["any" if req.is_empty() else " or ".join(req), float(sup.get("mana_multiplier", 100)) / 100.0],
		"body": "\n".join(lines),
	}


static func support(sup_id: String, data: GameData) -> String:
	var sup: Dictionary = data.supports[sup_id]
	var lines: Array[String] = ["[b][color=%s]%s[/color][/b]" % [RARITY_COLORS["gem"], sup["name"]]]
	var req: Array = sup.get("requires", [])
	lines.append("[color=#9a8c78]Supports %s skills, cost x%.2f[/color]" % ["any" if req.is_empty() else " or ".join(req), float(sup.get("mana_multiplier", 100)) / 100.0])
	for md in sup.get("modifiers", []):
		lines.append("[color=#8fb0ff]%s[/color]" % modifier(Modifier.from_dict(md)))
	return "\n".join(lines)


## The headline numbers of a build, for comparisons.
static func key_numbers(b: CharacterBuild) -> Dictionary:
	var best := 0.0
	for s in b.skills:
		best = maxf(best, s.tooltip_dps())
	return {
		"DPS": best,
		"Life": b.max_life(),
		"Mana": b.max_mana(),
		"Armour": b.stats.compute("armour"),
		"Fire res": b.resistance("fire"),
		"Cold res": b.resistance("cold"),
		"Lightning res": b.resistance("lightning"),
		"Move speed": b.stats.compute("move_speed"),
	}


## Green and red lines for what would change between two builds.
static func compare(before: CharacterBuild, after: CharacterBuild) -> String:
	var a := key_numbers(before)
	var b := key_numbers(after)
	var lines: Array[String] = []
	for k in a:
		var diff: float = b[k] - a[k]
		if absf(diff) < 0.05:
			continue
		var pct := ""
		if k in ["DPS", "Life", "Mana", "Armour"] and a[k] > 0.0:
			pct = " (%+d%%)" % roundi(diff / a[k] * 100.0)
		var color := "#7ee07a" if diff > 0 else "#ff6655"
		var fmt := "%+.1f" if k == "Move speed" else "%+d"
		lines.append("[color=%s]%s %s%s[/color]" % [color, fmt % (diff if k == "Move speed" else roundi(diff)), k, pct])
	for stat in MECHANIC_NAMES:
		var diff := after.stats.compute(stat) - before.stats.compute(stat)
		if absf(diff) < 0.05:
			continue
		lines.append("[color=%s]%s%s %s[/color]" % ["#7ee07a" if diff > 0 else "#ff6655", "+" if diff > 0 else "", _num(diff), MECHANIC_NAMES[stat]])
	if lines.is_empty():
		return "[color=#9a8c78]No change to your main numbers[/color]"
	return "\n".join(lines)
