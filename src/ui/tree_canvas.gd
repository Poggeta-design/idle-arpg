class_name TreeCanvas
extends Control
## Draws and handles input for the passive tree inside TreeWindow.

const UNIT := 46.0

var window: TreeWindow
var pan := Vector2.ZERO
var zoom := 0.55
## Text to highlight matching nodes (from the search box).
var search := ""
var hovered := ""
var dragging := false
var drag_moved := 0.0


func _tree_to_screen(p: Array) -> Vector2:
	return size / 2.0 + pan + Vector2(float(p[0]), float(p[1])) * UNIT * zoom


func _node_radius(kind: String) -> float:
	match kind:
		"keystone":
			return 17.0 * zoom
		"notable":
			return 13.0 * zoom
		"start":
			return 16.0 * zoom
	return 8.0 * zoom


func _draw() -> void:
	if window == null or window.profile == null:
		return
	var data := window.data
	var prof := window.profile
	var taken: Array = prof.d["passives"]
	var start := prof.start_node()
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d0a08"))
	# Links first.
	for id in data.passives:
		var a := _tree_to_screen(data.passives[id]["position"])
		for link in data.passives[id]["links"]:
			if String(link) < String(id):
				continue
			var b := _tree_to_screen(data.passives[link]["position"])
			var on: bool = (taken.has(id) or id == start) and (taken.has(link) or link == start)
			draw_line(a, b, Color("d8a84a") if on else Color("3a3029"), (4.0 if on else 2.5) * zoom)
	# Then nodes.
	for id in data.passives:
		var node: Dictionary = data.passives[id]
		var p := _tree_to_screen(node["position"])
		var r := _node_radius(node["type"])
		var is_taken: bool = taken.has(id) or id == start
		var can_take := prof.can_allocate(id)
		var fill := Color("1c1612")
		var ring := Color("5a4a3a")
		if is_taken:
			fill = Color("c8913a") if node["type"] == "small" else Color("e8b84a")
			ring = Color("ffe0a0")
		elif can_take:
			ring = Color("9be07a")
			fill = Color("2a3a22")
		var theme := theme_color(node)
		if not is_taken and not can_take:
			ring = ring.lerp(theme, 0.55)
		elif is_taken:
			fill = fill.lerp(theme, 0.35)
		if node["type"] == "keystone":
			ring = ring.lerp(Color("e06040"), 0.4)
		if id == hovered:
			ring = Color.WHITE
		if search.length() >= 2 and matches(id):
			draw_arc(p, r + 9.0 * zoom, 0, TAU, 24, Color("5fd0ff"), 3.0)
		if node["type"] == "keystone" or node["type"] == "start":
			var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			var outline := PackedVector2Array([p + Vector2(0, -r - 3), p + Vector2(r + 3, 0), p + Vector2(0, r + 3), p + Vector2(-r - 3, 0)])
			draw_colored_polygon(outline, ring)
			draw_colored_polygon(pts, fill)
		else:
			draw_circle(p, r + 3.0 * zoom, ring)
			draw_circle(p, r, fill)
	# Labels for notables and keystones when zoomed in enough.
	var font := ThemeDB.fallback_font
	for id in data.passives:
		var node: Dictionary = data.passives[id]
		if node["type"] == "keystone" or (node["type"] == "notable" and zoom >= 0.5):
			var fs := maxi(10, int((15 if node["type"] == "keystone" else 13) * maxf(zoom, 0.75)))
			var w := font.get_string_size(node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := _tree_to_screen(node["position"]) + Vector2(-w / 2.0, _node_radius(node["type"]) + fs + 2)
			var col := Color("e8d9b0") if taken.has(id) else (Color("e07a5a") if node["type"] == "keystone" else Color("9a8c78"))
			draw_string_outline(font, p, node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
			draw_string(font, p, node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A colour hint for what a node is about, from its first modifier.
static func theme_color(node: Dictionary) -> Color:
	var mods: Array = node.get("modifiers", [])
	if mods.is_empty():
		return Color("9a8c78")
	var md: Dictionary = mods[0]
	var stat := String(md["stat"])
	var tags: Array = md.get("tags", [])
	if tags.has("Fire") or stat in ["added_fire", "ignite_chance", "burn_damage", "corpse_explode"]:
		return Color("ff7a2a")
	if tags.has("Cold") or stat == "chill_chance":
		return Color("7fd6ff")
	if tags.has("Lightning") or stat == "shock_chance":
		return Color("fff27a")
	if stat in ["life", "life_leech", "life_on_kill", "life_regen"]:
		return Color("d04040")
	if stat in ["mana", "mana_regen", "mana_on_kill"]:
		return Color("4a7ad8")
	if stat in ["armour", "block_chance", "damage_reduction", "fire_res", "cold_res", "lightning_res"]:
		return Color("b8b0a0")
	if stat.begins_with("crit") or stat in ["cull", "damage_vs_unique"]:
		return Color("c070ff")
	if stat in ["speed", "speed_on_kill", "move_speed"]:
		return Color("7ee07a")
	return Color("d8a84a")


func matches(id: String) -> bool:
	var needle := search.to_lower()
	var node: Dictionary = window.data.passives[id]
	if String(node["name"]).to_lower().contains(needle):
		return true
	for md in node.get("modifiers", []):
		if TextFormat.modifier(Modifier.from_dict(md)).to_lower().contains(needle):
			return true
	return false


func _node_at(pos: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id in window.data.passives:
		var node: Dictionary = window.data.passives[id]
		var d := pos.distance_to(_tree_to_screen(node["position"]))
		if d <= _node_radius(node["type"]) + 6.0 and d < best_d:
			best_d = d
			best = id
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if dragging:
			pan += event.relative
			drag_moved += event.relative.length()
			queue_redraw()
		var id := _node_at(event.position)
		if id != hovered:
			hovered = id
			if id == "":
				window.tip.hide()
			else:
				window.tip.show_text(window.node_tooltip(id))
			queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 1.0 / 1.1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				dragging = true
				drag_moved = 0.0
			else:
				dragging = false
				if drag_moved < 6.0:
					var id := _node_at(event.position)
					if id != "" and window.profile.allocate(id):
						window.changed()
						window.tip.show_text(window.node_tooltip(id))
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var id := _node_at(event.position)
			if id != "" and window.profile.refund(id):
				window.changed()
				window.tip.show_text(window.node_tooltip(id))


func _zoom_at(at: Vector2, factor: float) -> void:
	var old := zoom
	zoom = clampf(zoom * factor, 0.3, 2.2)
	var k := zoom / old
	pan = (pan + size / 2.0 - at) * k - size / 2.0 + at
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hovered = ""
		if window != null:
			window.tip.hide()
		queue_redraw()
