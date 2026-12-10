class_name BattleWorld
extends Node2D
## Draws the simulation with pixel-art sprites: a dark tiled zone lit by
## torches, the character and monsters with simple animation, skill effects,
## particles, loot on the ground and floating numbers. The simulation itself
## never touches any of this.
##
## Drawing happens on child layers, bottom to top:
##   ground   floor tiles and decals (drawn once per run)
##   lights   additive glows: torches, the character's light, fire, loot beams
##   things   corpses, props, loot, monsters and the character, sorted by depth
##   fx       skill effects and particles
##   glow     additive effects on top (bolts, novas, sparks)
##   text     names, loot labels and damage numbers

const PX := 32.0  # pixels per simulation unit

const TYPE_COLORS := {
	"physical": Color("e6dcc8"),
	"fire": Color("ff7a2a"),
	"cold": Color("7fd6ff"),
	"lightning": Color("fff27a"),
	"chaos": Color("b45cff"),
}
const RARITY_OUTLINE := {
	"normal": Color(0, 0, 0, 0.0),
	"magic": Color("6a8cff"),
	"rare": Color("e8c547"),
	"boss": Color("e0402f"),
}
## How much of the floor tiles' pattern shows through (1 = full detail).
const FLOOR_DETAIL := 0.42
const RARITY_SCALE := {"normal": 1.0, "magic": 1.12, "rare": 1.32, "boss": 2.0}
const RARITY_RADIUS := {"normal": 0.35, "magic": 0.42, "rare": 0.52, "boss": 0.95}
const DROP_LIFE := 12.0
## Some zones have their own decor props.
const ZONE_PROPS := {
	"ashen_road": ["column_0", "column_1", "statue_wraith"],
	"rat_warrens": ["column_2", "column_1"],
	"drowned_chapel": ["tree_0", "tree_1", "column_0"],
	"gallows_hill": ["statue_evil", "column_1", "tree_2"],
	"bone_orchard": ["tree_2", "tree_1", "sarcophagus"],
	"cinder_crypt": ["sarcophagus", "statue_evil", "column_2"],
	"weeping_marsh": ["tree_0", "tree_1", "tree_2"],
	"cathedral_of_ash": ["column_0", "column_1", "statue_wraith", "sarcophagus"],
	"the_ossuary": ["sarcophagus", "statue_evil", "column_2"],
}

var sim: CombatSim
var prev := {}
var alpha := 1.0
var clock := 0.0
var effects: Array = []
var floaters: Array = []
var corpses: Array = []
var drops: Array = []
var particles: Array = []
var props: Array = []
var torches: Array = []
var decals: Array = []
## Per-fighter animation state: lunge timer and direction, facing.
var anim := {}
## Screen shake in pixels; the battle screen reads it for the camera.
var shake := 0.0
## Optional: returns {"upgrade": bool, "text": String} for a dropped item.
var judge_item: Callable
var font: Font

var ground := Node2D.new()
var lights := Node2D.new()
var things := Node2D.new()
var fx := Node2D.new()
var glow_layer := Node2D.new()
var text_layer := Node2D.new()


func _ready() -> void:
	font = UiTheme.font("bold")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	lights.material = add
	glow_layer.material = add
	for layer in [ground, lights, things, fx, glow_layer, text_layer]:
		add_child(layer)
	text_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ground.draw.connect(_draw_ground)
	lights.draw.connect(_draw_lights)
	things.draw.connect(_draw_things)
	fx.draw.connect(_draw_fx)
	glow_layer.draw.connect(_draw_glow)
	text_layer.draw.connect(_draw_text)


func setup(p_sim: CombatSim) -> void:
	sim = p_sim
	prev.clear()
	effects.clear()
	floaters.clear()
	corpses.clear()
	drops.clear()
	particles.clear()
	anim.clear()
	shake = 0.0
	snapshot()
	_make_scenery()
	ground.queue_redraw()
	_redraw()


func _redraw() -> void:
	for layer in [lights, things, fx, glow_layer, text_layer]:
		layer.queue_redraw()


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


func _make_scenery() -> void:
	props.clear()
	torches.clear()
	decals.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value * 7919
	var length := zone_length()
	var names: Array = ZONE_PROPS.get(sim.zone_id, ZONE_PROPS["ashen_road"])
	for i in int(length * 0.35):
		var y := rng.randf_range(7.0, 15.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		props.append({"tex": Art.decor(names[rng.randi() % names.size()]), "pos": Vector2(rng.randf_range(-10.0, length + 10.0), y) * PX, "flip": rng.randf() < 0.5})
	var x := -6.0
	while x < length + 10.0:
		for side in [-1.0, 1.0]:
			torches.append({"pos": Vector2(x + rng.randf_range(-1.5, 1.5), side * rng.randf_range(5.5, 6.5)) * PX, "phase": rng.randf() * TAU})
		x += rng.randf_range(8.0, 12.0)
	for i in int(length * 0.5):
		var kind := "blood_%d" % (rng.randi() % 5)
		decals.append({"tex": Art.decor(kind), "pos": Vector2(rng.randf_range(-10.0, length + 10.0), rng.randf_range(-9.0, 9.0)) * PX, "alpha": rng.randf_range(0.25, 0.6)})


# --- Events from the simulation -------------------------------------------

func on_events(events: Array) -> void:
	for ev in events:
		match ev["type"]:
			"skill":
				_skill_effect(ev)
			"kill":
				var f: Fighter = ev["fighter"]
				var p: Vector2 = ev["pos"] * PX
				corpses.append({"fighter": f, "pos": p, "t": 0.0, "flip": _anim(f)["flip"]})
				_blood(p, 10 if f.rarity == "normal" else 22)
				if ev["rarity"] in ["rare", "boss"]:
					effects.append({"kind": "pillar", "pos": p, "color": RARITY_OUTLINE[ev["rarity"]], "t": 0.0, "dur": 2.5})
					_add_shake(10.0 if ev["rarity"] == "boss" else 5.0)
					_burst(p, RARITY_OUTLINE[ev["rarity"]], 30, 160.0, true)
			"monster_hit":
				var m := _anim(ev.get("by", null))
				var c: Color = TYPE_COLORS.get(ev["damage_type"], Color.WHITE)
				if ev["ranged"]:
					effects.append({"kind": "shot", "from": ev["from"] * PX, "to": ev["to"] * PX, "color": c, "t": 0.0, "dur": 0.25})
				else:
					effects.append({"kind": "claw", "pos": ev["to"] * PX, "dir": (ev["to"] - ev["from"]).normalized(), "color": Color("c23b2b"), "t": 0.0, "dur": 0.2})
					m["lunge"] = 0.25
					m["dir"] = (ev["to"] - ev["from"]).normalized()
				_floater(ev["to"] * PX + Vector2(0, -30), "-%d" % roundi(ev["amount"]), Color("ff5544"), false)
				if ev["amount"] > sim.player.max_life * 0.12:
					_add_shake(4.0 + 10.0 * ev["amount"] / sim.player.max_life)
			"block":
				_floater(ev["to"] * PX + Vector2(0, -30), "Blocked", Color("9fc4ff"), false)
				_burst(ev["to"] * PX + (ev["from"] - ev["to"]).normalized() * 10.0, Color("cfe0ff"), 8, 90.0, true)
			"explode":
				var p: Vector2 = ev["pos"] * PX
				effects.append({"kind": "nova", "pos": p, "color": TYPE_COLORS["fire"], "t": 0.0, "dur": 0.4, "radius": ev["radius"] * PX})
				_burst(p, TYPE_COLORS["fire"], 26, 150.0, true)
				_add_shake(3.0)
				for h in ev["hits"]:
					_floater(h["pos"] * PX + Vector2(randf_range(-10, 10), -26), str(roundi(h["amount"])), TYPE_COLORS["fire"], false)
			"loot":
				var info := {}
				if ev.has("item") and judge_item.is_valid():
					info = judge_item.call(ev["item"])
				var slot: String = ev["item"]["slot"] if ev.has("item") else "gem"
				drops.append({"pos": ev["pos"] * PX, "rarity": ev["rarity"], "name": ev["name"], "t": 0.0, "slot": slot, "upgrade": info.get("upgrade", false), "note": info.get("text", "")})
				_burst(ev["pos"] * PX, Color(TextFormat.RARITY_COLORS.get(ev["rarity"], "#ffffff")), 14, 120.0, true)
			"flask":
				effects.append({"kind": "ring", "pos": sim.player.pos * PX, "color": Color("d04050"), "t": 0.0, "dur": 0.6, "radius": 40.0})
				_burst(sim.player.pos * PX, Color("ff5060"), 12, 70.0, true)


func _skill_effect(ev: Dictionary) -> void:
	var c: Color = TYPE_COLORS.get(ev["damage_type"], Color.WHITE)
	var from: Vector2 = ev["from"] * PX
	var radius: float = ev["radius"] * PX
	var me := _anim(sim.player)
	if not ev["primaries"].is_empty():
		me["dir"] = (ev["primaries"][0] * PX - from).normalized()
	me["lunge"] = 0.2
	match String(ev["delivery"]):
		"nova":
			effects.append({"kind": "nova", "pos": from, "color": c, "t": 0.0, "dur": 0.4, "radius": radius})
			_burst(from, c, 24, radius * 2.2, true)
		"melee":
			for p in ev["primaries"]:
				var to: Vector2 = p * PX
				effects.append({"kind": "slash", "pos": to, "dir": (to - from).normalized(), "color": c, "t": 0.0, "dur": 0.22, "radius": maxf(radius, 0.9 * PX)})
		"projectile":
			for p in ev["primaries"]:
				effects.append({"kind": "bolt", "from": from, "to": p * PX, "color": c, "t": 0.0, "dur": 0.3, "radius": radius, "jagged": ev["damage_type"] == "lightning", "burst": false})
	if ev["crit"]:
		_add_shake(3.0)
	for h in ev["hits"]:
		var hp: Vector2 = h["pos"] * PX
		if h.get("culled", false):
			_floater(hp + Vector2(0, -40), "CULLED", Color("ff3030"), true)
			_blood(hp, 16)
		_floater(hp + Vector2(randf_range(-10, 10), -26), str(roundi(h["amount"])), Color("ffd84a") if ev["crit"] else c.lerp(Color.WHITE, 0.4), ev["crit"])
		if ev["delivery"] == "melee":
			_blood(hp, 4)
		if h.get("ignite", false):
			_burst(hp, TYPE_COLORS["fire"], 6, 60.0, true)
		if h.get("shock", false):
			_burst(hp, TYPE_COLORS["lightning"], 6, 90.0, true)
		if h.get("chill", false):
			_burst(hp, TYPE_COLORS["cold"], 6, 50.0, true)


func _floater(pos: Vector2, text: String, color: Color, big: bool) -> void:
	floaters.append({"pos": pos, "text": text, "color": color, "big": big, "t": 0.0, "dur": 1.0 if big else 0.75})


## Shows a big golden effect on the character (level up and the like).
func celebrate(color: Color) -> void:
	var p := sim.player.pos * PX
	effects.append({"kind": "pillar", "pos": p, "color": color, "t": 0.0, "dur": 2.0})
	effects.append({"kind": "ring", "pos": p, "color": color, "t": 0.0, "dur": 0.9, "radius": 70.0})
	_burst(p, color, 40, 180.0, true)


func _add_shake(amount: float) -> void:
	shake = minf(16.0, maxf(shake, amount))


func _anim(f) -> Dictionary:
	if f == null:
		return {"lunge": 0.0, "dir": Vector2.ZERO, "flip": false}
	if not anim.has(f):
		anim[f] = {"lunge": 0.0, "dir": Vector2.RIGHT, "flip": false, "phase": randf() * TAU}
	return anim[f]


# --- Particles ----------------------------------------------------------------

func _burst(pos: Vector2, color: Color, count: int, speed: float, additive: bool) -> void:
	for i in count:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a)) * randf_range(0.3, 1.0) * speed
		particles.append({"pos": pos, "vel": v + Vector2(0, -speed * 0.3), "t": 0.0, "dur": randf_range(0.35, 0.8), "color": color, "size": randf_range(1.5, 3.5), "add": additive, "grav": 140.0})


func _blood(pos: Vector2, count: int) -> void:
	for i in count:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) * 0.6) * randf_range(30.0, 110.0)
		particles.append({"pos": pos + Vector2(0, -8), "vel": v + Vector2(0, -60), "t": 0.0, "dur": randf_range(0.4, 0.7), "color": Color("8a1010"), "size": randf_range(1.5, 3.0), "add": false, "grav": 300.0})


## Ages effects. `delta` is in game seconds, so effects speed up with the game.
func advance(delta: float) -> void:
	clock += delta
	for list in [effects, floaters, particles]:
		for e in list:
			e["t"] += delta
		var i: int = list.size() - 1
		while i >= 0:
			if list[i]["t"] >= list[i]["dur"]:
				list.remove_at(i)
			i -= 1
	for p in particles:
		p["vel"].y += p["grav"] * delta
		p["pos"] += p["vel"] * delta
	for c in corpses:
		c["t"] += delta
	for dr in drops:
		dr["t"] += delta
	drops = drops.filter(func(dr): return dr["upgrade"] or dr["t"] < DROP_LIFE)
	for a in anim.values():
		a["lunge"] = maxf(0.0, a["lunge"] - delta)
	sim.player.hit_flash = maxf(0.0, sim.player.hit_flash - delta)
	for e in sim.enemies:
		e.hit_flash = maxf(0.0, e.hit_flash - delta)
		# Ailment sparks and flames.
		if e.is_alive():
			if e.burn_timer > 0.0 and randf() < delta * 14.0:
				particles.append({"pos": e.pos * PX + Vector2(randf_range(-8, 8), randf_range(-14, 2)), "vel": Vector2(randf_range(-10, 10), -50), "t": 0.0, "dur": 0.5, "color": Color("ff8a2a"), "size": randf_range(2, 3.5), "add": true, "grav": -30.0})
			if e.shock_timer > 0.0 and randf() < delta * 6.0:
				_burst(e.pos * PX + Vector2(0, -10), TYPE_COLORS["lightning"], 3, 70.0, true)
	shake = maxf(0.0, shake - delta * 30.0)
	_redraw()


# --- Drawing ------------------------------------------------------------------

func _draw_ground() -> void:
	if sim == null:
		return
	var tiles := Art.floors(sim.zone_id)
	var length := int(zone_length())
	# Even out zones: bright dirt and dark stone end up at a similar gloom.
	var bright := _tile_brightness(tiles)
	var norm := clampf(0.09 / maxf(bright, 0.01), 0.3, 1.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.seed_value * 31
	for gx in range(-14, length + 14):
		for gy in range(-17, 17):
			var dist := absf(gy + 0.5)
			var light := lerpf(0.78, 0.22, clampf((dist - 3.0) / 13.0, 0.0, 1.0)) * norm
			if tiles.is_empty():
				ground.draw_rect(Rect2(gx * PX, gy * PX, PX, PX), Color("2a221c") * light)
				continue
			var t: Texture2D = tiles[rng.randi() % tiles.size()]
			# Lay the tile at low opacity over its own average tone, so the
			# floor reads as calm texture instead of busy pattern.
			var r := Rect2(gx * PX, gy * PX, PX, PX)
			var base := bright * light
			ground.draw_rect(r, Color(base, base * 0.93, base * 0.88))
			ground.draw_texture_rect(t, r, false, Color(light, light * 0.95, light * 0.92, FLOOR_DETAIL))
	for d in decals:
		if d["tex"] != null:
			ground.draw_texture(d["tex"], d["pos"] - Vector2(16, 16), Color(0.7, 0.7, 0.7, d["alpha"]))


static var _brightness_cache := {}


func _tile_brightness(tiles: Array[Texture2D]) -> float:
	if tiles.is_empty():
		return 0.32
	var key := tiles[0].resource_path
	if _brightness_cache.has(key):
		return _brightness_cache[key]
	var total := 0.0
	var n := 0
	for t in tiles:
		var img := t.get_image()
		if img == null:
			continue
		if img.is_compressed():
			img.decompress()
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				total += img.get_pixel(x, y).get_luminance()
				n += 1
	var b := total / maxf(1.0, n) if n > 0 else 0.32
	_brightness_cache[key] = b
	return b


func _draw_lights() -> void:
	if sim == null:
		return
	# The character carries a dim light.
	_light(screen_pos(sim.player), 360.0, Color(0.5, 0.4, 0.28))
	for t in torches:
		var flicker := 0.85 + 0.15 * sin(clock * 9.0 + t["phase"]) * sin(clock * 5.3 + t["phase"] * 2.0)
		_light(t["pos"] + Vector2(0, -10), 190.0 * flicker, Color(0.55, 0.32, 0.12) * flicker)
	for e in sim.enemies:
		if not e.is_alive():
			continue
		var p := screen_pos(e)
		if e.burn_timer > 0.0:
			_light(p, 90.0, Color(0.7, 0.3, 0.05))
		if e.rarity in ["rare", "boss"]:
			_light(p, 70.0 * RARITY_SCALE[e.rarity], RARITY_OUTLINE[e.rarity] * 0.35)
	for dr in drops:
		var col := Color(TextFormat.RARITY_COLORS.get(dr["rarity"], "#ffffff"))
		var fade := _drop_fade(dr)
		_light(dr["pos"], 70.0 if dr["upgrade"] else 45.0, col * 0.5 * fade)
	for fxd in effects:
		if fxd["kind"] == "bolt":
			var k: float = fxd["t"] / fxd["dur"]
			var travel := clampf(k / 0.45, 0.0, 1.0)
			_light(fxd["from"].lerp(fxd["to"], travel), 120.0, fxd["color"] * 0.45 * (1.0 - k * 0.5))
		elif fxd["kind"] == "nova":
			var k: float = fxd["t"] / fxd["dur"]
			_light(fxd["pos"], fxd["radius"] * 2.4, fxd["color"] * 0.4 * (1.0 - k))


func _light(pos: Vector2, size: float, col: Color) -> void:
	lights.draw_texture_rect(Art.glow(), Rect2(pos - Vector2(size, size) / 2.0, Vector2(size, size)), false, col)


func _draw_things() -> void:
	if sim == null:
		return
	var items: Array = []
	for pr in props:
		items.append({"y": pr["pos"].y, "kind": "prop", "ref": pr})
	for t in torches:
		items.append({"y": t["pos"].y, "kind": "torch", "ref": t})
	for c in corpses:
		items.append({"y": c["pos"].y - 20.0, "kind": "corpse", "ref": c})
	for dr in drops:
		items.append({"y": dr["pos"].y - 10.0, "kind": "drop", "ref": dr})
	for e in sim.enemies:
		if e.is_alive():
			items.append({"y": screen_pos(e).y, "kind": "monster", "ref": e})
	items.append({"y": screen_pos(sim.player).y, "kind": "player", "ref": sim.player})
	items.sort_custom(func(a, b): return a["y"] < b["y"])
	for it in items:
		match it["kind"]:
			"prop":
				var pr: Dictionary = it["ref"]
				if pr["tex"] != null:
					things.draw_set_transform(pr["pos"], 0.0, Vector2(-1.5 if pr["flip"] else 1.5, 1.5))
					things.draw_texture(pr["tex"], Vector2(-16, -28), Color(0.55, 0.5, 0.48))
					things.draw_set_transform_matrix(Transform2D.IDENTITY)
			"torch":
				var frame := 1 + int(clock * 8.0 + it["ref"]["phase"] * 3.0) % 4
				var tt := Art.decor("torch_%d" % frame)
				if tt != null:
					things.draw_texture(tt, it["ref"]["pos"] - Vector2(16, 28))
			"corpse":
				_draw_corpse(it["ref"])
			"drop":
				_draw_drop(it["ref"])
			"monster":
				_draw_fighter(it["ref"], Art.monster(it["ref"].monster_id), RARITY_SCALE[it["ref"].rarity])
			"player":
				_draw_fighter(sim.player, Art.hero(), 1.25)


func _draw_fighter(f: Fighter, tex: Texture2D, scale: float) -> void:
	var p := screen_pos(f)
	var a := _anim(f)
	var moving: bool = prev.get(f, f.pos).distance_to(f.pos) > 0.001
	# Face whoever we're fighting.
	var target: Vector2 = sim.player.pos if not f.is_player else _nearest_enemy_pos(f)
	if absf(target.x - f.pos.x) > 0.05:
		a["flip"] = target.x > f.pos.x
	var bob := sin(clock * 3.0 + a.get("phase", 0.0)) * 1.2
	if moving:
		bob = -absf(sin(clock * 11.0 + a.get("phase", 0.0))) * 3.0
	var lunge: float = a["lunge"]
	var lunge_off: Vector2 = a["dir"] * sin(lunge / 0.25 * PI) * 7.0 if lunge > 0.0 else Vector2.ZERO
	var base := p + lunge_off
	# Shadow and rarity ring on the ground.
	things.draw_set_transform(p + Vector2(0, 6 * scale), 0.0, Vector2(1.0, 0.45))
	things.draw_circle(Vector2.ZERO, 11.0 * scale, Color(0, 0, 0, 0.45))
	if not f.is_player and f.rarity != "normal":
		things.draw_arc(Vector2.ZERO, 15.0 * scale, 0, TAU, 32, RARITY_OUTLINE[f.rarity], 2.5)
	things.draw_set_transform_matrix(Transform2D.IDENTITY)
	var col := Color(0.92, 0.9, 0.88)
	if f.chill_timer > 0.0:
		col = Color(0.6, 0.8, 1.35)
	if f.burn_timer > 0.0:
		col = col * Color(1.25, 0.85, 0.7)
	if f.hit_flash > 0.0:
		col = Color(2.6, 2.4, 2.4)
	if f.is_player and not f.is_alive():
		col = Color(0.35, 0.3, 0.3)
	if tex != null:
		things.draw_set_transform(base + Vector2(0, bob), 0.0, Vector2(-scale if a["flip"] else scale, scale))
		things.draw_texture(tex, Vector2(-16, -26), col)
		things.draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		things.draw_circle(base, RARITY_RADIUS[f.rarity] * PX, Color.GRAY)
	# Health bars: always for the character, once damaged for monsters.
	var top := base + Vector2(0, -26 * scale - 6)
	if f.is_player:
		var w := 44.0
		var bar := base + Vector2(-w / 2, 10)
		things.draw_rect(Rect2(bar, Vector2(w, 5)), Color(0, 0, 0, 0.8))
		things.draw_rect(Rect2(bar, Vector2(w * clampf(f.life / f.max_life, 0, 1), 5)), Color("d03838"))
		things.draw_rect(Rect2(bar + Vector2(0, 6), Vector2(w, 4)), Color(0, 0, 0, 0.8))
		things.draw_rect(Rect2(bar + Vector2(0, 6), Vector2(w * clampf(f.mana / maxf(1.0, f.max_mana), 0, 1), 4)), Color("3a6ad8"))
	elif f.life < f.max_life or f.rarity in ["rare", "boss"]:
		var w := 30.0 * scale
		things.draw_rect(Rect2(top + Vector2(-w / 2, 0), Vector2(w, 4)), Color(0, 0, 0, 0.8))
		things.draw_rect(Rect2(top + Vector2(-w / 2, 0), Vector2(w * clampf(f.life / f.max_life, 0, 1), 4)), Color("c0302a"))


func _nearest_enemy_pos(f: Fighter) -> Vector2:
	var best := INF
	var out := f.pos + Vector2.RIGHT
	for e in sim.enemies:
		if e.is_alive():
			var d := f.pos.distance_squared_to(e.pos)
			if d < best:
				best = d
				out = e.pos
	return out


func _draw_corpse(c: Dictionary) -> void:
	var f: Fighter = c["fighter"]
	var fade := clampf(1.0 - (c["t"] - 5.0) / 5.0, 0.0, 1.0)
	if fade <= 0.0:
		return
	var tex := Art.monster(f.monster_id)
	var scale: float = RARITY_SCALE[f.rarity]
	var fall := clampf(c["t"] / 0.25, 0.0, 1.0)
	var blood := Art.decor("blood_3")
	if blood != null:
		things.draw_texture_rect(blood, Rect2(c["pos"] - Vector2(16, 10) * scale, Vector2(32, 24) * scale), false, Color(1, 1, 1, 0.8 * fade))
	if tex != null:
		things.draw_set_transform(c["pos"], (PI / 2.0 if c["flip"] else -PI / 2.0) * fall, Vector2(scale, scale))
		things.draw_texture(tex, Vector2(-16, -26), Color(0.4, 0.33, 0.3, fade))
		things.draw_set_transform_matrix(Transform2D.IDENTITY)


func _drop_fade(dr: Dictionary) -> float:
	if dr["upgrade"]:
		return 1.0
	return clampf((DROP_LIFE - dr["t"]) / 2.0, 0.0, 1.0)


func _draw_drop(dr: Dictionary) -> void:
	var col := Color(TextFormat.RARITY_COLORS.get(dr["rarity"], "#ffffff"))
	var fade := _drop_fade(dr)
	var p: Vector2 = dr["pos"]
	var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - dr["t"] / 0.25)
	var tex := Art.item(dr["slot"])
	if tex != null:
		things.draw_set_transform(p + Vector2(0, -4.0 - 2.0 * sin(clock * 3.0)), 0.0, Vector2(pop, pop) * 0.8)
		things.draw_texture(tex, Vector2(-16, -16), Color(1, 1, 1, fade))
		things.draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		things.draw_rect(Rect2(p + Vector2(-5, -5), Vector2(10, 10)), Color(col, fade))


func _draw_fx() -> void:
	if sim == null:
		return
	for e in effects:
		_draw_effect(e)
	for p in particles:
		if p["add"]:
			continue
		var k: float = p["t"] / p["dur"]
		fx.draw_rect(Rect2(p["pos"] - Vector2.ONE * p["size"] / 2.0, Vector2.ONE * p["size"]), Color(p["color"], 1.0 - k * k))


func _draw_glow() -> void:
	if sim == null:
		return
	for p in particles:
		if not p["add"]:
			continue
		var k: float = p["t"] / p["dur"]
		var s: float = p["size"] * (1.0 - k * 0.5)
		glow_layer.draw_rect(Rect2(p["pos"] - Vector2.ONE * s / 2.0, Vector2.ONE * s), Color(p["color"], 1.0 - k))
	# Loot beams.
	for dr in drops:
		if dr["rarity"] in ["rare", "gem"] or dr["upgrade"]:
			var col := Color(TextFormat.RARITY_COLORS.get(dr["rarity"], "#ffffff"))
			if dr["upgrade"]:
				col = Color("7ee07a")
			var h := 120.0 if dr["upgrade"] else 80.0
			var fade := _drop_fade(dr) * (0.7 + 0.3 * sin(clock * 4.0))
			glow_layer.draw_rect(Rect2(dr["pos"] + Vector2(-3, -h), Vector2(6, h)), Color(col, 0.35 * fade))
			glow_layer.draw_rect(Rect2(dr["pos"] + Vector2(-1, -h), Vector2(2, h)), Color(col, 0.6 * fade))
	for e in effects:
		var k: float = e["t"] / e["dur"]
		match e["kind"]:
			"bolt":
				var travel := clampf(k / 0.45, 0.0, 1.0)
				if travel < 1.0:
					var head: Vector2 = e["from"].lerp(e["to"], travel)
					var tail: Vector2 = e["from"].lerp(e["to"], maxf(0.0, travel - 0.25))
					if e["jagged"]:
						_jagged(glow_layer, tail, head, e["color"], 3.0)
					else:
						glow_layer.draw_line(tail, head, Color(e["color"], 0.5), 6)
						glow_layer.draw_texture_rect(Art.glow(), Rect2(head - Vector2(22, 22), Vector2(44, 44)), false, e["color"])
						glow_layer.draw_circle(head, 4, Color.WHITE)
						if randf() < 0.6:
							particles.append({"pos": head, "vel": Vector2(randf_range(-30, 30), randf_range(-30, 30)), "t": 0.0, "dur": 0.35, "color": e["color"], "size": 3.0, "add": true, "grav": 0.0})
				elif not e["burst"]:
					e["burst"] = true
					_burst(e["to"], e["color"], 12, maxf(e["radius"], 30.0) * 2.5, true)
			"pillar":
				var h := 160.0
				glow_layer.draw_rect(Rect2(e["pos"] + Vector2(-8, -h), Vector2(16, h)), Color(e["color"], 0.45 * (1.0 - k)))
				glow_layer.draw_rect(Rect2(e["pos"] + Vector2(-2, -h), Vector2(4, h)), Color(Color.WHITE, 0.5 * (1.0 - k)))


func _draw_effect(e: Dictionary) -> void:
	var k: float = e["t"] / e["dur"]
	var col: Color = e["color"]
	match e["kind"]:
		"slash":
			var a: float = e["dir"].angle()
			col.a = 1.0 - k
			var r: float = e["radius"]
			fx.draw_arc(e["pos"] - e["dir"] * r * 0.4, r, a - 1.2 + k * 0.6, a + 1.2 + k * 0.6, 18, col, 6.0 * (1.0 - k) + 1.0)
			fx.draw_arc(e["pos"] - e["dir"] * r * 0.4, r, a - 0.9 + k * 0.6, a + 0.9 + k * 0.6, 18, Color(1, 1, 1, col.a), 2.0)
			if r > PX:
				fx.draw_circle(e["pos"], r, Color(col, 0.15 * (1.0 - k)))
		"bolt":
			var travel := clampf(k / 0.45, 0.0, 1.0)
			if travel >= 1.0:
				var bk := (k - 0.45) / 0.55
				var r: float = maxf(e["radius"], 14.0)
				fx.draw_circle(e["to"], r * (0.6 + 0.4 * bk), Color(col, 0.4 * (1.0 - bk)))
				fx.draw_arc(e["to"], r * (0.6 + 0.4 * bk), 0, TAU, 24, Color(col, 1.0 - bk), 2)
		"nova":
			var r: float = e["radius"] * (0.3 + 0.7 * k)
			fx.draw_circle(e["pos"], r, Color(col, 0.22 * (1.0 - k)))
			fx.draw_arc(e["pos"], r, 0, TAU, 48, Color(col, 1.0 - k), 5)
			fx.draw_arc(e["pos"], r * 0.92, 0, TAU, 48, Color(1, 1, 1, 0.6 * (1.0 - k)), 2)
		"shot":
			var head: Vector2 = e["from"].lerp(e["to"], k)
			fx.draw_line(e["from"].lerp(e["to"], maxf(0.0, k - 0.3)), head, Color(col, 0.9), 3)
		"claw":
			col.a = 1.0 - k
			var side := Vector2(-e["dir"].y, e["dir"].x)
			for i in 3:
				var o: Vector2 = side * (i - 1) * 6.0
				fx.draw_line(e["pos"] + o - e["dir"] * 10, e["pos"] + o + e["dir"] * 10, col, 2)
		"ring":
			fx.draw_arc(e["pos"], e["radius"] * (0.5 + k), 0, TAU, 32, Color(col, 1.0 - k), 4)


func _jagged(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var points := PackedVector2Array([a])
	var n := 6
	var side := (b - a).normalized().orthogonal()
	for i in range(1, n):
		points.append(a.lerp(b, float(i) / n) + side * randf_range(-9, 9))
	points.append(b)
	ci.draw_polyline(points, Color(col, 0.35), width + 5)
	ci.draw_polyline(points, col, width)
	ci.draw_polyline(points, Color.WHITE, 1.0)


## Text centred on `pos`, with a dark outline.
func _text(pos: Vector2, text: String, size: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := pos - Vector2(w / 2.0, 0)
	text_layer.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, col.a))
	text_layer.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_text() -> void:
	if sim == null:
		return
	for e in sim.enemies:
		if e.is_alive() and e.rarity in ["rare", "boss"]:
			var p := screen_pos(e)
			var label := e.name if e.rare_mod == "" else "%s (%s)" % [e.name, sim.data.rarities["rare_mods"][e.rare_mod]["name"]]
			var at := p + Vector2(0, -26 * RARITY_SCALE[e.rarity] - 12)
			_text(at, label, 13, RARITY_OUTLINE[e.rarity])
	for dr in drops:
		var fade := _drop_fade(dr)
		var col := Color(TextFormat.RARITY_COLORS.get(dr["rarity"], "#ffffff"))
		var at: Vector2 = dr["pos"] + Vector2(0, -22)
		var label: String = dr["name"]
		var size := 12
		if dr["upgrade"]:
			label = "▲ " + label
			size = 14
		_text(at, label, size, Color(col, fade))
		if dr["note"] != "":
			var nc := Color("7ee07a") if dr["upgrade"] else Color("9a8c78")
			_text(at + Vector2(0, -15), dr["note"], 11, Color(nc, fade))
	for f in floaters:
		var k: float = f["t"] / f["dur"]
		var size := 22 if f["big"] else 14
		if f["big"]:
			size = int(size * (1.0 + 0.5 * maxf(0.0, 1.0 - k * 6.0)))
		var col: Color = f["color"]
		col.a = 1.0 - k * k
		var p: Vector2 = f["pos"] + Vector2(0, -40.0 * k)
		var text: String = f["text"] + ("!" if f["big"] and f["text"].is_valid_int() else "")
		_text(p, text, size, col)
