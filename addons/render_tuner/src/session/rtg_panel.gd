class_name RTGPanel
extends PanelContainer
## Right-hand settings panel. Generic by design: it renders whatever the
## settings schema exposes — sections in priority order, each optionally with
## sub-scopes (a selector switching which scope's rows are visible) and
## optional gate rows (a section's enable toggle collapsing its settings while
## disabled). It knows no parameter names and no section names; all of that
## lives in the engine interfaces and the section registry. Family sections
## (Ambient Occlusion) bind their selector to the effects model, so selecting
## a member also activates it. Clicking a value row's label resets it to the
## default; a row whose value differs from that default shows its label in
## italics.

var _effects: RTGEffects
var _toggles: RTGSceneToggles
var _settings: RTGSettings
var _prefs: RTGPrefs
var _camera: Camera3D
## The Camera FOV slider: it drives the fly camera only.
var _fov_slider: HSlider
var _sun: DirectionalLight3D
## The sun's rotation at setup time doubles as each slider's reset default.
var _sun_home_azimuth: float = -32.0
var _sun_home_elevation: float = 75.0
var _box: VBoxContainer
## Family section renderers, keyed by section id — there can be more than one
## family section (Ambient Occlusion, Global Illumination), each with its own
## selector and rows container: {meta, rows_box, buttons, hint}. A family's
## selection change rebuilds every section rendering that family.
var _family_sections: Dictionary = {}
## Scoped (non-family) section renderers: section id -> {rows_box: VBoxContainer}.
## Rebuilt when the section's selected scope changes.
var _scoped_rows: Dictionary = {}
var _scene_box: VBoxContainer
## Holds the sun sliders so they can be created later if the host replaces its
## light after the panel was built.
var _light_box: VBoxContainer
var _sun_azimuth: HSlider
var _sun_elevation: HSlider
## Branding row: title + the X close button.
var _title_row: HBoxContainer
var _title_label: RichTextLabel
var _close_button: Button
## Holds the HUD (RTGHud.dock()) under the title, outside the scroll view.
var monitor_slot: HBoxContainer
## Under the monitors: Autosave, Save and the scene the Scene layers are for.
var _session_bar: HBoxContainer
var _autosave_check: CheckButton
var _save_button: Button
var _scene_label: Label
var _clear_compare_button: Button
var _clear_scene_button: Button
var _clear_global_button: Button
## Section id -> {"layers": {"global": Button, "scene": Button},
## "slots": {slot: Button}, "clear": Button}: the header controls.
var _layer_controls: Dictionary = {}
## The comparison's slot strip under the session bar (shown while sections
## are compared): slot -> {"button": Button, "time": Label}.
var _compare_bar: PanelContainer
var _compare_slots: Dictionary = {}
## The compared sections, moved here at the top of the list.
var _compare_box: VBoxContainer
## Section id -> {"section": its VBox, "sep": the line above it}, in panel order.
var _section_nodes: Dictionary = {}
## Asks before a section's "!" clears its selected layer.
## A section's reset dialog: Clear Scene with Scene selected; Clear RTG or
## Set to Defaults with Global.
var _clear_layer_dialog: ConfirmationDialog
var _clear_layer_scene: Button
var _clear_layer_global: Button
var _clear_layer_defaults: Button
var _clear_layer_section: String = ""
## "!" Clear All RTG Settings button and its confirmation.
var _clear_all_button: Button
var _clear_all_dialog: ConfirmationDialog
## The tuner session this panel belongs to (set via setup_tuner()).
var _tuner: RTGTuner
var _hotkey_button: Button
## Container the tuning sections are built into: `_box` itself, or the
## content of a collapsible while it is being filled.
var _sections_parent: VBoxContainer
## The RTG Settings section at the top: its session options (filled by
## setup_tuner()) above the Scene and Scopes groups.
var _rtg_options: VBoxContainer
## RTG's own settings: a drawer in the title bar under the chevron line that
## opens and closes it.
var _rtg_scroll: ScrollContainer
var _rtg_drawer: PanelContainer
var _rtg_chevron: Button
var _scopes_box: VBoxContainer
var _toggle_checks: Dictionary = {}  # "textures"/"lighting"/"sky" -> CheckButton
## Refresh closures for the schema rows: {widget: Control, refresh: Callable}.
## Called (with stale entries pruned) whenever restored state arrives, so
## rows built before the autoload's startup restore show the real values.
var _row_refreshers: Array[Dictionary] = []
## While building a persistent section its rows register refreshers; family
## and scope row groups are rebuilt wholesale instead.
var _persistent_rows: bool = false
## Every rendered setting row: {source, key, label: RichTextLabel}. Drives the
## italic "not at its default" label.
var _row_states: Array[Dictionary] = []
## Schema section headers: section id -> {header: Button, meta}. A header is
## italic while any of its section's rows is off its default.
var _section_headers: Dictionary = {}

## Modules referenced by the note when their directory is not installed.
const KNOWN_MODULES: Array[String] = ["xegtao", "cortao"]

## Node name suffix per control class: every node RTG builds is named
## "<What><Type>" (SaveScopeHBox, GlowExpandButton) so the live tree is
## readable in the remote inspector.
const _TYPE_SUFFIX: Dictionary = {
	"HBoxContainer": "HBox", "VBoxContainer": "VBox", "GridContainer": "Grid",
	"MarginContainer": "Margin", "ScrollContainer": "Scroll",
	"Label": "Label", "RichTextLabel": "Label", "Button": "Button",
	"CheckButton": "Check", "OptionButton": "Option", "HSlider": "Slider",
	"ColorPickerButton": "ColorPicker", "HSeparator": "Separator",
	"ConfirmationDialog": "Dialog", "PanelContainer": "Panel",
	"VSeparator": "Separator",
}

## Font size of the selector buttons (mode strips and tabs).
const SELECTOR_FONT_SIZE: int = 13
## Pixels of the heavier lines: the chevron band and the end of the compared
## sections.
const THICK_LINE: int = 3
## Marks the label of a setting read only at startup; the legend under the
## sections says what it means.
const RESTART_MARK: String = "*"
const RESTART_TEXT: String = "Project setting: saved to project.godot and applied on the next engine restart."
## The settings section whose rows (the debug views) render in the Scene
## subsection, beside the texture / lighting / sky / color toggles.
const DEBUG_SECTION: String = "debug"


func _ready() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	# Full height; the extra right offset keeps breathing room between the
	# content and the screen edge.
	offset_left = -400.0
	offset_right = 0.0
	offset_top = 0.0
	offset_bottom = 0.0
	# A row wider than the panel must push it left, never off the screen edge.
	grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var margin: MarginContainer = named(MarginContainer.new(), "Panel")
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin, true)

	# The title bar sits above the scroll view, so it never scrolls away.
	var frame: VBoxContainer = named(VBoxContainer.new(), "Panel Frame")
	frame.add_theme_constant_override("separation", 6)
	margin.add_child(frame, true)

	# Title row: branding + close button (the button only works once
	# setup_tuner() hands the panel its session).
	_title_row = named(HBoxContainer.new(), "Title")
	_title_row.add_theme_constant_override("separation", 8)
	frame.add_child(_title_row, true)
	# The performance monitors dock here while the panel is shown.
	monitor_slot = named(HBoxContainer.new(), "Monitors")
	frame.add_child(monitor_slot, true)
	# Autosave, Save and the scene name, filled in by setup_tuner().
	_session_bar = named(HBoxContainer.new(), "Session")
	_session_bar.add_theme_constant_override("separation", 4)
	frame.add_child(_session_bar, true)
	_build_rtg_drawer(frame)

	var scroll: ScrollContainer = named(ScrollContainer.new(), "Panel")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(scroll, true)

	_box = named(VBoxContainer.new(), "Panel")
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_box, true)
	_title_label = named(RichTextLabel.new(), "Title")
	_title_label.bbcode_enabled = true
	# [center] rather than horizontal_alignment, which RichTextLabel only has
	# since Godot 4.5.
	_title_label.text = "[center][img=20x20]%s[/img] [b]Render Tuner[/b]" \
			% icon_path("Camera3D")
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.fit_content = true
	_title_label.scroll_active = false
	_title_label.add_theme_font_size_override("normal_font_size", 16)
	_title_label.add_theme_font_size_override("bold_font_size", 22)
	_title_row.add_child(_title_label, true)
	_close_button = named(Button.new(), "Close")
	_close_button.icon = _icon("GuiClose")
	_style_icon_button(_close_button)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.tooltip_text = "Close RTG"
	_close_button.pressed.connect(func() -> void:
		if _tuner != null:
			_tuner.request_close()
	)
	_title_row.add_child(_close_button, true)
	_sections_parent = _box


## The path of one of the editor icons copied into shared/icons (the editor's
## own icons don't exist in a running game).
func icon_path(icon: String) -> String:
	return get_script().resource_path.get_base_dir().path_join("../../shared/icons/%s.svg" % icon).simplify_path()


func _icon(icon: String) -> Texture2D:
	return load(icon_path(icon)) as Texture2D


## Gives a row's control and its label the same tooltip (a label passes
## clicks on, but still shows the tip). Parts with a tip of their own keep it.
static func _tip(control: Control, text: String) -> void:
	control.tooltip_text = text
	var row: Node = control.get_parent()
	if not (row is HBoxContainer):
		return
	for child: Node in row.get_children():
		if child is Control and child != control and (child as Control).tooltip_text.is_empty():
			var other: Control = child
			other.tooltip_text = text
			if other.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				other.mouse_filter = Control.MOUSE_FILTER_PASS


## An icon button that looks flat until hovered.
static func _style_icon_button(button: Button) -> void:
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(3.0)
	var hover: StyleBoxFlat = _pill(Color(1.0, 1.0, 1.0, 0.14), 3.0)
	var pressed: StyleBoxFlat = _pill(Color(1.0, 1.0, 1.0, 0.24), 3.0)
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


func setup(effects: RTGEffects, toggles: RTGSceneToggles, camera: Camera3D,
		sun: DirectionalLight3D, settings: RTGSettings) -> void:
	_effects = effects
	_toggles = toggles
	_settings = settings
	_camera = camera
	_sun = sun if is_instance_valid(sun) else null
	if _sun != null:
		_sun_home_azimuth = _sun.rotation_degrees.y
		_sun_home_elevation = -_sun.rotation_degrees.x
	effects.selection_changed.connect(_on_family_selection_changed)
	toggles.feature_state_changed.connect(_refresh_toggles)
	effects.state_restored.connect(_on_effects_restored)
	_settings.state_restored.connect(_refresh_rows)
	_settings.settings_changed.connect(_update_row_states)

	_build_rtg_settings()
	# The schema sections, in registry priority order — all collapsed at
	# startup; the operator opens what they need. This panel has no idea what
	# any section contains.
	_persistent_rows = true
	_compare_box = named(VBoxContainer.new(), "Compare")
	_compare_box.add_theme_constant_override("separation", 6)
	_compare_box.visible = false
	_box.add_child(_compare_box, true)
	for meta: Dictionary in _settings.sections():
		if meta["id"] == DEBUG_SECTION or not _settings.section_available(meta["id"]):
			continue
		var sep: HSeparator = _add_separator()
		var box: VBoxContainer = _collapsible(meta["name"], true)
		_section_nodes[meta["id"]] = {"section": box.get_meta("section"), "sep": sep}
		_section_headers[meta["id"]] = {"header": box.get_meta("header"),
				"row": box.get_meta("header_row"), "meta": meta}
		if not meta["family"].is_empty():
			_build_family_section(box, meta)
		else:
			_build_section(box, meta)
	_persistent_rows = false
	_build_restart_legend()
	_build_module_note()
	_update_section_headers()
	_tidy_separators()


## Hands the panel its session: brands the title with the autoload version,
## adds the X close target, the Tuner settings section (top of the panel) and
## the keyboard-command footer. Called by RTGTuner right after setup().
func setup_tuner(tuner: RTGTuner) -> void:
	_tuner = tuner
	_settings = tuner.autoload.settings
	_prefs = tuner.autoload.prefs
	_title_label.text += "   v" + _tuner.autoload.version
	_close_button.visible = true
	_build_clear_all()
	_build_session_bar()
	_build_compare_bar()
	_build_layer_controls()
	# The hotkey button follows preference changes (e.g. a programmatic
	# rebind); the key and its modifiers arrive as separate writes.
	_prefs.prefs_changed.connect(func(key: String) -> void:
		if key == "hotkey_key" or key == "hotkey_mods":
			refresh_hotkey_label()
	)

	# The session options open the RTG Settings group, above Scene and Scopes.
	var settings_content: VBoxContainer = _rtg_options
	var pause_check: CheckButton = _toggle_row(settings_content, "(P)ause the game",
		func() -> bool: return bool(_prefs.get_value("pause_game", true)),
		func(on: bool) -> void: _prefs.set_value("pause_game", on))
	_tip(pause_check, "Pauses the game while RTG is open, and views it through RTG's fly camera.\n"
			+ "Off: the game keeps running on its own camera, so you can watch the scopes "
			+ "and zebra stripes in play. The mouse, Esc and R are the game's then, but "
			+ "RTG's other keys may conflict with the game's own input.")
	var apply_check: CheckButton = _toggle_row(settings_content, "Load environment at start",
		func() -> bool: return bool(_prefs.get_value("apply_at_start", true)),
		func(on: bool) -> void: _prefs.set_value("apply_at_start", on))
	_tip(apply_check, "Off: rtg_config.ini is not applied on boot or " \
			+ "scene change. The scene's own state is still read so the " \
			+ "panel mirrors it.")
	var export_check: CheckButton = _toggle_row(settings_content, "Export RTG",
		func() -> bool: return bool(_prefs.get_value("overlay_in_export", false)),
		func(on: bool) -> void: _prefs.set_value("overlay_in_export", on))
	_tip(export_check, "Allows the overlay hotkey to work in exported " \
			+ "builds. Off by default for shipping.")
	_hotkey_button = named(Button.new(), "OverlayHotkey")
	_hotkey_button.focus_mode = Control.FOCUS_NONE
	_hotkey_button.tooltip_text = "Click, then press a key combo (e.g. Alt+`): " \
			+ "it becomes the overlay hotkey. Esc cancels."
	_hotkey_button.pressed.connect(func() -> void: _tuner.begin_hotkey_capture())
	var hotkey_row: HBoxContainer = named(HBoxContainer.new(), "OverlayHotkey")
	hotkey_row.add_theme_constant_override("separation", 8)
	var hotkey_label: Label = named(Label.new(), "OverlayHotkey")
	hotkey_label.text = "Overlay hotkey"
	hotkey_label.add_theme_font_size_override("font_size", 12)
	_hotkey_button.add_theme_font_size_override("font_size", 12)
	hotkey_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hotkey_row.add_child(hotkey_label, true)
	_hotkey_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hotkey_row.add_child(_hotkey_button, true)
	settings_content.add_child(hotkey_row, true)
	_tip(_hotkey_button, _hotkey_button.tooltip_text)
	refresh_hotkey_label()
	settings_content = _scopes_box
	var scopes_check: CheckButton = _toggle_row(settings_content, "Show (V)ideo scopes",
		func() -> bool: return bool(_prefs.get_value("scopes", false)),
		func(on: bool) -> void: _prefs.set_value("scopes", on))
	_tip(scopes_check, "Shows the scopes turned on below, or hides them all.")
	for id: String in RTGScopes.IDS:
		var key: String = "scope_" + id
		var scope_check: CheckButton = _toggle_row(settings_content, RTGScopes.LABELS[id] + " scope",
			func() -> bool: return bool(_prefs.get_value(key, true)),
			func(on: bool) -> void: _prefs.set_value(key, on))
		_tip(scope_check, "Shows this video scope at the bottom of the view, in every view.")
	var zebra_check: CheckButton = _toggle_row(settings_content, "(Z)ebra stripes on clipped areas",
		func() -> bool: return bool(_prefs.get_value("zebra", false)),
		func(on: bool) -> void: _prefs.set_value("zebra", on))
	_tip(zebra_check, "Draws diagonal stripes on the parts of the view at 100% brightness.")
	_prefs.prefs_changed.connect(func(key: String) -> void:
		if key == "zebra":  # The Z key.
			zebra_check.set_pressed_no_signal(bool(_prefs.get_value("zebra", false)))
		elif key == "pause_game":  # The P key.
			pause_check.set_pressed_no_signal(bool(_prefs.get_value("pause_game", true)))
		elif key == "scopes":  # The V key.
			scopes_check.set_pressed_no_signal(bool(_prefs.get_value("scopes", false))))

	# Keyboard commands, at the bottom of the panel.
	var keys: Label = named(Label.new(), "KeyCommands")
	keys.text = ("(%s) close · (F12 or X) panel / HUD / hidden · (V)ideo scopes · (P)ause · (R)eset pose · "
			+ "(1-0) compare slot · (Tab/Shift+Tab) next/previous slot · "
			+ "Ctrl+S save · Ctrl+Z undo · "
			+ "Ctrl+Shift+Z redo · Esc mouse") % _prefs.hotkey_label()
	keys.add_theme_font_size_override("font_size", 11)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.modulate = Color(1.0, 1.0, 1.0, 0.65)
	_box.add_child(keys, true)
	refresh_compare()


## The reset button left of the close X: asks what to clear (this scene's
## Scene layers, the Global layer or the comparison), then clears it.
func _build_clear_all() -> void:
	_clear_all_button = named(Button.new(), "Clear All")
	_clear_all_button.icon = _icon("RotateLeft")
	_style_icon_button(_clear_all_button)
	_clear_all_button.focus_mode = Control.FOCUS_NONE
	_clear_all_button.tooltip_text = "Clear RTG settings: this scene's, Global, or the comparison"
	_title_row.add_child(_clear_all_button, true)
	_title_row.move_child(_clear_all_button, _close_button.get_index())
	_clear_all_dialog = _dialog("Clear All", "Clear RTG Settings",
			"Choose what to clear. The game goes back to what is left\n"
			+ "(Global, then its own values). This cannot be undone.")
	# One button per thing to clear; OK is unused. Each is added left of the
	# last: Comparison, Scene, Global, Cancel.
	_clear_all_dialog.get_ok_button().visible = false
	_clear_global_button = _clear_all_dialog.add_button("Clear Global", false, "global")
	_clear_scene_button = _clear_all_dialog.add_button("", false, "scene")
	_clear_compare_button = _clear_all_dialog.add_button("Clear Comparison", false, "compare")
	for button: Button in [_clear_compare_button, _clear_scene_button, _clear_global_button]:
		_accent_button(button)
	_clear_all_dialog.custom_action.connect(_on_clear_action)
	_clear_all_button.pressed.connect(func() -> void:
		_clear_scene_button.visible = _tuner.has_scene_section()
		_clear_scene_button.text = "Clear Scene %s" % _tuner.scene_label()
		_clear_compare_button.visible = not _tuner.autoload.layers.compared().is_empty()
		_clear_all_dialog.reset_size()
		_clear_all_dialog.popup_centered())
	_clear_layer_dialog = _dialog("Clear Layer", "Reset Section", "")
	_clear_layer_dialog.get_ok_button().visible = false
	# Added right to left: Defaults, RTG (or Scene), Cancel.
	_clear_layer_global = _clear_layer_dialog.add_button("Clear RTG", false, "global")
	_clear_layer_scene = _clear_layer_dialog.add_button("Clear Scene", false, "scene")
	_clear_layer_defaults = _clear_layer_dialog.add_button("Set to Defaults", false, "defaults")
	for button: Button in [_clear_layer_global, _clear_layer_scene, _clear_layer_defaults]:
		_accent_button(button)
	_clear_layer_dialog.custom_action.connect(func(action: StringName) -> void:
		_clear_layer_dialog.hide()
		if String(action) == "defaults":
			_tuner.set_section_defaults(_clear_layer_section)
		else:
			_tuner.clear_layer(_clear_layer_section)
		refresh_layers())


## A confirmation dialog in the tuner's look, added to the panel.
func _dialog(base: String, title: String, text: String) -> ConfirmationDialog:
	var dialog: ConfirmationDialog = named(ConfirmationDialog.new(), base)
	dialog.title = title
	dialog.theme = theme
	# Let the theme's dark rounded frame show instead of the window's own
	# grey clear color.
	dialog.transparent_bg = true
	dialog.get_label().add_theme_font_size_override("font_size", 13)
	dialog.dialog_text = text
	for button: Button in [dialog.get_ok_button(), dialog.get_cancel_button()]:
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(dialog, true)
	return dialog


## A dialog button in the accent color.
static func _accent_button(button: Button) -> void:
	var accent: StyleBoxFlat = _pill(RTGTuner.ACCENT)
	accent.content_margin_top = 4.0
	accent.content_margin_bottom = 4.0
	var accent_hover: StyleBoxFlat = accent.duplicate()
	accent_hover.bg_color = RTGTuner.ACCENT.lightened(0.15)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("normal", accent)
	button.add_theme_stylebox_override("hover", accent_hover)
	button.add_theme_stylebox_override("pressed", accent_hover)


func _on_clear_action(action: StringName) -> void:
	_clear_all_dialog.hide()
	if _tuner == null:
		return
	match String(action):
		"compare":
			_tuner.clear_compare()
		"scene":
			_tuner.clear_scene()
		"global":
			_tuner.clear_global()


## The session bar: Autosave, the Save button (lit while there are unsaved
## changes) and the scene whose Scene layers the sections edit.
func _build_session_bar() -> void:
	_autosave_check = named(CheckButton.new(), "Autosave")
	_autosave_check.text = "Autosave"
	_autosave_check.add_theme_font_size_override("font_size", 12)
	_autosave_check.focus_mode = Control.FOCUS_NONE
	_autosave_check.button_pressed = _tuner.persist
	_autosave_check.tooltip_text = "Autosave: every change is written to rtg_config.ini " \
			+ "as you make it.\nOff: changes are kept until you Save (Ctrl+S)."
	_autosave_check.toggled.connect(func(on: bool) -> void:
		_tuner.persist = on
		_prefs.set_value("persist", on)
		if on:
			_tuner.save_now()
		refresh_layers())
	_session_bar.add_child(_autosave_check, true)
	_save_button = named(Button.new(), "Save")
	_save_button.text = "Save"
	_save_button.focus_mode = Control.FOCUS_NONE
	_save_button.tooltip_text = "Write the unsaved changes to rtg_config.ini (Ctrl+S)."
	_style_mode_button(_save_button, 8.0)
	_save_button.add_theme_font_size_override("font_size", 12)
	_save_button.pressed.connect(func() -> void: _tuner.save_now())
	_session_bar.add_child(_save_button, true)
	var spacer: Control = named(Control.new(), "Session Spacer")
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_session_bar.add_child(spacer, true)
	_scene_label = named(Label.new(), "Scene Name")
	_scene_label.add_theme_font_size_override("font_size", 11)
	_scene_label.modulate = Color(1.0, 1.0, 1.0, 0.6)
	_scene_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_session_bar.add_child(_scene_label, true)
	refresh_layers()


## Builds each section's header controls: [Global | Scene], Compare and the
## reset button.
func _build_layer_controls() -> void:
	for section_id: String in _section_headers:
		var row: HBoxContainer = _section_headers[section_id]["row"]
		var title: String = _settings.section_title(section_id)
		var layer_strip: PanelContainer = named(PanelContainer.new(), section_id + " Layers")
		layer_strip.add_theme_stylebox_override("panel", _strip_style())
		layer_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var layer_row: HBoxContainer = named(HBoxContainer.new(), section_id + " Layers")
		layer_row.add_theme_constant_override("separation", 0)
		layer_strip.add_child(layer_row, true)
		var layer_buttons: Dictionary = {}
		for which: String in ["global", "scene"]:
			var button: Button = _header_button(section_id + " " + which, which.substr(0, 1).to_upper())
			button.tooltip_text = ("Global: %s values for every scene." if which == "global"
					else "Scene: %s values for this scene only. The first click copies Global.") % title
			button.pressed.connect(func() -> void:
				_tuner.select_layer(section_id, which)
				refresh_layers())
			layer_row.add_child(button, true)
			layer_buttons[which] = button
		row.add_child(layer_strip, true)
		var compare_strip: PanelContainer = named(PanelContainer.new(), section_id + " Compare")
		compare_strip.add_theme_stylebox_override("panel", _strip_style())
		compare_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var compare: Button = _header_button(section_id + " Compare", "Compare")
		compare.tooltip_text = ("Compare %s: moves it to the top and saves its values into the "
				+ "slots 1-0 above, to switch between with the number keys.") % title
		compare.toggled.connect(func(on: bool) -> void: _tuner.set_compared(section_id, on))
		compare_strip.add_child(compare, true)
		row.add_child(compare_strip, true)
		var clear: Button = named(Button.new(), section_id + " Clear")
		clear.icon = _icon("RotateLeft")
		_style_icon_button(clear)
		clear.focus_mode = Control.FOCUS_NONE
		clear.tooltip_text = ("Reset %s: clear its Scene values (back to Global), "
				+ "or its Global values (back to the project settings), or set it to defaults.") % title
		clear.pressed.connect(func() -> void:
			_clear_layer_section = section_id
			var scene: bool = _tuner.autoload.layers.layer(section_id) == "scene"
			_clear_layer_scene.visible = scene
			_clear_layer_global.visible = not scene
			_clear_layer_defaults.visible = not scene
			_clear_layer_dialog.dialog_text = ("%s uses this scene's values.\n\n"
					+ "Clear Scene: revert to Global.") % title if scene \
					else ("%s uses the Global values.\n\n"
					+ "Clear RTG: revert to the project settings.\n"
					+ "Set to Defaults: set every value to its default.") % title
			_clear_layer_dialog.reset_size()
			_clear_layer_dialog.popup_centered())
		row.add_child(clear, true)
		_layer_controls[section_id] = {"layers": layer_buttons, "compare": compare,
			"clear": clear}
	refresh_layers()


## The comparison's slots 1-0, under the RTG Settings chevron while sections are
## compared. A click on an empty slot saves the compared sections into it, on
## a filled one loads it; Ctrl+click overwrites, Alt+click erases. Each slot shows the GPU time
## measured while it was on screen.
func _build_compare_bar() -> void:
	_compare_bar = named(PanelContainer.new(), "Compare")
	_compare_bar.add_theme_stylebox_override("panel", _section_style())
	var frame: Node = _rtg_scroll.get_parent()
	frame.add_child(_compare_bar, true)
	frame.move_child(_compare_bar, _rtg_scroll.get_index() + 1)
	var box: VBoxContainer = named(VBoxContainer.new(), "Compare")
	box.add_theme_constant_override("separation", 2)
	_compare_bar.add_child(box, true)
	var caption_row: HBoxContainer = named(HBoxContainer.new(), "Compare Caption")
	caption_row.add_theme_constant_override("separation", 8)
	box.add_child(caption_row, true)
	var caption: Label = named(Label.new(), "Compare Caption")
	caption.text = "Compare"
	caption.add_theme_font_size_override("font_size", 14)
	caption_row.add_child(caption, true)
	var help: Label = named(Label.new(), "Compare Help")
	help.text = "Click a slot to load it, or to save into an empty one.\n" \
			+ "Ctrl+click saves over it, Alt+click erases it.\n" \
			+ "Keys 1-0 load, Ctrl+1-0 save, Tab/Shift+Tab rotates through profiles."
	help.add_theme_font_size_override("font_size", 10)
	help.modulate = Color(1.0, 1.0, 1.0, 0.6)
	# The block sits on the right; its lines stay left-aligned.
	help.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	help.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_row.add_child(help, true)
	var slots: HBoxContainer = named(HBoxContainer.new(), "Compare Slots")
	slots.add_theme_constant_override("separation", 0)
	box.add_child(slots, true)
	for slot: int in RTGLayers.SLOTS:
		var cell: VBoxContainer = named(VBoxContainer.new(), "Compare Slot %d" % slot)
		cell.add_theme_constant_override("separation", 0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button: Button = _header_button("Compare Slot %d" % slot, str(slot))
		button.add_theme_font_size_override("font_size", 13)
		button.tooltip_text = ("Slot %d: click to save the compared sections' values here, "
				+ "or to load them once saved. Ctrl+click saves over it, Alt+click erases it. "
				+ "The %d key loads it, Ctrl+%d saves into it.") \
				% [slot, slot, slot]
		button.pressed.connect(func() -> void:
			var layers: RTGLayers = _tuner.autoload.layers
			if Input.is_key_pressed(KEY_ALT):
				_tuner.erase_slot(slot)
			elif Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) \
					or not layers.has_slot(slot):
				_tuner.save_slot(slot)
			else:
				_tuner.load_slot(slot)
			refresh_layers())
		cell.add_child(button, true)
		var time: Label = named(Label.new(), "Compare Slot %d Time" % slot)
		time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		time.add_theme_font_size_override("font_size", 9)
		time.modulate = Color(1.0, 1.0, 1.0, 0.6)
		time.tooltip_text = "GPU frame time (ms) while this slot was on screen."
		time.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(time, true)
		slots.add_child(cell, true)
		_compare_slots[slot] = {"button": button, "time": time}


## Moves the compared sections to the top of the list (opening each one that
## joins) and the others back to their place, and shows the slot strip while
## anything is compared.
func refresh_compare() -> void:
	if _tuner == null or _compare_box == null:
		return
	var compared: Array[String] = _tuner.autoload.layers.compared()
	var anchor: int = _compare_box.get_index() + 1
	for section_id: String in _section_nodes:
		var nodes: Dictionary = _section_nodes[section_id]
		var section: VBoxContainer = nodes["section"]
		var sep: HSeparator = nodes["sep"]
		var target: Container = _compare_box if compared.has(section_id) else _box
		if section.get_parent() != target:
			if target == _compare_box:
				var header: Button = _section_headers[section_id]["header"]
				if header.text.begins_with("▸"):
					header.pressed.emit()
			sep.reparent(target, false)
			section.reparent(target, false)
		if target == _box:
			# Back in panel order, after the sections before it.
			_box.move_child(sep, anchor)
			_box.move_child(section, anchor + 1)
			anchor += 2
		else:
			_compare_box.move_child(sep, -1)
			_compare_box.move_child(section, -1)
	_compare_box.visible = not compared.is_empty()
	_tidy_separators()
	refresh_layers()


## Hides a section line with nothing above it, or right under another line.
func _tidy_separators() -> void:
	for box: Container in [_box, _compare_box]:
		if box == null:
			continue
		var previous: Control = null
		for child: Node in box.get_children():
			if not (child is Control):
				continue
			var control: Control = child
			if control is HSeparator and control.name.begins_with("Section"):
				control.visible = previous != null and not (previous is HSeparator)
				# The line under the compared sections marks where they end.
				_set_thick(control, previous != null and previous == _compare_box)
			if control.visible:
				previous = control


## Each slot's GPU time, from the tuner's measurements.
func refresh_slot_times() -> void:
	if _tuner == null:
		return
	for slot: int in _compare_slots:
		var time: Label = _compare_slots[slot]["time"]
		var ms: float = float(_tuner.slot_gpu.get(slot, -1.0))
		time.text = "%.2f" % ms if ms >= 0.0 else " "


## A small mode button for a section header's strips.
func _header_button(base: String, text: String) -> Button:
	var button: Button = named(Button.new(), base)
	button.text = text
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	_style_mode_button(button, 3.0)
	button.add_theme_font_size_override("font_size", 11)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBox = button.get_theme_stylebox(state)
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
	return button


## Shows each section's layer and Compare state, the comparison's slots, the
## Save button and the scene name. A layer or slot button is filled when
## selected (a slot only while the compared sections still have its values),
## white when it holds values, dim when empty.
func refresh_layers() -> void:
	if _tuner == null:
		return
	var layers: RTGLayers = _tuner.autoload.layers
	var has_scene: bool = _tuner.has_scene_section()
	for section_id: String in _layer_controls:
		var controls: Dictionary = _layer_controls[section_id]
		var which: String = layers.layer(section_id)
		var global_button: Button = controls["layers"]["global"]
		var scene_button: Button = controls["layers"]["scene"]
		global_button.set_pressed_no_signal(which == "global")
		scene_button.set_pressed_no_signal(which == "scene")
		_set_has_data(global_button, true)
		_set_has_data(scene_button, layers.has_scene_layer(section_id))
		scene_button.disabled = not has_scene
		var compare: Button = controls["compare"]
		compare.set_pressed_no_signal(layers.is_compared(section_id))
		_set_has_data(compare, true)
	if _compare_bar != null:
		_compare_bar.visible = not layers.compared().is_empty()
		var selected: int = layers.selected_slot() if _compare_bar.visible else -1
		for slot: int in _compare_slots:
			var button: Button = _compare_slots[slot]["button"]
			button.set_pressed_no_signal(slot == selected)
			_set_has_data(button, layers.has_slot(slot))
		refresh_slot_times()
	if _save_button != null:
		_save_button.disabled = _tuner.persist or not layers.has_unsaved()
		_save_button.modulate.a = 0.4 if _save_button.disabled else 1.0
	if _scene_label != null:
		_scene_label.text = ("Scene: " + _tuner.scene_label()) if has_scene else "No scene file"
		_scene_label.tooltip_text = ("Scene buttons save values for %s." % layers.scene_id) \
				if has_scene else ("This scene has no file or apply_scene() id, "
				+ "so its sections only have Global values.")


## White text on a button that holds values, grey on an empty one.
static func _set_has_data(button: Button, has_data: bool) -> void:
	button.add_theme_color_override("font_color",
			Color(1.0, 1.0, 1.0, 0.95 if has_data else 0.3))


## Updates the hotkey button's label from the stored binding.
func refresh_hotkey_label() -> void:
	if _hotkey_button != null and _prefs != null:
		_hotkey_button.text = _prefs.hotkey_label()


## While capturing, the button asks for the new key instead of re-triggering.
func set_hotkey_capturing(on: bool) -> void:
	if _hotkey_button == null:
		return
	_hotkey_button.disabled = on
	var label: String = _prefs.hotkey_label() if _prefs != null else ""
	_hotkey_button.text = "Press a key… (Esc cancels)" if on else label


## Inserts an arbitrary control at the top of the scrolling content, under
## the fixed title bar (public hook for host integrations; the tuner builds
## its own sections directly).
func add_extra_control(control: Control) -> void:
	_box.add_child(control, true)
	_box.move_child(control, 0)  # above all sections


## Adds a collapsible accordion section: "<Title>SectionVBox" holding a flat
## header button that toggles the content's visibility and the content box,
## on a darker panel (SECTION_STYLE) so a section's rows read apart from its
## header. Returns the content box to fill; its "header" meta is the button,
## "header_row" the row it sits in (where a section's controls go).
func _collapsible(title: String, collapsed: bool = false) -> VBoxContainer:
	var section: VBoxContainer = named(VBoxContainer.new(), title + " Section")
	section.add_theme_constant_override("separation", 4)
	var header_row: HBoxContainer = named(HBoxContainer.new(), title + " Header")
	header_row.add_theme_constant_override("separation", 4)
	var header: Button = named(Button.new(), title + " Expand")
	header.focus_mode = Control.FOCUS_NONE
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.clip_text = true
	header.tooltip_text = title
	header.text = ("▸ " if collapsed else "▾ ") + title
	var frame: PanelContainer = named(PanelContainer.new(), title)
	frame.add_theme_stylebox_override("panel", _section_style())
	var content: VBoxContainer = named(VBoxContainer.new(), title)
	content.add_theme_constant_override("separation", 4)
	content.set_meta("header", header)
	content.set_meta("header_row", header_row)
	content.set_meta("section", section)
	frame.visible = not collapsed
	content.visible = not collapsed
	header.pressed.connect(func() -> void:
		content.visible = not content.visible
		frame.visible = content.visible
		header.text = ("▾ " if content.visible else "▸ ") + title
	)
	frame.add_child(content, true)
	header_row.add_child(header, true)
	section.add_child(header_row, true)
	section.add_child(frame, true)
	_sections_parent.add_child(section, true)
	return content


## The darker panel under a section's rows.
static func _section_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.22)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 6.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


## A framed group of rows inside a section, captioned `title` in small
## capitals: related rows that belong together but need no collapsing.
## Returns the box to fill.
func _group(parent: Container, title: String) -> VBoxContainer:
	var frame: PanelContainer = named(PanelContainer.new(), title + " Group")
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.03)
	style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 6.0
	frame.add_theme_stylebox_override("panel", style)
	parent.add_child(frame, true)
	var box: VBoxContainer = named(VBoxContainer.new(), title + " Group")
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box, true)
	var caption: Label = named(Label.new(), title + " Caption")
	caption.text = title.to_upper()
	caption.add_theme_font_size_override("font_size", 10)
	caption.modulate = Color(1.0, 1.0, 1.0, 0.5)
	box.add_child(caption, true)
	return box


## Names `node` "<Base><Type>" from free text or a key ("Save scope" ->
## "SaveScopeHBox", "light_energy" -> "LightEnergySlider"). Returns the node.
static func named(node: Node, base: String) -> Node:
	var words: PackedStringArray = base.replace("_", " ").replace("/", " ").split(" ", false)
	var pascal: String = ""
	for word: String in words:
		var clean: String = ""
		for c: String in word:
			if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
				clean += c
		if not clean.is_empty():
			pascal += clean[0].to_upper() + clean.substr(1)
	node.name = pascal + _TYPE_SUFFIX.get(node.get_class(), node.get_class())
	return node


# --- Build helpers ---------------------------------------------------------


## A fainter, thinner line between row groups within a section.
func _add_group_separator(parent: Container) -> HSeparator:
	var sep: HSeparator = named(HSeparator.new(), "Group")
	sep.modulate = Color(1.0, 1.0, 1.0, 0.22)
	sep.add_theme_constant_override("separation", 2)
	parent.add_child(sep, true)
	return sep


func _add_separator() -> HSeparator:
	var sep: HSeparator = named(HSeparator.new(), "Section")
	sep.modulate = Color(1.0, 1.0, 1.0, 0.35)
	_sections_parent.add_child(sep, true)
	return sep


## Draws `sep` as a heavier line than the theme's, or (`thick` false) as the
## theme's own again.
static func _set_thick(sep: HSeparator, thick: bool) -> void:
	if not thick:
		sep.remove_theme_stylebox_override("separator")
		sep.remove_theme_constant_override("separation")
		return
	var line: StyleBoxLine = ThemeDB.get_default_theme().get_stylebox(&"separator", &"HSeparator").duplicate()
	line.thickness = THICK_LINE
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", THICK_LINE + 4)


func _add_row(parent: Container, label_text: String, control: Control,
		trailing: Control = null, name_base: String = "") -> HBoxContainer:
	var base: String = name_base if not name_base.is_empty() else label_text
	var row: HBoxContainer = named(HBoxContainer.new(), base)
	named(control, base)
	row.add_theme_constant_override("separation", 8)
	# A RichTextLabel so the row can switch to italics (BBCode [i]) while its
	# value is off its default; it wraps long labels at its minimum width.
	var label: RichTextLabel = named(RichTextLabel.new(), base)
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", 12)
	label.add_theme_font_size_override("italics_font_size", 12)
	label.custom_minimum_size = Vector2(140.0, 0.0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.set_meta("plain_text", label_text)
	_set_label_italic(label, false)
	row.add_child(label, true)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control, true)
	# Check rows: clicking the label toggles the button too (the label is
	# otherwise dead space next to a small checkbox).
	if control is BaseButton and (control as BaseButton).toggle_mode:
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		label.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed \
					and event.button_index == MOUSE_BUTTON_LEFT:
				var button: BaseButton = control as BaseButton
				button.button_pressed = not button.button_pressed
		)
	if trailing != null:
		named(trailing, base + " Value")
		trailing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(trailing, true)
	parent.add_child(row, true)
	return row


## Makes the row's label clickable: clicking it runs the reset callable.
## Only for value rows — toggle rows must not get this, or the reset would
## undo the toggle on the same click.
func _make_resettable(row: HBoxContainer, reset: Callable) -> void:
	var label: RichTextLabel = row.get_child(0) as RichTextLabel
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.tooltip_text = "Click to reset to default"
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			reset.call()
	)


## Standard slider row: value readout on the right, label click resets.
## Clicking the readout turns it into a field to type a value in (Enter or
## clicking away applies it, clamped to the slider's range; Esc cancels).
## With `apply_on_release`, a drag only moves the readout and the value is
## applied once when the drag ends — for settings whose every write costs
## engine work (buffer reallocation, cascade or pipeline rebuilds). Clicks on
## the track and wheel steps still apply immediately: they are single writes.
func _slider_row(parent: Container, label_text: String, slider: HSlider,
		on_change: Callable, reset: Callable, apply_on_release: bool = false,
		name_base: String = "") -> HBoxContainer:
	var value_label := Label.new()
	value_label.add_theme_font_size_override("font_size", 12)
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	value_label.text = String.num(slider.value, 4)
	var readout := HBoxContainer.new()
	readout.add_child(value_label)
	readout.add_child(_value_editor(slider, value_label))
	# Lambdas capture locals by value: a one-element array is shared state.
	var dragging: Array[bool] = [false]
	if apply_on_release:
		slider.drag_started.connect(func() -> void: dragging[0] = true)
		slider.drag_ended.connect(func(value_changed: bool) -> void:
			dragging[0] = false
			if value_changed:
				on_change.call(slider.value)
		)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = String.num(value, 4)
		if not dragging[0]:
			on_change.call(value)
	)
	# The readout is updated together with the slider by row refreshers.
	slider.set_meta("value_label", value_label)
	var row: HBoxContainer = _add_row(parent, label_text, slider, readout, name_base)
	_make_resettable(row, reset)
	# While the mouse hovers a slider, the wheel adjusts it (and is consumed,
	# so the panel doesn't scroll instead).
	slider.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			var direction: float = 0.0
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				direction = 1.0
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				direction = -1.0
			if direction != 0.0:
				var wheel_step: float = maxf(slider.step, (slider.max_value - slider.min_value) * 0.01)
				slider.value = clampf(slider.value + direction * wheel_step,
						slider.min_value, slider.max_value)
				get_viewport().set_input_as_handled()
	)
	return row


## The field that replaces `value_label` while a value is typed, hidden
## until the label is clicked.
func _value_editor(slider: HSlider, value_label: Label) -> LineEdit:
	var field := LineEdit.new()
	field.visible = false
	field.custom_minimum_size = value_label.custom_minimum_size
	field.add_theme_font_size_override("font_size", 12)
	field.select_all_on_focus = true
	value_label.mouse_filter = Control.MOUSE_FILTER_STOP
	value_label.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	value_label.tooltip_text = "Click to type a value"
	var finish: Callable = func(apply: bool) -> void:
		if not field.visible:
			return
		field.visible = false
		value_label.visible = true
		var text: String = field.text.strip_edges()
		if apply and text.is_valid_float():
			slider.value = clampf(text.to_float(), slider.min_value, slider.max_value)
		field.release_focus()
	value_label.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			field.text = value_label.text
			value_label.visible = false
			field.visible = true
			field.grab_focus()
			field.select_all()
			value_label.accept_event()
	)
	field.text_submitted.connect(func(_text: String) -> void: finish.call(true))
	field.focus_exited.connect(func() -> void: finish.call(true))
	field.gui_input.connect(func(event: InputEvent) -> void:
		var key: InputEventKey = event as InputEventKey
		if key != null and key.pressed and key.keycode == KEY_ESCAPE:
			finish.call(false)
			field.accept_event()
	)
	return field


func _toggle_row(parent: Container, label: String, getter: Callable, setter: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = bool(getter.call())
	check.toggled.connect(func(on: bool) -> void: setter.call(on))
	_add_row(parent, label, check)
	return check


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _number(value: Variant, fallback: float) -> float:
	return float(value) if value != null else fallback


# --- Section rendering (generic) --------------------------------------------


## A family section: the member selector (bound to the effects model —
## selecting also activates) plus the selected member's rows.
func _build_family_section(box: VBoxContainer, meta: Dictionary) -> void:
	_sections_parent = box
	var family: String = meta["family"]
	# A mode strip, not tabs: exactly one member is active, so the members sit
	# in one rounded bar with the active one filled in
	# ( None | SSAO (built-in) | CORTAO | [XeGTAO] ).
	var strip: PanelContainer = named(PanelContainer.new(), meta["id"] + " Modes")
	strip.add_theme_stylebox_override("panel", _strip_style())
	var row: HBoxContainer = named(HBoxContainer.new(), meta["id"] + " Modes")
	row.add_theme_constant_override("separation", 0)
	strip.add_child(row, true)
	# One group per selector: sharing one across sections would let a scope
	# switch in one section deactivate another section's selection.
	var group := ButtonGroup.new()
	var buttons: Dictionary = {}
	var ids: Array[String] = _effects.available_effects(family)
	for i: int in ids.size():
		var id: String = ids[i]
		if i > 0:
			var divider: VSeparator = named(VSeparator.new(), id + " Mode")
			divider.modulate = Color(1.0, 1.0, 1.0, 0.25)
			row.add_child(divider, true)
		var button: Button = named(Button.new(), id)
		button.text = "None" if id == "disabled" else _effects.get_title(family, id)
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_mode_button(button)
		# toggled (not pressed) so programmatic selection also routes here;
		# the ButtonGroup's deactivation of the old member passes on: false.
		button.toggled.connect(func(on: bool) -> void:
			if on:
				_effects.set_effect(family, id))
		row.add_child(button, true)
		buttons[id] = button
	box.add_child(strip, true)
	var rows_box: VBoxContainer = named(VBoxContainer.new(), meta["id"] + " Rows")
	rows_box.add_theme_constant_override("separation", 4)
	box.add_child(rows_box, true)
	var hint: Label = named(Label.new(), meta["id"] + " Hint")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(1.0, 1.0, 1.0, 0.65)
	box.add_child(hint, true)
	_family_sections[meta["id"]] = {"meta": meta, "rows_box": rows_box,
		"buttons": buttons, "hint": hint}
	_sections_parent = _box
	_on_family_selection_changed(family)


## The mode strip's rounded frame.
static func _strip_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.35)
	style.border_color = Color(1.0, 1.0, 1.0, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(2.0)
	return style


## Mode strip buttons: flat text, the active member a filled pill.
static func _style_mode_button(button: Button, pad: float = 6.0) -> void:
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = pad
	empty.content_margin_right = pad
	empty.content_margin_top = 3.0
	empty.content_margin_bottom = 3.0
	var hover: StyleBoxFlat = _pill(Color(1.0, 1.0, 1.0, 0.08), pad)
	var active: StyleBoxFlat = _pill(Color(0.26, 0.48, 0.85, 0.9), pad)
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


static func _pill(color: Color, pad: float = 6.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


## A plain section: sub-scopes (when the interface declared more than one)
## get a selector bound to the persisted scope preference; rows render with
## their gate handling.
func _build_section(box: VBoxContainer, meta: Dictionary) -> void:
	var section_id: String = meta["id"]
	var scopes: Array = meta["scopes"]
	if scopes.size() > 1:
		_sections_parent = box
		var grid: GridContainer = named(GridContainer.new(), section_id + " Scopes")
		grid.columns = 2
		# One group per selector: sharing one across sections would let a
		# selection here deactivate another section's selector.
		var group := ButtonGroup.new()
		for scope: Dictionary in scopes:
			var scope_id: String = scope["id"]
			var button: Button = named(Button.new(), scope_id)
			button.add_theme_font_size_override("font_size", SELECTOR_FONT_SIZE)
			button.text = scope["title"]
			button.toggle_mode = true
			button.button_group = group
			button.focus_mode = Control.FOCUS_NONE
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.button_pressed = _settings.get_scope(section_id) == scope_id
			button.toggled.connect(func(on: bool) -> void:
				if on:
					_settings.set_scope(section_id, scope_id)
					_rebuild_scope_rows(section_id))
			grid.add_child(button, true)
		box.add_child(grid, true)
		var rows_box: VBoxContainer = named(VBoxContainer.new(), section_id + " Rows")
		rows_box.add_theme_constant_override("separation", 4)
		box.add_child(rows_box, true)
		_scoped_rows[section_id] = {"rows_box": rows_box, "meta": meta}
		_rebuild_scope_rows(section_id)
		_sections_parent = _box
		return
	var rows_box: VBoxContainer = named(VBoxContainer.new(), section_id + " Rows")
	rows_box.add_theme_constant_override("separation", 4)
	box.add_child(rows_box, true)
	_render_scope_rows(rows_box, _visible_rows(meta, _settings.get_scope(section_id)))
	_sections_parent = _box


## Re-renders a scoped section's rows after a scope switch.
func _rebuild_scope_rows(section_id: String) -> void:
	var state: Dictionary = _scoped_rows.get(section_id)
	if state.is_empty():
		return
	var rows_box: VBoxContainer = state["rows_box"]
	_clear_children(rows_box)
	_render_scope_rows(rows_box, _visible_rows(state["meta"],
			_settings.get_scope(section_id)))


## Rows of a section visible under `scope`: hidden rows dropped, family-less
## sections match on the row's scope id.
func _visible_rows(meta: Dictionary, scope: String) -> Array:
	var out: Array = []
	for row: Dictionary in _settings.get_rows(meta["id"]):
		if _settings.row_hidden(row):
			continue
		if row.get("scope", "") != scope:
			continue
		out.append(row)
	return out


## Renders one scope's rows in order. A gate row is a switch: the rows
## "gated_by" it render in blocks shown only while it is on, and gates can
## nest (a subgroup's switch inside its group's). A gate this list doesn't
## show gates nothing here. Rows of a new "group" start after a faint line.
func _render_scope_rows(parent: Container, rows: Array) -> void:
	var gate_rows: Dictionary = {}  # gate id -> gate row
	var gate_blocks: Dictionary = {}  # gate id -> Array[VBoxContainer]
	for row: Dictionary in rows:
		if bool(row.get("gate", false)):
			var blocks: Array[VBoxContainer] = []
			gate_rows[_row_id(row)] = row
			gate_blocks[_row_id(row)] = blocks
	# The open blocks, outermost first: [[gate id, block], ...].
	var open: Array = []
	var group: String = ""
	var first: bool = true
	for row: Dictionary in rows:
		var row_group: String = str(row.get("group", ""))
		var new_group: bool = not first and row_group != group
		first = false
		group = row_group
		if new_group:
			open.clear()
		var chain: Array[String] = _gate_chain(row, gate_rows)
		var keep: int = 0
		while keep < open.size() and keep < chain.size() and open[keep][0] == chain[keep]:
			keep += 1
		open.resize(keep)
		var target: Container = parent if open.is_empty() else open[-1][1]
		for index: int in range(keep, chain.size()):
			var block: VBoxContainer = _gated_block(gate_rows[chain[index]],
					gate_blocks[chain[index]])
			target.add_child(block, true)
			open.append([chain[index], block])
			target = block
		if new_group:
			_add_group_separator(target)
		var shown: Dictionary = row
		if row.get("note", "") == "restart":
			shown = row.duplicate()
			shown["label"] = str(row["label"]) + " " + RESTART_MARK
		if gate_blocks.has(_row_id(row)):
			_render_gate(target, gate_blocks[_row_id(row)], shown)
		else:
			_add_row_entry(target, shown)


## "source/key": how gates are named in "gated_by".
static func _row_id(row: Dictionary) -> String:
	return "%s/%s" % [row["source"], row["key"]]


## The gates a row sits behind, outermost first: its own "gated_by", that
## gate's, and so on, as far as they are among `gate_rows`.
static func _gate_chain(row: Dictionary, gate_rows: Dictionary) -> Array[String]:
	var chain: Array[String] = []
	var id: String = row.get("gated_by", "")
	while gate_rows.has(id) and not chain.has(id):
		chain.push_front(id)
		id = gate_rows[id].get("gated_by", "")
	return chain


## A block of rows shown only while `gate` is on, added to `blocks` (every
## block the gate toggle shows and hides).
func _gated_block(gate: Dictionary, blocks: Array[VBoxContainer]) -> VBoxContainer:
	var block: VBoxContainer = named(VBoxContainer.new(), gate["key"] + " Gated")
	block.add_theme_constant_override("separation", 4)
	block.visible = bool(_settings.get_value(gate["source"], gate["key"]))
	blocks.append(block)
	return block


## The gate toggle: writes the gate property through the facade; the gated
## blocks follow the state live.
func _render_gate(parent: Container, blocks: Array[VBoxContainer], gate: Dictionary) -> void:
	var source: String = gate["source"]
	var key: String = gate["key"]
	var check := CheckButton.new()
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = bool(_settings.get_value(source, key))
	check.toggled.connect(func(on: bool) -> void:
		_settings.set_value(source, key, on)
		for block: VBoxContainer in blocks:
			block.visible = on)
	var row_box: HBoxContainer = _add_row(parent, gate["label"], check, null, key)
	_attach_doc(row_box.get_child(0) as Control, source, key)
	_register_refresher(check, func() -> void:
		var on: bool = bool(_settings.get_value(source, key))
		check.set_pressed_no_signal(on)
		for block: VBoxContainer in blocks:
			block.visible = on)


## Renders one schema row of any type through the facade. Returns false when
## the row is not renderable (hidden, unknown type).
func _add_row_entry(parent: Container, row: Dictionary) -> bool:
	if _settings.row_hidden(row):
		return false
	match row["type"]:
		"float":
			_add_float_row(parent, row)
		"int":
			_add_int_row(parent, row)
		"bool":
			_add_bool_row(parent, row)
		"enum":
			_add_enum_row(parent, row)
		"color":
			_add_color_row(parent, row)
		_:
			return false
	return true


## Registers a row's refresh closure so restored state can update the widget
## (signal-free, so refreshing never re-triggers saves). Stale entries (rows
## rebuilt since) are pruned here.
func _register_refresher(widget: Control, refresh: Callable) -> void:
	if not _persistent_rows:
		return
	_row_refreshers = _row_refreshers.filter(func(entry: Dictionary) -> bool:
		return is_instance_valid(entry["widget"]))
	_row_refreshers.append({"widget": widget, "refresh": refresh})


## Shows the current values everywhere after a change the widgets did not
## make (undo / redo): persistent rows refresh, tab and mode rows rebuild.
func refresh_values() -> void:
	_refresh_rows()
	for section_id: String in _scoped_rows:
		_rebuild_scope_rows(section_id)
	for section_id: String in _family_sections:
		_rebuild_family_rows(_family_sections[section_id])
	_update_row_states()


## Re-reads every persistent row's value from its getter into the widget.
func _refresh_rows() -> void:
	_row_refreshers = _row_refreshers.filter(func(entry: Dictionary) -> bool:
		return is_instance_valid(entry["widget"]))
	for entry: Dictionary in _row_refreshers:
		entry["refresh"].call()
	_update_row_states()


## Registers a setting row for the italic "not at its default" label.
func _track_setting_row(row_box: HBoxContainer, source: String, key: String) -> void:
	var state: Dictionary = {"source": source, "key": key,
		"label": row_box.get_child(0) as RichTextLabel}
	_row_states.append(state)
	_update_row_state(state)
	_attach_doc(row_box.get_child(0) as Control, source, key)


## Gives a setting row's label a tooltip from the engine's class reference:
## where the setting lives in the API and its description (RTGDocs). Built
## the first time the mouse enters the label, after any tooltip the row set
## ("Click to reset to default"), which stays at the end.
func _attach_doc(label: Control, source: String, key: String) -> void:
	RTGDocs.request()
	if label.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.mouse_entered.connect(func() -> void:
		if label.has_meta("doc_done"):
			return
		label.set_meta("doc_done", true)
		label.tooltip_text = _doc_tooltip(source, key, label.tooltip_text))


## The tooltip for one setting: its API path, its description, what each of
## its options does, the restart note, then `hint`.
func _doc_tooltip(source: String, key: String, hint: String) -> String:
	var provider: RTGSettingsProvider = _settings.catalog.get_provider(source)
	if provider == null:
		return hint
	var ref: Dictionary = provider.doc_ref(key)
	var entry: Dictionary = provider.schema_entry(key)
	var parts: PackedStringArray = []
	var width: int = RTGDocs.WRAP
	if not ref.is_empty():
		var cls: String = ref["class"]
		var member: String = ref["member"]
		var path: String = ("%s: %s" if cls == "ProjectSettings" else "%s.%s") % [cls, member]
		if ref.has("call"):
			path = "%s()\n%s" % [ref["call"], path]
		parts.append(path)
		var description: String = RTGDocs.describe(ref)
		var documented: Dictionary = RTGDocs.enum_values(ref) \
				if entry.get("type", "") == "enum" else {}
		var option_lines: PackedStringArray = []
		var options: Array = entry.get("options", [])
		var values: Array = entry.get("values", range(options.size()))
		for i: int in options.size():
			var text: String = documented.get(str(values[i]), "")
			if not text.is_empty():
				option_lines.append("%s: %s" % [options[i], text])
		width = RTGDocs.width_for(description + "\n".join(option_lines))
		if not description.is_empty():
			parts.append(RTGDocs.wrap(description, "", width))
		var wrapped: PackedStringArray = []
		for line: String in option_lines:
			wrapped.append(RTGDocs.wrap(line, "    ", width))
		if not wrapped.is_empty():
			parts.append("\n".join(wrapped))
	if bool(entry.get("restart", false)):
		parts.append(RTGDocs.wrap(RESTART_MARK + " " + RESTART_TEXT, "", width))
	if not hint.is_empty():
		parts.append(hint)
	return "\n\n".join(parts)


func _update_row_states() -> void:
	_row_states = _row_states.filter(func(state: Dictionary) -> bool:
		return is_instance_valid(state["label"]))
	for state: Dictionary in _row_states:
		_update_row_state(state)
	_update_section_headers()


## Italic section headers: a section reads italic while any row it holds is
## off its default — rows in every sub-scope (tab) count, in a family section
## only the selected member's.
func _update_section_headers() -> void:
	var italics: Font = get_theme_font("italics_font", "RichTextLabel")
	for section_id: String in _section_headers:
		var entry: Dictionary = _section_headers[section_id]
		var header: Button = entry["header"]
		if not is_instance_valid(header):
			continue
		if _section_modified(entry["meta"]):
			header.add_theme_font_override("font", italics)
		else:
			header.remove_theme_font_override("font")


func _section_modified(meta: Dictionary) -> bool:
	var family: String = meta["family"]
	var selected: String = _effects.get_effect(family) if not family.is_empty() else ""
	for row: Dictionary in _settings.get_rows(meta["id"]):
		if _settings.row_hidden(row):
			continue
		if not family.is_empty() and row.get("effect", "") != selected:
			continue
		if _settings.is_modified(row["source"], row["key"]):
			return true
	return false


## The label turns italic while the value differs from the default a label
## click restores, and upright again once it matches.
func _update_row_state(state: Dictionary) -> void:
	_set_label_italic(state["label"], _settings.is_modified(state["source"], state["key"]))


## Sets a row label's BBCode from its plain text, in italics or not.
static func _set_label_italic(label: RichTextLabel, italic: bool) -> void:
	var plain: String = label.get_meta("plain_text", "")
	var escaped: String = plain.replace("[", "[lb]")
	var text: String = "[i]%s[/i]" % escaped if italic else escaped
	if label.text != text:
		label.text = text


## Updates a slider's value readout (also called by row refreshers, which
## bypass value_changed).
func _update_value_label(slider: HSlider) -> void:
	if slider.has_meta("value_label"):
		var label: Label = slider.get_meta("value_label")
		if label != null:
			label.text = String.num(slider.value, 4)


func _add_float_row(parent: Container, row: Dictionary) -> void:
	var source: String = row["source"]
	var key: String = row["key"]
	var slider := HSlider.new()
	slider.min_value = float(row["min"])
	slider.max_value = float(row["max"])
	slider.step = float(row["step"])
	slider.value = _number(_settings.get_value(source, key), float(row["min"]))
	slider.custom_minimum_size = Vector2(100.0, 16.0)
	slider.focus_mode = Control.FOCUS_NONE
	var row_box: HBoxContainer = _slider_row(parent, row["label"], slider,
		func(value: float) -> void: _settings.set_value(source, key, value),
		func() -> void:
			_settings.reset(source, key)
			slider.set_value_no_signal(_number(
				_settings.get_value(source, key), slider.min_value))
			_update_value_label(slider),
		bool(row.get("apply_on_release", false)), key)
	_track_setting_row(row_box, source, key)
	_register_refresher(slider, func() -> void:
		var value: Variant = _settings.get_value(source, key)
		slider.set_value_no_signal(_number(value, slider.min_value))
		_update_value_label(slider))


func _add_int_row(parent: Container, row: Dictionary) -> void:
	var source: String = row["source"]
	var key: String = row["key"]
	var slider := HSlider.new()
	slider.min_value = float(row["min"])
	slider.max_value = float(row["max"])
	slider.step = 1.0
	slider.value = _number(_settings.get_value(source, key), float(row["min"]))
	slider.custom_minimum_size = Vector2(100.0, 16.0)
	slider.focus_mode = Control.FOCUS_NONE
	var row_box: HBoxContainer = _slider_row(parent, row["label"], slider,
		func(value: float) -> void: _settings.set_value(source, key, int(value)),
		func() -> void:
			_settings.reset(source, key)
			slider.set_value_no_signal(_number(
				_settings.get_value(source, key), slider.min_value))
			_update_value_label(slider),
		bool(row.get("apply_on_release", false)), key)
	_track_setting_row(row_box, source, key)
	_register_refresher(slider, func() -> void:
		var value: Variant = _settings.get_value(source, key)
		slider.set_value_no_signal(_number(value, slider.min_value))
		_update_value_label(slider))


func _add_bool_row(parent: Container, row: Dictionary) -> void:
	var source: String = row["source"]
	var key: String = row["key"]
	var check := CheckButton.new()
	check.focus_mode = Control.FOCUS_NONE
	check.button_pressed = bool(_settings.get_value(source, key))
	check.toggled.connect(func(on: bool) -> void:
		_settings.set_value(source, key, on)
	)
	var row_box: HBoxContainer = _add_row(parent, row["label"], check, null, key)
	_track_setting_row(row_box, source, key)
	_register_refresher(check, func() -> void:
		check.set_pressed_no_signal(bool(_settings.get_value(source, key))))


func _add_color_row(parent: Container, row: Dictionary) -> void:
	var source: String = row["source"]
	var key: String = row["key"]
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(60.0, 20.0)
	picker.focus_mode = Control.FOCUS_NONE
	var value: Variant = _settings.get_value(source, key)
	if value is Color:
		picker.color = value
	picker.color_changed.connect(func(color: Color) -> void:
		_settings.set_value(source, key, color)
	)
	var row_box: HBoxContainer = _add_row(parent, row["label"], picker, null, key)
	_track_setting_row(row_box, source, key)
	_make_resettable(row_box, func() -> void:
		_settings.reset(source, key)
		var current: Variant = _settings.get_value(source, key)
		if current is Color:
			picker.color = current)
	_register_refresher(picker, func() -> void:
		var current: Variant = _settings.get_value(source, key)
		if current is Color:
			picker.color = current)


func _add_enum_row(parent: Container, row: Dictionary) -> void:
	var source: String = row["source"]
	var key: String = row["key"]
	var select := OptionButton.new()
	select.add_theme_font_size_override("font_size", 12)
	select.focus_mode = Control.FOCUS_NONE
	# Long option names ("FSR 2.2 (Slow)", "Adaptive") must not widen the
	# panel: the button takes the row's width and clips its text.
	select.fit_to_longest_item = false
	select.clip_text = true
	for option: String in row["options"]:
		select.add_item(option)
	# Optional "values" maps option index -> stored value (defaults to index).
	var values: Array = row.get("values", range(row["options"].size()))
	var stored: int = int(_number(_settings.get_value(source, key), 0.0))
	var current_index: int = values.find(stored)
	if current_index < 0:
		current_index = 0
	select.select(current_index)
	select.item_selected.connect(func(index: int) -> void:
		_settings.set_value(source, key, values[index])
	)
	var row_box: HBoxContainer = _add_row(parent, row["label"], select, null, key)
	_track_setting_row(row_box, source, key)
	_make_resettable(row_box, func() -> void:
		_settings.reset(source, key)
		var value: int = int(_number(_settings.get_value(source, key), 0.0))
		var index: int = values.find(value)
		select.select(index if index >= 0 else 0))
	_register_refresher(select, func() -> void:
		var value: int = int(_number(_settings.get_value(source, key), 0.0))
		var value_index: int = values.find(value)
		select.select(value_index if value_index >= 0 else 0))


## The legend for RESTART_MARK, under the sections.
func _build_restart_legend() -> void:
	var note: Label = named(Label.new(), "Restart Legend")
	note.text = RESTART_MARK + " " + RESTART_TEXT
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.modulate = Color(1.0, 1.0, 1.0, 0.6)
	_sections_parent.add_child(note, true)


# --- Family selection -------------------------------------------------------


func _on_family_selection_changed(family: String) -> void:
	var selected: String = _effects.get_effect(family)
	for section_id: String in _family_sections:
		var state: Dictionary = _family_sections[section_id]
		if state["meta"]["family"] != family:
			continue
		for id: String in state["buttons"]:
			(state["buttons"][id] as Button).set_pressed_no_signal(id == selected)
		_rebuild_family_rows(state)
		var hint: String = _effects.get_effect_hint(family)
		var hint_label: Label = state["hint"]
		hint_label.text = hint
		hint_label.visible = not hint.is_empty()
	_update_section_headers()


## The selected member's rows: rows owned by that effect (built-in SSAO's
## environment/rendering/project rows, or the selected module's rows).
func _rebuild_family_rows(state: Dictionary) -> void:
	var rows_box: VBoxContainer = state["rows_box"]
	_clear_children(rows_box)
	var family: String = state["meta"]["family"]
	var selected: String = _effects.get_effect(family)
	var rows: Array = []
	for row: Dictionary in _settings.get_rows(state["meta"]["id"]):
		if _settings.row_hidden(row):
			continue
		if row.get("effect", "") != selected:
			continue
		rows.append(row)
	RTGLog.debug("family rows rebuild: section=%s selected=%s rows=%d"
			% [state["meta"]["id"], selected, rows.size()])
	if rows.is_empty():
		var note: Label = named(Label.new(), "No Parameters")
		note.text = "No parameters for this effect."
		note.add_theme_font_size_override("font_size", 12)
		note.modulate = Color(1.0, 1.0, 1.0, 0.6)
		rows_box.add_child(note, true)
		return
	_render_scope_rows(rows_box, rows)


## After an effects restore: refresh every family selector (a boot restore no
## longer emits selection_changed) and the scene toggles.
func _on_effects_restored() -> void:
	for section_id: String in _family_sections:
		_on_family_selection_changed(_family_sections[section_id]["meta"]["family"])
	_refresh_toggles()


# --- Scene / camera / light sections ---------------------------------------


## The RTG Settings section at the top of the panel: the session options,
## then the Scene group (view toggles, debug views, camera and sun) and the
## Scopes group, set off from the tuning sections by a line.
## The chevron line (------v------) and the RTG Settings drawer it opens
## under it; the line stays put, so the same click closes it again. The
## drawer scrolls on its own once it would take over half the screen.
func _build_rtg_drawer(frame: VBoxContainer) -> void:
	var handle: HBoxContainer = named(HBoxContainer.new(), "RTG Settings Handle")
	handle.add_theme_constant_override("separation", 6)
	frame.add_child(handle, true)
	_rtg_scroll = named(ScrollContainer.new(), "RTG Settings")
	_rtg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rtg_scroll.visible = false
	frame.add_child(_rtg_scroll, true)
	_rtg_drawer = named(PanelContainer.new(), "RTG Settings")
	_rtg_drawer.add_theme_stylebox_override("panel", _section_style())
	_rtg_drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rtg_drawer.minimum_size_changed.connect(_fit_rtg_drawer)
	_rtg_scroll.add_child(_rtg_drawer, true)
	# The whole band is the click target, lines and all; it brightens on hover.
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	handle.tooltip_text = "RTG Settings: the overlay's own options, the scene view and the scopes."
	handle.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			_toggle_rtg_drawer()
			handle.accept_event())
	_rtg_chevron = named(Button.new(), "RTG Settings Expand")
	_rtg_chevron.flat = true
	_rtg_chevron.focus_mode = Control.FOCUS_NONE
	_rtg_chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE  # The band takes the clicks.
	_rtg_chevron.text = "▼"
	_rtg_chevron.add_theme_font_size_override("font_size", 12)
	_rtg_chevron.custom_minimum_size.x = 56.0
	for state: String in ["normal", "hover", "pressed", "focus"]:
		_rtg_chevron.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_rtg_chevron.pressed.connect(_toggle_rtg_drawer)
	var lines: Array[HSeparator] = []
	for side: int in 2:
		var line: HSeparator = named(HSeparator.new(), "RTG Settings Handle")
		_set_thick(line, true)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		handle.add_child(line, true)
		lines.append(line)
		if side == 0:
			handle.add_child(_rtg_chevron, true)
	var highlight: Callable = func(on: bool) -> void:
		for line: HSeparator in lines:
			line.modulate = Color(1.0, 1.0, 1.0, 0.7 if on else 0.35)
		_rtg_chevron.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0 if on else 0.75))
	highlight.call(false)
	handle.mouse_entered.connect(highlight.bind(true))
	handle.mouse_exited.connect(highlight.bind(false))


## Opens or closes the RTG Settings drawer.
func _toggle_rtg_drawer() -> void:
	_rtg_scroll.visible = not _rtg_scroll.visible
	_rtg_chevron.text = "▲" if _rtg_scroll.visible else "▼"
	_fit_rtg_drawer()


## Sizes the open drawer to its content, at most half the screen.
func _fit_rtg_drawer() -> void:
	if _rtg_scroll == null or not _rtg_scroll.visible or not is_inside_tree():
		return
	var cap: float = get_viewport_rect().size.y * 0.5
	_rtg_scroll.custom_minimum_size.y = minf(_rtg_drawer.get_combined_minimum_size().y, cap)


func _build_rtg_settings() -> void:
	var content: VBoxContainer = named(VBoxContainer.new(), "RTG Settings")
	content.add_theme_constant_override("separation", 4)
	_rtg_drawer.add_child(content, true)
	_rtg_options = named(VBoxContainer.new(), "RTG Options")
	_rtg_options.add_theme_constant_override("separation", 4)
	content.add_child(_rtg_options, true)
	var scene_content: VBoxContainer = _group(content, "Scene")
	_scene_box = named(VBoxContainer.new(), "SceneToggles")
	_scene_box.add_theme_constant_override("separation", 4)
	_build_scene_toggles()
	scene_content.add_child(_scene_box, true)
	_build_debug_rows(scene_content)
	_build_camera_controls(scene_content)
	_light_box = named(VBoxContainer.new(), "Sun")
	_light_box.add_theme_constant_override("separation", 4)
	scene_content.add_child(_light_box, true)
	_build_light_controls(_light_box)
	_scopes_box = _group(content, "Scopes")


## The debug views (Viewport debug draw and any other DEBUG_SECTION rows),
## under the view toggles.
func _build_debug_rows(parent: VBoxContainer) -> void:
	for meta: Dictionary in _settings.sections():
		if meta["id"] != DEBUG_SECTION or not _settings.section_available(DEBUG_SECTION):
			continue
		_persistent_rows = true
		_build_section(parent, meta)
		_persistent_rows = false


func _build_scene_toggles() -> void:
	_toggle_checks["textures"] = _toggle_row(_scene_box, "(T)extures",
		func() -> bool: return not _toggles.is_textures_off(),
		func(on: bool) -> void: _toggles.set_textures_off(not on))
	_toggle_checks["lighting"] = _toggle_row(_scene_box, "(L)ighting",
		func() -> bool: return not _toggles.is_lighting_off(),
		func(on: bool) -> void: _toggles.set_lighting_off(not on))
	_toggle_checks["sky"] = _toggle_row(_scene_box, "S(k)y",
		func() -> bool: return not _toggles.is_sky_off(),
		func(on: bool) -> void: _toggles.set_sky_off(not on))
	_toggle_checks["color"] = _toggle_row(_scene_box, "(C)olor",
		func() -> bool: return not _toggles.is_color_off(),
		func(on: bool) -> void: _toggles.set_color_off(not on))
	_tip(_toggle_checks["textures"], "Off: every surface gets a flat white material, "
			+ "to judge the lighting on its own (T).")
	_tip(_toggle_checks["lighting"], "Off: every directional light (the sun) at energy 0, "
			+ "to see what the sky, ambient and other lights give (L).")
	_tip(_toggle_checks["sky"], "Off: a black background, with the sky's ambient light "
			+ "and reflections off (K).")
	_tip(_toggle_checks["color"], "Off: saturation 0, to judge values without hue (C).")


func _refresh_toggles() -> void:
	if _toggles == null:
		return
	(_toggle_checks["textures"] as CheckButton).set_pressed_no_signal(not _toggles.is_textures_off())
	(_toggle_checks["lighting"] as CheckButton).set_pressed_no_signal(not _toggles.is_lighting_off())
	(_toggle_checks["sky"] as CheckButton).set_pressed_no_signal(not _toggles.is_sky_off())
	(_toggle_checks["color"] as CheckButton).set_pressed_no_signal(not _toggles.is_color_off())


func _build_camera_controls(parent: Container) -> void:
	if _camera == null:
		return
	var fov_slider := HSlider.new()
	_fov_slider = fov_slider
	fov_slider.min_value = 30.0
	fov_slider.max_value = 110.0
	fov_slider.step = 1.0
	fov_slider.value = _camera.fov
	fov_slider.custom_minimum_size = Vector2(120.0, 16.0)
	fov_slider.focus_mode = Control.FOCUS_NONE
	var fly: RTGFlyCamera = _camera as RTGFlyCamera
	var fov_tip: String = "The fly camera's vertical field of view in degrees; the mouse " \
			+ "wheel changes it too. Click the label for %d." % int(RTGFlyCamera.DEFAULT_FOV)
	if fly != null:
		_slider_row(parent, "Camera FOV", fov_slider,
			func(value: float) -> void: fly.adjust_fov(value),
			func() -> void: fly.adjust_fov(RTGFlyCamera.DEFAULT_FOV))
		_tip(fov_slider, fov_tip)
		# Keep the slider in sync with mouse-wheel FOV changes.
		fly.fov_changed.connect(func(f: float) -> void:
			fov_slider.value = f
		)
	else:
		_slider_row(parent, "Camera FOV", fov_slider,
			func(value: float) -> void: _camera.fov = value,
			func() -> void: _camera.fov = RTGFlyCamera.DEFAULT_FOV)
		_tip(fov_slider, fov_tip)


## The fly camera's rows work only while it is the view: idle while the game
## runs on its own camera (Pause the game off).
func set_fly_camera_live(on: bool) -> void:
	if _fov_slider == null or not is_instance_valid(_fov_slider):
		return
	_fov_slider.editable = on
	(_fov_slider.get_parent() as Control).modulate.a = 1.0 if on else 0.5


func _build_light_controls(parent: Container) -> void:
	# Already built, or no usable light yet (a host may add or replace it after
	# this panel is created; retarget_sun() fills the rows in then).
	if _sun_azimuth != null or not is_instance_valid(_sun):
		return
	_sun_azimuth = HSlider.new()
	_sun_azimuth.min_value = -180.0
	_sun_azimuth.max_value = 180.0
	_sun_azimuth.step = 1.0
	_sun_azimuth.value = _sun.rotation_degrees.y
	_sun_azimuth.custom_minimum_size = Vector2(120.0, 16.0)
	_sun_azimuth.focus_mode = Control.FOCUS_NONE

	_sun_elevation = HSlider.new()
	_sun_elevation.min_value = 0.0
	_sun_elevation.max_value = 180.0
	_sun_elevation.step = 1.0
	_sun_elevation.value = -_sun.rotation_degrees.x
	_sun_elevation.custom_minimum_size = Vector2(120.0, 16.0)
	_sun_elevation.focus_mode = Control.FOCUS_NONE

	_slider_row(parent, "Sun azimuth", _sun_azimuth,
		func(_value: float) -> void: _update_sun(),
		func() -> void: _sun_azimuth.value = _sun_home_azimuth)
	_slider_row(parent, "Sun elevation", _sun_elevation,
		func(_value: float) -> void: _update_sun(),
		func() -> void: _sun_elevation.value = _sun_home_elevation)
	_tip(_sun_azimuth, "The sun's compass direction in degrees. Not saved: "
			+ "a look at the scene under another light. Click the label to go back.")
	_tip(_sun_elevation, "The sun's height above the horizon in degrees (90 is overhead). "
			+ "Not saved. Click the label to go back.")


## Points the sun rows at a replacement light. A host may free and rebuild its
## lighting (Sky3D or otherwise) after startup, in whatever arrangement it
## uses; the panel keeps working instead of holding a dangling reference.
func retarget_sun(sun: DirectionalLight3D) -> void:
	if not is_instance_valid(sun):
		sun = null
	if sun == _sun:
		return
	_sun = sun
	if sun == null:
		return
	_sun_home_azimuth = sun.rotation_degrees.y
	_sun_home_elevation = -sun.rotation_degrees.x
	if _sun_azimuth == null:
		if _light_box != null:
			_build_light_controls(_light_box)
		return
	_sun_azimuth.set_value_no_signal(sun.rotation_degrees.y)
	_sun_elevation.set_value_no_signal(-sun.rotation_degrees.x)


func _update_sun() -> void:
	if is_instance_valid(_sun):
		_sun.rotation_degrees = Vector3(-_sun_elevation.value, _sun_azimuth.value, 0.0)


# --- Module note ------------------------------------------------------------


func _build_module_note() -> void:
	var missing: Array[String] = []
	var available: Array[String] = _effects.available_effects("ao")
	for id: String in KNOWN_MODULES:
		if not available.has(id):
			missing.append(_effects.get_title("ao", id))
	if missing.is_empty():
		return
	var note: Label = named(Label.new(), "Missing Modules")
	var text: String = "Modules not installed: "
	for i: int in missing.size():
		if i > 0:
			text += ", "
		text += missing[i]
	text += "\nSee design_notes.md."
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.modulate = Color(1.0, 1.0, 1.0, 0.6)
	_sections_parent.add_child(note, true)
