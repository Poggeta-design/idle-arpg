class_name SkillsWindow
extends GameWindow
## Pick up to three active skills, link support gems to them, and set the
## behavior rules the character follows while it fights.

const CONDITIONS := [
	["always", "Always"],
	["life_below", "If life below"],
	["enemies_within", "If enemies nearby"],
	["target_rarity", "If target is rare/boss"],
]
const PRIORITIES := [["nearest", "Nearest enemy"], ["lowest_life", "Lowest life enemy"], ["highest_rarity", "Rarest enemy (bosses first)"]]


func refresh() -> void:
	clear_body()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)
	var current := profile.build()

	col.add_child(heading("Active skills  (up to %d)" % Profile.MAX_ACTIVE_SKILLS))
	var unlocked := profile.unlocked_skills()
	var locked: Array[String] = []
	for id in data.skills:
		if not unlocked.has(id):
			locked.append("%s (level %d)" % [data.skills[id]["name"], int(data.skills[id].get("unlock_level", 1))])
	if not locked.is_empty():
		var l := Label.new()
		l.text = "Unlocks later: " + ", ".join(locked)
		l.add_theme_color_override("font_color", Color("9a8c78"))
		col.add_child(l)

	var skills: Array = profile.d["skills"]
	for slot in Profile.MAX_ACTIVE_SKILLS:
		col.add_child(_skill_row(slot, skills, unlocked, current))

	col.add_child(HSeparator.new())
	var owned: Array = profile.d["owned_supports"]
	var gem_text := "None yet. Rare monsters and bosses drop them." if owned.is_empty() else ", ".join(owned.map(func(s): return data.supports[s]["name"]))
	col.add_child(rich("[color=#c8a46a]Support gems you own:[/color] " + gem_text))

	col.add_child(HSeparator.new())
	col.add_child(heading("Behavior rules  (%d of %d slots)" % [profile.d["rules"].size(), profile.max_rules()]))
	var hint := Label.new()
	hint.text = "Every moment, your character uses the first skill rule that fits. Flask rules are checked on their own."
	hint.add_theme_color_override("font_color", Color("9a8c78"))
	col.add_child(hint)
	var rules: Array = profile.d["rules"]
	for i in rules.size():
		col.add_child(_rule_row(i, rules))
	var add := Button.new()
	add.text = "+ Add rule"
	add.disabled = rules.size() >= profile.max_rules()
	add.pressed.connect(func():
		var r: Array = profile.d["rules"].duplicate(true)
		r.insert(0, {"if": "enemies_within", "count": 3, "radius": 3, "do": "skill", "skill": skills[0]["id"]})
		profile.set_rules(r)
		changed())
	col.add_child(add)
	if rules.size() >= profile.max_rules():
		var more := Label.new()
		more.text = "More rule slots unlock every 8 levels."
		more.add_theme_color_override("font_color", Color("9a8c78"))
		col.add_child(more)

	col.add_child(HSeparator.new())
	var prow := HBoxContainer.new()
	var plabel := Label.new()
	plabel.text = "Target choice"
	plabel.custom_minimum_size.x = 120
	prow.add_child(plabel)
	var pick := OptionButton.new()
	for i in PRIORITIES.size():
		pick.add_item(PRIORITIES[i][1])
		if PRIORITIES[i][0] == profile.d["target_priority"]:
			pick.select(i)
	pick.item_selected.connect(func(i):
		profile.d["target_priority"] = PRIORITIES[i][0]
		profile.save()
		changed())
	prow.add_child(pick)
	col.add_child(prow)


func _skill_row(slot: int, skills: Array, unlocked: Array, current: CharacterBuild) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.inset())
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if slot < skills.size():
		icon.texture = Art.skill(skills[slot]["id"])
	else:
		icon.modulate = Color(0.3, 0.3, 0.3)
	outer.add_child(icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(lines)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	lines.add_child(row)
	var sup_row := HBoxContainer.new()
	sup_row.add_theme_constant_override("separation", 8)
	var has_skill := slot < skills.size()
	var pick := OptionButton.new()
	pick.custom_minimum_size.x = 150
	var options: Array = []
	if slot > 0:
		pick.add_item("(empty)")
		options.append("")
	for id in unlocked:
		var used_elsewhere := false
		for j in skills.size():
			if j != slot and skills[j]["id"] == id:
				used_elsewhere = true
		if used_elsewhere:
			continue
		pick.add_item(data.skills[id]["name"])
		options.append(id)
		if has_skill and skills[slot]["id"] == id:
			pick.select(options.size() - 1)
	if not has_skill:
		pick.select(0)
	pick.item_selected.connect(func(i):
		var list: Array = profile.d["skills"].duplicate(true)
		var chosen: String = options[i]
		if chosen == "":
			if slot < list.size():
				list.remove_at(slot)
		elif slot < list.size():
			list[slot] = {"id": chosen, "supports": []}
		else:
			list.append({"id": chosen, "supports": []})
		profile.set_skills(list)
		changed())
	row.add_child(pick)
	if not has_skill:
		return panel

	var entry: Dictionary = skills[slot]
	var def: Dictionary = data.skills[entry["id"]]
	lines.add_child(sup_row)
	var sup_label := Label.new()
	sup_label.text = "Supports:"
	sup_label.custom_minimum_size.x = 80
	sup_label.add_theme_color_override("font_color", Color("9a8c78"))
	sup_row.add_child(sup_label)
	for k in int(def.get("support_slots", 0)):
		var sp := OptionButton.new()
		sp.custom_minimum_size.x = 140
		sp.add_item("(no support)")
		var sup_options: Array = [""]
		for sup_id in profile.d["owned_supports"]:
			var req: Array = data.supports[sup_id].get("requires", [])
			var fits := req.is_empty() or req.any(func(t): return def.get("tags", []).has(t))
			var used: bool = entry["supports"].has(sup_id) and (k >= entry["supports"].size() or entry["supports"][k] != sup_id)
			if not fits or used:
				continue
			sp.add_item(data.supports[sup_id]["name"])
			sup_options.append(sup_id)
			if k < entry["supports"].size() and entry["supports"][k] == sup_id:
				sp.select(sup_options.size() - 1)
		sp.disabled = sup_options.size() == 1
		sp.item_selected.connect(func(i):
			var list: Array = profile.d["skills"].duplicate(true)
			var sups: Array = list[slot]["supports"]
			while sups.size() <= k:
				sups.append("")
			sups[k] = sup_options[i]
			list[slot]["supports"] = sups.filter(func(s): return s != "")
			profile.set_skills(list)
			changed())
		if k < entry["supports"].size():
			var sid: String = entry["supports"][k]
			hover(sp, func(): return [TextFormat.support_card(sid, data)])
		sup_row.add_child(sp)
	var s := current.get_skill(entry["id"])
	if s != null:
		var info := Label.new()
		info.text = "%.1f DPS   %.2f uses/s   cost %.1f %s" % [s.tooltip_dps(), s.uses_per_second(), s.mana_cost(), "life" if current.stats.has_flag("flag_blood_magic") else "mana"]
		info.add_theme_color_override("font_color", Color("efe6d4"))
		row.add_child(info)
	return panel


func _rule_row(i: int, rules: Array) -> Control:
	var rule: Dictionary = rules[i]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var num := Label.new()
	num.text = "%d." % (i + 1)
	num.custom_minimum_size.x = 24
	row.add_child(num)

	var cond := OptionButton.new()
	for c in CONDITIONS.size():
		cond.add_item(CONDITIONS[c][1])
		if CONDITIONS[c][0] == rule.get("if", "always"):
			cond.select(c)
	cond.item_selected.connect(func(c): _edit_rule(i, _set_condition.bind(CONDITIONS[c][0])))
	row.add_child(cond)

	match String(rule.get("if", "always")):
		"life_below":
			row.add_child(_spin(i, "value", 5, 95, 5, int(rule.get("value", 40)), "%"))
		"enemies_within":
			row.add_child(_spin(i, "count", 1, 10, 1, int(rule.get("count", 3)), ""))
			var more := Label.new()
			more.text = "or more"
			row.add_child(more)

	var arrow := Label.new()
	arrow.text = "then"
	arrow.add_theme_color_override("font_color", Color("9a8c78"))
	row.add_child(arrow)

	var action := OptionButton.new()
	var actions: Array = [["flask", "", "Drink life flask"]]
	for s in profile.d["skills"]:
		actions.append(["skill", s["id"], "Use " + data.skills[s["id"]]["name"]])
	for a in actions.size():
		action.add_item(actions[a][2])
		if actions[a][0] == rule.get("do", "") and (actions[a][0] == "flask" or actions[a][1] == rule.get("skill", "")):
			action.select(a)
	action.item_selected.connect(func(a): _edit_rule(i, _set_action.bind(actions[a][0], actions[a][1])))
	row.add_child(action)

	for spec in [["Up", -1], ["Down", 1]]:
		var b := Button.new()
		b.text = spec[0]
		var target: int = i + spec[1]
		b.disabled = target < 0 or target >= rules.size()
		b.pressed.connect(func():
			var r: Array = profile.d["rules"].duplicate(true)
			var tmp = r[i]
			r[i] = r[target]
			r[target] = tmp
			profile.set_rules(r)
			changed())
		row.add_child(b)
	var del := Button.new()
	del.text = "Remove"
	del.disabled = rules.size() <= 1
	del.pressed.connect(func():
		var r: Array = profile.d["rules"].duplicate(true)
		r.remove_at(i)
		profile.set_rules(r)
		changed())
	row.add_child(del)
	return row


func _spin(i: int, key: String, lo: int, hi: int, step: int, value: int, suffix: String) -> SpinBox:
	var sb := SpinBox.new()
	sb.custom_minimum_size.x = 80
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.value = value
	sb.suffix = suffix
	sb.value_changed.connect(func(v):
		var r: Array = profile.d["rules"].duplicate(true)
		r[i][key] = int(v)
		profile.set_rules(r)
		build_changed.emit())
	return sb


func _set_condition(r: Dictionary, cond: String) -> void:
	r["if"] = cond
	if cond == "life_below":
		r["value"] = 40
	elif cond == "enemies_within":
		r["count"] = 3
		r["radius"] = 3
	elif cond == "target_rarity":
		r["value"] = ["rare", "boss"]


func _set_action(r: Dictionary, kind: String, skill_id: String) -> void:
	r["do"] = kind
	if kind == "skill":
		r["skill"] = skill_id
	else:
		r.erase("skill")


func _edit_rule(i: int, edit: Callable) -> void:
	var r: Array = profile.d["rules"].duplicate(true)
	edit.call(r[i])
	profile.set_rules(r)
	changed()
