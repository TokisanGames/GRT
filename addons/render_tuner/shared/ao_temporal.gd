@tool
class_name GRTAOTemporal
extends RefCounted
## AO-only temporal accumulation for the AO effects: blends each frame's
## occlusion into a history reprojected by the camera's motion (see
## ao_temporal.glsl). Each view keeps its own history in its render buffers.
## Render thread only.

## The two history textures a view alternates between, in the effect's context.
const HISTORY: Array[StringName] = [&"temporal_history_a", &"temporal_history_b"]
## Relative depth difference past which a history sample is another surface's.
const DEPTH_TOLERANCE: float = 0.05
## How far the history may sit from the local mean of this frame's values, in
## standard deviations.
const CLAMP_GAMMA: float = 1.5

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
## Per view (its render buffers' instance id): [camera transform, frame drawn,
## index of the history texture last written].
var _views: Dictionary = {}


func _init(rd: RenderingDevice, file: RDShaderFile) -> void:
	_rd = rd
	var spirv: RDShaderSPIRV = file.get_spirv() if file != null else null
	if spirv == null or not str(spirv.compile_error_compute).strip_edges().is_empty():
		push_error("GRT AO temporal filter: the shader did not compile (import the addon first)")
		return
	_shader = rd.shader_create_from_spirv(spirv, "ao_temporal")
	_pipeline = rd.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_sampler = rd.sampler_create(state)


## Accumulates `ao` into this view's history and writes the result to
## `target`. Returns false, writing nothing, if the shader is missing.
func accumulate(buffers: RenderSceneBuffersRD, scene_data: RenderSceneData, context: StringName,
		ao: RID, target: RID, frames: int) -> bool:
	if not _pipeline.is_valid():
		return false
	var size: Vector2i = buffers.get_internal_size()
	var reset: bool = _ensure_history(buffers, context, size)
	var key: int = buffers.get_instance_id()
	var camera: Transform3D = scene_data.get_cam_transform()
	var frame: int = Engine.get_frames_drawn()
	var state: Array = _views.get(key, [])
	# A view that skipped a frame has a history from elsewhere.
	if state.is_empty() or int(state[1]) != frame - 1:
		reset = true
	var read_index: int = 0 if state.is_empty() else int(state[2])
	var write_index: int = 1 - read_index
	var previous_camera: Transform3D = camera if state.is_empty() else state[0]
	var to_previous: Transform3D = previous_camera.affine_inverse() * camera
	if _views.size() > 32 and not _views.has(key):
		_views.clear()  # Views come and go (editor, sub-viewports): forget them now and then.
	_views[key] = [camera, frame, write_index]

	var basis: Basis = to_previous.basis
	var push := PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, to_previous.origin.x,
		basis.x.y, basis.y.y, basis.z.y, to_previous.origin.y,
		basis.x.z, basis.y.z, basis.z.z, to_previous.origin.z,
		0.0, 0.0, float(maxi(frames, 1)), CLAMP_GAMMA,
		DEPTH_TOLERANCE, 0.0, 0.0, 0.0,
	]).to_byte_array()
	push.encode_s32(48, size.x)
	push.encode_s32(52, size.y)
	push.encode_u32(68, 1 if reset else 0)

	var uniforms: Array = [
		_sampled(0, ao),
		_sampled(1, buffers.get_depth_layer(0, false)),
		_sampled(2, buffers.get_texture(context, HISTORY[read_index])),
		_image(3, target),
		_image(4, buffers.get_texture(context, HISTORY[write_index])),
		_uniform_buffer(5, scene_data.get_uniform_buffer()),
	]
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, uniforms), 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, (size.x + 7) / 8, (size.y + 7) / 8, 1)
	_rd.compute_list_end()
	return true


## Frees the pipeline too, with the shader.
func free_resources() -> void:
	for rid: RID in [_shader, _sampler]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_shader = RID()
	_pipeline = RID()
	_sampler = RID()
	_views.clear()


## Creates the history textures if the view has none at this size; true if
## it made new ones.
func _ensure_history(buffers: RenderSceneBuffersRD, context: StringName, size: Vector2i) -> bool:
	# The effect clears its context when the view resizes, these with it.
	if buffers.has_texture(context, HISTORY[0]):
		return false
	var usage: int = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	for texture_name: StringName in HISTORY:
		var args: Array = [context, texture_name, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, usage,
				RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true]
		# create_texture gained a required `discardable` argument in 4.4.
		var version: Dictionary = Engine.get_version_info()
		if version["major"] > 4 or (version["major"] == 4 and version["minor"] >= 4):
			args.append(false)
		buffers.callv(&"create_texture", args)
	return true


func _sampled(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(_sampler)
	uniform.add_id(texture)
	return uniform


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


func _uniform_buffer(binding: int, buffer: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	uniform.binding = binding
	uniform.add_id(buffer)
	return uniform
