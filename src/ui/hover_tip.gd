class_name HoverTip
extends PanelContainer
## A tooltip that follows the mouse. Call show_text() on hover, hide() on exit.

var label := RichTextLabel.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0c0907", 0.97)
	style.border_color = Color("6a5440")
	style.set_border_width_all(1)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	label.bbcode_enabled = true
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.scroll_active = false
	add_child(label)
	hide()


func show_text(text: String) -> void:
	label.text = text
	show()
	reset_size()


func _process(_delta: float) -> void:
	if not visible:
		return
	var vp := get_viewport_rect().size
	var p := get_global_mouse_position() + Vector2(18, 18)
	if p.x + size.x > vp.x:
		p.x = get_global_mouse_position().x - size.x - 12
	if p.y + size.y > vp.y:
		p.y = vp.y - size.y - 4
	global_position = p
