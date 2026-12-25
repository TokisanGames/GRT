@tool
class_name RTGConfigStore
extends RefCounted
## Persistence for Render Tuner settings: a single rtg_config.ini holding a
## [global] section plus one section per scene, keyed by the scene file path
## (e.g. [res://src/main.tscn]). Load order is [global] first, then the scene
## section overrides per key. Each section carries ONE key, "settings": a
## dictionary of sub-dictionaries, one per settings provider section
## (environment, viewport, light, rendering, project, per-effect, effects,
## scene) plus rtg (the overlay's own preferences).
##
## There is deliberately no migration from the pre-0.4 ini shape (separate
## render/ao/tuner keys): those files are simply ignored, and unknown settings
## sub-sections are never retained.
##
## File locations. The rule is "read and write the same file":
## - Editor and editor playtests (not `template`): `res://rtg_config.ini`, so
##   tuning lives in the project and gets committed. A stale `user://` file
##   left by a test export can never shadow it.
## - Exported games (`template`): `user://rtg_config.ini` for writes, with
##   `res://rtg_config.ini` (if shipped) as read-only defaults under it. The
##   first save creates the user file; later saves never touch the PCK.
##
## A failed write (e.g. the file is locked) keeps the store dirty, so the
## change is retried on the next save instead of being silently dropped.
const FILE_NAME: String = "rtg_config.ini"
const GLOBAL_SECTION: String = "global"
const SETTINGS_KEY: String = "settings"
## The settings sub-section holding the overlay's own preferences.
const PREFS_KEY: String = "rtg"

var _config := ConfigFile.new()
var _path: String = ""
var _dirty: bool = false
## Counts reload()s, so copies of the stored data know when they are stale.
var generation: int = 0


func _init() -> void:
	_path = _detect_path()
	_migrate_legacy_file(_path)  # Deprecated: remove after 2027-01-01.
	_migrate_legacy_keys_in(_path)  # Deprecated: remove after 2027-01-01.
	reload()


## True for exported builds (debug and release), false in the editor and in
## playtests run from the project sources.
static func is_exported() -> bool:
	return OS.has_feature("template")


static func _detect_path() -> String:
	if is_exported():
		return "user://" + FILE_NAME
	if _res_writable():
		return "res://" + FILE_NAME
	return "user://" + FILE_NAME


static func _res_writable() -> bool:
	if not FileAccess.file_exists("res://project.godot"):
		return false
	var test: String = "res://" + FILE_NAME + ".write_test"
	var file: FileAccess = FileAccess.open(test, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test))
	return true


## Section name for a scene's overrides: the scene file path, or [global]
## when the scene has no file path (never saved / built in code).
static func scene_section_for(scene: Node) -> String:
	if scene == null or scene.scene_file_path.is_empty():
		return GLOBAL_SECTION
	return scene.scene_file_path


## A copy of the settings dict stored for `scope`, or {} when none. A copy,
## because changing the stored dict in place would make save_settings() see
## no change and skip the write.
func load_settings(scope: String) -> Dictionary:
	var value: Variant = get_value(scope, SETTINGS_KEY, {})
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


## Replaces the settings dict stored for `scope` and writes the file.
func save_settings(scope: String, settings: Dictionary) -> void:
	set_settings(scope, settings)
	save()


## Replaces the settings dict stored for `scope`; save() writes it.
func set_settings(scope: String, settings: Dictionary) -> void:
	set_value(scope, SETTINGS_KEY, settings)


## Removes a whole section (a scene's saved tuning), and with `write` writes
## the file.
func erase_section(section: String, write: bool = true) -> void:
	if not _config.has_section(section):
		return
	_config.erase_section(section)
	_dirty = true
	if write:
		save()


func reload() -> void:
	_config = ConfigFile.new()
	_dirty = false
	generation += 1
	if not is_exported():
		# Dev project: the res:// file is the single source of truth.
		_merge_into(_config, _path)
	else:
		# Export: shipped defaults first (if the ini made it into the PCK),
		# then the player's own saves on top, per key.
		_merge_into(_config, "res://" + FILE_NAME)
		_merge_into(_config, "user://" + FILE_NAME)
	_migrate_legacy_keys(_config)  # Deprecated: remove after 2027-01-01.


static func _merge_into(dest: ConfigFile, path: String) -> void:
	var src := ConfigFile.new()
	if src.load(path) != OK:
		return
	for section: String in src.get_sections():
		for key: String in src.get_section_keys(section):
			dest.set_value(section, key, src.get_value(section, key))


func get_value(section: String, key: String, default: Variant = null) -> Variant:
	return _config.get_value(section, key, default)


## Skips identical writes so save() only touches disk on real changes.
func set_value(section: String, key: String, value: Variant) -> void:
	if _config.has_section_key(section, key) and _config.get_value(section, key) == value:
		return
	_config.set_value(section, key, value)
	_dirty = true


func has_section(section: String) -> bool:
	return _config.has_section(section)


func save() -> void:
	if not _dirty:
		return
	var err: Error = _config.save(_path)
	if err != OK:
		# Keep dirty: the file may be locked (viewer/sync/AV); the next save
		# retries instead of the change being lost.
		push_warning("RTG: failed to save %s (error %d), will retry" % [_path, err])
		return
	_dirty = false

# --- Deprecated: remove after 2027-01-01 ------------------------------------
# Upgrades configs saved before the rename: Godot Render Tuner (GRT) saved
# grt_config.ini, with the overlay's own preferences under "grt", and
# "overlay_in_export" for what is now "export_overlay". This block, its three
# calls in _init() and reload(), and its checks in tools/headless_check.gd go
# together.

const LEGACY_FILE_NAME: String = "grt_config.ini"
const LEGACY_PREFS_KEY: String = "grt"
## Old preference names, and what they are called now.
const LEGACY_PREF_NAMES: Dictionary = {"overlay_in_export": "export_overlay"}


## Renames a grt_config.ini beside `path` to rtg_config.ini, unless that
## already exists.
static func _migrate_legacy_file(path: String) -> void:
	var legacy: String = path.get_base_dir().path_join(LEGACY_FILE_NAME)
	if FileAccess.file_exists(path) or not FileAccess.file_exists(legacy):
		return
	var error: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(legacy),
			ProjectSettings.globalize_path(path))
	if error == OK:
		print("Render Tuner: renamed %s to %s" % [legacy, path])
	else:
		push_warning("Render Tuner: could not rename %s to %s: %s" % [legacy, path, error_string(error)])


## Rewrites the file at `path` with the overlay's preferences moved from
## "grt" to "rtg" and renamed, if it still has an old key.
static func _migrate_legacy_keys_in(path: String) -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK or not _migrate_legacy_keys(config):
		return
	var error: Error = config.save(path)
	if error == OK:
		print("Render Tuner: renamed old preference keys in %s" % path)
	else:
		push_warning("Render Tuner: could not update %s: %s" % [path, error_string(error)])


## Moves the overlay's preferences from "grt" to "rtg" and gives old
## preference names their new ones, in every section of `config`; true if
## anything moved. Also run on every load, for the read-only defaults an
## exported game ships in res://.
static func _migrate_legacy_keys(config: ConfigFile) -> bool:
	var moved: bool = false
	for section: String in config.get_sections():
		var value: Variant = config.get_value(section, SETTINGS_KEY, null)
		if not value is Dictionary:
			continue
		var settings: Dictionary = value
		var changed: bool = false
		if settings.has(LEGACY_PREFS_KEY):
			if not settings.has(PREFS_KEY):
				settings[PREFS_KEY] = settings[LEGACY_PREFS_KEY]
			settings.erase(LEGACY_PREFS_KEY)
			changed = true
		if settings.get(PREFS_KEY) is Dictionary:
			var prefs: Dictionary = settings[PREFS_KEY]
			for old: String in LEGACY_PREF_NAMES:
				if prefs.has(old):
					if not prefs.has(LEGACY_PREF_NAMES[old]):
						prefs[LEGACY_PREF_NAMES[old]] = prefs[old]
					prefs.erase(old)
					changed = true
		if changed:
			config.set_value(section, SETTINGS_KEY, settings)
			moved = true
	return moved
