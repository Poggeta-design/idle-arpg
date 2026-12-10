class_name TreeCanvas
extends Control
## Draws and handles input for the passive tree inside TreeWindow.

const UNIT := 46.0

var window: TreeWindow
var pan := Vector2.ZERO
var zoom := 0.75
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
		if node["type"] == "keystone":
			ring = ring.lerp(Color("e06040"), 0.5)
		if id == hovered:
			ring = Color.WHITE
		if node["type"] == "keystone" or node["type"] == "start":
			var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			var outline := PackedVector2Array([p + Vector2(0, -r - 3), p + Vector2(r + 3, 0), p + Vector2(0, r + 3), p + Vector2(-r - 3, 0)])
			draw_colored_polygon(outline, ring)
			draw_colored_polygon(pts, fill)
		else:
			draw_circle(p, r + 3.0 * zoom, ring)
			draw_circle(p, r, fill)
	# Labels for notables and keystones when zoomed in enough.
	if zoom >= 0.7:
		var font := ThemeDB.fallback_font
		for id in data.passives:
			var node: Dictionary = data.passives[id]
			if node["type"] in ["notable", "keystone"]:
				var p := _tree_to_screen(node["position"]) + Vector2(0, _node_radius(node["type"]) + 16 * zoom)
				draw_string_outline(font, p, node["name"], HORIZONTAL_ALIGNMENT_CENTER, -1, int(13 * zoom), 4, Color.BLACK)
				draw_string(font, p, node["name"], HORIZONTAL_ALIGNMENT_CENTER, -1, int(13 * zoom), Color("e8d9b0") if taken.has(id) else Color("9a8c78"))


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
	zoom = clampf(zoom * factor, 0.5, 2.2)
	var k := zoom / old
	pan = (pan + size / 2.0 - at) * k - size / 2.0 + at
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hovered = ""
		if window != null:
			window.tip.hide()
		queue_redraw()
