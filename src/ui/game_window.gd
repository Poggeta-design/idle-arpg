class_name GameWindow
extends PanelContainer
## Base for the full-size windows (inventory, passive tree, skills) that open
## over the battle. The battle keeps running behind them.

signal build_changed
signal closed

var profile: Profile
var data: GameData
var tip: HoverTip
var body := VBoxContainer.new()
var title_label := Label.new()


func setup(p_profile: Profile, p_tip: HoverTip, title: String, right_margin: int) -> void:
	profile = p_profile
	data = p_profile.data
	tip = p_tip
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 24
	offset_top = 24
	offset_right = -right_margin - 24
	offset_bottom = -24
	var style := StyleBoxFlat.new()
	style.bg_color = Color("120e0b", 0.97)
	style.border_color = Color("6a5440")
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_color", Color("e8d9b0"))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	var close := Button.new()
	close.text = "Close (Esc)"
	close.pressed.connect(close_window)
	head.add_child(close)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	outer.add_child(body)
	hide()


func open() -> void:
	show()
	refresh()


func close_window() -> void:
	tip.hide()
	hide()
	closed.emit()


## Rebuilds the window's contents from the profile. Override in each window.
func refresh() -> void:
	pass


func clear_body() -> void:
	tip.hide()
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()


func changed() -> void:
	build_changed.emit()
	refresh()


static func heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color("c8a46a"))
	return l


static func rich(text: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	return r


func hover(control: Control, text_func: Callable) -> void:
	control.mouse_entered.connect(func(): tip.show_text(text_func.call()))
	control.mouse_exited.connect(func(): tip.hide())
