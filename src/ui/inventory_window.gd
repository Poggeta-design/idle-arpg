class_name InventoryWindow
extends GameWindow
## Equipped gear on the left, found items on the right. Hover an item to see
## what it would change; left-click to equip, right-click to discard.

const SLOTS := ["weapon", "helmet", "body", "gloves", "boots", "amulet"]


func refresh() -> void:
	clear_body()
	var current := profile.build()
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	body.add_child(columns)

	# Left: equipped items and character numbers.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)
	left.add_child(heading("Equipped"))
	for slot in SLOTS:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = TextFormat.SLOT_NAMES[slot]
		name_label.custom_minimum_size.x = 100
		name_label.add_theme_color_override("font_color", Color("9a8c78"))
		row.add_child(name_label)
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if profile.d["equipped"].has(slot):
			var item: Dictionary = profile.d["equipped"][slot]
			b.text = item["name"]
			b.icon = Art.item(slot)
			b.add_theme_color_override("font_color", Color(TextFormat.RARITY_COLORS[item["rarity"]]))
			hover(b, func(): return TextFormat.item(item, data) + "\n\n[color=#9a8c78]Click to take off[/color]")
			b.pressed.connect(func():
				profile.unequip(slot)
				changed())
		else:
			b.text = "(empty)"
			b.disabled = true
		row.add_child(b)
		left.add_child(row)
	left.add_child(HSeparator.new())
	left.add_child(heading("Character"))
	var nums := TextFormat.key_numbers(current)
	var lines: Array[String] = []
	lines.append("Level %d %s" % [profile.level(), data.classes[profile.d["class"]]["name"]])
	lines.append("Best skill DPS: [b]%.1f[/b]" % nums["DPS"])
	lines.append("Life %d   Mana %d   Armour %d" % [nums["Life"], nums["Mana"], nums["Armour"]])
	lines.append("Resists: [color=#ff7a2a]%d%%[/color] / [color=#7fd6ff]%d%%[/color] / [color=#fff27a]%d%%[/color]  (max 75%%)" % [nums["Fire res"], nums["Cold res"], nums["Lightning res"]])
	lines.append("Life regen %.1f/s   Mana regen %.1f/s" % [current.stats.compute("life_regen"), current.stats.compute("mana_regen")])
	for stat in TextFormat.MECHANIC_NAMES:
		var v := current.stats.compute(stat)
		if absf(v) >= 0.05:
			lines.append("[color=#c8b8a0]%s%s[/color]" % [TextFormat._num(v), TextFormat.MECHANIC_NAMES[stat]])
	left.add_child(rich("\n".join(lines)))

	# Right: inventory grid.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var head := HBoxContainer.new()
	right.add_child(head)
	var inv_title := heading("Inventory  %d / %d" % [profile.inventory().size(), int(data.loot.get("inventory_size", 60))])
	inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(inv_title)
	# Which items are upgrades right now, and the best one per slot.
	var judged := {}
	var best_per_slot := {}
	for item in profile.inventory():
		var ev := profile.evaluate_item(item, current)
		judged[int(item["uid"])] = ev
		if ev["upgrade"] and (not best_per_slot.has(item["slot"]) or ev["score"] > judged[int(best_per_slot[item["slot"]]["uid"])]["score"]):
			best_per_slot[item["slot"]] = item
	var equip_best := Button.new()
	equip_best.text = "Equip all upgrades (%d)" % best_per_slot.size()
	equip_best.disabled = best_per_slot.is_empty()
	equip_best.pressed.connect(func():
		for slot in best_per_slot:
			profile.equip(int(best_per_slot[slot]["uid"]))
		changed())
	head.add_child(equip_best)
	var junk := Button.new()
	junk.text = "Discard non-upgrades"
	junk.tooltip_text = "Throws away every item that wouldn't improve your character right now."
	junk.pressed.connect(func():
		profile.d["inventory"] = profile.inventory().filter(func(it): return judged[int(it["uid"])]["upgrade"])
		profile.save()
		changed())
	head.add_child(junk)
	var hint := Label.new()
	hint.text = "Hover to compare. Left-click to equip. Right-click to discard."
	hint.add_theme_color_override("font_color", Color("9a8c78"))
	right.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	if profile.inventory().is_empty():
		var empty := Label.new()
		empty.text = "Nothing yet. Monsters drop gear as your character fights."
		grid.add_child(empty)
	var items := profile.inventory().duplicate()
	items.sort_custom(func(a, b):
		var ua: bool = judged[int(a["uid"])]["upgrade"]
		var ub: bool = judged[int(b["uid"])]["upgrade"]
		if ua != ub:
			return ua
		if a["slot"] != b["slot"]:
			return SLOTS.find(a["slot"]) < SLOTS.find(b["slot"])
		return judged[int(a["uid"])]["score"] > judged[int(b["uid"])]["score"])
	for item in items:
		var b := Button.new()
		b.custom_minimum_size = Vector2(190, 0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		var ev: Dictionary = judged[int(item["uid"])]
		b.text = ("▲ " if ev["upgrade"] else "") + item["name"] + ("  (new)" if item.get("new", false) else "")
		b.icon = Art.item(item["slot"])
		b.tooltip_text = ""
		if ev["upgrade"]:
			var up := StyleBoxFlat.new()
			up.bg_color = Color("1e2a18")
			up.border_color = Color("7ee07a")
			up.set_border_width_all(1)
			up.set_content_margin_all(4)
			b.add_theme_stylebox_override("normal", up)
		b.add_theme_color_override("font_color", Color(TextFormat.RARITY_COLORS[item["rarity"]]))
		var uid := int(item["uid"])
		hover(b, func(): return _compare_text(item, current))
		b.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed:
				if ev.button_index == MOUSE_BUTTON_LEFT:
					profile.equip(uid)
					changed()
				elif ev.button_index == MOUSE_BUTTON_RIGHT:
					profile.discard(uid)
					changed())
		grid.add_child(b)


func _compare_text(item: Dictionary, current: CharacterBuild) -> String:
	var items: Dictionary = profile.d["equipped"].duplicate()
	items[item["slot"]] = item
	var after := profile.build_with({"items": items.values()})
	var text := TextFormat.item(item, data)
	text += "\n\n[color=#c8a46a]If you equip this:[/color]\n" + TextFormat.compare(current, after)
	if profile.d["equipped"].has(item["slot"]):
		text += "\n\n[color=#9a8c78]Replaces:[/color] " + TextFormat.item_name(profile.d["equipped"][item["slot"]])
	return text
