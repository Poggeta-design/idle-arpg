extends Node
## The main screen: the character fighting on the left, live stats on the right.
## Runs repeat on their own; when one ends a summary shows, then the next starts.

const PANEL_WIDTH := 340
const PAUSE_BETWEEN_RUNS := 3.0
const ZOOM := 1.7

var data: GameData
var world: BattleWorld
var camera: Camera2D
var sim: CombatSim
var build: CharacterBuild
var speed := 1.0
var accumulator := 0.0
var end_timer := 0.0
var run_number := 0
var history: Array = []

var build_paths: Array[String] = []
var zone_ids: Array = []

# UI
var build_picker := OptionButton.new()
var zone_picker := OptionButton.new()
var speed_buttons: Array[Button] = []
var life_bar := ProgressBar.new()
var mana_bar := ProgressBar.new()
var life_text := Label.new()
var mana_text := Label.new()
var stat_labels := {}
var skill_box := VBoxContainer.new()
var history_label := RichTextLabel.new()
var banner := Label.new()
var zone_title := Label.new()
var flask_label := Label.new()


func _ready() -> void:
	data = GameData.get_shared()
	RenderingServer.set_default_clear_color(Color("17120f"))
	world = BattleWorld.new()
	add_child(world)
	camera = Camera2D.new()
	camera.zoom = Vector2(ZOOM, ZOOM)
	camera.offset = Vector2(PANEL_WIDTH / 2.0 / ZOOM, 0)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)
	_build_ui()
	start_run()


# --- Runs -------------------------------------------------------------------

func start_run() -> void:
	if build_paths.is_empty():
		banner.text = "No builds found in res://builds/"
		return
	build = CharacterBuild.load_file(build_paths[build_picker.selected], data)
	run_number += 1
	sim = CombatSim.new(build, zone_ids[zone_picker.selected], run_number, data)
	world.setup(sim)
	accumulator = 0.0
	camera.position = sim.player.pos * BattleWorld.PX
	camera.reset_smoothing()
	zone_title.text = "%s   (monster level %d)" % [sim.zone["name"], int(sim.zone["level"])]
	_rebuild_skill_rows()
	_show_banner("Run %d: %s enters %s" % [run_number, build.name, sim.zone["name"]], Color("e8d9b0"))
	if not build.errors.is_empty():
		_show_banner("Build problems: " + "; ".join(build.errors), Color("ff8866"))


func _process(delta: float) -> void:
	if sim == null:
		return
	if sim.finished:
		end_timer -= delta
		world.advance(delta)
		if end_timer <= 0.0:
			start_run()
		return
	accumulator += delta * speed
	while accumulator >= CombatSim.DT and not sim.finished:
		world.snapshot()
		sim.step()
		world.on_events(sim.events)
		accumulator -= CombatSim.DT
	world.alpha = clampf(accumulator / CombatSim.DT, 0.0, 1.0)
	world.advance(delta * speed)
	camera.position = world.screen_pos(sim.player)
	_update_panel()
	if sim.finished:
		_on_run_finished()


func _on_run_finished() -> void:
	end_timer = PAUSE_BETWEEN_RUNS
	var r := sim.result()
	history.push_front(r)
	if history.size() > 8:
		history.pop_back()
	if r["cleared"]:
		_show_banner("ZONE CLEARED in %s   %d kills   %.0f DPS" % [_clock(r["time"]), r["kills"], r["dps"]], Color("9be07a"))
	elif r["died"]:
		_show_banner("SLAIN by %s   (final hit %d)" % [r["killer"], roundi(r["killing_blow"])], Color("ff5544"))
	else:
		_show_banner("Out of time", Color("e8c547"))
	_update_history()


func _show_banner(text: String, color: Color) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(banner, "modulate:a", 0.0, 0.8)


func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


# --- UI ---------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	zone_title.position = Vector2(20, 14)
	zone_title.add_theme_font_size_override("font_size", 20)
	zone_title.add_theme_color_override("font_color", Color("e8d9b0"))
	zone_title.add_theme_constant_override("outline_size", 6)
	zone_title.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(zone_title)

	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.anchor_left = 0.0
	banner.anchor_right = 1.0
	banner.offset_right = -PANEL_WIDTH
	banner.offset_top = 60
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 26)
	banner.add_theme_constant_override("outline_size", 8)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(banner)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color("100c0a")
	style.border_color = Color("4a3a2c")
	style.border_width_left = 2
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	var title := Label.new()
	title.text = "IDLE ARPG"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("c8463c"))
	col.add_child(title)

	for f in DirAccess.get_files_at("res://builds/"):
		if f.ends_with(".json"):
			build_paths.append("res://builds/" + f)
			build_picker.add_item(f.get_basename().capitalize())
	build_picker.item_selected.connect(func(_i): start_run())
	col.add_child(_row("Build", build_picker))

	zone_ids = data.zones.keys()
	for z in zone_ids:
		zone_picker.add_item("%s (lvl %d)" % [data.zones[z]["name"], data.zones[z]["level"]])
	zone_picker.select(zone_ids.size() - 1)
	zone_picker.item_selected.connect(func(_i): start_run())
	col.add_child(_row("Zone", zone_picker))

	var speeds := HBoxContainer.new()
	var speed_label := Label.new()
	speed_label.text = "Speed"
	speed_label.custom_minimum_size.x = 60
	speeds.add_child(speed_label)
	for s in [1, 2, 4, 8]:
		var b := Button.new()
		b.text = "%dx" % s
		b.toggle_mode = true
		b.button_pressed = s == 1
		b.pressed.connect(_set_speed.bind(float(s), b))
		speeds.add_child(b)
		speed_buttons.append(b)
	col.add_child(speeds)

	col.add_child(HSeparator.new())
	col.add_child(_bar(life_bar, life_text, Color("b02a2a")))
	col.add_child(_bar(mana_bar, mana_text, Color("2c55b8")))
	flask_label.add_theme_color_override("font_color", Color("d8a0a0"))
	col.add_child(flask_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	for key in ["Time", "Kills", "DPS", "Kills / min", "XP / hour", "Damage taken"]:
		var k := Label.new()
		k.text = key
		k.add_theme_color_override("font_color", Color("9a8c78"))
		var v := Label.new()
		v.add_theme_color_override("font_color", Color("efe6d4"))
		grid.add_child(k)
		grid.add_child(v)
		stat_labels[key] = v
	col.add_child(grid)

	col.add_child(HSeparator.new())
	var skills_title := Label.new()
	skills_title.text = "Damage by skill"
	skills_title.add_theme_color_override("font_color", Color("9a8c78"))
	col.add_child(skills_title)
	col.add_child(skill_box)

	col.add_child(HSeparator.new())
	var hist_title := Label.new()
	hist_title.text = "Recent runs"
	hist_title.add_theme_color_override("font_color", Color("9a8c78"))
	col.add_child(hist_title)
	history_label.bbcode_enabled = true
	history_label.fit_content = true
	history_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(history_label)

	var tester := Button.new()
	tester.text = "Open build tester (numbers only)"
	tester.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/build_tester.tscn"))
	col.add_child(tester)


func _row(text: String, control: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 60
	box.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(control)
	return box


func _bar(bar: ProgressBar, text: Label, color: Color) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 22)
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("241c18")
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	holder.add_child(bar)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_constant_override("outline_size", 4)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	holder.add_child(text)
	return holder


func _set_speed(value: float, pressed_button: Button) -> void:
	speed = value
	for b in speed_buttons:
		b.button_pressed = b == pressed_button


func _rebuild_skill_rows() -> void:
	for c in skill_box.get_children():
		c.queue_free()
	for s in build.skills:
		var row := VBoxContainer.new()
		row.name = s.id
		var label := Label.new()
		label.name = "Label"
		label.add_theme_color_override("font_color", BattleWorld.TYPE_COLORS.get(s.main_damage_type(), Color.WHITE))
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.name = "Bar"
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		var fill := StyleBoxFlat.new()
		fill.bg_color = BattleWorld.TYPE_COLORS.get(s.main_damage_type(), Color.WHITE).darkened(0.2)
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("241c18")
		bar.add_theme_stylebox_override("background", bg)
		row.add_child(bar)
		skill_box.add_child(row)


func _update_panel() -> void:
	var pl := sim.player
	life_bar.max_value = pl.max_life
	life_bar.value = maxf(0.0, pl.life)
	life_text.text = "Life %d / %d" % [maxi(0, roundi(pl.life)), roundi(pl.max_life)]
	mana_bar.max_value = maxf(1.0, pl.max_mana)
	mana_bar.value = pl.mana
	mana_text.text = "Mana %d / %d" % [roundi(pl.mana), roundi(pl.max_mana)]
	flask_label.text = "Life flask charges: %s" % ("● ".repeat(sim.flask_charges) + "○ ".repeat(CombatSim.FLASK_MAX_CHARGES - sim.flask_charges))
	var minutes := maxf(sim.time, CombatSim.DT) / 60.0
	stat_labels["Time"].text = _clock(sim.time)
	stat_labels["Kills"].text = "%d / %d" % [sim.kills, sim.enemies.size()]
	stat_labels["DPS"].text = "%.1f" % (sim.damage_dealt / maxf(sim.time, CombatSim.DT))
	stat_labels["Kills / min"].text = "%.1f" % (sim.kills / minutes)
	stat_labels["XP / hour"].text = "%d" % roundi(sim.xp / minutes * 60.0)
	stat_labels["Damage taken"].text = "%d" % roundi(sim.damage_taken)
	for row in skill_box.get_children():
		var info: Dictionary = sim.by_skill.get(String(row.name), {})
		if info.is_empty():
			continue
		var share: float = info["damage"] / maxf(1.0, sim.damage_dealt)
		var s := build.get_skill(String(row.name))
		row.get_node("Label").text = "%s   %d%%   (%d uses)" % [s.display_name(), roundi(share * 100.0), info["uses"]]
		row.get_node("Bar").value = share * 100.0


func _update_history() -> void:
	var lines: Array[String] = []
	for r in history:
		var outcome := "[color=#9be07a]Cleared[/color]" if r["cleared"] else ("[color=#ff5544]Died[/color]" if r["died"] else "[color=#e8c547]Timeout[/color]")
		lines.append("%s  %s  %d kills  %.0f DPS" % [outcome, _clock(r["time"]), r["kills"], r["dps"]])
	history_label.text = "\n".join(lines)
