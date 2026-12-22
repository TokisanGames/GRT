class_name GRTLayout
extends RefCounted
## The hand-written layer over the generated rows. Interfaces enumerate rows
## from the engine; this table hides the useless ones, renames, reorders and
## regroups them, and enumeration never clobbers it. Rows are named
## "source/key" (e.g. "light/light_size"); section ids are the catalog's.
##
## A project can add its own layer in grt_config.ini, under [global] settings
## -> ui -> rows, with the same four keys plus "sections" (an Array of section
## ids shown first, in that order). It is merged over this one: its hidden
## list adds to this one, its labels / move / order win per entry.

## The display sections in rendering-pipeline order, top to bottom: id ->
## name and priority. Render resolution first, then the scene content (detail,
## lights, shadows, Sky3D), then the lighting built on it (ambient, GI, probes),
## the screen-space passes (GI, AO, reflections), effects (fog, the camera's
## depth of field and exposure, glow), the final color (tonemap, adjustments)
## and last
## anti-aliasing, which works on the finished image. Interfaces route rows
## into these ids; a section an interface declares that is not listed here
## keeps the interface's own name and priority. "requires" names the settings
## source whose scene nodes the section is about: without one in the scene
## (no directional light, no VoxelGI, no probe) the section is not shown.
const SECTIONS: Dictionary = {
	"performance": {"name": "Resolution & performance", "priority": 0},
	"detail": {"name": "Detail & textures", "priority": 1},
	"light": {"name": "Lighting", "priority": 2, "requires": "light"},
	"shadows": {"name": "Shadows", "priority": 3},
	"sky3d": {"name": "Sky3D", "priority": 4},
	"ambient": {"name": "Ambient light", "priority": 5},
	"gi": {"name": "Global Illumination", "priority": 6},
	"voxelgi": {"name": "VoxelGI", "priority": 7, "requires": "voxel_gi"},
	"reflection_probes": {"name": "Reflection probes", "priority": 8,
		"requires": "reflection_probe"},
	"ao": {"name": "Ambient Occlusion", "priority": 9},
	"ssr": {"name": "Screen-space reflections", "priority": 10},
	"fog": {"name": "Fog", "priority": 11},
	"volumetric_fog": {"name": "Volumetric fog", "priority": 12},
	"camera": {"name": "Camera", "priority": 13},
	"glow": {"name": "Glow", "priority": 14},
	"tonemap": {"name": "Tonemap", "priority": 16},
	"adjust": {"name": "Color adjustments", "priority": 17},
	"aa": {"name": "Anti-aliasing", "priority": 18},
}

## Rows never shown. Settings that only matter with physical light units,
## baking, or features GRT does not drive.
const HIDDEN: Array = [
	"light/light_intensity_lumens",
	"light/light_intensity_lux",
	"light/light_temperature",
	"light/light_negative",
	"light/light_bake_mode",
	"light/shadow_reverse_cull_face",
	"light/shadow_transmittance_bias",
	"environment/glow_map_strength",
]

## Label overrides: "source/key" -> label.
const LABELS: Dictionary = {}

## Regrouping: "source/key" -> display section id (the section must exist).
const MOVE: Dictionary = {}

## Row order per section: the listed rows first, in this order; the rest
## follow in their generated order.
const ORDER: Dictionary = {
	"performance": ["engine/vsync_mode", "engine/max_fps"],
}

## Row groups per section, drawn with a thin line between them: each group
## lists its rows in order. Rows no group lists follow, as one more group.
const GROUPS: Dictionary = {
	"shadows": [
		# The sun.
		["light/shadow_enabled", "light/shadow_bias", "light/shadow_normal_bias",
			"light/shadow_opacity", "light/shadow_blur", "light/directional_shadow_mode",
			"light/directional_shadow_split_1", "light/directional_shadow_split_2",
			"light/directional_shadow_split_3", "light/directional_shadow_blend_splits",
			"light/directional_shadow_fade_start", "light/directional_shadow_max_distance",
			"light/directional_shadow_pancake_size", "rendering/directional_shadow_size",
			"rendering/directional_shadow_16_bits", "rendering/directional_soft_shadow_quality"],
		# Omni and spot lights.
		["viewport/positional_shadow_atlas_size", "viewport/positional_shadow_atlas_16_bits",
			"rendering/positional_soft_shadow_quality"],
		# Contact shadows (Godot 4.8+): the sun's switch and the project's settings.
		["light/shadow_contact_shadows_allow", "light/shadow_contact_shadows_blur",
			"rendering/contact_shadow_length", "rendering/contact_shadow_surface_thickness"],
		["project/rendering/lights_and_shadows/multi_bounce_occlusion/enabled"],
	],
}


## The built-in layer as a dictionary (the shape the ini layer uses).
static func defaults() -> Dictionary:
	return {"hidden": HIDDEN, "labels": LABELS, "move": MOVE, "order": ORDER,
		"groups": GROUPS}


## `over` merged onto `base`: hidden lists combine, other entries of `over`
## win per key.
static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var hidden: Array = base.get("hidden", []).duplicate()
	for id: Variant in over.get("hidden", []):
		if not hidden.has(id):
			hidden.append(id)
	var out: Dictionary = {"hidden": hidden}
	for part: String in ["labels", "move", "order", "groups"]:
		var merged: Dictionary = base.get(part, {}).duplicate()
		var extra: Variant = over.get(part, {})
		if extra is Dictionary:
			merged.merge(extra, true)
		out[part] = merged
	if over.get("sections") is Array:
		out["sections"] = over["sections"]
	return out


## Applies `layout` to the generated rows: section id -> Array of rows (each
## with "source" and "key"). Returns the display view in the same shape; the
## input is not modified. Rows of a grouped section carry "group" (its index).
static func apply(layout: Dictionary, rows_by_section: Dictionary) -> Dictionary:
	var hidden: Array = layout.get("hidden", [])
	var labels: Dictionary = layout.get("labels", {})
	var move: Dictionary = layout.get("move", {})
	var order: Dictionary = layout.get("order", {})
	var out: Dictionary = {}
	for section_id: String in rows_by_section:
		out[section_id] = []
	for section_id: String in rows_by_section:
		for row: Dictionary in rows_by_section[section_id]:
			var id: String = "%s/%s" % [row["source"], row["key"]]
			var view: Dictionary = row
			if hidden.has(id) or labels.has(id):
				view = row.duplicate()
				if hidden.has(id):
					view["hidden"] = true
				if labels.has(id):
					view["label"] = labels[id]
			var target: String = move.get(id, section_id)
			if not out.has(target):
				target = section_id
			out[target].append(view)
	for section_id: String in order:
		if out.has(section_id):
			out[section_id] = _ordered(out[section_id], order[section_id])
	var groups: Dictionary = layout.get("groups", {})
	for section_id: String in groups:
		if out.has(section_id):
			out[section_id] = _grouped(out[section_id], groups[section_id])
	return out


## `rows` in the order `groups` lists them, each tagged with its group index;
## unlisted rows follow as one last group.
static func _grouped(rows: Array, groups: Array) -> Array:
	var out: Array = []
	var rest: Array = rows.duplicate()
	for index: int in groups.size():
		for row: Dictionary in _ordered(rest, groups[index]).slice(0, groups[index].size()):
			if not groups[index].has("%s/%s" % [row["source"], row["key"]]):
				break
			var view: Dictionary = row.duplicate()
			view["group"] = index
			out.append(view)
			rest.erase(row)
	for row: Dictionary in rest:
		var view: Dictionary = row.duplicate()
		view["group"] = groups.size()
		out.append(view)
	return out


static func _ordered(rows: Array, ids: Array) -> Array:
	var first: Array = []
	var rest: Array = rows.duplicate()
	for id: Variant in ids:
		for row: Dictionary in rest:
			if "%s/%s" % [row["source"], row["key"]] == id:
				first.append(row)
				rest.erase(row)
				break
	return first + rest
