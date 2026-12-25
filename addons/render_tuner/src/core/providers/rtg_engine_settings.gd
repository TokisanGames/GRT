extends "res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd"
## Engine-wide frame pacing settings with live getters and setters: the FPS
## cap (Engine.max_fps) and the main window's vsync mode. Both are readable,
## so their starting value is the live state; defaults are the project
## settings the engine starts from. Routed into the performance section.

const RTGSchemaBuilder = preload("res://addons/render_tuner/src/core/settings/rtg_schema_builder.gd")

const ENTRIES: Array[Dictionary] = [
	{"key": "max_fps", "path": "application/run/max_fps", "label": "FPS Cap (0 = none)",
		"overrides": {"min": 0.0, "max": 360.0, "step": 1.0}},
	{"key": "vsync_mode", "path": "display/window/vsync/vsync_mode", "label": "V-Sync"},
]


func _init() -> void:
	section = "engine"
	title = "Engine"
	var infos: Dictionary = {}
	for info: Dictionary in ProjectSettings.get_property_list():
		infos[info["name"]] = info
	for spec: Dictionary in ENTRIES:
		var info: Dictionary = infos.get(spec["path"], {})
		if info.is_empty():
			continue
		var renamed: Dictionary = info.duplicate()
		renamed["name"] = spec["key"]
		var entry: Dictionary = RTGSchemaBuilder.entry_from_info(
				renamed, spec["label"], spec.get("overrides", {}))
		if entry.is_empty():
			continue
		schema.append(entry)
		defaults[spec["key"]] = ProjectSettings.get_setting_with_override(spec["path"])


func section_contributions() -> Array:
	var rows: Array = []
	for entry: Dictionary in schema:
		rows.append(build_row(entry, {}))
	return [{"section": {"id": "performance"}, "rows": rows}]


func has_target() -> bool:
	return true


## The FPS cap is Engine.max_fps; vsync is documented as its project
## setting, with its options on DisplayServer's enum.
func doc_ref(key: String) -> Dictionary:
	match key:
		"max_fps":
			return {"class": "Engine", "member": "max_fps"}
		"vsync_mode":
			return {"class": "ProjectSettings", "member": "display/window/vsync/vsync_mode",
				"call": "DisplayServer.window_set_vsync_mode", "enum": "DisplayServer.VSyncMode"}
	return {}


func get_live(key: String) -> Variant:
	match key:
		"max_fps":
			return Engine.max_fps
		"vsync_mode":
			return DisplayServer.window_get_vsync_mode()
	return null


func set_live(key: String, value: Variant) -> void:
	match key:
		"max_fps":
			Engine.max_fps = int(value)
		"vsync_mode":
			DisplayServer.window_set_vsync_mode(int(value) as DisplayServer.VSyncMode)
