class_name HoverTip
extends HBoxContainer
## A tooltip that follows the mouse. show_text() shows plain BBCode,
## show_cards() shows ARPG-style item cards side by side (for comparisons).
##
## A card is a dictionary: {"title", "color" (rarity colour), "subtitle",
## "body" (BBCode), "tag" (small label above the card, such as "Equipped")}.

const HEADER_BG := {
	"normal": Color("2e2924"),
	"magic": Color("1c2650"),
	"rare": Color("4a3a10"),
	"gem": Color("10403a"),
	"unique": Color("4a2810"),
	"passive": Color("2a2016"),
	"notable": Color("43340f"),
	"keystone": Color("4a1a10"),
}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	add_theme_constant_override("separation", 8)
	hide()


func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()


func show_text(text: String) -> void:
	show_cards([{"body": text}])


func show_cards(cards: Array) -> void:
	_clear()
	for c in cards:
		add_child(_card(c))
	show()
	reset_size()


func _card(c: Dictionary) -> Control:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	if c.get("tag", "") != "":
		var tag := Label.new()
		tag.text = c["tag"]
		tag.add_theme_font_override("font", UiTheme.font("title"))
		tag.add_theme_font_size_override("font_size", 12)
		tag.add_theme_color_override("font_color", UiTheme.MUTED)
		tag.add_theme_constant_override("outline_size", 4)
		tag.add_theme_color_override("font_outline_color", Color.BLACK)
		col.add_child(tag)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UiTheme.tooltip_box(c.get("color", Color(0, 0, 0, 0)) if c.get("title", "") != "" else Color(0, 0, 0, 0)))
	col.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 0)
	panel.add_child(inner)
	if c.get("title", "") != "":
		var head := PanelContainer.new()
		var hs := StyleBoxFlat.new()
		hs.bg_color = HEADER_BG.get(c.get("kind", "normal"), HEADER_BG["normal"])
		hs.border_color = Color(c.get("color", UiTheme.GOLD), 0.6)
		hs.border_width_bottom = 1
		hs.corner_radius_top_left = UiTheme.radius() + 1
		hs.corner_radius_top_right = UiTheme.radius() + 1
		hs.anti_aliasing = true
		hs.content_margin_left = 14
		hs.content_margin_right = 14
		hs.content_margin_top = 6
		hs.content_margin_bottom = 6
		head.add_theme_stylebox_override("panel", hs)
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", -2)
		head.add_child(hv)
		var t := UiTheme.title(c["title"], 17, c.get("color", UiTheme.GOLD))
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hv.add_child(t)
		if c.get("subtitle", "") != "":
			var s := Label.new()
			s.text = c["subtitle"]
			s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			s.add_theme_font_size_override("font_size", 14)
			s.add_theme_color_override("font_color", UiTheme.MUTED)
			hv.add_child(s)
		inner.add_child(head)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12 if side in ["left", "right"] else 8)
	inner.add_child(margin)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.scroll_active = false
	label.add_theme_font_size_override("normal_font_size", 16)
	label.add_theme_font_size_override("bold_font_size", 16)
	label.text = c.get("body", "")
	margin.add_child(label)
	return col


func _process(_delta: float) -> void:
	if not visible:
		return
	var vp := get_viewport_rect().size
	var p := get_global_mouse_position() + Vector2(18, 18)
	if p.x + size.x > vp.x:
		p.x = get_global_mouse_position().x - size.x - 12
	if p.y + size.y > vp.y:
		p.y = vp.y - size.y - 4
	p.x = maxf(4.0, p.x)
	p.y = maxf(4.0, p.y)
	global_position = p
