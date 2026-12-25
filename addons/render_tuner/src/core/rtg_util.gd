@tool
extends RefCounted
## Small static helpers used across RTG: debug logging, build and plugin
## checks, script discovery, class lookups, labels from setting keys, value
## comparison and text wrapping.

## The plugin's manifest, as listed in the project's enabled editor plugins.
const PLUGIN_PATH: String = "res://addons/render_tuner/plugin.cfg"
## Tokens kept verbatim (uppercase) when humanizing key remainders.
const ACRONYMS: Dictionary = {
	"ao": true, "hdr": true, "msaa": true, "fxaa": true, "smaa": true,
	"taa": true, "ssil": true, "ssao": true, "ssr": true, "sdfgi": true,
	"gi": true, "agx": true, "lod": true, "uv": true, "fov": true,
	"mb": true, "ggx": true, "vrs": true, "fsr": true,
}
## Tooltip text width, in characters: WRAP for short texts, growing up to WRAP_MAX.
const WRAP: int = 72
const WRAP_MAX: int = 120


## Prints `message` when RTG_DEBUG=1 (or GRT_DEBUG=1, deprecated: remove
## after 2027-01-01) is set in the environment: a normal run prints nothing
## and pays one environment lookup, only where a caller already does
## something noteworthy.
static func debug(message: String) -> void:
	# Deprecated: remove the GRT_DEBUG check after 2027-01-01.
	if OS.get_environment("RTG_DEBUG") == "1" or OS.get_environment("GRT_DEBUG") == "1":
		print("RenderTuner debug: " + message)


## True for exported builds (debug and release), false in the editor and in
## playtests run from the project sources.
static func is_exported() -> bool:
	return OS.has_feature("template")


## True when the RTG editor plugin is enabled in the project (in exports
## too: the setting is exported with the project).
static func plugin_enabled() -> bool:
	var enabled: PackedStringArray = ProjectSettings.get_setting(
			"editor_plugins/enabled", PackedStringArray())
	return enabled.has(PLUGIN_PATH)


## The .gd scripts directly in `dir`, also in exported games (where they are
## listed under their .remap name).
static func script_files(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for file_name: String in DirAccess.get_files_at(dir):
		file_name = file_name.trim_suffix(".remap")
		if file_name.ends_with(".gd") and not out.has(dir + "/" + file_name):
			out.append(dir + "/" + file_name)
	return out


## True when `node` is `class_name_str` natively or through its script chain
## (a GDScript `class_name`, including inherited script classes).
static func is_instance_of_class(node: Object, class_name_str: String) -> bool:
	if ClassDB.class_exists(class_name_str):
		return node.is_class(class_name_str)
	var script: Script = node.get_script()
	while script != null:
		if script.get_global_name() == class_name_str:
			return true
		script = script.get_base_script()
	return false


## The global script declaring `class_name_str`, or null (native classes and
## unknown names).
static func script_of(class_name_str: String) -> Script:
	for info: Dictionary in ProjectSettings.get_global_class_list():
		if String(info["class"]) == class_name_str:
			return load(info["path"])
	return null


## The native class instances of `class_name_str` are built on: the class
## itself when native, else the script class's native base ("Sky3D" ->
## "WorldEnvironment"). Empty when the class is unknown.
static func native_base_of(class_name_str: String) -> StringName:
	if ClassDB.class_exists(class_name_str):
		return StringName(class_name_str)
	var script: Script = script_of(class_name_str)
	return script.get_instance_base_type() if script != null else &""


## Derives a row label from a key: strips the longest matching filter prefix
## ("ssao_radius" + "ssao_" -> "Radius"), then humanizes the remainder.
## An explicit label override always wins.
static func derive_label(key: String, filters: Array, overrides: Dictionary) -> String:
	if overrides.has(key):
		return overrides[key]
	var remainder: String = key
	var best: String = ""
	for filter: String in filters:
		if key.begins_with(filter) and filter.length() > best.length():
			best = filter
	if not best.is_empty():
		remainder = key.substr(best.length())
	return humanize(remainder)


## "ao_channel_affect" -> "AO Channel Affect"; "y_scale" -> "Y Scale";
## "levels/1" -> "Levels 1" (Godot grouping slashes read as word breaks).
static func humanize(remainder: String) -> String:
	var words: PackedStringArray = remainder.replace("/", "_").split("_", false)
	var out: String = ""
	for word: String in words:
		if not out.is_empty():
			out += " "
		if ACRONYMS.has(word):
			out += word.to_upper()
		else:
			out += word.substr(0, 1).to_upper() + word.substr(1)
	return out if not out.is_empty() else remainder.capitalize()


## Equal values, numbers and colors approximately.
static func same(a: Variant, b: Variant) -> bool:
	var numeric: Array[int] = [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]
	if numeric.has(typeof(a)) and numeric.has(typeof(b)):
		return is_equal_approx(float(a), float(b))
	if a is Color and b is Color:
		return (a as Color).is_equal_approx(b)
	return typeof(a) == typeof(b) and a == b


## A line length that keeps a long text from making a tall, narrow tooltip:
## WRAP for short texts, growing with the length up to WRAP_MAX.
static func width_for(text: String) -> int:
	return clampi(int(sqrt(float(text.length())) * 3.2), WRAP, WRAP_MAX)


## `text` broken into lines of at most `width` characters (paragraphs kept;
## every line after the first starts with `indent`, so an option's later
## paragraphs stay under it).
static func wrap(text: String, indent: String = "", width: int = WRAP) -> String:
	var lines: PackedStringArray = []
	for paragraph: String in text.split("\n"):
		var start: String = "" if lines.is_empty() else indent
		var line: String = start
		for word: String in paragraph.split(" ", false):
			if line.length() > start.length() and line.length() + 1 + word.length() > width:
				lines.append(line)
				line = indent + word
			else:
				line = line + word if line.length() == start.length() else line + " " + word
		lines.append(line)
	return "\n".join(lines)
