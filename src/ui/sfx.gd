class_name Sfx
extends RefCounted
## Plays the game's sound effects (assets/sfx, made by tools/make_sounds.py).
## Sfx.play("loot_rare"). The same sound won't repeat within a short gap,
## so fast game speeds don't turn into noise.

const MIN_GAP := 0.12
const VOICES := 8

static var _players: Array[AudioStreamPlayer] = []
static var _next := 0
static var _last := {}
static var volume := 0.7


static func _ensure() -> void:
	if not _players.is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		tree.root.add_child.call_deferred(p)
		_players.append(p)


static func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)


static func play(name: String, pitch_jitter := 0.04) -> void:
	_ensure()
	if _players.is_empty() or volume <= 0.001:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < MIN_GAP:
		return
	_last[name] = now
	var stream: AudioStream = Art.tex_any("res://assets/sfx/%s.wav" % name)
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	if not p.is_inside_tree():
		return
	p.stream = stream
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
