class_name GRTRoutes
extends RefCounted
## Where every engine setting GRT finds is shown. The sources list everything
## the running engine has (a class's properties with their Inspector groups,
## every rendering project setting), and these tables decide what happens to
## each: shown in a section, or blocked. Nothing here lists what exists, so a
## setting a newer Godot adds shows up by itself, under its Inspector group or
## project setting path.
##
## A setting's route path is
##   <source>/<Inspector group>/<subgroup>/<key>     e.g. "light/Shadow/shadow_bias"
##   project/<project setting path>                  e.g. "project/rendering/vrs/mode"
## with empty parts left out. ROUTES are tried in order and the first pattern
## that matches wins (String.match: * matches anything, including "/").

## [pattern, route]. A route has:
##   section      display section id (GRTLayout.SECTIONS)
##   block        true: never shown
##   scope        sub-scope within the section (family member or view)
##   scope_title  the scope's selector title (plain sections with views)
##   group        rows sharing it sit together, with a thin line between
##                groups (default: the Inspector group or path segment)
##   gated_by     "<source>/<key>" of the switch these rows hide behind
##                (default: their Inspector group's "<prefix>enabled"
##                switch, if it has one; a subgroup's own switch wins)
const ROUTES: Array = [
	# --- Environment ---------------------------------------------------------
	["environment/Background/background_canvas_max_layer", {"block": true}],
	["environment/Background/background_camera_feed_id", {"block": true}],
	# Only with physical light units, which GRT doesn't drive.
	["environment/Background/background_intensity", {"block": true}],
	["environment/Background/*", {"section": "background", "group": "Background"}],
	["environment/Sky/*", {"section": "background", "group": "Sky"}],
	["environment/Ambient Light/*", {"section": "ambient"}],
	["environment/Reflected Light/*", {"section": "ambient", "group": "Reflected light"}],
	["environment/Tonemap/*", {"section": "tonemap"}],
	["environment/SSR/*", {"section": "ssr"}],
	["environment/SSAO/*", {"section": "ao", "scope": "ssao"}],
	["environment/SSIL/*", {"section": "gi", "scope": "ssil"}],
	["environment/SDFGI/*", {"section": "gi", "scope": "sdfgi"}],
	["environment/Glow/glow_map*", {"block": true}],
	["environment/Glow/*", {"section": "glow"}],
	["environment/Fog/*", {"section": "fog"}],
	["environment/Volumetric Fog/*", {"section": "volumetric_fog"}],
	["environment/Adjustments/*", {"section": "adjust"}],
	["environment/*", {"section": "other", "group": "Environment"}],

	# --- The sun ---------------------------------------------------------------
	# Physical light units, baking and negative lights aren't tuned by GRT.
	["light/Light/light_intensity_*", {"block": true}],
	["light/Light/light_temperature", {"block": true}],
	["light/Light/light_negative", {"block": true}],
	["light/Light/light_bake_mode", {"block": true}],
	["light/Shadow/shadow_reverse_cull_face", {"block": true}],
	["light/Shadow/shadow_transmittance_bias", {"block": true}],
	["light/Shadow/Contact Shadows/*", {"section": "shadows", "group": "Contact shadows",
		"gated_by": "light/shadow_enabled"}],
	["light/Shadow/*", {"section": "shadows", "group": "Sun"}],
	["light/Directional Shadow/*", {"section": "shadows", "group": "Sun",
		"gated_by": "light/shadow_enabled"}],
	# A directional light has no distance fade.
	["light/Distance Fade/*", {"block": true}],
	["light/Editor/*", {"block": true}],
	["light/visible", {"section": "light", "group": "Light"}],
	["light/*", {"section": "light", "group": "Light", "gated_by": "light/visible"}],

	# --- The game's viewport ---------------------------------------------------
	["viewport/Rendering/msaa_2d", {"block": true}],
	["viewport/Rendering/msaa_3d", {"section": "aa"}],
	["viewport/Rendering/screen_space_aa", {"section": "aa"}],
	["viewport/Rendering/use_taa", {"section": "aa"}],
	["viewport/Rendering/use_debanding", {"section": "aa"}],
	["viewport/Rendering/use_occlusion_culling", {"section": "detail"}],
	["viewport/Rendering/mesh_lod_threshold", {"section": "detail"}],
	["viewport/Rendering/debug_draw", {"section": "debug"}],
	["viewport/Rendering/*", {"section": "performance", "group": "Viewport"}],
	["viewport/Scaling 3D/texture_mipmap_bias", {"section": "detail"}],
	["viewport/Scaling 3D/anisotropic_filtering_level", {"section": "detail"}],
	["viewport/Scaling 3D/*", {"section": "performance"}],
	["viewport/Variable Rate Shading/*", {"section": "performance"}],
	["viewport/Positional Shadow Atlas/*", {"section": "shadows", "group": "Omni/spot"}],
	# GUI, physics, audio, 2D and node properties.
	["viewport/*", {"block": true}],

	# --- Camera attributes -----------------------------------------------------
	# ISO only applies with physical light units.
	["camera/Exposure/exposure_sensitivity", {"block": true}],
	["camera/Exposure/*", {"section": "camera", "scope": "exposure", "scope_title": "Exposure"}],
	["camera/Auto Exposure/*", {"section": "camera", "scope": "exposure",
		"scope_title": "Exposure", "group": "Auto exposure"}],
	["camera/DOF Blur/*", {"section": "camera", "scope": "dof",
		"scope_title": "Depth of field"}],
	["camera/*", {"section": "camera", "scope": "exposure", "scope_title": "Exposure",
		"group": "Other"}],

	# --- VoxelGI and reflection probes -----------------------------------------
	["voxel_gi/visible", {"section": "voxelgi"}],
	["voxel_gi/*", {"section": "voxelgi", "gated_by": "voxel_gi/visible"}],
	# Placement stays with the level.
	["reflection_probe/blend_distance", {"block": true}],
	["reflection_probe/visible", {"section": "reflection_probes"}],
	["reflection_probe/*", {"section": "reflection_probes",
		"gated_by": "reflection_probe/visible"}],

	# --- Project settings (rendering/) -----------------------------------------
	# Not the 3D image: 2D, drivers, imports, shader caches, limits and baking.
	["project/rendering/2d/*", {"block": true}],
	["project/rendering/textures/canvas_textures/*", {"block": true}],
	["project/rendering/textures/vram_compression/*", {"block": true}],
	["project/rendering/textures/lossless_compression/*", {"block": true}],
	["project/rendering/textures/webp_compression/*", {"block": true}],
	["project/rendering/textures/basis_universal/*", {"block": true}],
	["project/rendering/shader_compiler/*", {"block": true}],
	["project/rendering/rendering_device/*", {"block": true}],
	["project/rendering/gl_compatibility/*", {"block": true}],
	["project/rendering/renderer/*", {"block": true}],
	["project/rendering/driver/threads/*", {"block": true}],
	["project/rendering/limits/*", {"block": true}],
	["project/rendering/lightmapping/bake_*", {"block": true}],
	["project/rendering/lightmapping/primitive_meshes/*", {"block": true}],
	["project/rendering/lightmapping/denoising/*", {"block": true}],
	["project/rendering/occlusion_culling/bvh_build_quality", {"block": true}],
	["project/rendering/occlusion_culling/occlusion_rays_per_thread", {"block": true}],
	["project/rendering/environment/defaults/default_environment", {"block": true}],
	["project/rendering/vrs/texture", {"block": true}],
	["project/rendering/viewport/transparent_background", {"block": true}],
	# Shadows: the same groups as the sun's and the viewport's rows.
	["project/rendering/lights_and_shadows/directional_shadow/*", {"section": "shadows",
		"group": "Sun", "gated_by": "light/shadow_enabled"}],
	["project/rendering/lights_and_shadows/positional_shadow/*", {"section": "shadows",
		"group": "Omni/spot"}],
	["project/rendering/lights_and_shadows/contact_shadow/*", {"section": "shadows",
		"group": "Contact shadows", "gated_by": "light/shadow_contact_shadows_allow"}],
	["project/rendering/lights_and_shadows/*", {"section": "shadows", "group": "Other"}],
	["project/rendering/environment/ssao/*", {"section": "ao", "scope": "ssao"}],
	["project/rendering/environment/ssil/*", {"section": "gi", "scope": "ssil"}],
	["project/rendering/global_illumination/sdfgi/*", {"section": "gi", "scope": "sdfgi"}],
	["project/rendering/global_illumination/*", {"section": "voxelgi"}],
	["project/rendering/environment/glow/*", {"section": "glow",
		"gated_by": "environment/glow_enabled"}],
	["project/rendering/environment/screen_space_reflection/*", {"section": "ssr",
		"gated_by": "environment/ssr_enabled"}],
	["project/rendering/environment/volumetric_fog/*", {"section": "volumetric_fog",
		"gated_by": "environment/volumetric_fog_enabled"}],
	["project/rendering/environment/fog/*", {"section": "fog",
		"gated_by": "environment/fog_enabled"}],
	["project/rendering/environment/subsurface_scattering/*", {"section": "detail"}],
	["project/rendering/environment/defaults/*", {"section": "background"}],
	["project/rendering/reflections/*", {"section": "ssr", "group": "Reflection probes and sky"}],
	["project/rendering/camera/*", {"section": "camera", "scope": "dof",
		"scope_title": "Depth of field"}],
	["project/rendering/anti_aliasing/*", {"section": "aa"}],
	["project/rendering/scaling_3d/*", {"section": "performance"}],
	["project/rendering/vrs/*", {"section": "performance"}],
	["project/rendering/viewport/*", {"section": "performance"}],
	["project/rendering/driver/*", {"section": "performance"}],
	["project/rendering/textures/*", {"section": "detail"}],
	["project/rendering/mesh_lod/*", {"section": "detail"}],
	["project/rendering/occlusion_culling/*", {"section": "detail"}],
	["project/rendering/shading/*", {"section": "detail"}],
	["project/rendering/lightmapping/*", {"section": "ambient", "group": "Lightmaps"}],
	["project/*", {"section": "other"}],
]

## Per-setting fixes, by "<source>/<key>": label, range (min/max/step),
## options/values (an enum the engine only hints as a number), hidden (listed
## but never shown: a selector owns it), gate (shown as its section's switch),
## apply_on_release (each write costs engine work), persist: false (live only,
## never saved: a debug view left on would hide the game on the next run).
const KEYS: Dictionary = {
	# Owned by the AO / GI selectors.
	"environment/ssao_enabled": {"hidden": true},
	"environment/ssil_enabled": {"hidden": true},
	"environment/sdfgi_enabled": {"hidden": true},
	"environment/ssao_light_affect": {"label": "Affect Direct Light"},
	"environment/ssr_fade_in": {"min": 0.0, "max": 1.0, "step": 0.01},
	"environment/ssr_fade_out": {"min": 0.0, "max": 1.0, "step": 0.01},
	# Each of these re-creates the SDFGI cascades.
	"environment/sdfgi_cascades": {"apply_on_release": true},
	"environment/sdfgi_min_cell_size": {"apply_on_release": true},
	"environment/sdfgi_cascade0_distance": {"apply_on_release": true},
	"environment/sdfgi_max_distance": {"apply_on_release": true},

	"light/visible": {"label": "Enabled", "gate": true},
	"light/shadow_enabled": {"label": "Shadows"},
	"light/directional_shadow_mode": {"label": "Sun Shadow Mode"},
	# Its subgroup's switch, though not named "enabled".
	"light/shadow_contact_shadows_allow": {"label": "Contact Shadows", "gate": true},
	"light/shadow_contact_shadows_blur": {"label": "Contact Shadow Blur"},

	"viewport/debug_draw": {"persist": false},
	"viewport/vrs_mode": {"label": "VRS Mode"},
	"viewport/vrs_update_mode": {"label": "VRS Update Mode"},
	"viewport/use_taa": {"label": "TAA"},
	"viewport/msaa_3d": {"label": "MSAA (3D)"},
	"viewport/screen_space_aa": {"label": "Screen-space AA"},
	"viewport/use_debanding": {"label": "Debanding"},
	"viewport/scaling_3d_mode": {"label": "Scaling Mode"},
	"viewport/scaling_3d_scale": {"label": "3D Resolution Scale",
		"min": 0.25, "max": 2.0, "step": 0.05, "apply_on_release": true},
	"viewport/fsr_sharpness": {"label": "FSR Sharpness (0 = sharpest)"},
	"viewport/mesh_lod_threshold": {"label": "Mesh LOD Threshold (px)",
		"min": 0.0, "max": 16.0, "step": 0.1},
	"viewport/anisotropic_filtering_level": {"label": "Anisotropic Filtering"},
	"viewport/texture_mipmap_bias": {"label": "Texture Mipmap Bias"},
	"viewport/use_occlusion_culling": {"label": "Occlusion Culling"},
	"viewport/positional_shadow_atlas_size": {"label": "Omni/Spot Atlas Size",
		"options": ["Disabled", "1024", "2048", "4096", "8192", "16384"],
		"values": [0, 1024, 2048, 4096, 8192, 16384], "apply_on_release": true},
	"viewport/positional_shadow_atlas_16_bits": {"label": "Omni/Spot Atlas 16-bit"},
	"viewport/positional_shadow_atlas_quad_0": {"label": "Atlas Quadrant 1 Subdivision"},
	"viewport/positional_shadow_atlas_quad_1": {"label": "Atlas Quadrant 2 Subdivision"},
	"viewport/positional_shadow_atlas_quad_2": {"label": "Atlas Quadrant 3 Subdivision"},
	"viewport/positional_shadow_atlas_quad_3": {"label": "Atlas Quadrant 4 Subdivision"},
	"viewport/use_hdr_2d": {"label": "HDR 2D"},

	"camera/exposure_multiplier": {"label": "Exposure Multiplier",
		"min": 0.0, "max": 8.0, "step": 0.01},
	"camera/auto_exposure_enabled": {"label": "Auto Exposure"},
	"camera/auto_exposure_min_sensitivity": {"label": "Min Sensitivity (ISO)",
		"min": 0.0, "max": 3200.0, "step": 1.0},
	"camera/auto_exposure_max_sensitivity": {"label": "Max Sensitivity (ISO)",
		"min": 0.0, "max": 3200.0, "step": 1.0},
	"camera/dof_blur_far_enabled": {"label": "Far Blur"},
	"camera/dof_blur_far_distance": {"label": "Far Distance (m)",
		"min": 0.1, "max": 500.0, "step": 0.1},
	"camera/dof_blur_far_transition": {"label": "Far Transition (m)",
		"min": 0.0, "max": 100.0, "step": 0.1},
	"camera/dof_blur_near_enabled": {"label": "Near Blur"},
	"camera/dof_blur_near_distance": {"label": "Near Distance (m)",
		"min": 0.0, "max": 50.0, "step": 0.05},
	"camera/dof_blur_near_transition": {"label": "Near Transition (m)",
		"min": 0.0, "max": 20.0, "step": 0.05},
	"camera/dof_blur_amount": {"label": "Amount", "min": 0.0, "max": 1.0, "step": 0.01},

	"voxel_gi/visible": {"label": "Enabled", "gate": true},
	"voxel_gi/use_two_bounces": {"label": "Two Bounces"},

	"reflection_probe/visible": {"label": "Enabled", "gate": true},
	"reflection_probe/update_mode": {"label": "Update Mode"},
	"reflection_probe/enable_shadows": {"label": "Shadows"},
	"reflection_probe/mesh_lod_threshold": {"label": "Mesh LOD Threshold (px)",
		"min": 0.0, "max": 16.0, "step": 0.1},
	"reflection_probe/ambient_color_energy": {"label": "Ambient Energy"},

	"project/rendering/lights_and_shadows/multi_bounce_occlusion/enabled":
		{"label": "Multi-bounce AO"},
}

## Project settings shown through another source's row, so the same setting
## isn't listed twice: the viewport property the project setting is the
## default for, or the sun's contact shadow switch, which sets both.
## (GRTRenderingServer.ENTRIES and GRTEngineSettings.ENTRIES are the others.)
const TIES: Dictionary = {
	"rendering/anti_aliasing/quality/msaa_2d": "viewport",
	"rendering/anti_aliasing/quality/msaa_3d": "viewport",
	"rendering/anti_aliasing/quality/screen_space_aa": "viewport",
	"rendering/anti_aliasing/quality/use_taa": "viewport",
	"rendering/anti_aliasing/quality/use_debanding": "viewport",
	"rendering/scaling_3d/mode": "viewport",
	"rendering/scaling_3d/scale": "viewport",
	"rendering/scaling_3d/fsr_sharpness": "viewport",
	"rendering/textures/default_filters/texture_mipmap_bias": "viewport",
	"rendering/textures/default_filters/anisotropic_filtering_level": "viewport",
	"rendering/mesh_lod/lod_change/threshold_pixels": "viewport",
	"rendering/occlusion_culling/use_occlusion_culling": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_size": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_16_bits": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_quadrant_0_subdiv": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_quadrant_1_subdiv": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_quadrant_2_subdiv": "viewport",
	"rendering/lights_and_shadows/positional_shadow/atlas_quadrant_3_subdiv": "viewport",
	"rendering/vrs/mode": "viewport",
	"rendering/viewport/hdr_2d": "viewport",
	"rendering/lights_and_shadows/contact_shadow/enabled": "light",
}

## Display group order per section: groups listed here come first, in this
## order; the rest follow in the order their rows were found.
const GROUP_ORDER: Dictionary = {
	"shadows": ["Sun", "Omni/spot", "Contact shadows"],
}


## The route path of a class property: empty parts are left out.
static func path_of(source: String, group: String, subgroup: String, key: String) -> String:
	var parts: PackedStringArray = [source]
	if not group.is_empty():
		parts.append(group)
	if not subgroup.is_empty():
		parts.append(subgroup)
	parts.append(key)
	return "/".join(parts)


## The first route matching `path`, or {} when none does.
static func route(path: String) -> Dictionary:
	for entry: Array in ROUTES:
		if path.match(entry[0]):
			return entry[1]
	return {}


## The per-setting fixes for `key` of `source` ({} when there are none).
static func key_meta(source: String, key: String) -> Dictionary:
	return KEYS.get(source + "/" + key, {})
