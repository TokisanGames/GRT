extends "res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd"
## The generic live-Object engine interface — registered for the Environment
## resource, the game's Viewport and the sun (a DirectionalLight3D). Every
## stored property of the class (and its parents, up to the node basics) is
## listed from ClassDB with its Inspector group, and RTGRoutes decides which
## section shows it or blocks it. A property the running engine doesn't have
## doesn't appear, and one a newer engine adds appears by itself: Godot 4.3
## shows no AgX or contact shadows, 4.7 adds SMAA. Labels are the key without
## its group's prefix ("ssao_radius" in SSAO is "Radius"), unless RTGRoutes
## gives one.

const RTGPropertyEnum = preload("res://addons/render_tuner/src/core/providers/rtg_property_enum.gd")
const RTGRoutes = preload("res://addons/render_tuner/src/core/settings/rtg_routes.gd")
const RTGSchemaBuilder = preload("res://addons/render_tuner/src/core/settings/rtg_schema_builder.gd")
const RTGUtil = preload("res://addons/render_tuner/src/core/rtg_util.gd")

## Project setting the renderer also needs on for a light's contact shadows
## (Godot 4.8+); read every frame, so set in memory rather than saved. Lights
## allow contact shadows by default, so the sun's "Contact Shadows" row shows
## and sets both: on only when the light and the project both are.
const CONTACT_SHADOW_SETTING: String = "rendering/lights_and_shadows/contact_shadow/enabled"
const CONTACT_SHADOW_KEY: String = "shadow_contact_shadows_allow"

## Where values go: `target.get(key)` / `target.set(key)`.
var target: Object

## Keys shown beyond the class's own groups, by the class that has them: a
## node's visibility as its section's switch.
var extra_keys: Dictionary = {}
## Built on the first section_contributions().
var _built: Array = []
var _was_built: bool = false


## Re-points the provider at a live object. Returns true when the target
## changed (the facade then captures a fresh baseline and replays overrides).
## The first bind also captures the engine defaults from a fresh instance of
## the target's class, so every row has a real default to reset to.
func bind(object: Object) -> bool:
	var changed: bool = object != (target if is_instance_valid(target) else null)
	target = object
	if changed and object != null and is_instance_valid(object) and defaults.is_empty():
		_capture_defaults(object.get_class())
	return changed


## Reads the engine defaults for every schema key off a fresh instance of
## `class_name` (the bind target's class, e.g. "Environment" or the host's
## concrete light class).
func _capture_defaults(class_name_str: String) -> void:
	if not ClassDB.class_exists(class_name_str) or not ClassDB.can_instantiate(class_name_str):
		return
	var instance: Object = ClassDB.instantiate(class_name_str)
	if instance == null:
		return
	for entry: Dictionary in schema:
		defaults[entry["key"]] = instance.get(entry["key"])
	if defaults.has(CONTACT_SHADOW_KEY):
		defaults[CONTACT_SHADOW_KEY] = bool(defaults[CONTACT_SHADOW_KEY]) \
				and bool(ProjectSettings.property_get_revert(CONTACT_SHADOW_SETTING))
	if instance is Node:
		instance.free()  # Resources are RefCounted and die with the reference


func has_target() -> bool:
	return target != null and is_instance_valid(target)


func get_live(key: String) -> Variant:
	if not has_target():
		return null
	if key == CONTACT_SHADOW_KEY:
		return bool(target.get(key)) \
				and bool(ProjectSettings.get_setting(CONTACT_SHADOW_SETTING, false))
	return target.get(key)


func set_live(key: String, value: Variant) -> void:
	if has_target():
		target.set(key, value)
		if key == CONTACT_SHADOW_KEY:
			ProjectSettings.set_setting(CONTACT_SHADOW_SETTING, bool(value))


## The ClassDB class the schema is built against (the bind target may arrive
## later, and schemas are version-gated per class, not per instance).
func target_class_name() -> String:
	match section:
		"environment":
			return "Environment"
		"viewport":
			return "Viewport"
		"light":
			# directional_shadow_* only exist on the directional class.
			return "DirectionalLight3D"
	return ""


func doc_ref(key: String) -> Dictionary:
	if not has_key(key):
		return {}
	return {"class": extra_keys.get(key, target_class_name()), "member": key}


func section_contributions() -> Array:
	if _was_built:
		return _built
	_was_built = true
	var listed: Array[Dictionary] = []
	# Extra keys first: they are their sections' switches.
	for key: String in extra_keys:
		listed.append({"info": RTGSchemaBuilder.find_property(extra_keys[key], key),
			"group": "", "group_prefix": "", "subgroup": "", "subgroup_prefix": ""})
	listed.append_array(RTGSchemaBuilder.class_properties(target_class_name()))
	var rows: Array = []
	# "<group>/<subgroup>" -> the id of that group's switch.
	var gates: Dictionary = {}
	for property: Dictionary in listed:
		var row: Dictionary = _row(property["info"], property["group"],
				property["group_prefix"], property["subgroup"], property["subgroup_prefix"])
		if row.is_empty():
			continue
		var group: String = property["group"]
		var subgroup: String = property["subgroup"]
		var own: String = group + "/" + subgroup
		var outer: String = group + "/"
		# A bool "<prefix>enabled" switch hides the rest of its group.
		var prefix: String = property["subgroup_prefix"] if not subgroup.is_empty() \
				else property["group_prefix"]
		var is_gate: bool = bool(row["gate"]) or (row["type"] == "bool" \
				and not group.is_empty() and row["key"] == prefix + "enabled" \
				and not bool(row["hidden"]))
		if not subgroup.is_empty() and not is_gate and gates.has(own):
			row["gated_by"] = gates[own]
		elif not row.has("gated_by") and gates.has(outer) \
				and not (is_gate and subgroup.is_empty()):
			row["gated_by"] = gates[outer]
		if is_gate:
			row["gate"] = true
			gates[own] = "%s/%s" % [section, row["key"]]
		rows.append(row)
	_built = contributions_of(rows)
	for row: Dictionary in rows:
		if not has_key(row["key"]):
			schema.append(row)
	return _built


## One routed display row for a listed property, or {} when it is blocked,
## unrouted or has no row type.
func _row(info: Dictionary, group: String, group_prefix: String, subgroup: String,
		subgroup_prefix: String) -> Dictionary:
	if info.is_empty():
		return {}
	var key: String = info["name"]
	var route: Dictionary = RTGRoutes.route(
			RTGRoutes.path_of(section, group, subgroup, key))
	if route.is_empty() or bool(route.get("block", false)):
		return {}
	var meta: Dictionary = RTGRoutes.key_meta(section, key)
	var label: String = meta.get("label", RTGUtil.derive_label(
			key, [group_prefix, subgroup_prefix], {}))
	var entry: Dictionary = RTGSchemaBuilder.entry_from_info(info, label, meta)
	if entry.is_empty():
		return {}
	return routed_row(entry, route, meta,
			subgroup if not subgroup.is_empty() else group)


## Rows grouped into one contribution per (section, scope), in first-seen
## order.
static func contributions_of(rows: Array) -> Array:
	var out: Array = []
	var index: Dictionary = {}
	for row: Dictionary in rows:
		var id: String = "%s|%s" % [row["section"], row["scope"]]
		if not index.has(id):
			index[id] = out.size()
			out.append({"section": {"id": row["section"]}, "scope": row["scope"],
				"scope_title": row.get("scope_title", ""), "rows": []})
		out[index[id]]["rows"].append(row)
	return out


static func for_environment() -> RTGPropertyEnum:
	var provider := RTGPropertyEnum.new()
	provider.section = "environment"
	provider.title = "Environment"
	return provider


static func for_viewport() -> RTGPropertyEnum:
	var provider := RTGPropertyEnum.new()
	provider.section = "viewport"
	provider.title = "Viewport"
	return provider


## The sun. Its visibility is the Lighting section's switch.
static func for_light() -> RTGPropertyEnum:
	var provider := RTGPropertyEnum.new()
	provider.section = "light"
	provider.title = "Light"
	provider.extra_keys = {"visible": "Node3D"}
	return provider
