@tool
extends RefCounted
## The scopes' rendering-device work: counts a viewport's pixels into bins
## (rtg_scopes_accumulate.glsl), then draws each scope's trace into its own
## texture (rtg_scopes_draw.glsl). render() and the resource set-up run on the
## render thread; `textures` are the main thread's handles to the traces.

const RTGScopes = preload("res://addons/render_tuner/src/ui/scopes/rtg_scopes.gd")

## The trace textures exist now: the views must draw again, since they
## skipped the traces until then.
signal textures_ready
## Whether any sample reached its clip level (RTGScopes.clip_levels) in the
## last frame read back: luma, red, green, blue.
signal clipping_changed(clipped: Array[bool])

const SHADER_DIR: String = "res://addons/render_tuner/src/ui/scopes/"
## Bins in the counts buffer: see the offsets in rtg_scopes_accumulate.glsl.
## The last four are the clipping flags.
const CLIPPED_OFFSET: int = 229376 + 256
const COUNT_ENTRIES: int = CLIPPED_OFFSET + 4
## Trace texture sizes; the views stretch them.
const TRACE_SIZES: Dictionary = {
	"waveform": Vector2i(256, 256),
	"parade": Vector2i(384, 256),
	"vector": Vector2i(256, 256),
	"histogram": Vector2i(256, 128),
}
## Trace brightness: how fast a bin glows as pixels pile up in it.
const GAINS: Dictionary = {"waveform": 48.0, "parade": 48.0, "vector": 900.0, "histogram": 1.0}
## About this many samples are counted per frame, however large the image.
const MAX_SAMPLES: Vector2i = Vector2i(960, 540)
## Source formats that hold linear values (sRGB-decoding views, HDR floats).
const LINEAR_FORMATS: Array[int] = [
	RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB,
	RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB,
	RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
	RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT,
]

## Scope id -> Texture2DRD showing its trace.
var textures: Dictionary = {}

var _rd: RenderingDevice
var _shaders: Dictionary = {}  # "accumulate" / "draw" -> RID
var _pipelines: Dictionary = {}
## The SPIR-V each shader was made from: a reimported .glsl (the editor keeps
## this object across script reloads) brings new SPIR-V, and the shader and
## pipeline are made again, so they always match the push constants.
var _spirv: Dictionary = {}  # shader name -> RDShaderSPIRV
var _sampler: RID
var _counts: RID
var _traces: Dictionary = {}  # scope id -> RID
var _failed: bool = false
## A clipping read back is on its way (render thread).
var _reading: bool = false
var _clipped: Array[bool] = [false, false, false, false]


func _init() -> void:
	for id: String in TRACE_SIZES:
		textures[id] = Texture2DRD.new()


## Render thread: measures the `measured` part of `source` (a texture RID of
## the RenderingServer) and draws the traces of the scopes in `flags` (bit i =
## RTGScopes.IDS[i]). `canvas_size`, `measured` and `excluded` are in the
## source viewport's canvas units.
func render(source: RID, canvas_size: Vector2, measured: Rect2, excluded: Array[Rect2], flags: int,
		clip_levels: PackedInt32Array) -> void:
	if not _ready_to_render():
		return
	var texture: RID = RenderingServer.texture_get_rd_texture(source)
	if not texture.is_valid():
		return
	var format: RDTextureFormat = _rd.texture_get_format(texture)
	var size := Vector2i(format.width, format.height)
	if size.x <= 0 or size.y <= 0:
		return
	var scale: Vector2 = Vector2(size) / canvas_size if canvas_size.x > 0.0 and canvas_size.y > 0.0 else Vector2.ONE
	var area: Rect2i = Rect2i(Rect2(measured.position * scale, measured.size * scale)).intersection(Rect2i(Vector2i.ZERO, size))
	if area.size.x <= 0 or area.size.y <= 0:
		return
	var stride: int = maxi(1, ceili(maxf(float(area.size.x) / MAX_SAMPLES.x, float(area.size.y) / MAX_SAMPLES.y)))
	var grid := Vector2i(ceili(float(area.size.x) / stride), ceili(float(area.size.y) / stride))

	_rd.buffer_clear(_counts, 0, COUNT_ENTRIES * 4)
	var ints := PackedInt32Array([area.position.x, area.position.y, area.size.x, area.size.y, grid.x, grid.y, flags,
			1 if LINEAR_FORMATS.has(format.format) else 0])
	ints.append_array(clip_levels)
	var rects := PackedFloat32Array()
	rects.resize(16)
	for i: int in mini(excluded.size(), 4):
		var rect: Rect2 = excluded[i]
		rects[i * 4] = rect.position.x * scale.x
		rects[i * 4 + 1] = rect.position.y * scale.y
		rects[i * 4 + 2] = rect.size.x * scale.x
		rects[i * 4 + 3] = rect.size.y * scale.y
	var push: PackedByteArray = ints.to_byte_array()
	push.append_array(rects.to_byte_array())
	_dispatch("accumulate", [_sampled(0, texture), _storage(1, _counts)], push,
			Vector2i(ceili(grid.x / 16.0), ceili(grid.y / 16.0)))

	var samples: float = float(grid.x * grid.y)
	var norms: Dictionary = {
		"waveform": samples / 256.0, "parade": samples / 128.0, "vector": samples, "histogram": 1.0,
	}
	for i: int in RTGScopes.IDS.size():
		var id: String = RTGScopes.IDS[i]
		if not flags & (1 << i):
			continue
		var draw_push := PackedByteArray()
		draw_push.resize(16)
		draw_push.encode_s32(0, i)
		draw_push.encode_float(4, GAINS[id])
		draw_push.encode_float(8, norms[id])
		var trace_size: Vector2i = TRACE_SIZES[id]
		_dispatch("draw", [_storage(0, _counts), _image(1, _traces[id])], draw_push,
				Vector2i(ceili(trace_size.x / 8.0), ceili(trace_size.y / 8.0)))
	# The clipping flags come back a few frames later, without waiting. Godot
	# 4.3 can't read back without stalling, so it shows no clipping lines.
	if not _reading and _rd.has_method(&"buffer_get_data_async"):
		_reading = true
		_rd.call(&"buffer_get_data_async", _counts, _on_clipping_read, CLIPPED_OFFSET * 4, 16)


## Render thread: the clipping flags arrived.
func _on_clipping_read(data: PackedByteArray) -> void:
	_reading = false
	if _failed or data.size() < 16:
		return
	var clipped: Array[bool] = []
	for i: int in 4:
		clipped.append(data.decode_u32(i * 4) != 0)
	if clipped != _clipped:
		_clipped = clipped
		_emit_clipping.call_deferred(clipped)


func _emit_clipping(clipped: Array[bool]) -> void:
	clipping_changed.emit(clipped)


## Main thread: frees the GPU resources (on the render thread).
func release() -> void:
	_failed = true  # No new resources after this.
	for texture: Texture2DRD in textures.values():
		texture.texture_rd_rid = RID()
	var rids: Array[RID] = []
	rids.append_array(_traces.values())
	rids.append_array(_shaders.values())  # Frees their pipelines too.
	rids.append_array([_counts, _sampler])
	_traces.clear()
	_shaders.clear()
	_spirv.clear()
	_pipelines.clear()
	RenderingServer.call_on_render_thread(_free_rids.bind(rids))


static func _free_rids(rids: Array[RID]) -> void:
	var rd: RenderingDevice = RenderingServer.get_rendering_device()
	for rid: RID in rids:
		if rid.is_valid():
			rd.free_rid(rid)


## Creates the shaders, the counts buffer and the trace textures the first
## time. False without a rendering device (Compatibility renderer) or when a
## shader failed to load.
func _ready_to_render() -> bool:
	if _failed:
		return false
	if _rd != null:
		return _update_shaders()
	_rd = RenderingServer.get_rendering_device()
	if _rd == null or not _update_shaders():
		_failed = true
		return false
	_sampler = _rd.sampler_create(RDSamplerState.new())
	_counts = _rd.storage_buffer_create(COUNT_ENTRIES * 4)
	var rids: Dictionary = {}
	for id: String in TRACE_SIZES:
		var format := RDTextureFormat.new()
		format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		format.width = TRACE_SIZES[id].x
		format.height = TRACE_SIZES[id].y
		format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
				| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		_traces[id] = _rd.texture_create(format, RDTextureView.new())
		_rd.texture_clear(_traces[id], Color(0.0, 0.0, 0.0, 0.0), 0, 1, 0, 1)
		rids[id] = _traces[id]
	_assign_textures.call_deferred(rids)
	return true


## Makes each shader and its pipeline, and in the editor again when its
## SPIR-V changed. False when a shader has never compiled.
func _update_shaders() -> bool:
	if not Engine.is_editor_hint() and _shaders.size() == 2:
		return true  # Only the editor reimports shaders.
	for shader_name: String in ["accumulate", "draw"]:
		var file: RDShaderFile = load(SHADER_DIR + "rtg_scopes_%s.glsl" % shader_name)
		var spirv: RDShaderSPIRV = file.get_spirv() if file != null else null
		if spirv == _spirv.get(shader_name):
			continue
		_spirv[shader_name] = spirv
		if spirv == null or not spirv.compile_error_compute.is_empty():
			push_error("RenderTuner: scopes shader %s failed to load" % shader_name)
			if not _shaders.has(shader_name):
				return false
			continue  # Keep the last one that compiled.
		if _shaders.has(shader_name):
			_rd.free_rid(_shaders[shader_name])  # Frees its pipeline too.
		var shader: RID = _rd.shader_create_from_spirv(spirv)
		_shaders[shader_name] = shader
		_pipelines[shader_name] = _rd.compute_pipeline_create(shader)
	return true


## Main thread: points the Texture2DRDs at the trace textures.
func _assign_textures(rids: Dictionary) -> void:
	for id: String in rids:
		if _traces.get(id) == rids[id]:
			textures[id].texture_rd_rid = rids[id]
	textures_ready.emit()


func _dispatch(shader_name: String, uniforms: Array, push: PackedByteArray, groups: Vector2i) -> void:
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipelines[shader_name])
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shaders[shader_name], 0, uniforms), 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, groups.x, groups.y, 1)
	_rd.compute_list_end()


func _sampled(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(_sampler)
	uniform.add_id(texture)
	return uniform


func _storage(binding: int, buffer: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform.binding = binding
	uniform.add_id(buffer)
	return uniform


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform
