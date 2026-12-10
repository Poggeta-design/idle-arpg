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
			return 22.0 * zoom
		"notable":
			return 16.0 * zoom
		"start":
			return 20.0 * zoom
	return 8.0 * zoom


var stars: Array = []
var clock := 0.0
## Recently taken or refunded nodes, for a ripple effect: id -> seconds.
var ripples := {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 160:
		stars.append({"p": Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40)), "s": rng.randf_range(0.5, 1.8), "ph": rng.randf() * TAU, "depth": rng.randf_range(0.2, 0.6)})


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	clock += delta
	for id in ripples.keys():
		ripples[id] += delta
		if ripples[id] > 0.8:
			ripples.erase(id)
	queue_redraw()


func ripple(id: String) -> void:
	ripples[id] = 0.0


func _icon_for(id: String, node: Dictionary) -> Texture2D:
	var t := Art.tex("res://assets/art/icons/%s.png" % id)
	if t != null:
		return t
	if node["type"] == "start":
		return Art.tex("res://assets/art/icons/start.png")
	return Art.tex("res://assets/art/icons/%s.png" % theme_name(node))


func _draw() -> void:
	if window == null or window.profile == null:
		return
	var data := window.data
	var prof := window.profile
	var taken: Array = prof.d["passives"]
	var start := prof.start_node()
	var glow := Art.glow()
	# Night sky: deep colour, nebula clouds by region, and drifting stars.
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0908"))
	for neb in [[Vector2(0, -9), Color(0.5, 0.25, 0.1)], [Vector2(-9, 5), Color(0.45, 0.12, 0.12)], [Vector2(9, 5), Color(0.15, 0.2, 0.45)], [Vector2(0, 9), Color(0.35, 0.3, 0.1)]]:
		var c := _tree_to_screen([neb[0].x, neb[0].y])
		var r := 900.0 * zoom
		draw_texture_rect(glow, Rect2(c - Vector2(r, r) / 2.0, Vector2(r, r)), false, Color(neb[1], 0.10))
	for st in stars:
		var p: Vector2 = size / 2.0 + pan * st["depth"] + st["p"] * UNIT * zoom * 0.9
		if Rect2(Vector2.ZERO, size).has_point(p):
			var tw := 0.22 + 0.18 * sin(clock * 1.3 + st["ph"])
			draw_circle(p, st["s"], Color(0.85, 0.82, 0.95, tw))

	# Links: faint threads, golden glowing paths once taken, green where you can go next.
	for id in data.passives:
		var a := _tree_to_screen(data.passives[id]["position"])
		for link in data.passives[id]["links"]:
			if String(link) < String(id):
				continue
			var b := _tree_to_screen(data.passives[link]["position"])
			var a_on: bool = taken.has(id) or id == start
			var b_on: bool = taken.has(link) or link == start
			if a_on and b_on:
				draw_line(a, b, Color(1.0, 0.7, 0.25, 0.18), 12.0 * zoom)
				draw_line(a, b, Color(1.0, 0.78, 0.35, 0.45), 6.0 * zoom)
				draw_line(a, b, Color("ffe6a8"), 2.5 * zoom)
				# A spark travels along each lit path.
				var k := fposmod(clock * 0.45 + float(hash(id + link) % 100) / 100.0, 1.0)
				draw_circle(a.lerp(b, k), 2.5 * zoom + 1.0, Color(1, 0.95, 0.8, 0.9))
			elif a_on or b_on:
				var pulse := 0.35 + 0.25 * sin(clock * 3.0)
				draw_line(a, b, Color(0.5, 0.9, 0.45, pulse), 3.0 * zoom)
			else:
				draw_line(a, b, Color(0.55, 0.5, 0.6, 0.22), 2.0 * zoom)

	# Nodes.
	for id in data.passives:
		var node: Dictionary = data.passives[id]
		var p := _tree_to_screen(node["position"])
		var r := _node_radius(node["type"])
		var is_taken: bool = taken.has(id) or id == start
		var can_take := prof.can_allocate(id)
		var tcol := theme_color(node)
		var kind: String = node["type"]
		if is_taken:
			var gs := r * 5.0
			draw_texture_rect(glow, Rect2(p - Vector2(gs, gs) / 2.0, Vector2(gs, gs)), false, Color(1.0, 0.75, 0.3, 0.5))
		elif can_take:
			var gs := r * (4.0 + 0.6 * sin(clock * 3.0))
			draw_texture_rect(glow, Rect2(p - Vector2(gs, gs) / 2.0, Vector2(gs, gs)), false, Color(0.4, 1.0, 0.4, 0.35))
		var ring := Color(0.42, 0.38, 0.45)
		if is_taken:
			ring = Color("ffd98a")
		elif can_take:
			ring = Color("9be07a")
		else:
			ring = ring.lerp(tcol, 0.35)
		if kind == "keystone":
			ring = ring.lerp(Color("ff7050"), 0.35)
		if id == hovered:
			ring = Color.WHITE
		if search.length() >= 2 and matches(id):
			draw_arc(p, r + 10.0 * zoom, 0, TAU, 28, Color("5fd0ff"), 3.0)
		if kind == "small":
			draw_circle(p, r + 2.5 * zoom, Color.BLACK)
			draw_circle(p, r + 1.5 * zoom, ring)
			draw_circle(p, r, tcol if is_taken else tcol.darkened(0.7))
			if is_taken:
				draw_circle(p, r * 0.45, Color(1, 1, 1, 0.8))
		else:
			var icon := _icon_for(id, node)
			# Ornate frame: a dark disc, the icon, then a ring (and a diamond for keystones).
			draw_circle(p, r + 4.0 * zoom, Color.BLACK)
			if icon != null:
				var col := Color.WHITE if is_taken else (Color(0.8, 0.8, 0.8) if can_take else Color(0.38, 0.36, 0.4))
				draw_texture_rect(icon, Rect2(p - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), false, col)
			draw_arc(p, r, 0, TAU, 36, ring, 3.0 * zoom + 1.0)
			if kind == "keystone":
				var d := r + 7.0 * zoom
				var pts := PackedVector2Array([p + Vector2(0, -d), p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0), p + Vector2(0, -d)])
				draw_polyline(pts, ring, 2.0 * zoom + 1.0)
			elif kind == "start":
				draw_arc(p, r + 6.0 * zoom, 0, TAU, 36, Color(ring, 0.5), 1.5)
		if ripples.has(id):
			var k: float = ripples[id] / 0.8
			draw_arc(p, r + 40.0 * zoom * k, 0, TAU, 32, Color(1.0, 0.85, 0.5, 1.0 - k), 3.0)

	# Names for notables and keystones.
	var font := UiTheme.font("title")
	for id in data.passives:
		var node: Dictionary = data.passives[id]
		if node["type"] == "keystone" or (node["type"] == "notable" and zoom >= 0.5):
			var fs := maxi(10, int((14 if node["type"] == "keystone" else 12) * maxf(zoom, 0.8)))
			var w := font.get_string_size(node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := _tree_to_screen(node["position"]) + Vector2(-w / 2.0, _node_radius(node["type"]) + fs + 6 * zoom)
			var col := Color("ffe6a8") if taken.has(id) else (Color("ff9070") if node["type"] == "keystone" else Color("a89c88"))
			draw_string_outline(font, p, node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color.BLACK)
			draw_string(font, p, node["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A short theme name for a node (picks its icon), from its first modifier.
static func theme_name(node: Dictionary) -> String:
	var mods: Array = node.get("modifiers", [])
	if mods.is_empty():
		return "physical"
	var md: Dictionary = mods[0]
	var stat := String(md["stat"])
	var tags: Array = md.get("tags", [])
	if tags.has("Fire") or stat in ["added_fire", "ignite_chance", "burn_damage", "corpse_explode"]:
		return "fire"
	if tags.has("Cold") or stat == "chill_chance":
		return "cold"
	if tags.has("Lightning") or stat == "shock_chance":
		return "lightning"
	if stat in ["life_leech"]:
		return "leech"
	if stat in ["life", "life_on_kill", "life_regen"]:
		return "life"
	if stat in ["mana", "mana_regen", "mana_on_kill"]:
		return "mana"
	if stat in ["armour", "block_chance", "damage_reduction", "fire_res", "cold_res", "lightning_res"]:
		return "defense"
	if stat.begins_with("crit") or stat in ["cull", "damage_vs_unique"]:
		return "crit"
	if stat in ["speed", "speed_on_kill", "move_speed"] or tags.has("Spell"):
		return "speed"
	if stat == "area" or tags.has("Area"):
		return "area"
	return "physical"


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
				window.tip.show_cards(window.node_tooltip(id))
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
						ripple(id)
						Sfx.play("passive")
						window.changed()
						window.tip.show_cards(window.node_tooltip(id))
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var id := _node_at(event.position)
			if id != "" and window.profile.refund(id):
				ripple(id)
				Sfx.play("refund")
				window.changed()
				window.tip.show_cards(window.node_tooltip(id))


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
