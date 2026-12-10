class_name TreeWindow
extends GameWindow
## The passive tree. Left-click a glowing node next to your path to take it,
## right-click an allocated node at the edge of your path to refund it.
## Drag to move around, mouse wheel to zoom.

var canvas := TreeCanvas.new()
var points_label := Label.new()
var totals := RichTextLabel.new()
var search_box := LineEdit.new()


func setup(p_profile: Profile, p_tip: HoverTip, title: String, right_margin: int) -> void:
	super.setup(p_profile, p_tip, title, right_margin)
	var head := HBoxContainer.new()
	body.add_child(head)
	points_label.add_theme_font_size_override("font_size", 18)
	points_label.add_theme_font_override("font", UiTheme.font("title"))
	points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(points_label)
	search_box.placeholder_text = "Search (e.g. leech, fire, block)"
	search_box.custom_minimum_size.x = 230
	search_box.text_changed.connect(func(t):
		canvas.search = t
		canvas.queue_redraw())
	head.add_child(search_box)
	var hint := Label.new()
	hint.text = "Left: take  Right: refund  Drag: move  Wheel: zoom"
	hint.add_theme_color_override("font_color", Color("9a8c78"))
	head.add_child(hint)
	var reset := Button.new()
	reset.text = "Refund all"
	reset.pressed.connect(func():
		profile.reset_passives()
		changed())
	head.add_child(reset)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	canvas.window = self
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	split.add_child(canvas)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", UiTheme.inset())
	well.custom_minimum_size.x = 260
	split.add_child(well)
	var side := ScrollContainer.new()
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	well.add_child(side)
	totals.bbcode_enabled = true
	totals.fit_content = true
	totals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(totals)


func refresh() -> void:
	var free := profile.passive_points_free()
	points_label.text = "Passive points: %d to spend   (%d used)" % [free, profile.d["passives"].size()]
	points_label.add_theme_color_override("font_color", Color("9be07a") if free > 0 else Color("e8d9b0"))
	canvas.queue_redraw()
	totals.text = _totals_text()


## Everything the allocated passives add up to, grouped by stat.
func _totals_text() -> String:
	var sums := {}
	var order: Array = []
	var keystones: Array[String] = []
	for id in profile.d["passives"]:
		var node: Dictionary = data.passives[id]
		if node["type"] == "keystone":
			keystones.append(node["name"])
			continue
		for md in node.get("modifiers", []):
			var m := Modifier.from_dict(md)
			var key := "%s|%d|%s" % [m.stat, m.kind, ",".join(m.tags)]
			if not sums.has(key):
				sums[key] = m
				order.append(key)
			else:
				sums[key] = Modifier.create(m.stat, m.kind, sums[key].value + m.value, m.tags)
	var lines: Array[String] = ["[font_size=18][color=#d8b26a]Your tree gives[/color][/font_size]"]
	if order.is_empty() and keystones.is_empty():
		lines.append("[color=#9a8c78]Nothing yet. Take glowing green nodes next to the centre.[/color]")
	for k in keystones:
		lines.append("[color=#ff8a60]◆ %s[/color]" % k)
	for key in order:
		lines.append("[color=#8fb0ff]%s[/color]" % TextFormat.modifier(sums[key]))
	return "\n".join(lines)


func node_tooltip(node_id: String) -> Array:
	var card := TextFormat.passive_card(node_id, data)
	var text := ""
	var node: Dictionary = data.passives[node_id]
	var allocated: bool = profile.d["passives"].has(node_id)
	var current := profile.build()
	if allocated:
		var without: Array = profile.d["passives"].duplicate()
		without.erase(node_id)
		text += "\n\n[color=#c8a46a]Taken. Refunding it would change:[/color]\n" + TextFormat.compare(current, profile.build_with({"passives": without}))
		if not profile.can_refund(node_id):
			text += "\n[color=#9a8c78]Other nodes depend on this one.[/color]"
	elif node["type"] != "start":
		var with: Array = profile.d["passives"].duplicate()
		with.append(node_id)
		text += "\n\n[color=#c8a46a]Taking it would change:[/color]\n" + TextFormat.compare(current, profile.build_with({"passives": with}))
		if not profile.can_allocate(node_id):
			text += "\n[color=#9a8c78]%s[/color]" % ("No points left. Level up to earn more." if profile.passive_points_free() <= 0 else "Not connected to your path yet.")
	card["body"] += text
	return [card]
