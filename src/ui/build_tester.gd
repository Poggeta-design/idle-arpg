extends Control
## Temporary main screen for step 2: pick a build and a zone, run the
## simulation, and read the numbers. The real battle view comes in step 3.

var data: GameData
var build_picker := OptionButton.new()
var zone_picker := OptionButton.new()
var runs_box := SpinBox.new()
var output := RichTextLabel.new()
var build_paths: Array[String] = []
var zone_ids: Array = []
var next_seed := 1


func _ready() -> void:
	data = GameData.get_shared()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = Color("17120f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_top = 24
	root.offset_right = -24
	root.offset_bottom = -24
	add_child(root)

	var title := Label.new()
	title.text = "Idle ARPG: build tester"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("e8d9b0"))
	root.add_child(title)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	root.add_child(bar)

	for f in DirAccess.get_files_at("res://builds/"):
		if f.ends_with(".json"):
			build_paths.append("res://builds/" + f)
			build_picker.add_item(f.get_basename().capitalize())
	bar.add_child(_labelled("Build", build_picker))

	zone_ids = data.zones.keys()
	for z in zone_ids:
		zone_picker.add_item("%s (level %d)" % [data.zones[z]["name"], data.zones[z]["level"]])
	zone_picker.select(zone_ids.size() - 1)
	bar.add_child(_labelled("Zone", zone_picker))

	runs_box.min_value = 1
	runs_box.max_value = 50
	runs_box.value = 3
	bar.add_child(_labelled("Runs", runs_box))

	var run_button := Button.new()
	run_button.text = "Run simulation"
	run_button.pressed.connect(_on_run)
	bar.add_child(run_button)

	var back := Button.new()
	back.text = "Back to the battle"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))
	bar.add_child(back)

	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Menlo", "DejaVu Sans Mono", "monospace"])
	output.add_theme_font_override("normal_font", mono)
	output.add_theme_font_size_override("normal_font_size", 15)
	output.add_theme_color_override("default_color", Color("d8cfc0"))
	output.scroll_following = true
	root.add_child(output)

	if not data.errors.is_empty():
		output.text = "Data problems:\n" + "\n".join(data.errors)
	else:
		_on_run()


func _labelled(text: String, control: Control) -> HBoxContainer:
	var box := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	box.add_child(label)
	box.add_child(control)
	return box


func _on_run() -> void:
	if build_paths.is_empty():
		return
	var b := CharacterBuild.load_file(build_paths[build_picker.selected], data)
	var zone: String = zone_ids[zone_picker.selected]
	output.text = SimReport.build_sheet(b) + "\n\n"
	for i in int(runs_box.value):
		var r := CombatSim.new(b, zone, next_seed, data).run()
		next_seed += 1
		output.text += SimReport.text(r) + "\n\n"
