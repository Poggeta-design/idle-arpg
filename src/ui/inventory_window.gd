class_name InventoryWindow
extends GameWindow
## The character sheet: an equipment doll around the hero, stats grouped into
## Offense, Defense and Utility, and the inventory as a grid of item tiles.
## Hover an item to compare it with what you wear; left-click to equip,
## right-click to discard. Click a worn item to take it off.

const SLOTS := ["weapon", "helmet", "body", "gloves", "boots", "amulet"]
const DOLL_SIZE := Vector2(320, 316)
## Where each slot sits on the doll (top-left of a 64 px tile).
const DOLL_POS := {
	"helmet": Vector2(128, 0),
	"amulet": Vector2(236, 28),
	"weapon": Vector2(20, 96),
	"body": Vector2(236, 120),
	"gloves": Vector2(20, 190),
	"boots": Vector2(128, 250),
}

## The last shown headline numbers, so changes can count up.
static var _last_numbers := {}


func refresh() -> void:
	clear_body()
	var current := profile.build()
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 22)
	body.add_child(columns)

	# Left: the doll and the character sheet.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = DOLL_SIZE.x
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)
	left.add_child(_doll(current))
	var sheet_scroll := ScrollContainer.new()
	sheet_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sheet_scroll)
	var sheet := VBoxContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_scroll.add_child(sheet)
	_sheet(sheet, current)

	# Right: inventory grid.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	var head := HBoxContainer.new()
	right.add_child(head)
	var inv_title := heading("Inventory  %d / %d" % [profile.inventory().size(), int(data.loot.get("inventory_size", 60))])
	inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(inv_title)

	var judged := {}
	var best_per_slot := {}
	for item in profile.inventory():
		var ev := profile.evaluate_item(item, current)
		judged[int(item["uid"])] = ev
		if ev["upgrade"] and (not best_per_slot.has(item["slot"]) or ev["score"] > judged[int(best_per_slot[item["slot"]]["uid"])]["score"]):
			best_per_slot[item["slot"]] = item
	var equip_best := Button.new()
	equip_best.text = "Equip upgrades (%d)" % best_per_slot.size()
	equip_best.disabled = best_per_slot.is_empty()
	equip_best.pressed.connect(func():
		for slot in best_per_slot:
			profile.equip(int(best_per_slot[slot]["uid"]))
		Sfx.play("equip")
		changed())
	head.add_child(equip_best)
	var junk := Button.new()
	junk.text = "Discard the rest"
	junk.tooltip_text = "Throws away every item that wouldn't improve your character right now."
	junk.pressed.connect(func():
		profile.d["inventory"] = profile.inventory().filter(func(it): return judged[int(it["uid"])]["upgrade"])
		profile.save()
		Sfx.play("discard")
		changed())
	head.add_child(junk)
	var hint := Label.new()
	hint.text = "Hover to compare  ·  Left-click: equip  ·  Right-click: discard  ·  ▲ upgrade  ·  ● new"
	hint.add_theme_color_override("font_color", UiTheme.MUTED)
	hint.add_theme_font_size_override("font_size", 14)
	right.add_child(hint)

	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", UiTheme.inset())
	well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(well)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	well.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	if profile.inventory().is_empty():
		var empty := Label.new()
		empty.text = "Nothing yet. Monsters drop gear as your character fights."
		empty.add_theme_color_override("font_color", UiTheme.MUTED)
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
		var tile := ItemTile.new(60)
		tile.set_item(item, item["slot"])
		tile.upgrade = judged[int(item["uid"])]["upgrade"]
		tile.is_new = item.get("new", false)
		var uid := int(item["uid"])
		hover(tile, func(): return _compare_cards(item, current))
		tile.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed:
				if ev.button_index == MOUSE_BUTTON_LEFT:
					profile.equip(uid)
					Sfx.play("equip")
					changed()
				elif ev.button_index == MOUSE_BUTTON_RIGHT:
					profile.discard(uid)
					Sfx.play("discard")
					changed())
		grid.add_child(tile)


func _doll(current: CharacterBuild) -> Control:
	var doll := Control.new()
	doll.custom_minimum_size = DOLL_SIZE
	doll.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	doll.draw.connect(func():
		var c := DOLL_SIZE / 2.0 + Vector2(0, 6)
		doll.draw_texture_rect(Art.glow(), Rect2(c - Vector2(150, 150), Vector2(300, 300)), false, Color(0.55, 0.38, 0.2, 0.55))
		# A faint summoning circle under the hero.
		doll.draw_set_transform(c + Vector2(0, 64), 0.0, Vector2(1.0, 0.35))
		doll.draw_arc(Vector2.ZERO, 70, 0, TAU, 48, Color(UiTheme.GOLD_DIM, 0.6), 2.0)
		doll.draw_arc(Vector2.ZERO, 58, 0, TAU, 48, Color(UiTheme.GOLD_DIM, 0.3), 1.0)
		doll.draw_set_transform_matrix(Transform2D.IDENTITY)
		var hero := Art.hero()
		if hero != null:
			doll.draw_texture_rect(hero, Rect2(c - Vector2(80, 92), Vector2(160, 160)), false))
	for slot in SLOTS:
		var tile := ItemTile.new(64)
		tile.position = DOLL_POS[slot]
		tile.empty_label = TextFormat.SLOT_NAMES[slot]
		var item: Dictionary = profile.d["equipped"].get(slot, {})
		tile.set_item(item, slot)
		if item.is_empty():
			hover(tile, func(): return [{"title": TextFormat.SLOT_NAMES[slot], "kind": "normal", "color": UiTheme.MUTED, "body": "[color=#9a8c78]Empty. Monsters drop gear for this slot.[/color]"}])
		else:
			hover(tile, func():
				var card := TextFormat.item_card(item, data, "Equipped")
				card["body"] += "\n\n[color=#6a5e50]Click to take it off[/color]"
				return [card])
			tile.pressed.connect(func():
				profile.unequip(slot)
				Sfx.play("discard")
				changed())
		doll.add_child(tile)
	return doll


## Offense, Defense and Utility, with headline numbers counting up after a change.
func _sheet(col: VBoxContainer, current: CharacterBuild) -> void:
	var nums := TextFormat.key_numbers(current)
	var s := current.stats
	var name := Label.new()
	name.text = "Level %d %s" % [profile.level(), data.classes[profile.d["class"]]["name"]]
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.add_theme_font_override("font", UiTheme.font("title"))
	name.add_theme_font_size_override("font_size", 17)
	col.add_child(name)

	var big := HBoxContainer.new()
	big.alignment = BoxContainer.ALIGNMENT_CENTER
	big.add_theme_constant_override("separation", 26)
	col.add_child(big)
	for key in ["DPS", "Life", "Mana"]:
		big.add_child(_big_number(key, nums[key]))

	col.add_child(UiTheme.divider("Offense"))
	var off: Array = []
	for sk in current.skills:
		off.append([sk.display_name() + " DPS", "%.1f" % sk.tooltip_dps()])
	off.append(["Critical chance (best skill)", "%.1f%%" % _best(current, func(sk): return sk.crit_chance())])
	off.append(["Critical multiplier", "%d%%" % roundi(s.compute("crit_multiplier"))])
	for stat in ["ignite_chance", "shock_chance", "chill_chance", "damage_vs_unique", "cull", "burn_damage"]:
		_mech(off, s, stat)
	col.add_child(_grid(off))

	col.add_child(UiTheme.divider("Defense"))
	var def: Array = [
		["Life", "%d" % roundi(nums["Life"])],
		["Armour", "%d" % roundi(nums["Armour"])],
		["Fire / Cold / Lightning", "[color=#ff8a4a]%d%%[/color] / [color=#8fdcff]%d%%[/color] / [color=#fff27a]%d%%[/color]" % [nums["Fire res"], nums["Cold res"], nums["Lightning res"]]],
		["Life regeneration", "%.1f /s" % s.compute("life_regen")],
	]
	for stat in ["block_chance", "damage_reduction", "life_leech", "life_on_kill"]:
		_mech(def, s, stat)
	col.add_child(_grid(def))

	col.add_child(UiTheme.divider("Utility"))
	var util: Array = [
		["Mana", "%d" % roundi(nums["Mana"])],
		["Mana regeneration", "%.1f /s" % s.compute("mana_regen")],
		["Movement speed", "%.1f" % nums["Move speed"]],
	]
	for stat in ["mana_on_kill", "speed_on_kill", "corpse_explode"]:
		_mech(util, s, stat)
	col.add_child(_grid(util))


func _best(b: CharacterBuild, f: Callable) -> float:
	var best := 0.0
	for sk in b.skills:
		best = maxf(best, f.call(sk))
	return best


func _mech(rows: Array, s: StatBlock, stat: String) -> void:
	var v := s.compute(stat)
	if absf(v) < 0.05:
		return
	var name: String = TextFormat.MECHANIC_NAMES[stat].strip_edges().trim_prefix("% ")
	rows.append([name.capitalize() if name == name.to_lower() else name, TextFormat._num(v) + ("%" if TextFormat.MECHANIC_NAMES[stat].begins_with("%") else "")])


func _grid(rows: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 1)
	for r in rows:
		var k := Label.new()
		k.text = r[0]
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.add_theme_color_override("font_color", UiTheme.MUTED)
		k.add_theme_font_size_override("font_size", 15)
		g.add_child(k)
		var v := RichTextLabel.new()
		v.bbcode_enabled = true
		v.fit_content = true
		v.scroll_active = false
		v.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_theme_font_size_override("normal_font_size", 15)
		v.text = "[right]%s[/right]" % r[1]
		v.custom_minimum_size.x = 110
		g.add_child(v)
	return g


## A big headline number that counts from its last value and flashes green
## or red when it changed.
func _big_number(key: String, value: float) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -4)
	var num := Label.new()
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_font_override("font", UiTheme.font("title"))
	num.add_theme_font_size_override("font_size", 24)
	num.add_theme_constant_override("outline_size", 5)
	num.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(num)
	var cap := Label.new()
	cap.text = key
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_color_override("font_color", UiTheme.MUTED)
	cap.add_theme_font_size_override("font_size", 13)
	box.add_child(cap)
	var from: float = _last_numbers.get(key, value)
	_last_numbers[key] = value
	var fmt := "%.1f" if key == "DPS" else "%d"
	num.text = fmt % (value if key == "DPS" else roundi(value))
	var base_col := UiTheme.TEXT
	num.add_theme_color_override("font_color", base_col)
	if absf(value - from) > 0.05:
		var flash := UiTheme.GOOD if value > from else UiTheme.BAD
		var tw := num.create_tween()
		tw.tween_method(func(v: float): num.text = fmt % (v if key == "DPS" else roundi(v)), from, value, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		num.add_theme_color_override("font_color", flash)
		var tw2 := num.create_tween()
		tw2.tween_interval(0.9)
		tw2.tween_callback(func(): num.add_theme_color_override("font_color", base_col))
	return box


func _compare_cards(item: Dictionary, current: CharacterBuild) -> Array:
	var items: Dictionary = profile.d["equipped"].duplicate()
	items[item["slot"]] = item
	var after := profile.build_with({"items": items.values()})
	var card := TextFormat.item_card(item, data, "Hovered" + ("  ·  NEW" if item.get("new", false) else ""))
	card["body"] += "\n\n[color=#c8a46a]If you equip this:[/color]\n" + TextFormat.compare(current, after)
	card["body"] += "\n[color=#6a5e50]Left-click: equip  ·  Right-click: discard[/color]"
	if profile.d["equipped"].has(item["slot"]):
		return [TextFormat.item_card(profile.d["equipped"][item["slot"]], data, "Equipped"), card]
	return [card]
