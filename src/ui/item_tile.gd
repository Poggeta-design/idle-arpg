class_name ItemTile
extends Button
## A square item slot: framed icon, rarity glow, an upgrade arrow and a
## "new" dot. Used for the equipment doll and the inventory grid.

var item: Dictionary = {}
var slot := ""
var upgrade := false
var is_new := false
var empty_label := ""


func _init(p_size := 60.0) -> void:
	custom_minimum_size = Vector2(p_size, p_size)
	focus_mode = Control.FOCUS_NONE
	expand_icon = true
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_theme_stylebox_override("normal", UiTheme.box("slot"))
	add_theme_stylebox_override("hover", UiTheme.box("slot_hover"))
	add_theme_stylebox_override("pressed", UiTheme.box("slot_hover"))
	add_theme_stylebox_override("disabled", UiTheme.box("slot"))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func set_item(p_item: Dictionary, p_slot: String) -> void:
	item = p_item
	slot = p_slot
	icon = Art.item(p_slot)
	if item.is_empty():
		modulate = Color(1, 1, 1, 1)
		self_modulate = Color(1, 1, 1, 1)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if item.is_empty():
		# A dim silhouette of what belongs here.
		var t := Art.item(slot)
		if t != null:
			draw_texture_rect(t, r.grow(-10), false, Color(0.25, 0.22, 0.2, 0.55))
		if empty_label != "":
			var f := UiTheme.font("body")
			var w := f.get_string_size(empty_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(f, Vector2((size.x - w) / 2.0, size.y - 5), empty_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiTheme.FAINT)
		return
	var col := Color(TextFormat.RARITY_COLORS.get(item.get("rarity", "normal"), "#ffffff"))
	# Rarity glow behind the edges.
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(col, 0.10)
	frame.border_color = Color(col, 0.75)
	frame.set_border_width_all(2 if UiTheme.radius() > 2 else 1)
	frame.set_corner_radius_all(UiTheme.radius())
	frame.anti_aliasing = true
	draw_style_box(frame, r.grow(-3))
	if upgrade:
		var g := UiTheme.GOOD
		var pts := PackedVector2Array([Vector2(size.x - 14, 4), Vector2(size.x - 4, 16), Vector2(size.x - 24, 16)])
		draw_colored_polygon(pts, Color.BLACK)
		var inner := PackedVector2Array([Vector2(size.x - 14, 6), Vector2(size.x - 7, 15), Vector2(size.x - 21, 15)])
		draw_colored_polygon(inner, g)
	if is_new:
		draw_circle(Vector2(8, 8), 4.0, Color.BLACK)
		draw_circle(Vector2(8, 8), 3.0, UiTheme.GOLD)
