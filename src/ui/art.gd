class_name Art
extends RefCounted
## Loads and caches the game's sprites (assets/art, from the CC0 Dungeon Crawl
## tile pack) and a few generated textures such as the soft light glow.

static var _cache := {}


static func tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	_cache[path] = t
	return t


## Any resource (sounds and the like), cached.
static func tex_any(path: String) -> Resource:
	if _cache.has(path):
		return _cache[path]
	var r: Resource = load(path) if ResourceLoader.exists(path) else null
	_cache[path] = r
	return r


static func monster(monster_id: String) -> Texture2D:
	return tex("res://assets/art/monsters/%s.png" % monster_id)


static func hero() -> Texture2D:
	return tex("res://assets/art/hero/hero.png")


static func decor(name: String) -> Texture2D:
	return tex("res://assets/art/decor/%s.png" % name)


static func item(slot: String) -> Texture2D:
	return tex("res://assets/art/items/%s.png" % slot)


static func skill(skill_id: String) -> Texture2D:
	return tex("res://assets/art/skills/%s.png" % skill_id)


## Floor tile variants for a zone (falls back to the first zone's tiles).
static func floors(zone_id: String) -> Array[Texture2D]:
	var key := "floors:" + zone_id
	if _cache.has(key):
		return _cache[key]
	var out: Array[Texture2D] = []
	for i in 8:
		var t := tex("res://assets/art/floors/%s/%d.png" % [zone_id, i])
		if t != null:
			out.append(t)
	if out.is_empty() and zone_id != "ashen_road":
		out = floors("ashen_road")
	_cache[key] = out
	return out


## A soft round light, white in the middle and clear at the edge.
static func glow() -> Texture2D:
	if _cache.has("glow"):
		return _cache["glow"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.45))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	_cache["glow"] = t
	return t


## A screen-edge vignette: clear in the middle, `color` at the edges.
static func vignette(color: Color) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, color)
	g.add_point(0.55, Color(color, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.05, 0.5)
	t.width = 256
	t.height = 256
	return t
