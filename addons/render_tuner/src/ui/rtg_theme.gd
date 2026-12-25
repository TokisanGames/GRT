extends RefCounted
## The overlay's look: its Theme, colors, line weights, icons and the
## styleboxes of its buttons, strips and section panels.

const RTGTheme = preload("res://addons/render_tuner/src/ui/rtg_theme.gd")


## The tuner's accent (the active mode, the dialog's main button, the
## highlighted dropdown item).
const ACCENT := Color(0.26, 0.48, 0.85, 0.9)
## Font size of the selector buttons (mode strips and tabs).
const SELECTOR_FONT_SIZE: int = 13
## Pixels of the heavier lines: the chevron band and the end of the compared
## sections.
const THICK_LINE: int = 3


## A copy of the default theme in RTG's look: compact tooltips, dark rounded
## dropdowns, menus and dialogs, and off switches and slider tracks that stand
## out from the dark panel. A copy, so the game's own controls keep theirs.
static func make() -> Theme:
	var theme: Theme
	# ThemeDB.get_default_theme() exists from 4.2 on (ClassDB-guarded for
	# safety); the empty-Theme fallback keeps older runtimes parse-safe.
	if ClassDB.class_has_method("ThemeDB", "get_default_theme"):
		theme = ThemeDB.get_default_theme().duplicate()
	else:
		theme = Theme.new()
	_style_tooltips(theme)
	_style_popups(theme)
	_style_toggles(theme)
	return theme


## Smaller, tighter tooltip text than the engine default, on a nearly
## opaque dark panel so it stays readable over a bright scene.
static func _style_tooltips(theme: Theme) -> void:
	var font := FontVariation.new()
	font.base_font = theme.default_font if theme.default_font != null else ThemeDB.fallback_font
	font.spacing_glyph = -1
	theme.set_font("font", "TooltipLabel", font)
	theme.set_font_size("font_size", "TooltipLabel", 13)
	var panel: StyleBoxFlat = _box_style(Color(0.05, 0.05, 0.06, 0.96), 4, Color(1.0, 1.0, 1.0, 0.16))
	panel.content_margin_left = 10.0
	panel.content_margin_right = 10.0
	panel.content_margin_top = 6.0
	panel.content_margin_bottom = 6.0
	theme.set_stylebox("panel", "TooltipPanel", panel)


## Dark rounded dropdowns, dropdown menus and dialogs with smaller text, in
## the same look as the panel's mode strips.
static func _style_popups(theme: Theme) -> void:
	# Dropdown buttons.
	var field: StyleBoxFlat = _box_style(Color(0.0, 0.0, 0.0, 0.35), 4, Color(1.0, 1.0, 1.0, 0.18))
	field.content_margin_left = 8.0
	field.content_margin_right = 6.0
	field.content_margin_top = 2.0
	field.content_margin_bottom = 2.0
	var field_hover: StyleBoxFlat = field.duplicate()
	field_hover.bg_color = Color(1.0, 1.0, 1.0, 0.08)
	for state: String in ["normal", "disabled"]:
		theme.set_stylebox(state, "OptionButton", field)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "OptionButton", field_hover)
	theme.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	# Their menus: a dark rounded list, the hovered item in the accent, no
	# radio circles on the unselected items.
	var menu: StyleBoxFlat = _box_style(Color(0.1, 0.11, 0.14, 0.98), 6, Color(1.0, 1.0, 1.0, 0.18))
	menu.set_content_margin_all(4.0)
	theme.set_stylebox("panel", "PopupMenu", menu)
	theme.set_stylebox("hover", "PopupMenu", _box_style(ACCENT, 4))
	theme.set_font_size("font_size", "PopupMenu", 13)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	theme.set_constant("v_separation", "PopupMenu", 6)
	var checked: Texture2D = theme.get_icon("radio_checked", "PopupMenu")
	if checked != null:
		var blank := Image.create(checked.get_width(), checked.get_height(), false, Image.FORMAT_RGBA8)
		theme.set_icon("radio_unchecked", "PopupMenu", ImageTexture.create_from_image(blank))
	# Dialogs: the same dark rounded panel, a quieter title, smaller text.
	var frame: StyleBox = theme.get_stylebox("embedded_border", "Window")
	if frame is StyleBoxFlat:
		var border: StyleBoxFlat = frame.duplicate()
		border.bg_color = Color(0.1, 0.11, 0.14, 0.98)
		border.border_color = Color(1.0, 1.0, 1.0, 0.18)
		border.set_border_width_all(1)
		border.set_corner_radius_all(8)
		border.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		border.shadow_size = 10
		theme.set_stylebox("embedded_border", "Window", border)
		theme.set_stylebox("embedded_unfocused_border", "Window", border)
	theme.set_font_size("title_font_size", "Window", 14)
	theme.set_color("title_color", "Window", Color(1.0, 1.0, 1.0, 0.85))
	var body := StyleBoxFlat.new()
	body.bg_color = Color(0.1, 0.11, 0.14, 0.0)
	body.content_margin_left = 16.0
	body.content_margin_right = 16.0
	body.content_margin_top = 10.0
	body.content_margin_bottom = 12.0
	theme.set_stylebox("panel", "AcceptDialog", body)
	theme.set_constant("buttons_separation", "AcceptDialog", 12)
	theme.set_constant("buttons_min_width", "AcceptDialog", 90)


## Off switches, empty checkboxes and slider tracks that stand out from the
## dark panel (the default theme draws them almost in the panel's color).
static func _style_toggles(theme: Theme) -> void:
	var switch_off: Texture2D = theme.get_icon("unchecked", "CheckButton")
	if switch_off != null:
		var size: Vector2i = Vector2i(switch_off.get_size())
		var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		var half: Vector2 = Vector2(size) * 0.5
		var knob_radius: float = half.y - 3.0
		var knob: Vector2 = Vector2(half.y, half.y)
		for y: int in size.y:
			for x: int in size.x:
				var p: Vector2 = Vector2(x, y) + Vector2(0.5, 0.5)
				var track: float = _rounded_rect_distance(p, half, half - Vector2(1.0, 1.0), half.y - 1.0)
				var color: Color = Color(1.0, 1.0, 1.0, 0.22 * clampf(0.5 - track, 0.0, 1.0))
				var dot: float = clampf(0.5 - (p.distance_to(knob) - knob_radius), 0.0, 1.0)
				color = color.blend(Color(1.0, 1.0, 1.0, 0.9 * dot))
				image.set_pixel(x, y, color)
		theme.set_icon("unchecked", "CheckButton", ImageTexture.create_from_image(image))
	var box_off: Texture2D = theme.get_icon("unchecked", "CheckBox")
	if box_off != null:
		var size: Vector2i = Vector2i(box_off.get_size())
		var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		var half: Vector2 = Vector2(size) * 0.5
		for y: int in size.y:
			for x: int in size.x:
				var p: Vector2 = Vector2(x, y) + Vector2(0.5, 0.5)
				var d: float = _rounded_rect_distance(p, half, half - Vector2(2.5, 2.5), 3.0)
				var fill: float = clampf(0.5 - d, 0.0, 1.0)
				var edge: float = clampf(0.75 - absf(d + 0.75), 0.0, 1.0)
				var color: Color = Color(1.0, 1.0, 1.0, 0.08 * fill)
				color = color.blend(Color(1.0, 1.0, 1.0, 0.6 * edge))
				image.set_pixel(x, y, color)
		theme.set_icon("unchecked", "CheckBox", ImageTexture.create_from_image(image))
	var track: StyleBox = theme.get_stylebox("slider", "HSlider")
	if track is StyleBoxFlat:
		var lighter: StyleBoxFlat = track.duplicate()
		lighter.bg_color = Color(1.0, 1.0, 1.0, 0.16)
		theme.set_stylebox("slider", "HSlider", lighter)


## Signed distance from `p` to a rounded rectangle (negative inside).
static func _rounded_rect_distance(p: Vector2, center: Vector2, half: Vector2, radius: float) -> float:
	var q: Vector2 = (p - center).abs() - half + Vector2(radius, radius)
	return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - radius


static func _box_style(color: Color, radius: int, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(1)
	return style


## The path of one of the editor icons copied into shared/icons (the editor's
## own icons don't exist in a running game).
static func icon_path(icon_name: String) -> String:
	return (RTGTheme as Script).resource_path.get_base_dir().path_join(
			"../../shared/icons/%s.svg" % icon_name).simplify_path()


## One of those icons, loaded.
static func icon(icon_name: String) -> Texture2D:
	return load(icon_path(icon_name)) as Texture2D


## The darker panel under a section's rows.
static func section_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.22)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 6.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


## The mode strip's rounded frame.
static func strip_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.35)
	style.border_color = Color(1.0, 1.0, 1.0, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(2.0)
	return style


## Mode strip buttons: flat text, the active member a filled pill.
static func style_mode_button(button: Button, pad: float = 6.0) -> void:
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = pad
	empty.content_margin_right = pad
	empty.content_margin_top = 3.0
	empty.content_margin_bottom = 3.0
	var hover: StyleBoxFlat = pill(Color(1.0, 1.0, 1.0, 0.08), pad)
	var active: StyleBoxFlat = pill(ACCENT, pad)
	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("hover_pressed", active)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.7))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", SELECTOR_FONT_SIZE)


static func pill(color: Color, pad: float = 6.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


## An icon button that looks flat until hovered.
static func style_icon_button(button: Button) -> void:
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(3.0)
	var hover: StyleBoxFlat = pill(Color(1.0, 1.0, 1.0, 0.14), 3.0)
	var pressed: StyleBoxFlat = pill(Color(1.0, 1.0, 1.0, 0.24), 3.0)
	for box: StyleBoxFlat in [hover, pressed]:
		box.content_margin_top = 3.0
		box.content_margin_bottom = 3.0
	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("icon_normal_color", Color(1.0, 1.0, 1.0, 0.7))
	button.add_theme_color_override("icon_hover_color", Color.WHITE)
	button.add_theme_color_override("icon_pressed_color", Color.WHITE)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## A dialog button in the accent color.
static func accent_button(button: Button) -> void:
	var accent: StyleBoxFlat = pill(ACCENT)
	accent.content_margin_top = 4.0
	accent.content_margin_bottom = 4.0
	var accent_hover: StyleBoxFlat = accent.duplicate()
	accent_hover.bg_color = ACCENT.lightened(0.15)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("normal", accent)
	button.add_theme_stylebox_override("hover", accent_hover)
	button.add_theme_stylebox_override("pressed", accent_hover)


## Draws `sep` as a heavier line than the theme's, or (`thick` false) as the
## theme's own again.
static func set_thick(sep: HSeparator, thick: bool) -> void:
	if not thick:
		sep.remove_theme_stylebox_override("separator")
		sep.remove_theme_constant_override("separation")
		return
	var line: StyleBoxLine = ThemeDB.get_default_theme().get_stylebox(&"separator", &"HSeparator").duplicate()
	line.thickness = THICK_LINE
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", THICK_LINE + 4)


## White text on a button that holds values, grey on an empty one.
static func set_has_data(button: Button, has_data: bool) -> void:
	button.add_theme_color_override("font_color",
			Color(1.0, 1.0, 1.0, 0.95 if has_data else 0.3))
