class_name TreeWindow
extends GameWindow
## The passive tree. Left-click a glowing node next to your path to take it,
## right-click an allocated node at the edge of your path to refund it.
## Drag to move around, mouse wheel to zoom.

var canvas := TreeCanvas.new()
var points_label := Label.new()


func setup(p_profile: Profile, p_tip: HoverTip, title: String, right_margin: int) -> void:
	super.setup(p_profile, p_tip, title, right_margin)
	var head := HBoxContainer.new()
	body.add_child(head)
	points_label.add_theme_font_size_override("font_size", 18)
	points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(points_label)
	var hint := Label.new()
	hint.text = "Left-click: take   Right-click: refund   Drag: move   Wheel: zoom"
	hint.add_theme_color_override("font_color", Color("9a8c78"))
	head.add_child(hint)
	var reset := Button.new()
	reset.text = "Refund all"
	reset.pressed.connect(func():
		profile.reset_passives()
		changed())
	head.add_child(reset)
	canvas.window = self
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	body.add_child(canvas)


func refresh() -> void:
	var free := profile.passive_points_free()
	points_label.text = "Passive points: %d to spend   (%d used)" % [free, profile.d["passives"].size()]
	points_label.add_theme_color_override("font_color", Color("9be07a") if free > 0 else Color("e8d9b0"))
	canvas.queue_redraw()


func node_tooltip(node_id: String) -> String:
	var text := TextFormat.passive(node_id, data)
	var node: Dictionary = data.passives[node_id]
	if node.has("description"):
		text += "\n[i]%s[/i]" % node["description"]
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
	return text
