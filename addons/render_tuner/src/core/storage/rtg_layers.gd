extends RefCounted
## Where tuned values are kept, per panel section: a Global layer for every
## scene, a Scene layer for the current scene, and the comparison's slots
## 1-0.
##
## - Each section shows, and writes to, the layer selected for it in this
##   scene: Global unless the scene selected Scene. A scene's Scene data does
##   not override Global by being there; only selecting it does.
## - Selecting Scene the first time copies the section's current (Global)
##   values into it. Clearing a section's layer drops that layer's values for
##   the section: Scene goes back to Global, Global to the game's own values.
## - The comparison: the sections being compared and slots 1-0, each holding
##   every compared section's values. A slot is a copy to recall: loading one
##   writes its values into each section's selected layer. The first section
##   compared puts the current values in slot 1; a section joining later gets
##   its current values in every filled slot; one leaving is removed from all
##   of them, and the last one leaving clears the slots.
##
## Storage, one rtg_config.ini section each, in the store's usual shape
## ({source: {key: value}}, plus "effects" {family: member}):
## - [global]: the Global layer, plus the scene toggles ("scene"), the
##   comparison ("compare": {sections: [ids], slot: the last loaded or saved,
##   slots: {number: values}}), the panel's ui meta and the overlay
##   preferences ("rtg", written by the autoload).
## - A scene's section: its Scene layer, plus "layers" {section id: true when
##   Scene is selected, false when Global is selected over kept Scene values}.
## - [custom1] ... [custom0], the whole-look profiles of earlier versions,
##   are erased.
##
## Values are kept here and written by flush(): at once with autosave on, on
## Save otherwise. The store keeps what is on disk, so the overlay's own
## preferences, saved at once, never write unsaved tuning with them.

const RTGConfigStore = preload("res://addons/render_tuner/src/core/storage/rtg_config_store.gd")
const RTGEffects = preload("res://addons/render_tuner/src/core/effects/rtg_effects.gd")
const RTGSceneToggles = preload("res://addons/render_tuner/src/core/rtg_scene_toggles.gd")
const RTGSettings = preload("res://addons/render_tuner/src/core/settings/rtg_settings.gd")
const RTGSettingsProvider = preload("res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd")
const RTGUtil = preload("res://addons/render_tuner/src/core/rtg_util.gd")

const GLOBAL: String = RTGConfigStore.GLOBAL_SECTION
## The ini sections of the old whole-look profiles.
const OLD_PROFILE_PREFIX: String = "custom"
## Comparison slots in number-key order.
const SLOTS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0]
## A scene's selected layer per section.
const LAYERS_KEY: String = "layers"
## The comparison, in [global].
const COMPARE_KEY: String = "compare"
## Settings-dict keys that are not provider sources.
const META_KEYS: Array[String] = ["effects", "scene", "rtg", "ui", LAYERS_KEY, COMPARE_KEY]

var store: RTGConfigStore
var settings: RTGSettings
var effects: RTGEffects
var toggles: RTGSceneToggles
## The current scene's ini section; GLOBAL when the scene has none (then
## there is no Scene layer).
var scene_id: String = GLOBAL
## Ini section -> working copy of its settings dict.
var _data: Dictionary = {}
## Ini sections changed since they were last written.
var _dirty: Dictionary = {}
## The store's reload count the working copies were read at.
var _generation: int = -1


func _init(config: RTGConfigStore, keyed: RTGSettings) -> void:
	store = config
	settings = keyed


# --- Working copies ---------------------------------------------------------


## The working copy of ini section `name` (read from the store the first
## time, and again after the store reloads).
func _section(name: String) -> Dictionary:
	if _generation != store.generation:
		_generation = store.generation
		_data.clear()
		_dirty.clear()
		_drop_old_profiles()
	if not _data.has(name):
		_data[name] = store.load_settings(name)
		if name != GLOBAL:
			_migrate_scene(_data[name])
	return _data[name]


## Erases the old whole-look profiles ([customN]) at the next write.
func _drop_old_profiles() -> void:
	for slot: int in SLOTS:
		var name: String = OLD_PROFILE_PREFIX + str(slot)
		if store.has_section(name):
			_data[name] = {}
			_set_dirty(name)


func _set_dirty(name: String) -> void:
	_dirty[name] = true


## True when there are changes not yet written to disk.
func has_unsaved() -> bool:
	return not _dirty.is_empty()


## Writes every changed working copy to rtg_config.ini. [global] keeps the
## stored overlay preferences and takes the panel's ui meta.
func flush() -> void:
	if _generation != store.generation:
		return  # The store reloaded: nothing here is newer than the file.
	for name: String in _dirty:
		var data: Dictionary = _data.get(name, {}).duplicate(true)
		if name == GLOBAL:
			var stored: Dictionary = store.load_settings(GLOBAL)
			if stored.has("rtg"):
				data["rtg"] = stored["rtg"]
			data["ui"] = settings.ui_meta()
		if data.is_empty():
			store.erase_section(name, false)
		else:
			store.set_settings(name, data)
	_dirty.clear()
	store.save()


## Forgets the working copies (unsaved changes too): the next read comes from
## the store.
func reload() -> void:
	_data.clear()
	_dirty.clear()
	_generation = store.generation
	_drop_old_profiles()


# --- Rows -------------------------------------------------------------------


## The persisted rows of `section`: [{source, key}] that are saved (not
## selector-owned, live-only or integration-driven).
func _rows(section: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in settings.get_rows(section):
		if settings.persists(row["source"], row["key"]):
			out.append({"source": row["source"], "key": row["key"]})
	return out


## "source/key" -> the section showing it.
func _owners() -> Dictionary:
	var out: Dictionary = {}
	for meta: Dictionary in settings.sections():
		for row: Dictionary in settings.get_rows(meta["id"]):
			out["%s/%s" % [row["source"], row["key"]]] = meta["id"]
	return out


## Effect family -> the section that selects it.
func _family_sections() -> Dictionary:
	var out: Dictionary = {}
	for meta: Dictionary in settings.sections():
		if not String(meta["family"]).is_empty():
			out[meta["family"]] = meta["id"]
	return out


## The section ids, in panel order.
func section_ids() -> Array[String]:
	var out: Array[String] = []
	for meta: Dictionary in settings.sections():
		out.append(meta["id"])
	return out


## True when the row's provider can be read now: only those rows are taken
## from the live state. The others keep what is stored (a VoxelGI section
## while the scene has none, a module that is not installed).
func _live(source: String) -> bool:
	var provider: RTGSettingsProvider = settings.catalog.get_provider(source)
	return provider != null and provider.is_available() and provider.has_target()


static func _put(data: Dictionary, source: String, key: String, value: Variant) -> void:
	if value == null:
		if data.get(source) is Dictionary:
			data[source].erase(key)
			if data[source].is_empty():
				data.erase(source)
		return
	if not (data.get(source) is Dictionary):
		data[source] = {}
	data[source][key] = value


static func _value(data: Dictionary, source: String, key: String) -> Variant:
	var values: Variant = data.get(source)
	return values.get(key) if values is Dictionary else null


# --- Layers -----------------------------------------------------------------


## The layer `section` shows and writes to: "scene" or "global".
func layer(section: String) -> String:
	if scene_id == GLOBAL:
		return "global"
	return "scene" if bool(_section(scene_id).get(LAYERS_KEY, {}).get(section, false)) else "global"


## True when this scene has Scene values for `section` (selected or not).
func has_scene_layer(section: String) -> bool:
	return scene_id != GLOBAL and _section(scene_id).get(LAYERS_KEY, {}).has(section)


## The ini section holding `section`'s selected layer.
func _target(section: String) -> String:
	return scene_id if layer(section) == "scene" else GLOBAL


## The state the game runs with in this scene: each section's values from
## its selected layer, the effect selection from its family's section.
## Values of rows no section shows come from Global.
func compose() -> Dictionary:
	var owners: Dictionary = _owners()
	var out: Dictionary = {}
	for name: String in ([GLOBAL] if scene_id == GLOBAL else [GLOBAL, scene_id]):
		var data: Dictionary = _section(name)
		for source: String in data:
			if META_KEYS.has(source) or not (data[source] is Dictionary):
				continue
			for key: String in data[source]:
				var section: String = owners.get("%s/%s" % [source, key], "")
				if _target(section) == name:
					_put(out, source, key, data[source][key])
	var families: Dictionary = _family_sections()
	var selection: Dictionary = {}
	for name: String in [GLOBAL, scene_id]:
		var saved: Dictionary = _section(name).get("effects", {})
		for family: String in saved:
			if _target(families.get(family, "")) == name:
				selection[family] = saved[family]
	out["effects"] = selection
	return out


## The scene toggles saved in [global].
func saved_toggles() -> Dictionary:
	return _section(GLOBAL).get("scene", {})


## The panel's ui meta saved in [global].
func saved_ui() -> Dictionary:
	return _section(GLOBAL).get("ui", {})


## Takes the live state into each section's selected layer (after any
## change). Returns true when a working copy changed.
func capture() -> bool:
	var live: Dictionary = settings.serialize()
	var before: Dictionary = {}
	for name: String in [GLOBAL, scene_id]:
		before[name] = _section(name).duplicate(true)
	var shown: Dictionary = {}
	for section: String in section_ids():
		var target: Dictionary = _section(_target(section))
		for row: Dictionary in _rows(section):
			shown["%s/%s" % [row["source"], row["key"]]] = true
			if _live(row["source"]):
				_put(target, row["source"], row["key"], _value(live, row["source"], row["key"]))
	# Saved values no section shows stay in Global.
	var global: Dictionary = _section(GLOBAL)
	for source: String in live:
		for key: String in live[source]:
			if not shown.has("%s/%s" % [source, key]):
				_put(global, source, key, live[source][key])
	var families: Dictionary = _family_sections()
	var selection: Dictionary = effects.serialize(true) if effects != null else {}
	for family: String in selection:
		var data: Dictionary = _section(_target(families.get(family, "")))
		if not (data.get("effects") is Dictionary):
			data["effects"] = {}
		data["effects"][family] = selection[family]
	if toggles != null:
		global["scene"] = toggles.serialize()
	if global.get("ui", {}) != settings.ui_meta():
		global["ui"] = settings.ui_meta()
	var changed: bool = false
	for name: String in before:
		if _section(name) != before[name]:
			_set_dirty(name)
			changed = true
	return changed


## Shows and edits `section` from `which` ("global" or "scene"). Scene the
## first time starts as a copy of the section's current values.
func select_layer(section: String, which: String) -> void:
	if scene_id == GLOBAL or layer(section) == which:
		return
	var scene: Dictionary = _section(scene_id)
	if not (scene.get(LAYERS_KEY) is Dictionary):
		scene[LAYERS_KEY] = {}
	var first: bool = which == "scene" and not scene[LAYERS_KEY].has(section)
	scene[LAYERS_KEY][section] = which == "scene"
	_set_dirty(scene_id)
	if first:
		capture()
	else:
		apply_section(section, _section(_target(section)))


## Drops the selected layer's values for `section`: Scene goes back to
## Global, Global to the game's own values.
func clear_layer(section: String) -> void:
	var name: String = _target(section)
	var data: Dictionary = _section(name)
	_erase_section(data, section)
	if name != GLOBAL and data.get(LAYERS_KEY) is Dictionary:
		data[LAYERS_KEY].erase(section)
		if data[LAYERS_KEY].is_empty():
			data.erase(LAYERS_KEY)
	_set_dirty(name)
	apply_section(section, _section(_target(section)))


## Removes `section`'s values (and its family's selection) from `data`.
func _erase_section(data: Dictionary, section: String) -> void:
	for row: Dictionary in settings.get_rows(section):
		_put(data, row["source"], row["key"], null)
	for family: String in _family_sections():
		if _family_sections()[family] == section and data.get("effects") is Dictionary:
			data["effects"].erase(family)


## Puts `section`'s rows to the values in `data` (the game's own values where
## `data` has none) and its family to `data`'s selection. Silent, like a
## restore: the caller saves.
func apply_section(section: String, data: Dictionary) -> void:
	var rows: Array[Dictionary] = []
	for row: Dictionary in _rows(section):
		if _live(row["source"]):
			rows.append(row)
	settings.apply_values(rows, data)
	if effects == null:
		return
	var families: Dictionary = _family_sections()
	for family: String in families:
		if families[family] == section:
			var saved: Dictionary = data.get("effects", {})
			effects.restore({family: saved.get(family, game_selection().get(family, "disabled"))})


## Erases this scene's Scene layer for every section.
func clear_scene() -> void:
	if scene_id == GLOBAL:
		return
	_data[scene_id] = {}
	_set_dirty(scene_id)


## Erases the Global layer (the scene toggles, the comparison and the panel's
## ui meta stay).
func clear_global() -> void:
	var global: Dictionary = _section(GLOBAL)
	var kept: Dictionary = {}
	for key: String in ["scene", "ui", COMPARE_KEY]:
		if global.has(key):
			kept[key] = global[key]
	_data[GLOBAL] = kept
	_set_dirty(GLOBAL)


## The game's own effect selection: whichever built-in member its
## environment had enabled when RTG first saw it.
func game_selection() -> Dictionary:
	var selection: Dictionary = {}
	if effects == null:
		return selection
	for family: String in effects.families():
		var flags: Dictionary = RTGEffects.ENABLE_FLAGS.get(family, {})
		var selected: String = "disabled"
		for member: String in flags:
			if bool(settings.get_baseline("environment", flags[member])):
				selected = member
				break
		selection[family] = selected
	return selection


## An older scene section (no "layers") overrode Global key by key: each
## section it has values for becomes a selected Scene layer holding Global's
## values with the scene's on top.
func _migrate_scene(data: Dictionary) -> void:
	if data.is_empty() or data.has(LAYERS_KEY):
		return
	var owners: Dictionary = _owners()
	var families: Dictionary = _family_sections()
	var sections: Dictionary = {}
	for source: String in data:
		if META_KEYS.has(source) or not (data[source] is Dictionary):
			continue
		for key: String in data[source]:
			var section: String = owners.get("%s/%s" % [source, key], "")
			if not section.is_empty():
				sections[section] = true
	for family: String in data.get("effects", {}):
		if families.has(family):
			sections[families[family]] = true
	if sections.is_empty():
		return
	var global: Dictionary = _section(GLOBAL)
	for section: String in sections:
		for row: Dictionary in settings.get_rows(section):
			if _value(data, row["source"], row["key"]) == null:
				_put(data, row["source"], row["key"], _value(global, row["source"], row["key"]))
		for family: String in families:
			if families[family] == section and not data.get("effects", {}).has(family) \
					and global.get("effects", {}).has(family):
				if not (data.get("effects") is Dictionary):
					data["effects"] = {}
				data["effects"][family] = global["effects"][family]
	data[LAYERS_KEY] = sections
	data.erase("scene")


# --- Comparison -------------------------------------------------------------


## The stored comparison ({} when nothing is compared).
func _compare() -> Dictionary:
	var compare: Variant = _section(GLOBAL).get(COMPARE_KEY)
	return compare if compare is Dictionary else {}


## The compared sections, in panel order.
func compared() -> Array[String]:
	var listed: Array = _compare().get("sections", [])
	var out: Array[String] = []
	for section: String in section_ids():
		if listed.has(section):
			out.append(section)
	return out


func is_compared(section: String) -> bool:
	return _compare().get("sections", []).has(section)


## The slots holding values, in number-key order.
func used_slots() -> Array[int]:
	var out: Array[int] = []
	var slots: Dictionary = _compare().get("slots", {})
	for slot: int in SLOTS:
		if slots.has(slot):
			out.append(slot)
	return out


func has_slot(slot: int) -> bool:
	return _compare().get("slots", {}).has(slot)


## The slot last loaded or saved, or -1.
func active_slot() -> int:
	return int(_compare().get("slot", -1))


## Adds `section` to the comparison or takes it out. The first section puts
## the current values in slot 1; a later one gets its current values in
## every filled slot. Leaving removes it from every slot; the last one leaving
## clears them.
func set_compared(section: String, on: bool) -> void:
	if on == is_compared(section):
		return
	var global: Dictionary = _section(GLOBAL)
	if not on:
		var compare: Dictionary = global[COMPARE_KEY]
		compare["sections"].erase(section)
		if compare["sections"].is_empty():
			global.erase(COMPARE_KEY)
		else:
			for slot: Variant in compare["slots"]:
				_erase_section(compare["slots"][slot], section)
		_set_dirty(GLOBAL)
		return
	if not (global.get(COMPARE_KEY) is Dictionary):
		global[COMPARE_KEY] = {"sections": [], "slot": -1, "slots": {}}
	var compare: Dictionary = global[COMPARE_KEY]
	compare["sections"].append(section)
	if compare["slots"].is_empty():
		save_slot(1)
	else:
		for slot: Variant in compare["slots"]:
			_snapshot(compare["slots"][slot], section)
	_set_dirty(GLOBAL)


## Saves every compared section's current values into `slot`.
func save_slot(slot: int) -> void:
	var compare: Dictionary = _compare()
	if compare.is_empty():
		return
	var data: Dictionary = {}
	for section: String in compare["sections"]:
		_snapshot(data, section)
	compare["slots"][slot] = data
	compare["slot"] = slot
	_set_dirty(GLOBAL)


## Writes `section`'s current values (and its family's selection) into
## `data`, in place of what it had.
func _snapshot(data: Dictionary, section: String) -> void:
	_erase_section(data, section)
	var live: Dictionary = settings.serialize()
	for row: Dictionary in _rows(section):
		_put(data, row["source"], row["key"], _value(live, row["source"], row["key"]))
	var families: Dictionary = _family_sections()
	for family: String in families:
		if families[family] == section and effects != null:
			if not (data.get("effects") is Dictionary):
				data["effects"] = {}
			data["effects"][family] = effects.get_effect(family)


## Empties `slot`. The compared sections and their values stay.
func erase_slot(slot: int) -> void:
	var compare: Dictionary = _compare()
	if compare.is_empty() or not compare["slots"].has(slot):
		return
	compare["slots"].erase(slot)
	if int(compare.get("slot", -1)) == slot:
		compare["slot"] = -1
	_set_dirty(GLOBAL)


## Loads `slot` into every compared section's selected layer. Returns false
## when the slot is empty.
func load_slot(slot: int) -> bool:
	if not has_slot(slot):
		return false
	var compare: Dictionary = _compare()
	for section: String in compared():
		apply_section(section, compare["slots"][slot])
	compare["slot"] = slot
	_set_dirty(GLOBAL)
	return true


## True when every compared section's live values are those of `slot`.
func slot_matches(slot: int) -> bool:
	if not has_slot(slot):
		return false
	var data: Dictionary = _compare()["slots"][slot]
	var families: Dictionary = _family_sections()
	for section: String in compared():
		for row: Dictionary in _rows(section):
			if not _live(row["source"]):
				continue
			var want: Variant = _value(data, row["source"], row["key"])
			if want == null:
				want = settings.get_baseline(row["source"], row["key"])
			var have: Variant = settings.get_value(row["source"], row["key"])
			if want != null and have != null and not RTGUtil.same(want, have):
				return false
		for family: String in families:
			if families[family] == section and effects != null:
				var want: String = data.get("effects", {}).get(family,
						game_selection().get(family, "disabled"))
				if effects.get_effect(family) != want:
					return false
	return true


## The slot shown as selected: the last loaded or saved, while the compared
## sections still have its values. -1 otherwise.
func selected_slot() -> int:
	var slot: int = active_slot()
	return slot if slot >= 0 and slot_matches(slot) else -1


## Ends the comparison: no compared sections, no slots. The values stay.
func clear_compare() -> void:
	var global: Dictionary = _section(GLOBAL)
	if global.has(COMPARE_KEY):
		global.erase(COMPARE_KEY)
		_set_dirty(GLOBAL)
