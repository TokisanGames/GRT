@tool
class_name GRTAOApplyMSAA
extends RefCounted
## Multiplies an occlusion texture into the multisampled color buffer, for
## AO effects that darken the image before transparents. Compute shaders can't
## write multisampled textures, and transparents draw on that buffer, not on
## the resolved copy. Render thread only.

var _rd: RenderingDevice
var _shader: RID
var _sampler: RID
## Framebuffer format -> pipeline; each MSAA level has its own format.
var _pipelines: Dictionary = {}


func _init(rd: RenderingDevice, file: RDShaderFile) -> void:
	_rd = rd
	_shader = rd.shader_create_from_spirv(file.get_spirv())
	_sampler = rd.sampler_create(RDSamplerState.new())


## Does nothing without MSAA.
func apply(buffers: RenderSceneBuffersRD, ao: RID) -> void:
	var color: RID = buffers.get_color_layer(0, true)
	if not color.is_valid() or not _shader.is_valid():
		return
	var framebuffer: RID = FramebufferCacheRD.get_cache_multipass([color], [], 1)
	var format: int = _rd.framebuffer_get_format(framebuffer)
	if not _pipelines.has(format):
		_pipelines[format] = _create_pipeline(format, _rd.texture_get_format(color).samples)
	var uniforms: Array = [_sampled(0, ao), _sampled(1, buffers.get_depth_layer(0, false))]
	var list: int = _draw_list_begin(framebuffer)
	_rd.draw_list_bind_render_pipeline(list, _pipelines[format])
	_rd.draw_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, uniforms), 0)
	_rd.draw_list_draw(list, false, 1, 3)
	_rd.draw_list_end()


## Opens a draw list that keeps the framebuffer's contents. Godot 4.4 dropped
## the load/store action arguments, so the call is made by name for both.
func _draw_list_begin(framebuffer: RID) -> int:
	var info: Dictionary = Engine.get_version_info()
	if info["major"] == 4 and int(info["minor"]) < 4:
		return _rd.call(&"draw_list_begin", framebuffer,
				RenderingDevice.INITIAL_ACTION_LOAD, RenderingDevice.FINAL_ACTION_STORE,
				RenderingDevice.INITIAL_ACTION_LOAD, RenderingDevice.FINAL_ACTION_STORE)
	return _rd.call(&"draw_list_begin", framebuffer)


## Frees the pipelines too, with the shader.
func free_resources() -> void:
	for rid: RID in [_shader, _sampler]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_shader = RID()
	_sampler = RID()
	_pipelines.clear()


func _create_pipeline(format: int, samples: int) -> RID:
	var multisample := RDPipelineMultisampleState.new()
	multisample.sample_count = samples
	# color = color x occlusion, alpha kept
	var attachment := RDPipelineColorBlendStateAttachment.new()
	attachment.enable_blend = true
	attachment.src_color_blend_factor = RenderingDevice.BLEND_FACTOR_ZERO
	attachment.dst_color_blend_factor = RenderingDevice.BLEND_FACTOR_SRC_COLOR
	attachment.src_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ZERO
	attachment.dst_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
	var blend := RDPipelineColorBlendState.new()
	blend.attachments = [attachment]
	return _rd.render_pipeline_create(_shader, format, -1, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
			RDPipelineRasterizationState.new(), multisample, RDPipelineDepthStencilState.new(), blend)


func _sampled(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(_sampler)
	uniform.add_id(texture)
	return uniform
