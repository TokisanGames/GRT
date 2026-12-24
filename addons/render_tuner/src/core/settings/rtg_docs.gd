class_name RTGDocs
extends RefCounted
## Descriptions for the panel's tooltips.
##
## Engine classes and project settings: Godot has no script API for its
## docs, but the editor caches its class reference as a Resource that any
## process can load: editor_doc_cache-<major>.<minor>.res in the editor's
## cache folder (%LOCALAPPDATA%\Godot on Windows, ~/.cache/godot on Linux,
## ~/Library/Caches/Godot on macOS, editor_data/cache beside a self-contained
## editor). Its "classes" metadata holds one dictionary per class (name,
## inherits, description, properties, constants...). It is loaded on a thread
## the first time a tooltip is wanted. Where no editor has run (an exported
## game on another machine) there are no engine descriptions.
##
## Script classes (RTG's AO modules, Sky3D): the `##` comment above the
## property, read from the script's source.
##
## A reference ("ref") says where a setting lives, as a provider's doc_ref()
## gives it: {"class", "member"}, plus "script" for a script class, "enum"
## ("Class.Enum") when the options are documented on another class's enum,
## and "call" (the function RTG applies it through, shown only).

const ENGINE_CACHE: String = "editor_doc_cache-%d.%d.res"
## Tooltip line length; long descriptions get wider lines (see width_for).
const WRAP: int = 72
const WRAP_MAX: int = 120

## Class name -> the class's doc dictionary.
static var _classes: Dictionary = {}
## "Class" -> {property name -> property doc dictionary}.
static var _properties: Dictionary = {}
## The cache file requested on a thread and not collected yet.
static var _pending: String = ""
static var _requested: bool = false
static var _markup: Array = []  # [[RegEx, replacement], ...]
static var _var_line: RegEx


## Starts loading the editor's doc cache on a thread (once).
static func request() -> void:
	if _requested:
		return
	_requested = true
	var version: Dictionary = Engine.get_version_info()
	var file: String = ENGINE_CACHE % [version["major"], version["minor"]]
	for dir: String in _cache_dirs():
		var path: String = dir.path_join(file)
		if FileAccess.file_exists(path):
			if ResourceLoader.load_threaded_request(path, "", false,
					ResourceLoader.CACHE_MODE_IGNORE) == OK:
				_pending = path
			return


## Where the editor keeps its cache (EditorPaths): the editor's own answer
## inside the editor; else the OS cache folder plus "Godot" (Windows, macOS)
## or "godot" (Linux), or the data folder's "cache" where the OS gives both
## the same folder; or editor_data/cache beside a self-contained editor (on
## macOS beside the .app). A game run from the editor runs the editor's
## binary, so the executable's folder is the editor's.
static func _cache_dirs() -> Array[String]:
	var dirs: Array[String] = []
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var paths: Object = Engine.get_singleton("EditorInterface").call("get_editor_paths")
		if paths != null:
			dirs.append(str(paths.call("get_cache_dir")))
	var exe_dir: String = OS.get_executable_path().get_base_dir()
	dirs.append(exe_dir.path_join("editor_data/cache"))
	dirs.append(exe_dir.path_join("../../../editor_data/cache").simplify_path())
	for godot: String in ["Godot", "godot"]:
		dirs.append(OS.get_cache_dir().path_join(godot))
		dirs.append(OS.get_data_dir().path_join(godot).path_join("cache"))
	return dirs


## Collects the finished load (waiting if it isn't) into the index.
static func _collect() -> void:
	request()
	if _pending.is_empty():
		return
	var res: Resource = ResourceLoader.load_threaded_get(_pending)
	_pending = ""
	if res == null:
		return
	for doc: Variant in res.get_meta("classes", []):
		if doc is Dictionary:
			_classes[doc.get("name", "")] = doc


## The plain-text description of the setting `ref` points at, or "".
static func describe(ref: Dictionary) -> String:
	if ref.is_empty():
		return ""
	var script: Script = ref.get("script") as Script
	if script != null:
		var text: String = script_comment(script, ref["member"])
		if not text.is_empty():
			return text
	return to_plain(_property(ref["class"], ref["member"]).get("description", ""))


## Option value (as a string) -> its plain-text description, for a setting
## whose enum constants are documented; {} for none.
static func enum_values(ref: Dictionary) -> Dictionary:
	if ref.is_empty():
		return {}
	var enumeration: String = ref.get("enum",
			_property(ref["class"], ref["member"]).get("enumeration", ""))
	if enumeration.is_empty():
		return {}
	var dotted: bool = enumeration.contains(".")
	var enum_class: String = enumeration.get_slice(".", 0) if dotted else ref["class"]
	var enum_name: String = enumeration.get_slice(".", 1) if dotted else enumeration
	_collect()
	var out: Dictionary = {}
	for constant: Variant in _classes.get(enum_class, {}).get("constants", []):
		if constant is Dictionary and constant.get("enumeration", "") == enum_name:
			out[str(constant.get("value", ""))] = to_plain(constant.get("description", ""))
	return out


## The property's doc dictionary, looked up through the inheritance chain.
static func _property(cls: String, member: String) -> Dictionary:
	_collect()
	var current: String = cls
	var seen: int = 0
	while not current.is_empty() and seen < 32:
		seen += 1
		if not _properties.has(current):
			var map: Dictionary = {}
			for property: Variant in _classes.get(current, {}).get("properties", []):
				if property is Dictionary:
					map[property.get("name", "")] = property
			_properties[current] = map
		if _properties[current].has(member):
			return _properties[current][member]
		current = _classes.get(current, {}).get("inherits", "")
	return {}


## A script's class_name (`fallback` for an unnamed script).
static func script_class_name(script: Script, fallback: String) -> String:
	if script != null and script.has_method("get_global_name"):  # Godot 4.3+
		var named: String = str(script.call("get_global_name"))
		if not named.is_empty():
			return named
	return fallback


## The `##` comment right above `member`'s declaration in `script` or a
## script it extends, as plain text ("" when there is none, or when the
## source isn't available, as in an export that ships compiled scripts).
static func script_comment(script: Script, member: String) -> String:
	if _var_line == null:
		_var_line = RegEx.new()
		_var_line.compile("^(?:@[\\w.]+(?:\\(.*\\))?\\s+)*(?:static\\s+)?var\\s+(\\w+)")
	var current: Script = script
	while current != null:
		var comment: PackedStringArray = []
		for line: String in current.source_code.split("\n"):
			if line.begins_with("##"):
				comment.append(line.substr(2).strip_edges())
				continue
			var found: RegExMatch = _var_line.search(line)
			if found != null and found.get_string(1) == member:
				return to_plain(_paragraphs(comment))
			# An annotation on its own line belongs to the var below it.
			if not (line.begins_with("@") and found == null):
				comment.clear()
		current = current.get_base_script()
	return ""


## Doc comment lines joined into paragraphs (an empty "##" line breaks one).
static func _paragraphs(lines: PackedStringArray) -> String:
	var out: String = ""
	for line: String in lines:
		if line.is_empty():
			out += "\n"
		elif out.is_empty() or out.ends_with("\n"):
			out += line
		else:
			out += " " + line
	return out


## Doc markup ([member x], [code]y[/code], [b]Note:[/b], [ClassName], code
## blocks) as plain text, one paragraph per line.
static func to_plain(text: String) -> String:
	if text.is_empty():
		return ""
	if _markup.is_empty():
		for pair: Array in [
				["\\[codeblocks?\\][\\s\\S]*?\\[/codeblocks?\\]", ""],
				["\\[url=[^\\]]*\\]([\\s\\S]*?)\\[/url\\]", "$1"],
				["\\[method ([^\\]]+)\\]", "$1()"],
				["\\[(member|constant|enum|param|signal|annotation|theme_item) ([^\\]]+)\\]", "$2"],
				["\\[/?(b|i|u|s|code|kbd|center|font[^\\]]*|color[^\\]]*)\\]", ""],
				["\\[br\\]", "\n"],
				["\\[([A-Z@][A-Za-z0-9_]*)\\]", "$1"]]:
			var regex := RegEx.new()
			regex.compile(pair[0])
			_markup.append([regex, pair[1]])
	var out: String = text
	for pair: Array in _markup:
		out = (pair[0] as RegEx).sub(out, pair[1], true)
	out = out.replace("[lb]", "[").replace("[rb]", "]")
	var paragraphs: PackedStringArray = []
	for line: String in out.split("\n"):
		var clean: String = line.strip_edges()
		if not clean.is_empty():
			paragraphs.append(clean)
	return "\n".join(paragraphs)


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
