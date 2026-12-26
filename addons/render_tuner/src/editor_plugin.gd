@tool
extends EditorPlugin
## Render Tuner — editor plugin wiring.
##
## Activating the plugin (Project Settings > Plugins) wires the project up
## for drop-in use, with zero scene changes required:
##  - registers the `RTG` autoload (`core/rtg_core.gd`), which applies
##    rtg_config.ini as scenes load, owns the shared effects / scene toggles /
##    render options, and opens the in-game tuner overlay on its hotkey.
##    While the game runs it consumes nothing.
##  - registers the AO modules' shader globals (`cortao_texture`,
##    `xe_gtao_texture`), which the Materials apply mode reads through the
##    modules' .gdshaderinc includes. They default to a shared 1x1 white
##    texture, so nothing darkens before a module first publishes.
##  - adds a RenderTuner menu to the 3D editor's toolbar: the overlay
##    preferences and the video scopes, shown at the bottom of the 3D viewport.
## Deactivating removes both again (a project that ships without the addon
## should not keep dead settings). Registration is idempotent, and it is
## re-checked on every editor start (_enter_tree) so a project enabled
## before these entries existed — or one where they were removed manually —
## is repaired.

const RTGConfigStore = preload("res://addons/render_tuner/src/core/storage/rtg_config_store.gd")
const RTGPrefs = preload("res://addons/render_tuner/src/core/storage/rtg_prefs.gd")
const RTGScopes = preload("res://addons/render_tuner/src/ui/scopes/rtg_scopes.gd")

const AUTOLOAD_NAME: String = "RTG"
## The leading "*" marks the autoload as an enabled singleton in
## project.godot (what the editor's UI writes).
const AUTOLOAD_VALUE: String = "*res://addons/render_tuner/src/core/rtg_core.gd"
## Shared 1x1 white default texture for both modules' shader globals.
const WHITE_TEXTURE: String = "res://addons/render_tuner/shared/white.png"
const SHADER_GLOBALS: Dictionary = {
	"cortao_texture": "sampler2D",
	"xe_gtao_texture": "sampler2D",
}
## RenderTuner menu items.
enum Item { APPLY_AT_START, EXPORT, HOTKEY, SCOPES, ZEBRA, SCOPE_FIRST = 10 }

var _menu: MenuButton
var _hotkey_dialog: AcceptDialog
var _scopes: RTGScopes
## The overlay preferences, read from and written to rtg_config.ini, which
## the game's tuner also writes.
var _store: RTGConfigStore
var _prefs: RTGPrefs


func _enable_plugin() -> void:
	_register()


func _disable_plugin() -> void:
	_unregister()


func _enter_tree() -> void:
	# Repair pass for the running session: registers anything missing. Only
	# touches ProjectSettings when something is actually absent.
	_register()
	_store = RTGConfigStore.new()
	_prefs = RTGPrefs.new()
	_load_prefs()
	_build_menu()
	_attach_scopes.call_deferred()
	# The game's tuner may have changed the preferences meanwhile.
	EditorInterface.get_base_control().get_window().focus_entered.connect(_on_editor_focus)


func _exit_tree() -> void:
	var window: Window = EditorInterface.get_base_control().get_window()
	if window.focus_entered.is_connected(_on_editor_focus):
		window.focus_entered.disconnect(_on_editor_focus)
	if _menu != null:
		remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _menu)
		_menu.queue_free()
		_menu = null
	if _hotkey_dialog != null:
		_hotkey_dialog.queue_free()
		_hotkey_dialog = null
	if _scopes != null and is_instance_valid(_scopes):
		_scopes.queue_free()
	_scopes = null


# --- RenderTuner menu and scopes ---------------------------------------------


func _load_prefs() -> void:
	_store.reload()
	_prefs.load(_store.load_settings(RTGConfigStore.GLOBAL_SECTION).get("rtg", {}))


## Writes one preference into the ini's [global] settings.rtg, keeping the
## rest of the file as it is on disk.
func _save_pref(key: String, value: Variant) -> void:
	_load_prefs()
	_prefs.set_value(key, value)
	var data: Dictionary = _store.load_settings(RTGConfigStore.GLOBAL_SECTION)
	data["rtg"] = _prefs.serialize()
	_store.save_settings(RTGConfigStore.GLOBAL_SECTION, data)
	_store.save()


func _build_menu() -> void:
	_menu = MenuButton.new()
	_menu.text = "RenderTuner"
	_menu.flat = true
	_menu.switch_on_hover = true
	var popup: PopupMenu = _menu.get_popup()
	popup.hide_on_checkable_item_selection = false
	popup.add_check_item("Apply at start", Item.APPLY_AT_START)
	popup.set_item_tooltip(popup.get_item_index(Item.APPLY_AT_START),
			"Apply rtg_config.ini when the game starts and when scenes change.")
	popup.add_check_item("Export Overlay", Item.EXPORT)
	popup.set_item_tooltip(popup.get_item_index(Item.EXPORT),
			"Allow the overlay hotkey in exported builds. Off for shipping.")
	popup.add_item("Change overlay hotkey...", Item.HOTKEY)
	popup.add_separator("Scopes")
	popup.add_check_item("Show video scopes", Item.SCOPES)
	popup.set_item_tooltip(popup.get_item_index(Item.SCOPES),
			"Show the scopes checked below at the bottom of the 3D view.")
	for i: int in RTGScopes.IDS.size():
		popup.add_check_item(RTGScopes.LABELS[RTGScopes.IDS[i]], Item.SCOPE_FIRST + i)
	popup.about_to_popup.connect(func() -> void:
		_load_prefs()
		_sync_menu()
	)
	popup.add_separator()
	popup.add_check_item("Zebra stripes on clipped areas", Item.ZEBRA)
	popup.set_item_tooltip(popup.get_item_index(Item.ZEBRA),
			"Draw diagonal stripes on the parts of the 3D view at 100% brightness.")
	popup.id_pressed.connect(_on_menu_id)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _menu)
	_sync_menu()


func _sync_menu() -> void:
	var popup: PopupMenu = _menu.get_popup()
	popup.set_item_checked(popup.get_item_index(Item.APPLY_AT_START),
			bool(_prefs.get_value("apply_at_start", true)))
	popup.set_item_checked(popup.get_item_index(Item.EXPORT),
			bool(_prefs.get_value("export_overlay", false)))
	popup.set_item_text(popup.get_item_index(Item.HOTKEY),
			"Change overlay hotkey (%s)..." % _prefs.hotkey_label())
	popup.set_item_checked(popup.get_item_index(Item.SCOPES), bool(_prefs.get_value("scopes", false)))
	popup.set_item_checked(popup.get_item_index(Item.ZEBRA), bool(_prefs.get_value("zebra", false)))
	for i: int in RTGScopes.IDS.size():
		popup.set_item_checked(popup.get_item_index(Item.SCOPE_FIRST + i),
				bool(_prefs.get_value("scope_" + RTGScopes.IDS[i], true)))


func _on_menu_id(id: int) -> void:
	match id:
		Item.APPLY_AT_START:
			_save_pref("apply_at_start", not bool(_prefs.get_value("apply_at_start", true)))
		Item.EXPORT:
			_save_pref("export_overlay", not bool(_prefs.get_value("export_overlay", false)))
		Item.HOTKEY:
			_ask_hotkey()
		Item.SCOPES:
			_save_pref("scopes", not bool(_prefs.get_value("scopes", false)))
			_apply_scopes()
		Item.ZEBRA:
			_save_pref("zebra", not bool(_prefs.get_value("zebra", false)))
			_apply_scopes()
		_:
			var key: String = "scope_" + RTGScopes.IDS[id - Item.SCOPE_FIRST]
			_save_pref(key, not bool(_prefs.get_value(key, true)))
			_apply_scopes()
	_sync_menu()


## Puts the scopes over the first 3D viewport, at its bottom center.
func _attach_scopes() -> void:
	var viewport: SubViewport = EditorInterface.get_editor_viewport_3d(0)
	if viewport == null or viewport.get_parent() == null:
		return
	# SubViewport < SubViewportContainer < the viewport's frame, which also
	# holds the overlay the editor draws its own info on.
	var frame: Control = viewport.get_parent().get_parent() as Control
	if frame == null:
		return
	_scopes = RTGScopes.new()
	_scopes.name = "RTGScopes"
	_scopes.source = viewport
	_scopes.ui_scale = EditorInterface.get_editor_scale()
	frame.add_child(_scopes)
	_apply_scopes()


func _apply_scopes() -> void:
	if _scopes == null or not is_instance_valid(_scopes):
		return
	_scopes.shown = bool(_prefs.get_value("scopes", false))
	_scopes.zebra = bool(_prefs.get_value("zebra", false))
	for id: String in RTGScopes.IDS:
		_scopes.set_scope(id, bool(_prefs.get_value("scope_" + id, true)))


func _on_editor_focus() -> void:
	_load_prefs()
	_apply_scopes()


## Asks for the new overlay hotkey: the next key pressed with its modifiers.
func _ask_hotkey() -> void:
	if _hotkey_dialog == null:
		_hotkey_dialog = AcceptDialog.new()
		_hotkey_dialog.title = "Overlay Hotkey"
		_hotkey_dialog.get_ok_button().text = "Cancel"
		_hotkey_dialog.window_input.connect(_on_hotkey_input)
		EditorInterface.get_base_control().add_child(_hotkey_dialog)
	_hotkey_dialog.dialog_text = "Press the new key combination, e.g. Alt+`.\nNow: %s" % _prefs.hotkey_label()
	_hotkey_dialog.popup_centered()


func _on_hotkey_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_ESCAPE]:
		return  # Wait for the key itself; Esc closes the dialog.
	var mods: int = (1 if key.ctrl_pressed else 0) | (2 if key.alt_pressed else 0) \
			| (4 if key.shift_pressed else 0) | (8 if key.meta_pressed else 0)
	_save_pref("hotkey_key", code)
	_save_pref("hotkey_mods", mods)
	_hotkey_dialog.set_input_as_handled()
	_hotkey_dialog.hide()
	_sync_menu()


func _register() -> void:
	# Before anything else: adding an autoload makes the editor reload the
	# list, which would try to load the old one's missing script again.
	var changed: bool = _remove_legacy_autoload()  # Deprecated: remove after 2027-01-01.
	if str(ProjectSettings.get_setting("autoload/" + AUTOLOAD_NAME, "")) != AUTOLOAD_VALUE:
		add_autoload_singleton(AUTOLOAD_NAME, AUTOLOAD_VALUE.trim_prefix("*"))
		# add_autoload_singleton may store the path without the singleton
		# marker; normalize so the running game treats it as a singleton.
		if str(ProjectSettings.get_setting("autoload/" + AUTOLOAD_NAME, "")) != AUTOLOAD_VALUE:
			ProjectSettings.set_setting("autoload/" + AUTOLOAD_NAME, AUTOLOAD_VALUE)
		changed = true
	for global_name: String in SHADER_GLOBALS:
		if _register_global(global_name):
			changed = true
	if changed:
		ProjectSettings.save()


func _register_global(global_name: String) -> bool:
	var setting: String = "shader_globals/" + global_name
	if not ProjectSettings.has_setting(setting):
		ProjectSettings.set_setting(setting, {"type": "sampler2D", "value": WHITE_TEXTURE})
	# New globals are only read from ProjectSettings at startup; also make
	# the global available in the live editor session.
	if not RenderingServer.global_shader_parameter_get_list().has(global_name):
		var white: Texture2D = load(WHITE_TEXTURE)
		if white == null:
			push_warning("RenderTuner: %s not importable yet; global %s defaults to empty" % [WHITE_TEXTURE, global_name])
		RenderingServer.global_shader_parameter_add(global_name,
				RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, white)
		return true
	return false


func _unregister() -> void:
	if ProjectSettings.has_setting("autoload/" + AUTOLOAD_NAME):
		remove_autoload_singleton(AUTOLOAD_NAME)
	for global_name: String in SHADER_GLOBALS:
		if RenderingServer.global_shader_parameter_get_list().has(global_name):
			RenderingServer.global_shader_parameter_remove(global_name)
		# Assigning null erases the setting.
		ProjectSettings.set_setting("shader_globals/" + global_name, null)
	ProjectSettings.save()

# --- Deprecated: remove after 2027-01-01 ------------------------------------
# The autoload's name before the rename: Godot Render Tuner (GRT) registered
# its autoload as GRT, pointing at grt_autoload.gd.

const LEGACY_AUTOLOAD_NAME: String = "GRT"


## Removes the old autoload, if a project still has it; true if it did.
func _remove_legacy_autoload() -> bool:
	var setting: String = "autoload/" + LEGACY_AUTOLOAD_NAME
	if not str(ProjectSettings.get_setting(setting, "")).contains("addons/render_tuner/"):
		return false
	remove_autoload_singleton(LEGACY_AUTOLOAD_NAME)
	if ProjectSettings.has_setting(setting):
		ProjectSettings.set_setting(setting, null)
	print("RenderTuner: removed the old GRT autoload")
	return true
