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
	var style := UiTheme.panel()
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 16
	style.content_margin_bottom = 18
	add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	title_label.text = title
	title_label.add_theme_font_override("font", UiTheme.font("title"))
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", UiTheme.GOLD)
	title_label.add_theme_constant_override("outline_size", 6)
	title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_label)
	var close := Button.new()
	close.text = "✕  Close"
	close.tooltip_text = "Esc also closes windows"
	close.pressed.connect(close_window)
	head.add_child(close)
	var rule := HSeparator.new()
	outer.add_child(rule)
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
	return UiTheme.title(text, 16, UiTheme.GOLD)


static func rich(text: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	return r


func hover(control: Control, text_func: Callable) -> void:
	control.mouse_entered.connect(func():
		var r = text_func.call()
		if r is Array:
			tip.show_cards(r)
		else:
			tip.show_text(r))
	control.mouse_exited.connect(func(): tip.hide())
