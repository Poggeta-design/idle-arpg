class_name BattleWorld
extends Node2D
## Draws the simulation: ground, monsters, the character, skill effects and
## damage numbers. Everything is simple shapes for now; real art replaces the
## draw calls later without touching the simulation.

const PX := 32.0  # pixels per simulation unit

const TYPE_COLORS := {
	"physical": Color("e6dcc8"),
	"fire": Color("ff7a2a"),
	"cold": Color("7fd6ff"),
	"lightning": Color("fff27a"),
	"chaos": Color("b45cff"),
}
const MONSTER_COLORS := {
	"grave_rat": Color("6b5a4a"),
	"ghoul": Color("6f7f5a"),
	"bone_archer": Color("bdb39a"),
	"ash_cultist": Color("8a3b2a"),
	"drowned_one": Color("3f6a74"),
	"gravekeeper": Color("5d5348"),
	"hollow_bishop": Color("7a2d3a"),
}
const RARITY_OUTLINE := {
	"normal": Color(0, 0, 0, 0.8),
	"magic": Color("6a8cff"),
	"rare": Color("e8c547"),
	"boss": Color("e0402f"),
}
const RARITY_RADIUS := {"normal": 0.35, "magic": 0.42, "rare": 0.52, "boss": 0.95}

var sim: CombatSim
var prev := {}
var alpha := 1.0
var effects: Array = []
var floaters: Array = []
var corpses: Array = []
var drops: Array = []
var decor: Array = []
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font


func setup(p_sim: CombatSim) -> void:
	sim = p_sim
	prev.clear()
	effects.clear()
	floaters.clear()
	corpses.clear()
	drops.clear()
	snapshot()
	_make_decor()
	queue_redraw()


## Remembers where everything was before the next tick, for smooth movement.
func snapshot() -> void:
	prev[sim.player] = sim.player.pos
	for e in sim.enemies:
		prev[e] = e.pos


func screen_pos(f: Fighter) -> Vector2:
	var from: Vector2 = prev.get(f, f.pos)
	return from.lerp(f.pos, alpha) * PX


func zone_length() -> float:
	var spacing := float(sim.zone.get("pack_spacing", 14))
	return spacing * (int(sim.zone["packs"]) + 2) + 8.0


func _make_decor() -> void:
	decor.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value * 7919
	var length := zone_length()
	for i in int(length * 1.6):
		var kind := rng.randi() % 5
		var y := rng.randf_range(-16.0, 16.0)
		if absf(y) < 7.5 and kind != 4:
			y = signf(y + 0.01) * rng.randf_range(7.5, 16.0)
		decor.append({"kind": kind, "pos": Vector2(rng.randf_range(-12.0, length + 12.0), y) * PX, "size": rng.randf_range(0.7, 1.3), "rot": rng.randf_range(-0.3, 0.3)})


# --- Events from the simulation -------------------------------------------

func on_events(events: Array) -> void:
	for ev in events:
		match ev["type"]:
			"skill":
				_skill_effect(ev)
			"kill":
				corpses.append({"pos": ev["pos"] * PX, "rarity": ev["rarity"], "color": MONSTER_COLORS.get(ev["fighter"].monster_id, Color.GRAY), "radius": RARITY_RADIUS[ev["rarity"]] * PX, "t": 0.0})
				effects.append({"kind": "burst", "pos": ev["pos"] * PX, "color": Color("8a1c1c"), "t": 0.0, "dur": 0.45, "radius": RARITY_RADIUS[ev["rarity"]] * PX * 2.2})
				if ev["rarity"] in ["rare", "boss"]:
					effects.append({"kind": "pillar", "pos": ev["pos"] * PX, "color": RARITY_OUTLINE[ev["rarity"]], "t": 0.0, "dur": 2.5})
			"monster_hit":
				var c: Color = TYPE_COLORS.get(ev["damage_type"], Color.WHITE)
				if ev["ranged"]:
					effects.append({"kind": "shot", "from": ev["from"] * PX, "to": ev["to"] * PX, "color": c, "t": 0.0, "dur": 0.25})
				else:
					effects.append({"kind": "claw", "pos": ev["to"] * PX, "dir": (ev["to"] - ev["from"]).normalized(), "color": Color("c23b2b"), "t": 0.0, "dur": 0.2})
				_floater(ev["to"] * PX + Vector2(0, -24), "-%d" % roundi(ev["amount"]), Color("ff5544"), false)
			"loot":
				drops.append({"pos": ev["pos"] * PX, "rarity": ev["rarity"], "name": ev["name"], "t": 0.0})
			"flask":
				effects.append({"kind": "ring", "pos": sim.player.pos * PX, "color": Color("d04050"), "t": 0.0, "dur": 0.6, "radius": 40.0})


func _skill_effect(ev: Dictionary) -> void:
	var c: Color = TYPE_COLORS.get(ev["damage_type"], Color.WHITE)
	var from: Vector2 = ev["from"] * PX
	var radius: float = ev["radius"] * PX
	match String(ev["delivery"]):
		"nova":
			effects.append({"kind": "nova", "pos": from, "color": c, "t": 0.0, "dur": 0.35, "radius": radius})
		"melee":
			for p in ev["primaries"]:
				var to: Vector2 = p * PX
				effects.append({"kind": "slash", "pos": to, "dir": (to - from).normalized(), "color": c, "t": 0.0, "dur": 0.22, "radius": maxf(radius, 0.9 * PX)})
		"projectile":
			for p in ev["primaries"]:
				effects.append({"kind": "bolt", "from": from, "to": p * PX, "color": c, "t": 0.0, "dur": 0.3, "radius": radius, "jagged": ev["damage_type"] == "lightning"})
	for h in ev["hits"]:
		_floater(h["pos"] * PX + Vector2(randf_range(-10, 10), -20), str(roundi(h["amount"])), Color("ffd84a") if ev["crit"] else c.lerp(Color.WHITE, 0.4), ev["crit"])


func _floater(pos: Vector2, text: String, color: Color, big: bool) -> void:
	floaters.append({"pos": pos, "text": text, "color": color, "big": big, "t": 0.0, "dur": 0.9 if big else 0.7})


## Ages effects. `delta` is in game seconds, so effects speed up with the game.
func advance(delta: float) -> void:
	for list in [effects, floaters]:
		for e in list:
			e["t"] += delta
		var i: int = list.size() - 1
		while i >= 0:
			if list[i]["t"] >= list[i]["dur"]:
				list.remove_at(i)
			i -= 1
	for c in corpses:
		c["t"] += delta
	for dr in drops:
		dr["t"] += delta
	drops = drops.filter(func(dr): return dr["t"] < 6.0)
	sim.player.hit_flash = maxf(0.0, sim.player.hit_flash - delta)
	for e in sim.enemies:
		e.hit_flash = maxf(0.0, e.hit_flash - delta)
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if sim == null:
		return
	var length := zone_length() * PX
	# The road through the zone.
	draw_rect(Rect2(Vector2(-12 * PX, -7.5 * PX), Vector2(length + 24 * PX, 15 * PX)), Color("2a221c"))
	draw_rect(Rect2(Vector2(-12 * PX, -3.0 * PX), Vector2(length + 24 * PX, 6 * PX)), Color("332920"))
	for d in decor:
		_draw_decor(d)
	for c in corpses:
		_draw_corpse(c)
	for dr in drops:
		_draw_drop(dr)
	for e in sim.enemies:
		if e.is_alive():
			_draw_monster(e)
	_draw_player()
	for fx in effects:
		_draw_effect(fx)
	for f in floaters:
		var k: float = f["t"] / f["dur"]
		var size := 22 if f["big"] else 15
		var col: Color = f["color"]
		col.a = 1.0 - k * k
		var p: Vector2 = f["pos"] + Vector2(0, -36.0 * k)
		var text: String = f["text"] + ("!" if f["big"] else "")
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, 4, Color(0, 0, 0, col.a))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, col)


func _draw_decor(d: Dictionary) -> void:
	var p: Vector2 = d["pos"]
	var s: float = d["size"]
	match d["kind"]:
		0:  # gravestone
			draw_rect(Rect2(p + Vector2(-8, -14) * s, Vector2(16, 18) * s), Color("4a4440"))
			draw_circle(p + Vector2(0, -14) * s, 8 * s, Color("4a4440"))
			draw_line(p + Vector2(-4, -12) * s, p + Vector2(4, -12) * s, Color("2e2a27"), 2)
		1:  # dead tree
			var top := p + Vector2(10 * d["rot"] * 3, -60) * s
			draw_line(p, top, Color("2b2018"), 6 * s)
			draw_line(top.lerp(p, 0.4), top.lerp(p, 0.4) + Vector2(-20, -18) * s, Color("2b2018"), 3 * s)
			draw_line(top.lerp(p, 0.25), top.lerp(p, 0.25) + Vector2(18, -14) * s, Color("2b2018"), 3 * s)
		2:  # bones
			draw_line(p + Vector2(-10, 0) * s, p + Vector2(10, 4) * s, Color("8a8270"), 3)
			draw_line(p + Vector2(-6, 6) * s, p + Vector2(6, -4) * s, Color("8a8270"), 3)
		3:  # dark puddle
			draw_circle(p, 22 * s, Color("1d1916"))
		4:  # pebbles on the road
			draw_circle(p, 3 * s, Color("3d332a"))


func _draw_corpse(c: Dictionary) -> void:
	var fade := clampf(1.0 - (c["t"] - 4.0) / 6.0, 0.25, 1.0)
	var col: Color = c["color"].darkened(0.55)
	col.a = fade
	draw_circle(c["pos"] + Vector2(3, 4), c["radius"] * 0.9, Color(0.35, 0.05, 0.05, 0.5 * fade))
	draw_circle(c["pos"], c["radius"] * 0.75, col)


func _draw_drop(dr: Dictionary) -> void:
	var col := Color(TextFormat.RARITY_COLORS.get(dr["rarity"], "#ffffff"))
	var fade := clampf((6.0 - dr["t"]) / 1.5, 0.0, 1.0)
	var p: Vector2 = dr["pos"]
	if dr["rarity"] in ["rare", "gem"]:
		draw_rect(Rect2(p + Vector2(-3, -70), Vector2(6, 70)), Color(col, 0.35 * fade))
	draw_rect(Rect2(p + Vector2(-5, -5), Vector2(10, 10)), Color(col, fade))
	var label: String = dr["name"]
	draw_string_outline(font, p + Vector2(0, -12), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, 4, Color(0, 0, 0, fade))
	draw_string(font, p + Vector2(0, -12), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(col, fade))


func _draw_monster(e: Fighter) -> void:
	var p := screen_pos(e)
	var r: float = RARITY_RADIUS[e.rarity] * PX
	var body: Color = MONSTER_COLORS.get(e.monster_id, Color.GRAY)
	if e.hit_flash > 0.0:
		body = body.lerp(Color.WHITE, 0.6)
	draw_circle(p + Vector2(0, r * 0.35), r, Color(0, 0, 0, 0.35))
	draw_circle(p, r + 2.5, RARITY_OUTLINE[e.rarity])
	draw_circle(p, r, body)
	# Eyes, facing the character.
	var face := (sim.player.pos * PX - p).normalized()
	var side := Vector2(-face.y, face.x)
	var eye := Color("ff3a2a") if e.rarity != "normal" else Color("e8d48a")
	draw_circle(p + face * r * 0.45 + side * r * 0.3, maxf(2.0, r * 0.13), eye)
	draw_circle(p + face * r * 0.45 - side * r * 0.3, maxf(2.0, r * 0.13), eye)
	if e.monster_id == "bone_archer":
		draw_arc(p + face * r * 0.9, r * 0.7, face.angle() - 1.1, face.angle() + 1.1, 10, Color("a89a7a"), 2)
	# Health bar once damaged, always for rares and bosses.
	if e.life < e.max_life or e.rarity in ["rare", "boss"]:
		var w := maxf(28.0, r * 2.2)
		var top := p + Vector2(-w / 2, -r - 12)
		draw_rect(Rect2(top, Vector2(w, 5)), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(top, Vector2(w * clampf(e.life / e.max_life, 0, 1), 5)), Color("c0302a"))
	if e.rarity in ["rare", "boss"]:
		var label := e.name if e.rare_mod == "" else "%s (%s)" % [e.name, sim.data.rarities["rare_mods"][e.rare_mod]["name"]]
		draw_string_outline(font, p + Vector2(0, -r - 18), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 14, 4, Color.BLACK)
		draw_string(font, p + Vector2(0, -r - 18), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 14, RARITY_OUTLINE[e.rarity])


func _draw_player() -> void:
	var pl := sim.player
	var p := screen_pos(pl)
	var r := 0.48 * PX
	var body := Color("cdbb92")
	if pl.hit_flash > 0.0:
		body = body.lerp(Color("ff4030"), 0.5)
	if not pl.is_alive():
		body = Color("4a3a30")
	draw_circle(p + Vector2(0, r * 0.35), r * 1.1, Color(0, 0, 0, 0.4))
	draw_circle(p, r + 3, Color("1a1410"))
	draw_circle(p, r, body)
	# Hood and a weapon pointing at the nearest monster.
	var face := Vector2.RIGHT
	var nearest: Fighter = null
	var best := INF
	for e in sim.enemies:
		if e.is_alive() and pl.distance_to(e) < best:
			best = pl.distance_to(e)
			nearest = e
	if nearest != null:
		face = (screen_pos(nearest) - p).normalized()
	draw_circle(p - face * r * 0.15, r * 0.7, Color("3a2e26"))
	draw_line(p + face * r * 0.6, p + face * r * 1.6, Color("d8d8d0"), 4)
	draw_circle(p + face * r * 0.35, 3.5, Color("ffdd88"))
	# Life and mana bars under the character.
	var w := 44.0
	var bar := p + Vector2(-w / 2, r + 8)
	draw_rect(Rect2(bar, Vector2(w, 5)), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(bar, Vector2(w * clampf(pl.life / pl.max_life, 0, 1), 5)), Color("d03838"))
	draw_rect(Rect2(bar + Vector2(0, 6), Vector2(w, 4)), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(bar + Vector2(0, 6), Vector2(w * clampf(pl.mana / maxf(1.0, pl.max_mana), 0, 1), 4)), Color("3a6ad8"))


func _draw_effect(fx: Dictionary) -> void:
	var k: float = fx["t"] / fx["dur"]
	var col: Color = fx["color"]
	match fx["kind"]:
		"slash":
			var a: float = fx["dir"].angle()
			col.a = 1.0 - k
			var r: float = fx["radius"]
			draw_arc(fx["pos"] - fx["dir"] * r * 0.4, r, a - 1.2 + k * 0.6, a + 1.2 + k * 0.6, 16, col, 5.0 * (1.0 - k) + 1.0)
			if r > PX:
				var fill := col
				fill.a = 0.18 * (1.0 - k)
				draw_circle(fx["pos"], r, fill)
		"bolt":
			var travel := clampf(k / 0.45, 0.0, 1.0)
			var head: Vector2 = fx["from"].lerp(fx["to"], travel)
			if travel < 1.0:
				var tail: Vector2 = fx["from"].lerp(fx["to"], maxf(0.0, travel - 0.2))
				if fx["jagged"]:
					_jagged(tail, head, col, 3.0)
				else:
					draw_line(tail, head, Color(col, 0.35), 3)
					draw_circle(head, 12, Color(col, 0.25))
					draw_circle(head, 7, col)
					draw_circle(head, 3, Color.WHITE)
			else:
				var bk := (k - 0.45) / 0.55
				var r: float = maxf(fx["radius"], 14.0)
				var fill := col
				fill.a = 0.5 * (1.0 - bk)
				draw_circle(fx["to"], r * (0.6 + 0.4 * bk), fill)
				draw_arc(fx["to"], r * (0.6 + 0.4 * bk), 0, TAU, 24, Color(col, 1.0 - bk), 2)
		"nova":
			var r: float = fx["radius"] * (0.3 + 0.7 * k)
			draw_circle(fx["pos"], r, Color(col, 0.25 * (1.0 - k)))
			draw_arc(fx["pos"], r, 0, TAU, 40, Color(col, 1.0 - k), 4)
		"burst":
			draw_circle(fx["pos"], fx["radius"] * (0.4 + 0.6 * k), Color(col, 0.6 * (1.0 - k)))
		"pillar":
			var h := 120.0
			draw_rect(Rect2(fx["pos"] + Vector2(-5, -h), Vector2(10, h)), Color(col, 0.6 * (1.0 - k)))
		"shot":
			var head: Vector2 = fx["from"].lerp(fx["to"], k)
			draw_line(fx["from"].lerp(fx["to"], maxf(0.0, k - 0.3)), head, Color(col, 0.9), 3)
		"claw":
			col.a = 1.0 - k
			var side := Vector2(-fx["dir"].y, fx["dir"].x)
			for i in 3:
				var o: Vector2 = side * (i - 1) * 6.0
				draw_line(fx["pos"] + o - fx["dir"] * 10, fx["pos"] + o + fx["dir"] * 10, col, 2)
		"ring":
			draw_arc(fx["pos"], fx["radius"] * (0.5 + k), 0, TAU, 32, Color(col, 1.0 - k), 4)


func _jagged(a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var points := PackedVector2Array([a])
	var n := 6
	var side := (b - a).normalized().orthogonal()
	for i in range(1, n):
		points.append(a.lerp(b, float(i) / n) + side * randf_range(-8, 8))
	points.append(b)
	draw_polyline(points, Color(col, 0.4), width + 4)
	draw_polyline(points, col, width)
