@tool
extends Control
## Video scopes of a viewport's image: luma waveform, RGB parade, vectorscope
## and histogram, side by side in a row centered at the bottom of this
## control's rect. Used by the editor plugin (over the 3D viewport) and by the
## tuner session (over the game).
##
## The pixels are counted and the traces drawn by compute shaders after each
## frame (RenderingServer.frame_post_draw), so a scope shows the previous
## frame. This control only lays out the views.

const RTGScopeView = preload("res://addons/render_tuner/src/ui/scopes/rtg_scope_view.gd")
const RTGScopesGPU = preload("res://addons/render_tuner/src/ui/scopes/rtg_scopes_gpu.gd")

## The scopes, in display order.
const IDS: Array[String] = ["waveform", "parade", "vector", "histogram"]
## Zebra stripes: diagonal black stripes over the areas at the clip level, drawn
## straight on the view. Stripe period in pixels, also in
## rtg_scopes_accumulate.glsl, which samples between the stripes.
const ZEBRA_PERIOD: int = 8
const ZEBRA_SHADER: String = """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest;
// The luma level (0-255) that counts as clipped: see clip_levels.
uniform float clip_level = 255.0;
const float PERIOD = %d.0;
void fragment() {
	vec3 rgb = clamp(textureLod(screen, SCREEN_UV, 0.0).rgb, 0.0, 1.0);
	float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	bool stripe = mod(floor(FRAGCOORD.x) + floor(FRAGCOORD.y), PERIOD) < PERIOD * 0.5;
	COLOR = luma * 255.0 + 0.5 >= clip_level && stripe ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(0.0);
}
"""
## Menu and settings labels.
const LABELS: Dictionary = {
	"waveform": "Waveform (luma)", "parade": "Parade (RGB)", "vector": "Vectorscope", "histogram": "Histogram",
}

## The viewport whose image is measured.
var source: Viewport
## Controls drawn over the source that must not be measured (the tuner's
## monitors). The scopes leave themselves out on their own. Drawn into the
## same viewport, the scopes only measure the part this control covers.
var excluded: Array[Control] = []
## UI scale (the editor's scale in the editor, 1 in a game). The scopes
## shrink further when the row would not fit.
var ui_scale: float = 1.0:
	set(value):
		ui_scale = value
		_fit()
## Shows or hides all the scopes that are on, keeping which ones are on.
var shown: bool = true:
	set(value):
		shown = value
		for id: String in IDS:
			_views[id].visible = shown and _enabled[id] and supported()
## Zebra stripes over this control's rect, apart from the scopes.
var zebra: bool = false:
	set(value):
		zebra = value
		_zebra.visible = value

## The 8-bit levels that count as clipped (luma, red, green, blue): the
## brightest the source can show. 255 unless the environment's adjustments
## lower it (see output_white()).
var clip_levels := PackedInt32Array([255, 255, 255, 255])
var _row: HBoxContainer
var _zebra: ColorRect
var _views: Dictionary = {}  # id -> RTGScopeView
var _enabled: Dictionary = {}  # id -> bool
var _gpu: RTGScopesGPU
## Editor only: the next frame is a redraw the scopes asked for, so it starts
## no settling (the editor only draws when something changed).
var _own_redraw: bool = false
## Editor only: frames still to draw after a change, so the clipping flags
## (read back a few frames late) arrive.
var _settle: int = 0
## LUT texture instance id -> its white texel, Color.
var _lut_whites: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zebra = ColorRect.new()
	_zebra.name = "Zebra"
	_zebra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zebra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = ZEBRA_SHADER % ZEBRA_PERIOD
	var material := ShaderMaterial.new()
	material.shader = shader
	_zebra.material = material
	_zebra.visible = false
	add_child(_zebra)
	_row = HBoxContainer.new()
	_row.name = "Row"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.anchor_left = 0.5
	_row.anchor_right = 0.5
	_row.anchor_top = 1.0
	_row.anchor_bottom = 1.0
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_row)
	_gpu = RTGScopesGPU.new()
	for id: String in IDS:
		var view := RTGScopeView.new()
		view.name = RTGScopeView.TITLES[id]
		view.scope = id
		view.trace = _gpu.textures[id]
		view.visible = false
		_row.add_child(view)
		_views[id] = view
		_enabled[id] = false
	_gpu.textures_ready.connect(func() -> void:
		for view: RTGScopeView in _views.values():
			view.queue_redraw()
	)
	_gpu.clipping_changed.connect(func(clipped: Array[bool]) -> void:
		for view: RTGScopeView in _views.values():
			view.clipped = clipped
		_own_redraw = true
	)
	resized.connect(_fit)
	_fit()


func _enter_tree() -> void:
	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)


func _exit_tree() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _gpu != null:
		_gpu.release()


## Shows or hides scope `id` ("waveform", "parade", "vector", "histogram").
func set_scope(id: String, on: bool) -> void:
	if not _views.has(id):
		return
	_enabled[id] = on
	_views[id].visible = shown and on and supported()
	_fit()


func is_scope_on(id: String) -> bool:
	return bool(_enabled.get(id, false))


## True when the scopes are shown and at least one is on.
func any_on() -> bool:
	return shown and _enabled.values().has(true) and supported()


## False on the Compatibility renderer, which has no compute shaders to draw
## the scopes with (the zebra stripes still work). Headless runs count as
## supported, so the scopes' layout can be tested there.
static func supported() -> bool:
	return RenderingServer.get_rendering_device() != null \
			or DisplayServer.get_name() == "headless"


## True when the scopes or the zebra stripes have something to show.
func has_content() -> bool:
	return any_on() or zebra


## The row of scopes, in this control's viewport (empty when none is on).
func row_rect() -> Rect2:
	return _row.get_global_rect() if any_on() else Rect2()


## Scales the views so the row of the scopes that are on fits the width.
func _fit() -> void:
	if _row == null:
		return
	var natural: float = 0.0
	var count: int = 0
	for id: String in IDS:
		if _enabled[id]:
			natural += RTGScopeView.base_size(id).x
			count += 1
	natural += 8.0 * maxi(count - 1, 0)
	var room: float = size.x / ui_scale - 24.0
	var fit: float = clampf(room / natural, 0.4, 1.0) if natural > 0.0 and size.x > 0.0 else 1.0
	var scale: float = ui_scale * fit
	var separation: int = int(8.0 * scale)
	_row.add_theme_constant_override("separation", separation)
	# Centered at the bottom: the row's offsets are set from its content.
	var row_size := Vector2(separation * maxi(count - 1, 0), 0.0)
	for id: String in IDS:
		var view: RTGScopeView = _views[id]
		view.ui_scale = scale
		if _enabled[id]:
			row_size.x += view.custom_minimum_size.x
			row_size.y = maxf(row_size.y, view.custom_minimum_size.y)
	var margin: float = 12.0 * ui_scale
	_row.offset_left = -row_size.x * 0.5
	_row.offset_right = row_size.x * 0.5
	_row.offset_top = -row_size.y - margin
	_row.offset_bottom = -margin


## The brightest output (0-1 per channel, sRGB-encoded) an environment lets
## through: a fully white tonemapped pixel after the adjustments, brightness,
## contrast and the color correction LUT. A LUT whose white texel is below
## 255 (most are, e.g. 252) caps every pixel there. Saturation leaves white
## alone. 1 when the adjustments are off.
func output_white(env: Environment) -> Color:
	if env == null or not env.adjustment_enabled:
		return Color.WHITE
	var level: float = _linear_to_srgb(env.adjustment_brightness)
	level = clampf(0.5 + (level - 0.5) * env.adjustment_contrast, 0.0, 1.0)
	var lut: Texture = env.adjustment_color_correction
	if lut == null:
		return Color(level, level, level)
	var white: Color = _lut_white(lut)
	# Godot samples the LUT at the color itself, clamped at the edges: inputs
	# near 1 land on the white texel. Lower inputs scale it (close enough for
	# a level that only matters when it is reached).
	return Color(white.r * level, white.g * level, white.b * level) if level < 1.0 else white


static func _linear_to_srgb(value: float) -> float:
	return value * 12.92 if value < 0.0031308 else 1.055 * pow(value, 1.0 / 2.4) - 0.055


## The LUT's output for white: its last texel (3D LUT) or last pixel (1D).
func _lut_white(lut: Texture) -> Color:
	var id: int = lut.get_instance_id()
	if _lut_whites.has(id):
		return _lut_whites[id]
	var white: Color = Color.WHITE
	var image: Image = null
	if lut is Texture3D:
		var slices: Array[Image] = (lut as Texture3D).get_data()
		image = slices.back() if not slices.is_empty() else null
	elif lut is Texture2D:
		image = (lut as Texture2D).get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		white = image.get_pixel(image.get_width() - 1, image.get_height() - 1)
	_lut_whites[id] = white
	return white


## Updates clip_levels from the source's environment.
func _update_clip_levels() -> void:
	var env: Environment = null
	var camera: Camera3D = source.get_camera_3d()
	if camera != null and camera.environment != null:
		env = camera.environment
	elif source.find_world_3d() != null:
		env = source.find_world_3d().environment
	var white: Color = output_white(env)
	var luma: float = 0.2126 * white.r + 0.7152 * white.g + 0.0722 * white.b
	var levels := PackedInt32Array()
	for value: float in [luma, white.r, white.g, white.b]:
		levels.append(clampi(roundi(value * 255.0), 0, 255))
	clip_levels = levels
	(_zebra.material as ShaderMaterial).set_shader_parameter("clip_level", float(levels[0]))


func _on_frame_post_draw() -> void:
	if not is_visible_in_tree() or not has_content() or source == null or not is_instance_valid(source):
		return
	_update_clip_levels()
	if not any_on():
		return
	var texture: ViewportTexture = source.get_texture()
	if texture == null:
		return
	var flags: int = 0
	for i: int in IDS.size():
		if _enabled[IDS[i]]:
			flags |= 1 << i
	if zebra and get_viewport() == source:
		flags |= 16  # The stripes are in the measured image.
	# The left-out rectangles, in the source's canvas coordinates. Only
	# controls drawn into the source itself can show up in its image.
	var rects: Array[Rect2] = []
	var covering: Array[Control] = excluded.duplicate()
	covering.append(_row)
	for control: Control in covering:
		if is_instance_valid(control) and control.is_visible_in_tree() \
				and control.get_viewport() == source and rects.size() < 4:
			rects.append(control.get_global_rect())
	# Over the game, only the view this control covers (the panel leaves the
	# rest); another viewport (the editor's 3D view) is measured whole.
	var canvas: Rect2 = source.get_visible_rect()
	var measured: Rect2 = get_global_rect() if get_viewport() == source else canvas
	RenderingServer.call_on_render_thread(_gpu.render.bind(
			texture.get_rid(), canvas.size, measured, rects, flags, clip_levels))
	if Engine.is_editor_hint():
		# A change starts a few more frames: the traces show this frame on
		# the next one, the clipping flags come back a few frames later.
		if _own_redraw:
			_own_redraw = false
		else:
			_settle = 4
		if _settle > 0:
			_settle -= 1
			_own_redraw = true
			for view: RTGScopeView in _views.values():
				if view.visible:
					view.queue_redraw()
