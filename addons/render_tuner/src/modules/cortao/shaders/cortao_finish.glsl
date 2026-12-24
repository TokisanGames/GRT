#[compute]
#version 450

// RTG: CORTAO's last pass when the Denoiser is off. Applies the intensity and
// the distance fade, as the filter's last pass does, without blurring.
// Hand-written, not generated.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform usampler2D packed_data; // MIP 0: linear depth as float bits, 0 = sky
layout(set = 0, binding = 1) uniform sampler2D source_ao;
layout(r8, set = 0, binding = 2) uniform restrict writeonly image2D out_ao;

layout(push_constant, std430) uniform Params {
	ivec2 size;
	float intensity;
	float fade_start; // View depth where the distance fade begins.
	float fade_end; // View depth where the occlusion is gone; 0 = no fade.
	float pad0;
	float pad1;
	float pad2;
} params;

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(pixel, params.size))) {
		return;
	}
	float depth = uintBitsToFloat(texelFetch(packed_data, pixel, 0).r);
	float visibility = 1.0;
	if (depth > 0.0) {
		visibility = pow(clamp(texelFetch(source_ao, pixel, 0).r, 0.0, 1.0), params.intensity);
		if (params.fade_end > 0.0) {
			visibility = mix(visibility, 1.0, smoothstep(params.fade_start, params.fade_end, depth));
		}
	}
	imageStore(out_ao, pixel, vec4(visibility));
}
