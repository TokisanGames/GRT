extends "res://addons/render_tuner/src/core/providers/rtg_settings_provider.gd"
## Engine interface for global render settings applied through live
## RenderingServer calls that have no object property: SSAO / SSIL quality,
## shadow atlas and soft-shadow filter quality, SDFGI ray and update budgets,
## volumetric fog resolution, glow upscaling, the roughness limiter, decal and
## projector filtering, subsurface scattering, VoxelGI quality, half-
## resolution GI, SSR half size, depth of field bokeh. Also the contact shadow
## length and thickness, project settings the renderer reads every frame, so
## they are written to ProjectSettings (in memory, not project.godot). All
## apply live: no restart.
##
## UNREADABLE VALUES: the RenderingServer has setters but no getters for
## these. Each key starts from the project setting the engine itself reads at
## startup for the same knob (with feature overrides such as `.mobile`), and
## the row is marked "unreadable": a game may have called the setter since,
## so the panel shows the value as unknown until the operator sets it. Rows
## marked "readable" have no such setter and read their value back directly.
## Clearing a change restores that project value.
##
## Several setters take more than one value (SSAO quality takes six): keys are
## grouped per setter, and a write re-sends only its own group. Row types,
## ranges and enum options come from the project setting's own hints.

const RTGPropertyEnum = preload("res://addons/render_tuner/src/core/providers/rtg_property_enum.gd")
const RTGRoutes = preload("res://addons/render_tuner/src/core/settings/rtg_routes.gd")
const RTGSchemaBuilder = preload("res://addons/render_tuner/src/core/settings/rtg_schema_builder.gd")

## One entry per key: key, path (the seeding project setting), group (the
## setter it is sent through), label,
## optional overrides (range, or an explicit option list), readable (the
## value is the live project setting itself) and minor (the Godot 4 minor
## version that added it: a project.godot saved by a newer engine can carry
## the path on an older one).
const ENTRIES: Array[Dictionary] = [
	{"key": "ssao_quality", "path": "rendering/environment/ssao/quality",
		"group": "ssao", "label": "Quality"},
	{"key": "ssao_half_size", "path": "rendering/environment/ssao/half_size",
		"group": "ssao", "label": "Half Size"},
	{"key": "ssao_blur_passes", "path": "rendering/environment/ssao/blur_passes",
		"group": "ssao", "label": "Blur Passes"},
	{"key": "ssao_adaptive_target", "path": "rendering/environment/ssao/adaptive_target",
		"group": "ssao", "label": "Adaptive Target"},
	{"key": "ssao_fadeout_from", "path": "rendering/environment/ssao/fadeout_from",
		"group": "ssao", "label": "Fade Start (m)",
		"overrides": {"min": 0.0, "max": 500.0, "step": 1.0}},
	{"key": "ssao_fadeout_to", "path": "rendering/environment/ssao/fadeout_to",
		"group": "ssao", "label": "Fade End (m)",
		"overrides": {"min": 0.0, "max": 1000.0, "step": 1.0}},
	{"key": "ssil_quality", "path": "rendering/environment/ssil/quality",
		"group": "ssil", "label": "Quality"},
	{"key": "ssil_half_size", "path": "rendering/environment/ssil/half_size",
		"group": "ssil", "label": "Half Size"},
	{"key": "ssil_blur_passes", "path": "rendering/environment/ssil/blur_passes",
		"group": "ssil", "label": "Blur Passes"},
	{"key": "ssil_adaptive_target", "path": "rendering/environment/ssil/adaptive_target",
		"group": "ssil", "label": "Adaptive Target"},
	{"key": "ssil_fadeout_from", "path": "rendering/environment/ssil/fadeout_from",
		"group": "ssil", "label": "Fade Start (m)",
		"overrides": {"min": 0.0, "max": 500.0, "step": 1.0}},
	{"key": "ssil_fadeout_to", "path": "rendering/environment/ssil/fadeout_to",
		"group": "ssil", "label": "Fade End (m)",
		"overrides": {"min": 0.0, "max": 1000.0, "step": 1.0}},
	{"key": "sdfgi_probe_ray_count", "path": "rendering/global_illumination/sdfgi/probe_ray_count",
		"group": "sdfgi_rays", "label": "Probe Rays"},
	{"key": "sdfgi_frames_to_converge", "path": "rendering/global_illumination/sdfgi/frames_to_converge",
		"group": "sdfgi_converge", "label": "Frames to Converge"},
	{"key": "sdfgi_frames_to_update_lights", "path": "rendering/global_illumination/sdfgi/frames_to_update_lights",
		"group": "sdfgi_lights", "label": "Frames to Update Lights"},
	{"key": "directional_shadow_size", "path": "rendering/lights_and_shadows/directional_shadow/size",
		"group": "directional_atlas", "label": "Sun Atlas Size",
		"overrides": {"options": ["1024", "2048", "4096", "8192", "16384"],
			"values": [1024, 2048, 4096, 8192, 16384]}},
	{"key": "directional_shadow_16_bits", "path": "rendering/lights_and_shadows/directional_shadow/16_bits",
		"group": "directional_atlas", "label": "Sun Atlas 16-bit"},
	{"key": "directional_soft_shadow_quality", "path": "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality",
		"group": "directional_soft", "label": "Sun Soft Shadow Quality"},
	{"key": "positional_soft_shadow_quality", "path": "rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",
		"group": "positional_soft", "label": "Omni/Spot Soft Shadow Quality"},
	{"key": "volumetric_fog_volume_size", "path": "rendering/environment/volumetric_fog/volume_size",
		"group": "volumetric_fog_volume", "label": "Volume Size"},
	{"key": "volumetric_fog_volume_depth", "path": "rendering/environment/volumetric_fog/volume_depth",
		"group": "volumetric_fog_volume", "label": "Volume Depth"},
	{"key": "volumetric_fog_use_filter", "path": "rendering/environment/volumetric_fog/use_filter",
		"group": "volumetric_fog_filter", "label": "Filter"},
	{"key": "glow_upscale_mode", "path": "rendering/environment/glow/upscale_mode",
		"group": "glow_upscale", "label": "Upscale Mode"},
	{"key": "roughness_limiter_enabled", "path": "rendering/anti_aliasing/screen_space_roughness_limiter/enabled",
		"group": "roughness_limiter", "label": "Specular AA (Roughness Limiter)"},
	{"key": "roughness_limiter_amount", "path": "rendering/anti_aliasing/screen_space_roughness_limiter/amount",
		"group": "roughness_limiter", "label": "Roughness Limiter Amount"},
	{"key": "roughness_limiter_limit", "path": "rendering/anti_aliasing/screen_space_roughness_limiter/limit",
		"group": "roughness_limiter", "label": "Roughness Limiter Limit"},
	{"key": "decals_filter", "path": "rendering/textures/decals/filter",
		"group": "decals_filter", "label": "Decal Filter"},
	{"key": "light_projectors_filter", "path": "rendering/textures/light_projectors/filter",
		"group": "light_projectors_filter", "label": "Light Projector Filter"},
	{"key": "subsurface_scattering_quality", "path": "rendering/environment/subsurface_scattering/subsurface_scattering_quality",
		"group": "sss_quality", "label": "Subsurface Scattering"},
	{"key": "subsurface_scattering_scale", "path": "rendering/environment/subsurface_scattering/subsurface_scattering_scale",
		"group": "sss_scale", "label": "Subsurface Scale"},
	{"key": "subsurface_scattering_depth_scale", "path": "rendering/environment/subsurface_scattering/subsurface_scattering_depth_scale",
		"group": "sss_scale", "label": "Subsurface Depth Scale"},
	{"key": "voxel_gi_quality", "path": "rendering/global_illumination/voxel_gi/quality",
		"group": "voxel_gi_quality", "label": "Quality"},
	{"key": "gi_half_resolution", "path": "rendering/global_illumination/gi/use_half_resolution",
		"group": "gi_half_resolution", "label": "Half Resolution (VoxelGI, SDFGI)"},
	{"key": "ssr_half_size", "path": "rendering/environment/screen_space_reflection/half_size",
		"group": "ssr_half_size", "label": "Half Size"},
	# Godot 4.8+. Turned on with the sun's Contact Shadows row.
	{"key": "contact_shadow_length", "path": "rendering/lights_and_shadows/contact_shadow/shadow_length",
		"group": "contact_shadow", "label": "Contact Shadow Length",
		"readable": true, "minor": 8},
	{"key": "contact_shadow_surface_thickness",
		"path": "rendering/lights_and_shadows/contact_shadow/surface_thickness",
		"group": "contact_shadow", "label": "Contact Shadow Thickness", "readable": true, "minor": 8},
	{"key": "dof_bokeh_shape", "path": "rendering/camera/depth_of_field/depth_of_field_bokeh_shape",
		"group": "dof_shape", "label": "Bokeh Shape"},
	{"key": "dof_bokeh_quality", "path": "rendering/camera/depth_of_field/depth_of_field_bokeh_quality",
		"group": "dof_quality", "label": "Bokeh Quality"},
	{"key": "dof_use_jitter", "path": "rendering/camera/depth_of_field/depth_of_field_use_jitter",
		"group": "dof_quality", "label": "Jitter"},
]

## Sections whose RS rows sit outside the gated block another interface's
## gate row opens (the shadow atlas applies whether or not the sun casts).
## Key -> current value (seeded from the project setting, then RTG's writes).
var _state: Dictionary = {}
## Key -> setter group.
var _group_of: Dictionary = {}
## Groups with every key present on this engine (only those are sent).
var _complete: Dictionary = {}


func _init() -> void:
	section = "rendering"
	title = "RenderingServer"
	var infos: Dictionary = {}
	for info: Dictionary in ProjectSettings.get_property_list():
		infos[info["name"]] = info
	var missing: Dictionary = {}
	for spec: Dictionary in ENTRIES:
		var entry: Dictionary = {}
		var info: Dictionary = infos.get(spec["path"], {})
		var version: Dictionary = Engine.get_version_info()
		if version["major"] == 4 and int(version["minor"]) < int(spec.get("minor", 0)):
			info = {}
		if not info.is_empty():
			var renamed: Dictionary = info.duplicate()
			renamed["name"] = spec["key"]
			entry = RTGSchemaBuilder.entry_from_info(
					renamed, spec["label"], spec.get("overrides", {}))
		if entry.is_empty():
			missing[spec["group"]] = true  # Not on this engine version.
			continue
		entry["unreadable"] = not spec.get("readable", false)
		schema.append(entry)
		_group_of[spec["key"]] = spec["group"]
		var value: Variant = ProjectSettings.get_setting_with_override(spec["path"])
		_state[spec["key"]] = value
		defaults[spec["key"]] = value
	for spec: Dictionary in ENTRIES:
		if not missing.has(spec["group"]):
			_complete[spec["group"]] = true


## Each row goes where RTGRoutes puts its project setting path.
func section_contributions() -> Array:
	var rows: Array = []
	for spec: Dictionary in ENTRIES:
		var entry: Dictionary = schema_entry(spec["key"])
		if entry.is_empty() or not _complete.has(spec["group"]):
			continue
		var path: String = "project/" + String(spec["path"])
		var route: Dictionary = RTGRoutes.route(path)
		if route.is_empty() or bool(route.get("block", false)):
			continue
		rows.append(routed_row(entry, route, {}, path.get_base_dir().get_file()))
	return RTGPropertyEnum.contributions_of(rows)


func has_target() -> bool:
	return true


## Setter group -> the function _send() calls, for tooltips.
const SETTERS: Dictionary = {
	"ssao": "RenderingServer.environment_set_ssao_quality",
	"ssil": "RenderingServer.environment_set_ssil_quality",
	"sdfgi_rays": "RenderingServer.environment_set_sdfgi_ray_count",
	"sdfgi_converge": "RenderingServer.environment_set_sdfgi_frames_to_converge",
	"sdfgi_lights": "RenderingServer.environment_set_sdfgi_frames_to_update_light",
	"directional_atlas": "RenderingServer.directional_shadow_atlas_set_size",
	"directional_soft": "RenderingServer.directional_soft_shadow_filter_set_quality",
	"positional_soft": "RenderingServer.positional_soft_shadow_filter_set_quality",
	"volumetric_fog_volume": "RenderingServer.environment_set_volumetric_fog_volume_size",
	"volumetric_fog_filter": "RenderingServer.environment_set_volumetric_fog_filter_active",
	"glow_upscale": "RenderingServer.environment_glow_set_use_bicubic_upscale",
	"roughness_limiter": "RenderingServer.screen_space_roughness_limiter_set_active",
	"decals_filter": "RenderingServer.decals_set_filter",
	"light_projectors_filter": "RenderingServer.light_projectors_set_filter",
	"sss_quality": "RenderingServer.sub_surface_scattering_set_quality",
	"sss_scale": "RenderingServer.sub_surface_scattering_set_scale",
	"voxel_gi_quality": "RenderingServer.voxel_gi_set_quality",
	"gi_half_resolution": "RenderingServer.gi_set_use_half_resolution",
	"ssr_half_size": "RenderingServer.environment_set_ssr_half_size",
	"dof_shape": "RenderingServer.camera_attributes_set_dof_blur_bokeh_shape",
	"dof_quality": "RenderingServer.camera_attributes_set_dof_blur_quality",
}


## The project setting the value starts from (its docs describe it), and
## the RenderingServer function it is applied through.
func doc_ref(key: String) -> Dictionary:
	for spec: Dictionary in ENTRIES:
		if spec["key"] == key:
			var ref: Dictionary = {"class": "ProjectSettings", "member": spec["path"]}
			if SETTERS.has(spec["group"]):
				ref["call"] = SETTERS[spec["group"]]
			return ref
	return {}


func get_live(key: String) -> Variant:
	return _state.get(key)


func set_live(key: String, value: Variant) -> void:
	if not _state.has(key) or not _complete.has(_group_of[key]):
		return
	_state[key] = value
	_send(_group_of[key])


## Re-sends one setter with its group's current values.
func _send(group: String) -> void:
	var v: Dictionary = _state
	match group:
		"ssao":
			RenderingServer.environment_set_ssao_quality(
				int(v["ssao_quality"]), bool(v["ssao_half_size"]),
				float(v["ssao_adaptive_target"]), int(v["ssao_blur_passes"]),
				float(v["ssao_fadeout_from"]), float(v["ssao_fadeout_to"]))
		"ssil":
			RenderingServer.environment_set_ssil_quality(
				int(v["ssil_quality"]), bool(v["ssil_half_size"]),
				float(v["ssil_adaptive_target"]), int(v["ssil_blur_passes"]),
				float(v["ssil_fadeout_from"]), float(v["ssil_fadeout_to"]))
		"sdfgi_rays":
			RenderingServer.environment_set_sdfgi_ray_count(int(v["sdfgi_probe_ray_count"]))
		"sdfgi_converge":
			RenderingServer.environment_set_sdfgi_frames_to_converge(
				int(v["sdfgi_frames_to_converge"]))
		"sdfgi_lights":
			RenderingServer.environment_set_sdfgi_frames_to_update_light(
				int(v["sdfgi_frames_to_update_lights"]))
		"directional_atlas":
			RenderingServer.directional_shadow_atlas_set_size(
				int(v["directional_shadow_size"]), bool(v["directional_shadow_16_bits"]))
		"directional_soft":
			RenderingServer.directional_soft_shadow_filter_set_quality(
				int(v["directional_soft_shadow_quality"]))
		"positional_soft":
			RenderingServer.positional_soft_shadow_filter_set_quality(
				int(v["positional_soft_shadow_quality"]))
		"volumetric_fog_volume":
			RenderingServer.environment_set_volumetric_fog_volume_size(
				int(v["volumetric_fog_volume_size"]), int(v["volumetric_fog_volume_depth"]))
		"volumetric_fog_filter":
			RenderingServer.environment_set_volumetric_fog_filter_active(
				bool(v["volumetric_fog_use_filter"]))
		"glow_upscale":
			RenderingServer.environment_glow_set_use_bicubic_upscale(
				int(v["glow_upscale_mode"]) == 1)
		"roughness_limiter":
			RenderingServer.screen_space_roughness_limiter_set_active(
				bool(v["roughness_limiter_enabled"]),
				float(v["roughness_limiter_amount"]), float(v["roughness_limiter_limit"]))
		"decals_filter":
			RenderingServer.decals_set_filter(int(v["decals_filter"]))
		"light_projectors_filter":
			RenderingServer.light_projectors_set_filter(int(v["light_projectors_filter"]))
		"sss_quality":
			RenderingServer.sub_surface_scattering_set_quality(
				int(v["subsurface_scattering_quality"]))
		"sss_scale":
			RenderingServer.sub_surface_scattering_set_scale(
				float(v["subsurface_scattering_scale"]),
				float(v["subsurface_scattering_depth_scale"]))
		"voxel_gi_quality":
			RenderingServer.voxel_gi_set_quality(
				int(v["voxel_gi_quality"]) as RenderingServer.VoxelGIQuality)
		"gi_half_resolution":
			RenderingServer.gi_set_use_half_resolution(bool(v["gi_half_resolution"]))
		"ssr_half_size":
			# Godot 4.6+: called by name so older engines still compile this
			# script (the row only exists where the project setting does).
			RenderingServer.call(&"environment_set_ssr_half_size", bool(v["ssr_half_size"]))
		"contact_shadow":
			for spec: Dictionary in ENTRIES:
				if spec["group"] == group:
					ProjectSettings.set_setting(spec["path"], v[spec["key"]])
		"dof_shape":
			RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(
				int(v["dof_bokeh_shape"]) as RenderingServer.DOFBokehShape)
		"dof_quality":
			RenderingServer.camera_attributes_set_dof_blur_quality(
				int(v["dof_bokeh_quality"]) as RenderingServer.DOFBlurQuality,
				bool(v["dof_use_jitter"]))
