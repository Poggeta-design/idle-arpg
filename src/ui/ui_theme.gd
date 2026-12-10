class_name UiTheme
extends RefCounted
## The game's look for every menu. The default "glass" look uses translucent
## dark panels whose edges differ by role (windows, wells, tooltips, buttons,
## slots), an ember accent, and Alegreya Sans (SIL OFL, assets/fonts).

const GOLD := Color("d8b26a")
const GOLD_DIM := Color("9a7a48")
const TEXT := Color("e8dcc0")
const MUTED := Color("9a8c78")
const FAINT := Color("6a5e50")
const GOOD := Color("7ee07a")
const BAD := Color("ff6655")
const BLOOD := Color("c8463c")
## Ember orange: hover and selection highlights in the glass look.
const ACCENT := Color("e0954a")

static var _theme: Theme
static var _fonts := {}
## Which look to use: "obsidian" (flat and minimal), "gilded" (dark with
## gold trim) or "glass" (translucent and modern). Override with the
## UI_STYLE environment variable for comparisons.
static var style := "glass"


static func current_style() -> String:
	var env := OS.get_environment("UI_STYLE")
	return env if env != "" else style


static func _flat(bg: Color, border: Color, width := 1, radius := 2, margin := 8, shadow := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(margin)
	b.anti_aliasing = radius > 0
	if shadow > 0:
		b.shadow_color = Color(0, 0, 0, 0.55)
		b.shadow_size = shadow
	return b


## The style boxes every screen uses, by role.
static func box(kind: String) -> StyleBox:
	match current_style():
		"gilded":
			match kind:
				"panel": return _flat(Color("130f0b", 0.98), Color("a07c44"), 2, 0, 16, 10)
				"inset": return _flat(Color("0a0807"), Color("3e3020"), 1, 0, 8)
				"tooltip": return _flat(Color("0d0a08", 0.98), Color("c09a58"), 2, 0, 0, 12)
				"button": return _flat(Color("2a1f15"), Color("8a6a3a"), 1, 0, 6)
				"button_hover": return _flat(Color("2e2318"), Color("c9a05a"), 1, 0, 6)
				"button_pressed": return _flat(Color("17120d"), Color("e8c27a"), 1, 0, 6)
				"button_disabled": return _flat(Color("15110e"), Color("2e2519"), 1, 0, 6)
				"slot": return _flat(Color("0b0907"), Color("6a5230"), 1, 0, 6)
				"slot_hover": return _flat(Color("15110c"), Color("e8c27a"), 1, 0, 6)
		"glass":
			# Each role has its own edge: windows a soft bright rim and deep
			# shadow, wells a faint recessed rim on darker glass, tooltips a
			# rim in the item's colour, buttons and slots light up in ember.
			match kind:
				"panel": return _flat(Color(0.055, 0.06, 0.07, 0.87), Color(1, 1, 1, 0.14), 1, 12, 18, 22)
				"inset": return _flat(Color(0, 0, 0, 0.32), Color(1, 1, 1, 0.06), 1, 8, 8)
				"tooltip": return _flat(Color(0.05, 0.05, 0.06, 0.96), Color(1, 1, 1, 0.22), 1, 8, 0, 16)
				"button": return _flat(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.11), 1, 6, 7)
				"button_hover": return _flat(Color(1, 1, 1, 0.10), Color(ACCENT, 0.55), 1, 6, 7)
				"button_pressed": return _flat(Color(ACCENT, 0.20), Color(ACCENT, 0.9), 1, 6, 7)
				"button_disabled": return _flat(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.05), 1, 6, 7)
				"slot": return _flat(Color(0, 0, 0, 0.30), Color(1, 1, 1, 0.07), 1, 8, 6)
				"slot_hover": return _flat(Color(1, 1, 1, 0.07), Color(ACCENT, 0.8), 1, 8, 6)
	# obsidian
	match kind:
		"panel": return _flat(Color("0f0d0c", 0.97), Color("3a322a"), 1, 2, 16, 8)
		"inset": return _flat(Color("090807"), Color("252019"), 1, 2, 8)
		"tooltip": return _flat(Color("0b0a09", 0.98), Color("5a4a36"), 1, 2, 0, 12)
		"button": return _flat(Color("1b1714"), Color("332b24"), 1, 2, 6)
		"button_hover": return _flat(Color("241e1a"), Color("8a6d45"), 1, 2, 6)
		"button_pressed": return _flat(Color("14110f"), Color("c9a46a"), 1, 2, 6)
		"button_disabled": return _flat(Color("131110"), Color("1f1b17"), 1, 2, 6)
		"slot": return _flat(Color("0c0a09"), Color("2e2722"), 1, 2, 6)
		"slot_hover": return _flat(Color("161210"), Color("c9a46a"), 1, 2, 6)
	return _flat(Color.BLACK, Color.GRAY)


static func font(name: String) -> Font:
	if name == "title" and current_style() == "glass":
		name = "bold"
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


static func panel() -> StyleBox:
	return box("panel")


static func inset() -> StyleBox:
	return box("inset")


## A tooltip frame; pass a colour to rim it in the item's rarity colour.
static func tooltip_box(rim := Color(0, 0, 0, 0)) -> StyleBox:
	var b := box("tooltip")
	if rim.a > 0.0 and b is StyleBoxFlat and current_style() == "glass":
		(b as StyleBoxFlat).border_color = Color(rim, 0.6)
	return b


## Corner rounding used by bars and small frames in the current look.
static func radius() -> int:
	return 6 if current_style() == "glass" else 2


## Thin line colour for dividers and separators.
static func line_color() -> Color:
	return Color(1, 1, 1, 0.09) if current_style() == "glass" else Color(GOLD_DIM, 0.45)


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 17

	for type in ["Button", "OptionButton", "MenuButton"]:
		var normal := box("button")
		normal.content_margin_left = 10
		normal.content_margin_right = 10
		t.set_stylebox("normal", type, normal)
		var hover := box("button_hover")
		hover.content_margin_left = 10
		hover.content_margin_right = 10
		t.set_stylebox("hover", type, hover)
		var pressed := box("button_pressed")
		pressed.content_margin_left = 10
		pressed.content_margin_right = 10
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		var disabled := box("button_disabled")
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

	var popup := box("tooltip")
	popup.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", popup)
	var popup_hover := StyleBoxFlat.new()
	popup_hover.bg_color = Color(ACCENT, 0.16) if current_style() == "glass" else Color("3a2c1e")
	popup_hover.border_color = ACCENT if current_style() == "glass" else GOLD_DIM
	popup_hover.border_width_left = 2
	popup_hover.set_corner_radius_all(radius())
	t.set_stylebox("hover", "PopupMenu", popup_hover)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("fff0c8"))
	t.set_font("font", "PopupMenu", font("body"))

	var line := box("inset")
	line.set_content_margin_all(6)
	t.set_stylebox("normal", "LineEdit", line)
	t.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("caret_color", "LineEdit", GOLD)

	var sep := StyleBoxLine.new()
	sep.color = line_color()
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)

	for bar in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0, 0, 0, 0.35)
		track.set_content_margin_all(3)
		var grab := StyleBoxFlat.new()
		grab.bg_color = Color(1, 1, 1, 0.14) if current_style() == "glass" else Color("5a4630")
		grab.set_corner_radius_all(3)
		var grab_hi: StyleBoxFlat = grab.duplicate()
		grab_hi.bg_color = Color(ACCENT, 0.6) if current_style() == "glass" else Color("8a6a40")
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
	bg.set_corner_radius_all(radius())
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
	box.add_child(title(text, 14, Color("c9a77a") if current_style() == "glass" else GOLD_DIM))
	var right := HSeparator.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(right)
	return box
