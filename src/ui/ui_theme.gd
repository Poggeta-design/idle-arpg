class_name UiTheme
extends RefCounted
## The game's look for every menu: carved stone panels with gold trim,
## a gothic title font (Cinzel) and a readable body font (Alegreya Sans).
## Textures come from tools/make_ui_art.py, fonts are SIL OFL (assets/fonts).

const GOLD := Color("d8b26a")
const GOLD_DIM := Color("9a7a48")
const TEXT := Color("e8dcc0")
const MUTED := Color("9a8c78")
const FAINT := Color("6a5e50")
const GOOD := Color("7ee07a")
const BAD := Color("ff6655")
const BLOOD := Color("c8463c")

static var _theme: Theme
static var _fonts := {}


static func font(name: String) -> Font:
	if _fonts.has(name):
		return _fonts[name]
	var path: String = {
		"title": "res://assets/fonts/Cinzel.ttf",
		"body": "res://assets/fonts/AlegreyaSans-Regular.ttf",
		"bold": "res://assets/fonts/AlegreyaSans-Bold.ttf",
	}[name]
	var f: Font = ThemeDB.fallback_font
	if ResourceLoader.exists(path):
		var loaded: FontFile = load(path)
		var fv := FontVariation.new()
		fv.base_font = loaded
		# Symbols such as ▲ ◆ ☠ come from the default font.
		fv.fallbacks = [ThemeDB.fallback_font]
		if name == "title":
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		f = fv
	_fonts[name] = f
	return f


static func tex_box(path: String, margin: int, content: int) -> StyleBox:
	var t := Art.tex(path)
	if t == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color("16110e")
		flat.border_color = GOLD_DIM
		flat.set_border_width_all(1)
		flat.set_content_margin_all(content)
		return flat
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.set_content_margin_all(content)
	return sb


static func panel() -> StyleBox:
	return tex_box("res://assets/ui/panel.png", 8, 16)


static func inset() -> StyleBox:
	return tex_box("res://assets/ui/inset.png", 4, 8)


static func tooltip_box() -> StyleBox:
	return tex_box("res://assets/ui/tooltip.png", 4, 0)


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 17

	for type in ["Button", "OptionButton", "MenuButton"]:
		var normal := tex_box("res://assets/ui/button.png", 4, 6)
		normal.content_margin_left = 10
		normal.content_margin_right = 10
		t.set_stylebox("normal", type, normal)
		var hover := tex_box("res://assets/ui/button_hover.png", 4, 6)
		hover.content_margin_left = 10
		hover.content_margin_right = 10
		t.set_stylebox("hover", type, hover)
		var pressed := tex_box("res://assets/ui/button_pressed.png", 4, 6)
		pressed.content_margin_left = 10
		pressed.content_margin_right = 10
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		var disabled := tex_box("res://assets/ui/button_disabled.png", 4, 6)
		disabled.content_margin_left = 10
		disabled.content_margin_right = 10
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color("fff0c8"))
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_hover_pressed_color", type, GOLD)
		t.set_color("font_disabled_color", type, FAINT)
		t.set_font("font", type, font("bold"))
		t.set_font_size("font_size", type, 16)

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color.BLACK)
	for type in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color("fff0c8"))
		t.set_color("font_pressed_color", type, TEXT)
		t.set_stylebox("normal", type, StyleBoxEmpty.new())
		t.set_stylebox("hover", type, StyleBoxEmpty.new())
		t.set_stylebox("pressed", type, StyleBoxEmpty.new())
		t.set_stylebox("focus", type, StyleBoxEmpty.new())

	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("panel", "Panel", panel())

	var popup := tex_box("res://assets/ui/inset.png", 4, 6)
	t.set_stylebox("panel", "PopupMenu", popup)
	var popup_hover := StyleBoxFlat.new()
	popup_hover.bg_color = Color("3a2c1e")
	popup_hover.border_color = GOLD_DIM
	popup_hover.border_width_left = 2
	t.set_stylebox("hover", "PopupMenu", popup_hover)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("fff0c8"))
	t.set_font("font", "PopupMenu", font("body"))

	var line := tex_box("res://assets/ui/inset.png", 4, 6)
	t.set_stylebox("normal", "LineEdit", line)
	t.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", GOLD)

	var sep := StyleBoxLine.new()
	sep.color = Color(GOLD_DIM, 0.45)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)

	for bar in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0, 0, 0, 0.35)
		track.set_content_margin_all(3)
		var grab := StyleBoxFlat.new()
		grab.bg_color = Color("5a4630")
		grab.set_corner_radius_all(3)
		var grab_hi: StyleBoxFlat = grab.duplicate()
		grab_hi.bg_color = Color("8a6a40")
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("grabber", bar, grab)
		t.set_stylebox("grabber_highlight", bar, grab_hi)
		t.set_stylebox("grabber_pressed", bar, grab_hi)

	t.set_font("normal_font", "RichTextLabel", font("body"))
	t.set_font("bold_font", "RichTextLabel", font("bold"))
	t.set_color("default_color", "RichTextLabel", TEXT)

	var tip := tooltip_box()
	tip.set_content_margin_all(8)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("1a1310")
	bg.set_corner_radius_all(2)
	t.set_stylebox("background", "ProgressBar", bg)
	_theme = t
	return t


## A gold title label in the gothic font.
static func title(text: String, size := 20, color := GOLD) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font("title"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	return l


## A thin ornamental divider with a title in the middle.
static func divider(text: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var left := HSeparator.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(left)
	box.add_child(title(text, 14, GOLD_DIM))
	var right := HSeparator.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(right)
	return box
