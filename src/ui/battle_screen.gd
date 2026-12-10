extends Node
## The main screen: the character fighting on the left, live stats on the right.
## Runs repeat on their own. After each run the character keeps its XP and loot,
## and the next run starts with whatever you changed in the build windows.

const PANEL_WIDTH := 340
const PAUSE_BETWEEN_RUNS := 5.0
const FEED_MAX := 7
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
var gear_button: Button
var loot_picker := OptionButton.new()
var feed := VBoxContainer.new()
var summary_card := PanelContainer.new()
var summary_text := RichTextLabel.new()
var vignette := TextureRect.new()
var hurt_vignette := TextureRect.new()
var toast := Label.new()
var power_labels := {}
var power_shown := {}
var life_ghost := ProgressBar.new()
var kills_spark := Sparkline.new()
var xp_spark := Sparkline.new()
var spark_timer := 0.0
var shown_stats := {}

# Feedback state for the current run.
var announced := {}
var live_levels := 0
var judge_cache := {}
var run_build_numbers := {}


func _ready() -> void:
	data = GameData.get_shared()
	profile = Profile.load_or_create(data)
	Sfx.set_volume(float(profile.d.get("volume", 0.7)))
	# Every button in the game clicks.
	get_tree().node_added.connect(func(n):
		if n is BaseButton and not n is ItemTile:
			n.pressed.connect(func(): Sfx.play("click")))
	RenderingServer.set_default_clear_color(Color("17120f"))
	world = BattleWorld.new()
	world.judge_item = _judge_item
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
	kills_spark.clear()
	xp_spark.clear()
	shown_stats.clear()
	_refresh_power_target()
	announced.clear()
	judge_cache.clear()
	live_levels = 0
	summary_card.hide()
	accumulator = 0.0
	camera.position = sim.player.pos * BattleWorld.PX
	camera.reset_smoothing()
	zone_title.text = "%s   (monster level %d)" % [sim.zone["name"], int(sim.zone["level"])]
	_rebuild_skill_rows()
	_refresh_zone_picker()
	_show_banner("Run %d: %s" % [run_number, sim.zone["name"]], Color("e8d9b0"), "")
	_feed("[color=#9a8c78]Run %d begins: %s[/color]" % [run_number, sim.zone["name"]])
	if not build.errors.is_empty():
		_show_banner("Build problems: " + "; ".join(build.errors), Color("ff8866"), "")


func _process(delta: float) -> void:
	if sim == null:
		return
	if sim.finished:
		end_timer -= delta
		world.advance(delta)
		_apply_shake()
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
	_apply_shake()
	_update_panel()
	_live_feedback()
	if sim.finished:
		_on_run_finished()


func _on_run_finished() -> void:
	end_timer = PAUSE_BETWEEN_RUNS / maxf(1.0, speed / 2.0)
	var r := sim.result()
	var summary := profile.apply_run(r)
	history.push_front(r)
	if history.size() > 6:
		history.pop_back()
	_show_summary(r, summary)
	var extra: Array[String] = []
	extra.append("+%d XP" % roundi(r["xp"]))
	if summary["items"] > 0:
		extra.append("%d new items" % summary["items"])
	if summary["upgrades"] > 0:
		extra.append("%d upgrades!" % summary["upgrades"])
	for g in summary["gems"]:
		extra.append("new support gem: %s" % data.supports[g]["name"])
	if summary["lost_items"] > 0:
		extra.append("inventory full: %d old items thrown away" % summary["lost_items"])
	if summary["levels"] > 0:
		extra.append("LEVEL UP! Now level %d" % profile.level())
		if live_levels < summary["levels"]:
			_level_up_feedback()
	if summary["unlocked"] != "":
		extra.append("Unlocked %s" % data.zones[summary["unlocked"]]["name"])
	if r["cleared"]:
		Sfx.play("clear")
	elif r["died"]:
		Sfx.play("death")
	if r["cleared"]:
		_show_banner("ZONE CLEARED in %s   %d kills" % [_clock(r["time"]), r["kills"]], Color("9be07a"), "   ".join(extra))
	elif r["died"]:
		_show_banner("SLAIN by %s   (final hit %d)" % [r["killer"], roundi(r["killing_blow"])], Color("ff5544"), "   ".join(extra))
	else:
		_show_banner("Out of time", Color("e8c547"), "   ".join(extra))
	for g in summary["gems"]:
		_feed("[color=#3fd0a0]New support gem: %s[/color]  [color=#9a8c78](equip it in Skills)[/color]" % data.supports[g]["name"])
	if summary["unlocked"] != "":
		_feed("[color=#9be07a]New zone unlocked: %s[/color]" % data.zones[summary["unlocked"]]["name"])
	if summary["filtered"] > 0:
		_feed("[color=#9a8c78]%d weaker items salvaged by your loot filter[/color]" % summary["filtered"])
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
	_refresh_power_target()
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
		if key == "inventory":
			profile.mark_items_seen()
			_update_level()


# --- UI ---------------------------------------------------------------------

func _build_ui() -> void:
	var canvas_layer := CanvasLayer.new()
	add_child(canvas_layer)
	# Everything in the interface hangs under one control that carries the theme.
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.theme = UiTheme.get_theme()
	canvas_layer.add_child(layer)

	zone_title.position = Vector2(20, 14)
	zone_title.add_theme_font_size_override("font_size", 20)
	zone_title.add_theme_font_override("font", UiTheme.font("title"))
	zone_title.add_theme_color_override("font_color", Color("e8d9b0"))
	zone_title.add_theme_constant_override("outline_size", 6)
	zone_title.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(zone_title)

	# Dark edges over the battle, and a red pulse when life is low.
	for v in [vignette, hurt_vignette]:
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_right = -PANEL_WIDTH
		v.stretch_mode = TextureRect.STRETCH_SCALE
		v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(v)
	vignette.texture = Art.vignette(Color(0, 0, 0, 0.6))
	hurt_vignette.texture = Art.vignette(Color(0.7, 0.0, 0.0, 0.9))
	hurt_vignette.modulate.a = 0.0

	# Event feed in the lower left of the battle area.
	feed.anchor_top = 1.0
	feed.anchor_bottom = 1.0
	feed.offset_left = 16
	feed.offset_bottom = -14
	feed.offset_top = -14
	feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed.custom_minimum_size.x = 560
	feed.add_theme_constant_override("separation", 2)
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(feed)

	# Level-up toast.
	toast.anchor_left = 0.0
	toast.anchor_right = 1.0
	toast.offset_right = -PANEL_WIDTH
	toast.anchor_top = 0.3
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_size_override("font_size", 46)
	toast.add_theme_font_override("font", UiTheme.font("title"))
	toast.add_theme_color_override("font_color", Color("ffd84a"))
	toast.add_theme_constant_override("outline_size", 10)
	toast.add_theme_color_override("font_outline_color", Color("2a1500"))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	layer.add_child(toast)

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
	banner.add_theme_font_size_override("font_size", 28)
	banner.add_theme_font_override("font", UiTheme.font("title"))
	banner2.add_theme_font_size_override("font_size", 17)
	banner2.add_theme_color_override("font_color", Color("e8d9b0"))

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH
	var style := UiTheme.panel()
	style.content_margin_left = 14
	style.content_margin_right = 12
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

	var title := UiTheme.title("IDLE ARPG", 22, Color("c9b48a"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	level_label.add_theme_font_override("font", UiTheme.font("title"))
	level_label.add_theme_font_size_override("font_size", 17)
	level_label.add_theme_color_override("font_color", UiTheme.GOLD)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(level_label)
	col.add_child(_bar(xp_bar, xp_text, Color("7a5f30"), 14))

	var buttons := HBoxContainer.new()
	for spec in [["Gear (I)", "inventory"], ["Passives (P)", "tree"], ["Skills (K)", "skills"]]:
		var b := tree_button if spec[1] == "tree" else Button.new()
		if spec[1] == "inventory":
			gear_button = b
		b.text = spec[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size.x = 60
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

	# The character's sheet numbers, counting up when the build changes.
	var power := HBoxContainer.new()
	power.alignment = BoxContainer.ALIGNMENT_CENTER
	power.add_theme_constant_override("separation", 18)
	for key in ["DPS", "Life", "Armour"]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -4)
		var num := Label.new()
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.add_theme_font_override("font", UiTheme.font("title"))
		num.add_theme_font_size_override("font_size", 19)
		box.add_child(num)
		var cap := Label.new()
		cap.text = "sheet " + key if key == "DPS" else key
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_size_override("font_size", 12)
		cap.add_theme_color_override("font_color", UiTheme.MUTED)
		box.add_child(cap)
		power.add_child(box)
		power_labels[key] = num
	col.add_child(power)

	col.add_child(UiTheme.divider("The Hunt"))
	zone_picker.item_selected.connect(func(i):
		profile.set_zone(zone_ids[i])
		start_run())
	zone_picker.clip_text = true
	zone_picker.fit_to_longest_item = false
	loot_picker.clip_text = true
	loot_picker.fit_to_longest_item = false
	col.add_child(_row("Zone", zone_picker))
	push_box.text = "Push to the next zone after a clear"
	push_box.button_pressed = profile.d["push_forward"]
	push_box.toggled.connect(func(on):
		profile.d["push_forward"] = on
		profile.save())
	col.add_child(push_box)
	for f in Profile.LOOT_FILTERS:
		loot_picker.add_item(Profile.LOOT_FILTERS[f])
	loot_picker.select(Profile.LOOT_FILTERS.keys().find(profile.loot_filter()))
	loot_picker.item_selected.connect(func(i): profile.set_loot_filter(Profile.LOOT_FILTERS.keys()[i]))
	loot_picker.tooltip_text = "What to do with items that drop. Items you don't keep are salvaged automatically."
	col.add_child(_row("Loot", loot_picker))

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

	col.add_child(UiTheme.divider("Vitals"))
	col.add_child(_bar(life_bar, life_text, Color("8e2622"), 20, life_ghost))
	col.add_child(_bar(mana_bar, mana_text, Color("2a4a8c"), 20))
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
	for spec in [["Kills / min", kills_spark, Color("e06050")], ["XP / hour", xp_spark, Color("d8b26a")]]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = spec[0]
		l.custom_minimum_size.x = 96
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", UiTheme.MUTED)
		row.add_child(l)
		var sp: Sparkline = spec[1]
		sp.color = spec[2]
		sp.custom_minimum_size = Vector2(0, 22)
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
		col.add_child(row)
	loot_label.add_theme_color_override("font_color", Color("f0d050"))
	col.add_child(loot_label)

	col.add_child(UiTheme.divider("Damage by skill"))
	col.add_child(skill_box)
	col.add_child(UiTheme.divider("Recent runs"))
	history_label.bbcode_enabled = true
	history_label.fit_content = true
	col.add_child(history_label)

	col.add_child(HSeparator.new())
	var vol_row := HBoxContainer.new()
	var vol_label := Label.new()
	vol_label.text = "Sound"
	vol_label.custom_minimum_size.x = 52
	vol_row.add_child(vol_label)
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = float(profile.d.get("volume", 0.7))
	vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vol.value_changed.connect(func(v):
		Sfx.set_volume(v)
		profile.d["volume"] = v
		profile.save()
		Sfx.play("click"))
	vol_row.add_child(vol)
	col.add_child(vol_row)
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
	confirm.theme = UiTheme.get_theme()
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
	_build_summary_card(layer)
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


func _bar(bar: ProgressBar, text: Label, color: Color, height: int, ghost: ProgressBar = null) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.border_color = Color(1, 1, 1, 0.10)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(UiTheme.radius())
	if ghost != null:
		# A pale bar that lags behind, showing how much was just lost.
		ghost.set_anchors_preset(Control.PRESET_FULL_RECT)
		ghost.show_percentage = false
		var gf := StyleBoxFlat.new()
		gf.bg_color = Color(0.85, 0.75, 0.62, 0.35)
		gf.set_corner_radius_all(UiTheme.radius())
		ghost.add_theme_stylebox_override("fill", gf)
		ghost.add_theme_stylebox_override("background", bg)
		holder.add_child(ghost)
		bg = StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0)
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.border_color = color.lightened(0.18)
	fill.border_width_top = 1
	fill.set_corner_radius_all(UiTheme.radius())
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
	if gear_button != null:
		var fresh := profile.new_item_count()
		var ups := profile.upgrade_item_count()
		gear_button.text = "Gear (I)" + (" ▲%d" % ups if ups > 0 else (" +%d" % fresh if fresh > 0 else ""))
		gear_button.add_theme_color_override("font_color", Color("7ee07a") if ups > 0 else (Color("f0d050") if fresh > 0 else Color("e8e0d0")))


func _rebuild_skill_rows() -> void:
	for c in skill_box.get_children():
		skill_box.remove_child(c)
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
	_roll("DPS", sim.damage_dealt / maxf(sim.time, CombatSim.DT), "%.1f")
	_roll("XP / hour", sim.xp / minutes * 60.0, "%d")
	_roll("Damage taken", sim.damage_taken, "%d")
	life_ghost.max_value = pl.max_life
	if life_ghost.value < life_bar.value:
		life_ghost.value = life_bar.value
	else:
		life_ghost.value = lerpf(life_ghost.value, life_bar.value, 0.04)
	spark_timer -= get_process_delta_time() * speed
	if spark_timer <= 0.0 and sim.time > 3.0:
		spark_timer = 2.0
		kills_spark.push(sim.kills / minutes)
		xp_spark.push(sim.xp / minutes * 60.0)
	_update_power()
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


# --- Feedback -----------------------------------------------------------------

func _apply_shake() -> void:
	var amount := world.shake
	camera.offset = Vector2(PANEL_WIDTH / 2.0 / ZOOM, 0) + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amount / ZOOM


## Called every frame during a run: low-life vignette, live level-ups,
## rare and boss announcements, and the drop feed.
func _live_feedback() -> void:
	var pl := sim.player
	var frac := pl.life / maxf(1.0, pl.max_life)
	var target := 0.0
	if pl.is_alive() and frac < 0.4:
		target = (0.4 - frac) / 0.4 * (0.75 + 0.25 * sin(Time.get_ticks_msec() / 160.0))
	hurt_vignette.modulate.a = lerpf(hurt_vignette.modulate.a, target, 0.2)

	# XP fills live; the level itself is saved when the run ends.
	var need := Profile.xp_to_next(profile.level())
	var have := float(profile.d["xp"]) + sim.xp
	var lvl := profile.level()
	var levels := 0
	while lvl < Profile.MAX_LEVEL and have >= Profile.xp_to_next(lvl):
		have -= Profile.xp_to_next(lvl)
		lvl += 1
		levels += 1
	if levels > live_levels:
		live_levels = levels
		_level_up_feedback(lvl)
	if lvl < Profile.MAX_LEVEL:
		need = Profile.xp_to_next(lvl)
		xp_bar.max_value = need
		xp_bar.value = have
		xp_text.text = "XP %d / %d" % [roundi(have), roundi(need)]

	for ev in sim.events:
		if ev["type"] == "loot":
			if ev["rarity"] == "gem":
				Sfx.play("loot_gem")
				_feed("[color=#3fd0a0]◆ Support gem: %s[/color]" % ev["name"])
			else:
				var j := _judge_item(ev["item"])
				var color: String = TextFormat.RARITY_COLORS.get(ev["rarity"], "#ffffff")
				var slot: String = TextFormat.SLOT_NAMES.get(ev["item"]["slot"], "")
				var tail := ""
				if j["upgrade"]:
					Sfx.play("upgrade")
				else:
					Sfx.play("loot_rare" if ev["rarity"] == "rare" else "loot_magic")
				if j["upgrade"]:
					tail = "  [color=#7ee07a][b]▲ UPGRADE[/b] %s[/color]" % j["text"]
				elif profile.keeps(ev["item"], false):
					tail = "  [color=#9a8c78]%s[/color]" % j["text"]
				else:
					tail = "  [color=#6a5e50](will be salvaged)[/color]"
				_feed("[color=%s]◆ %s[/color] [color=#9a8c78]%s[/color]%s" % [color, ev["name"], slot, tail])
		elif ev["type"] == "kill" and ev["rarity"] in ["rare", "boss"]:
			_feed("[color=%s]✝ %s slain[/color]" % ["#e0402f" if ev["rarity"] == "boss" else "#e8c547", ev["fighter"].name])
	for e in sim.enemies:
		if e.aggro and e.is_alive() and e.rarity in ["rare", "boss"] and not announced.has(e):
			announced[e] = true
			if e.rarity == "boss":
				Sfx.play("boss")
				_feed("[color=#e0402f][b]☠ %s awakens![/b][/color]" % e.name)
				_show_banner("%s" % e.name, Color("e0402f"), "Boss fight")
			else:
				var mod: String = sim.data.rarities["rare_mods"][e.rare_mod]["name"] if e.rare_mod != "" else ""
				_feed("[color=#e8c547]Rare monster: %s[/color] [color=#9a8c78]%s[/color]" % [e.name, mod])


## How a dropped item compares with the current gear, cached per item.
func _judge_item(item: Dictionary) -> Dictionary:
	var key := str(item.hash())
	if judge_cache.has(key):
		return judge_cache[key]
	var ev := profile.evaluate_item(item, build)
	var parts: Array[String] = []
	if absf(ev["dps_pct"]) >= 1.0:
		parts.append("%+d%% DPS" % roundi(ev["dps_pct"]))
	if absf(ev["life_pct"]) >= 1.0:
		parts.append("%+d%% Life" % roundi(ev["life_pct"]))
	var text := ", ".join(parts)
	if text == "":
		text = "better defences" if ev["upgrade"] else "no gain"
	var out := {"upgrade": ev["upgrade"], "text": text}
	judge_cache[key] = out
	return out


func _feed(bbcode: String) -> void:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.custom_minimum_size.x = 560
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("outline_size", 5)
	line.add_theme_color_override("font_outline_color", Color.BLACK)
	line.add_theme_font_size_override("normal_font_size", 15)
	line.add_theme_font_size_override("bold_font_size", 15)
	line.text = bbcode
	feed.add_child(line)
	while feed.get_child_count() > FEED_MAX:
		var old := feed.get_child(0)
		feed.remove_child(old)
		old.queue_free()
	var tw := line.create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(line, "modulate:a", 0.0, 1.5)
	tw.tween_callback(func():
		if is_instance_valid(line) and line.get_parent() == feed:
			feed.remove_child(line)
			line.queue_free())


func _level_up_feedback(new_level: int = -1) -> void:
	if new_level < 0:
		new_level = profile.level()
	world.celebrate(Color("ffd84a"))
	Sfx.play("levelup")
	toast.text = "LEVEL %d" % new_level
	toast.modulate.a = 1.0
	toast.scale = Vector2.ONE
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.8)
	var unlocks: Array[String] = ["+1 passive point"]
	for id in data.skills:
		if int(data.skills[id].get("unlock_level", 1)) == new_level:
			unlocks.append("new skill: %s" % data.skills[id]["name"])
	if new_level % 8 == 0:
		unlocks.append("+1 behavior rule slot")
	_feed("[color=#ffd84a][b]Level %d![/b][/color] [color=#e8d9b0]%s[/color]" % [new_level, ", ".join(unlocks)])


func _build_summary_card(layer: Control) -> void:
	summary_card.anchor_left = 0.5
	summary_card.anchor_right = 0.5
	summary_card.anchor_top = 0.0
	summary_card.anchor_bottom = 0.0
	summary_card.offset_left = -PANEL_WIDTH / 2.0 - 230
	summary_card.offset_right = -PANEL_WIDTH / 2.0 + 230
	summary_card.offset_top = 140
	var style := UiTheme.panel()
	style.set_content_margin_all(18)
	summary_card.add_theme_stylebox_override("panel", style)
	summary_text.bbcode_enabled = true
	summary_text.fit_content = true
	summary_text.scroll_active = false
	summary_text.custom_minimum_size.x = 428
	summary_text.add_theme_font_size_override("normal_font_size", 15)
	summary_text.add_theme_font_size_override("bold_font_size", 15)
	summary_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary_card.add_child(summary_text)
	summary_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary_card.hide()
	layer.add_child(summary_card)


func _show_summary(r: Dictionary, summary: Dictionary) -> void:
	var lines: Array[String] = []
	if r["cleared"]:
		lines.append("[font=res://assets/fonts/Cinzel.ttf][font_size=26][color=#9be07a]Zone Cleared[/color][/font_size][/font]")
	elif r["died"]:
		lines.append("[font=res://assets/fonts/Cinzel.ttf][font_size=26][color=#ff5544]Slain[/color][/font_size][/font]  [color=#9a8c78]by %s[/color]" % r["killer"])
	else:
		lines.append("[font=res://assets/fonts/Cinzel.ttf][font_size=26][color=#e8c547]Out of Time[/color][/font_size][/font]")
	lines.append("[color=#9a8c78]%s  ·  %s  ·  %d kills  ·  +%d XP[/color]" % [data.zones[r["zone"]]["name"], _clock(r["time"]), r["kills"], roundi(r["xp"])])
	if summary["levels"] > 0:
		lines.append("[color=#ffd84a][b]Level up![/b] You are now level %d. Spend your passive points (P).[/color]" % profile.level())
	var found: Array = summary["found"]
	found.sort_custom(func(a, b): return a["eval"]["score"] > b["eval"]["score"])
	if found.is_empty() and summary["gems"].is_empty():
		lines.append("[color=#6a5e50]No loot this time.[/color]")
	else:
		lines.append("")
		lines.append("[color=#e8d9b0]Loot[/color]")
		for f in found.slice(0, 6):
			var item: Dictionary = f["item"]
			var j := _judge_item(item)
			var tag := ""
			if f["eval"]["upgrade"]:
				tag = "[color=#7ee07a]▲ upgrade, %s[/color]" % j["text"]
			elif not f["kept"]:
				tag = "[color=#6a5e50]salvaged[/color]"
			else:
				tag = "[color=#9a8c78]%s[/color]" % j["text"]
			lines.append("  %s [color=#9a8c78]%s[/color]  %s" % [TextFormat.item_name(item), TextFormat.SLOT_NAMES.get(item["slot"], ""), tag])
		if found.size() > 6:
			lines.append("  [color=#9a8c78]and %d more[/color]" % (found.size() - 6))
		for g in summary["gems"]:
			lines.append("  [color=#3fd0a0]%s[/color] [color=#9a8c78]support gem[/color]" % data.supports[g]["name"])
	if summary["upgrades"] > 0:
		lines.append("")
		lines.append("[color=#7ee07a]Open Gear (I) to equip your upgrades.[/color]")
	if summary["unlocked"] != "":
		lines.append("[color=#9be07a]Unlocked: %s[/color]" % data.zones[summary["unlocked"]]["name"])
	summary_text.text = "\n".join(lines)
	summary_card.modulate.a = 0.0
	summary_card.show()
	var tw := create_tween()
	tw.tween_property(summary_card, "modulate:a", 1.0, 0.25)


## Rolls a side-panel number toward its real value so it visibly counts.
func _roll(key: String, target: float, fmt: String) -> void:
	var shown: float = shown_stats.get(key, target)
	shown = lerpf(shown, target, 0.15)
	if absf(shown - target) < 0.5:
		shown = target
	shown_stats[key] = shown
	stat_labels[key].text = fmt % (shown if fmt == "%.1f" else roundi(shown))


## Sheet DPS, Life and Armour count up and flash when the build changes.
func _update_power() -> void:
	if build == null:
		return
	var target := _power_target
	for key in power_labels:
		var lab: Label = power_labels[key]
		var goal: float = target.get(key, 0.0)
		var shown: float = power_shown.get(key, goal)
		var next := lerpf(shown, goal, 0.08)
		if absf(next - goal) < 0.05:
			next = goal
		power_shown[key] = next
		lab.text = ("%.1f" % next) if key == "DPS" else str(roundi(next))
		var col := UiTheme.TEXT
		if absf(next - goal) > 0.05:
			col = UiTheme.GOOD if goal > next else UiTheme.BAD
		lab.add_theme_color_override("font_color", col)


var _power_target := {}


func _refresh_power_target() -> void:
	var nums := TextFormat.key_numbers(profile.build())
	_power_target = {"DPS": nums["DPS"], "Life": nums["Life"], "Armour": nums["Armour"]}
	if power_shown.is_empty():
		power_shown = _power_target.duplicate()
