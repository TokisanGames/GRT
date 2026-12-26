extends "res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd"
## Engine interface for the rendering project settings: every rendering/
## setting the running engine defines, routed and filtered by RTGRoutes
## (2D, drivers, imports and limits are blocked there). A setting another
## interface already shows is left out: the ones RTGRoutes.TIES names (shown
## through a viewport or light property) and the ones RTGRenderingServer sends
## live.
##
## Writes go to ProjectSettings. A setting the engine only reads at startup
## (flagged "restart if changed") is also saved into project.godot, and its
## row notes that it needs a restart; the rest stay in memory, like any other
## RTG change, and many of them apply at once.

const RTGPropertyEnum = preload("res://addons/render_tuner/src/core/providers/rtg_property_enum.gd")
const RTGRenderingServer = preload("res://addons/render_tuner/src/core/providers/rtg_rendering_server.gd")
const RTGRoutes = preload("res://addons/render_tuner/src/core/settings/rtg_routes.gd")
const RTGSchemaBuilder = preload("res://addons/render_tuner/src/core/settings/rtg_schema_builder.gd")
const RTGUtil = preload("res://addons/render_tuner/src/core/rtg_util.gd")

## The path a setting is listed under: only engine-defined rendering settings,
## without feature-tag variants ("...size.mobile").
const ROOT: String = "rendering/"

## Paths of restart-flagged settings.
var _restart: Dictionary = {}


func _init() -> void:
	section = "project"
	title = "ProjectSettings"
	schema = []
	var shown_elsewhere: Dictionary = RTGRoutes.TIES.duplicate()
	for spec: Dictionary in RTGRenderingServer.ENTRIES:
		shown_elsewhere[spec["path"]] = true
	for info: Dictionary in ProjectSettings.get_property_list():
		var path: String = info["name"]
		if not path.begins_with(ROOT) or path.contains(".") or shown_elsewhere.has(path):
			continue
		# A setting the engine defines has a default; one a newer engine saved
		# into project.godot is only a stored value here.
		if ProjectSettings.property_get_revert(path) == null:
			continue
		var route: Dictionary = RTGRoutes.route("project/" + path)
		if route.is_empty() or bool(route.get("block", false)):
			continue
		var meta: Dictionary = _sized(info, RTGRoutes.key_meta("project", path))
		var entry: Dictionary = RTGSchemaBuilder.entry_from_info(info,
				meta.get("label", label_of(path)), meta)
		if entry.is_empty():
			continue
		entry["route"] = route
		entry["meta"] = meta
		if int(info["usage"]) & PROPERTY_USAGE_RESTART_IF_CHANGED:
			_restart[path] = true
			entry["restart"] = true
		schema.append(entry)
		defaults[path] = ProjectSettings.property_get_revert(path)


## `meta` with a slider range for a number the engine gives no range hint
## (a texture memory budget in MB, a decay time in ms): zero to four times the
## larger of its default and its current value.
static func _sized(info: Dictionary, meta: Dictionary) -> Dictionary:
	var kind: int = int(info["type"])
	if (kind != TYPE_INT and kind != TYPE_FLOAT) or int(info["hint"]) == PROPERTY_HINT_RANGE \
			or meta.has("max"):
		return meta
	var path: String = info["name"]
	var top: float = 4.0 * maxf(absf(float(ProjectSettings.property_get_revert(path))),
			absf(float(ProjectSettings.get_setting(path))))
	if top <= 1.0:
		return meta
	var sized: Dictionary = meta.duplicate()
	sized["max"] = ceilf(top) if kind == TYPE_INT else top
	return sized


## "rendering/textures/decals/filter" -> "Decals Filter";
## "rendering/reflections/specular_occlusion/enabled" -> "Specular Occlusion";
## "rendering/textures/streaming/min_lod" -> "Min LOD". A one-word name is
## too vague alone, so it carries its parent's name.
static func label_of(path: String) -> String:
	var name: String = path.get_file()
	var parent: String = path.get_base_dir().get_file()
	if name.begins_with(parent + "_"):
		name = name.substr(parent.length() + 1)
	if name == "enabled" or name == "enable":
		return RTGUtil.humanize(parent)
	if not name.contains("_"):
		return RTGUtil.humanize(parent) + " " + RTGUtil.humanize(name)
	return RTGUtil.humanize(name)


func has_target() -> bool:
	return true


func doc_ref(key: String) -> Dictionary:
	return {"class": "ProjectSettings", "member": key} if has_key(key) else {}


func get_live(key: String) -> Variant:
	if not has_key(key):
		return null
	return ProjectSettings.get_setting(key, defaults.get(key))


func set_live(key: String, value: Variant) -> void:
	if not has_key(key):
		return
	ProjectSettings.set_setting(key, value)
	if _restart.has(key):
		# Read once at startup: saved so the next run uses it.
		ProjectSettings.save()


func get_default(key: String) -> Variant:
	return defaults.get(key)


## Each setting goes where RTGRoutes puts its path. A bool named "enabled"
## is the switch for the other settings in its folder
## (rendering/textures/streaming/enabled hides the streaming budget).
func section_contributions() -> Array:
	var switches: Dictionary = {}  # folder -> its "enabled" setting's row id
	for entry: Dictionary in schema:
		var path: String = entry["key"]
		if entry["type"] == "bool" and path.get_file() == "enabled":
			switches[path.get_base_dir()] = "%s/%s" % [section, path]
	var rows: Array = []
	for entry: Dictionary in schema:
		var path: String = entry["key"]
		var plain: Dictionary = entry.duplicate()
		plain.erase("route")
		plain.erase("meta")
		var row: Dictionary = routed_row(plain, entry["route"], entry["meta"],
				path.get_base_dir().get_file())
		var switch: String = switches.get(path.get_base_dir(), "")
		if switch == "%s/%s" % [section, path]:
			row["gate"] = true
		elif not switch.is_empty() and not row.has("gated_by"):
			row["gated_by"] = switch
		if bool(entry.get("restart", false)):
			row["note"] = "restart"
		rows.append(row)
	return RTGPropertyEnum.contributions_of(rows)
