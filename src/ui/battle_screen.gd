extends Node
## The main screen: the character fighting on the left, live stats on the right.
## Runs repeat on their own. After each run the character keeps its XP and loot,
## and the next run starts with whatever you changed in the build windows.

const PANEL_WIDTH := 340
const PAUSE_BETWEEN_RUNS := 3.0
const ZOOM := 1.7

var data: GameData
var profile: Profile
var world: BattleWorld
var camera: Camera2D
var sim: CombatSim
var build: CharacterBuild
var speed := 1.0
var accumulator := 0.0
var end_timer := 0.0
var run_number := 0
var history: Array = []
var pending_changes := false

# UI
var tip := HoverTip.new()
var windows := {}
var zone_picker := OptionButton.new()
var zone_ids: Array = []
var push_box := CheckBox.new()
var speed_buttons: Array[Button] = []
var level_label := Label.new()
var xp_bar := ProgressBar.new()
var xp_text := Label.new()
var life_bar := ProgressBar.new()
var mana_bar := ProgressBar.new()
var life_text := Label.new()
var mana_text := Label.new()
var stat_labels := {}
var skill_box := VBoxContainer.new()
var history_label := RichTextLabel.new()
var banner := Label.new()
var banner2 := Label.new()
var zone_title := Label.new()
var flask_label := Label.new()
var tree_button := Button.new()
var pending_box := HBoxContainer.new()
var loot_label := Label.new()
var updater := Updater.new()
var update_label := Label.new()


func _ready() -> void:
	data = GameData.get_shared()
	profile = Profile.load_or_create(data)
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
	updater.status_changed.connect(func(t): update_label.text = t)
	add_child(updater)
	start_run()


# --- Runs -------------------------------------------------------------------

func start_run() -> void:
	build = profile.build()
	run_number += 1
	pending_changes = false
	pending_box.hide()
	sim = CombatSim.new(build, profile.zone(), int(Time.get_unix_time_from_system()) % 100000 + run_number, data)
	sim.loot_enabled = true
	sim.owned_supports = profile.d["owned_supports"]
	world.setup(sim)
	accumulator = 0.0
	camera.position = sim.player.pos * BattleWorld.PX
	camera.reset_smoothing()
	zone_title.text = "%s   (monster level %d)" % [sim.zone["name"], int(sim.zone["level"])]
	_rebuild_skill_rows()
	_refresh_zone_picker()
	_show_banner("Run %d: %s" % [run_number, sim.zone["name"]], Color("e8d9b0"), "")
	if not build.errors.is_empty():
		_show_banner("Build problems: " + "; ".join(build.errors), Color("ff8866"), "")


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
	end_timer = PAUSE_BETWEEN_RUNS / maxf(1.0, speed / 2.0)
	var r := sim.result()
	var summary := profile.apply_run(r)
	history.push_front(r)
	if history.size() > 6:
		history.pop_back()
	var extra: Array[String] = []
	extra.append("+%d XP" % roundi(r["xp"]))
	if summary["items"] > 0:
		extra.append("%d new items" % summary["items"])
	for g in summary["gems"]:
		extra.append("new support gem: %s" % data.supports[g]["name"])
	if summary["lost_items"] > 0:
		extra.append("inventory full: %d old items thrown away" % summary["lost_items"])
	if summary["levels"] > 0:
		extra.append("LEVEL UP! Now level %d" % profile.level())
	if summary["unlocked"] != "":
		extra.append("Unlocked %s" % data.zones[summary["unlocked"]]["name"])
	if r["cleared"]:
		_show_banner("ZONE CLEARED in %s   %d kills" % [_clock(r["time"]), r["kills"]], Color("9be07a"), "   ".join(extra))
	elif r["died"]:
		_show_banner("SLAIN by %s   (final hit %d)" % [r["killer"], roundi(r["killing_blow"])], Color("ff5544"), "   ".join(extra))
	else:
		_show_banner("Out of time", Color("e8c547"), "   ".join(extra))
	_update_history()
	_update_level()
	_refresh_zone_picker()
	for w in windows.values():
		if w.visible:
			w.refresh()
	if updater.state == "ready":
		_show_banner("Installing update, the game restarts in a moment...", Color("9be07a"), "Your character is saved.")
		get_tree().create_timer(2.0).timeout.connect(func(): updater.apply_and_restart())


func _show_banner(text: String, color: Color, sub: String) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	banner2.text = sub
	for l in [banner, banner2]:
		l.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(3.5)
		tw.tween_property(l, "modulate:a", 0.0, 0.8)


func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _on_build_changed() -> void:
	pending_changes = true
	pending_box.show()
	_update_level()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_I:
				_toggle("inventory")
			KEY_P:
				_toggle("tree")
			KEY_K:
				_toggle("skills")
			KEY_ESCAPE:
				for w in windows.values():
					if w.visible:
						w.close_window()


func _toggle(key: String) -> void:
	var w: GameWindow = windows[key]
	var was_open := w.visible
	for other in windows.values():
		if other.visible:
			other.close_window()
	if not was_open:
		w.open()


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

	var y := 56
	for l in [banner, banner2]:
		l.anchor_left = 0.0
		l.anchor_right = 1.0
		l.offset_right = -PANEL_WIDTH
		l.offset_top = y
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(l)
		y += 38
	banner.add_theme_font_size_override("font_size", 26)
	banner2.add_theme_font_size_override("font_size", 17)
	banner2.add_theme_color_override("font_color", Color("e8d9b0"))

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color("100c0a")
	style.border_color = Color("4a3a2c")
	style.border_width_left = 2
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	scroll.add_child(col)

	var title := Label.new()
	title.text = "IDLE ARPG"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("c8463c"))
	col.add_child(title)

	level_label.add_theme_font_size_override("font_size", 17)
	level_label.add_theme_color_override("font_color", Color("e8d9b0"))
	col.add_child(level_label)
	col.add_child(_bar(xp_bar, xp_text, Color("8a6a2a"), 16))

	var buttons := HBoxContainer.new()
	for spec in [["Gear (I)", "inventory"], ["Passives (P)", "tree"], ["Skills (K)", "skills"]]:
		var b := tree_button if spec[1] == "tree" else Button.new()
		b.text = spec[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_toggle.bind(spec[1]))
		buttons.add_child(b)
	col.add_child(buttons)

	var pending_label := Label.new()
	pending_label.text = "Changes apply next run"
	pending_label.add_theme_color_override("font_color", Color("e8c547"))
	pending_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pending_box.add_child(pending_label)
	var restart := Button.new()
	restart.text = "Restart now"
	restart.pressed.connect(start_run)
	pending_box.add_child(restart)
	pending_box.hide()
	col.add_child(pending_box)

	col.add_child(HSeparator.new())
	zone_picker.item_selected.connect(func(i):
		profile.set_zone(zone_ids[i])
		start_run())
	zone_picker.clip_text = true
	col.add_child(_row("Zone", zone_picker))
	push_box.text = "Push to the next zone after a clear"
	push_box.button_pressed = profile.d["push_forward"]
	push_box.toggled.connect(func(on):
		profile.d["push_forward"] = on
		profile.save())
	col.add_child(push_box)

	var speeds := HBoxContainer.new()
	var speed_label := Label.new()
	speed_label.text = "Speed"
	speed_label.custom_minimum_size.x = 52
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
	col.add_child(_bar(life_bar, life_text, Color("b02a2a"), 22))
	col.add_child(_bar(mana_bar, mana_text, Color("2c55b8"), 22))
	flask_label.add_theme_color_override("font_color", Color("d8a0a0"))
	col.add_child(flask_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	for key in ["Time", "Kills", "DPS", "XP / hour", "Damage taken"]:
		var k := Label.new()
		k.text = key
		k.add_theme_color_override("font_color", Color("9a8c78"))
		var v := Label.new()
		v.add_theme_color_override("font_color", Color("efe6d4"))
		grid.add_child(k)
		grid.add_child(v)
		stat_labels[key] = v
	col.add_child(grid)
	loot_label.add_theme_color_override("font_color", Color("f0d050"))
	col.add_child(loot_label)

	col.add_child(HSeparator.new())
	col.add_child(_small_title("Damage by skill"))
	col.add_child(skill_box)
	col.add_child(HSeparator.new())
	col.add_child(_small_title("Recent runs"))
	history_label.bbcode_enabled = true
	history_label.fit_content = true
	col.add_child(history_label)

	col.add_child(HSeparator.new())
	var bottom := HBoxContainer.new()
	var tester := Button.new()
	tester.text = "Build tester"
	tester.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/build_tester.tscn"))
	bottom.add_child(tester)
	var fresh := Button.new()
	fresh.text = "New character"
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "Start over with a new level 1 character?\nYour current character, gear and progress will be deleted."
	confirm.confirmed.connect(func():
		profile.reset()
		history.clear()
		_update_history()
		start_run())
	layer.add_child(confirm)
	fresh.pressed.connect(func(): confirm.popup_centered())
	bottom.add_child(fresh)
	col.add_child(bottom)
	update_label.text = "Game build %d" % Updater.read_local_build()
	update_label.add_theme_color_override("font_color", Color("6a5e50"))
	update_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	col.add_child(update_label)

	# Windows open over the battle area.
	for spec in [["inventory", InventoryWindow.new(), "Gear and inventory"], ["tree", TreeWindow.new(), "Passive tree"], ["skills", SkillsWindow.new(), "Skills, supports and behavior"]]:
		var w: GameWindow = spec[1]
		w.setup(profile, tip, spec[2], PANEL_WIDTH)
		w.build_changed.connect(_on_build_changed)
		layer.add_child(w)
		windows[spec[0]] = w
	layer.add_child(tip)
	_update_level()


func _small_title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("9a8c78"))
	return l


func _row(text: String, control: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 52
	box.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(control)
	return box


func _bar(bar: ProgressBar, text: Label, color: Color, height: int) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, height)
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
	text.add_theme_font_size_override("font_size", 13 if height < 20 else 15)
	holder.add_child(text)
	return holder


func _set_speed(value: float, pressed_button: Button) -> void:
	speed = value
	for b in speed_buttons:
		b.button_pressed = b == pressed_button


func _refresh_zone_picker() -> void:
	zone_picker.clear()
	zone_ids.clear()
	for z in data.zone_order():
		if not profile.d["unlocked_zones"].has(z):
			continue
		var mark := "  (cleared)" if profile.d["cleared_zones"].has(z) else ""
		zone_picker.add_item("%s, lvl %d%s" % [data.zones[z]["name"], int(data.zones[z]["level"]), mark])
		zone_ids.append(z)
		if z == profile.zone():
			zone_picker.select(zone_ids.size() - 1)


func _update_level() -> void:
	level_label.text = "%s, level %d" % [data.classes[profile.d["class"]]["name"], profile.level()]
	var need := Profile.xp_to_next(profile.level())
	xp_bar.max_value = need
	xp_bar.value = float(profile.d["xp"])
	xp_text.text = "XP %d / %d" % [roundi(float(profile.d["xp"])), roundi(need)] if profile.level() < Profile.MAX_LEVEL else "Max level"
	var free := profile.passive_points_free()
	tree_button.text = "Passives (P)" + (" +%d" % free if free > 0 else "")
	tree_button.add_theme_color_override("font_color", Color("9be07a") if free > 0 else Color("e8e0d0"))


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
	flask_label.text = "Life flask: %s" % ("● ".repeat(sim.flask_charges) + "○ ".repeat(CombatSim.FLASK_MAX_CHARGES - sim.flask_charges))
	var minutes := maxf(sim.time, CombatSim.DT) / 60.0
	stat_labels["Time"].text = _clock(sim.time)
	stat_labels["Kills"].text = "%d / %d" % [sim.kills, sim.enemies.size()]
	stat_labels["DPS"].text = "%.1f" % (sim.damage_dealt / maxf(sim.time, CombatSim.DT))
	stat_labels["XP / hour"].text = "%d" % roundi(sim.xp / minutes * 60.0)
	stat_labels["Damage taken"].text = "%d" % roundi(sim.damage_taken)
	loot_label.text = "Loot this run: %d items%s" % [sim.loot.size(), (", %d gems" % sim.gems.size()) if not sim.gems.is_empty() else ""]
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
		lines.append("%s %s  %s  %d kills" % [outcome, data.zones[r["zone"]]["name"].trim_prefix("The "), _clock(r["time"]), r["kills"]])
	history_label.text = "\n".join(lines)
