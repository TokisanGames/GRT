#[compute]
#version 450

// AO-only temporal accumulation (GRT). Each frame's occlusion, drawn with a
// new noise pattern, is blended into a history reprojected by the camera's
// motion, so the noise averages out over frames instead of across pixels.
// Only the occlusion is accumulated, not the image. The history is dropped
// where its depth doesn't match where this pixel was (disocclusion, moving
// objects), and clamped to the spread of this frame's values around the pixel
// (wind-moved foliage, lighting changes).

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D current_ao;
layout(set = 0, binding = 1) uniform sampler2D depth_buffer;
// R: occlusion; G: linear depth, 0 = none; B: frames accumulated.
layout(set = 0, binding = 2) uniform sampler2D history;
layout(r8, set = 0, binding = 3) uniform restrict writeonly image2D out_ao;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D out_history;

// The start of Godot's scene data uniform buffer. Its matrices match the
// depth and screen conventions of whichever rendering backend is in use.
layout(set = 0, binding = 5, std140) uniform SceneDataBlock {
	mat4 projection_matrix;
	mat4 inv_projection_matrix;
} scene_data;

layout(push_constant, std430) uniform Params {
	// Rows of the transform from this frame's view space to the last frame's.
	vec4 to_previous_x;
	vec4 to_previous_y;
	vec4 to_previous_z;
	ivec2 size;
	float max_frames;
	float clamp_gamma; // Standard deviations the history may sit from the local mean.
	float depth_tolerance; // Relative depth difference past which history is rejected.
	uint reset;
	vec2 pad;
} params;

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(pixel, params.size))) {
		return;
	}
	float current = texelFetch(current_ao, pixel, 0).r;
	float depth = texelFetch(depth_buffer, pixel, 0).r;
	if (depth <= 0.0) {
		// Sky (reverse-Z): nothing to accumulate.
		imageStore(out_ao, pixel, vec4(current));
		imageStore(out_history, pixel, vec4(current, 0.0, 0.0, 0.0));
		return;
	}
	vec2 uv = (vec2(pixel) + 0.5) / vec2(params.size);
	vec4 view = scene_data.inv_projection_matrix * vec4(uv * 2.0 - 1.0, depth, 1.0);
	view = vec4(view.xyz / view.w, 1.0);

	// The spread of this frame's values around the pixel.
	float sum = 0.0;
	float sum_squares = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			float value = texelFetch(current_ao, clamp(pixel + ivec2(x, y), ivec2(0), params.size - 1), 0).r;
			sum += value;
			sum_squares += value * value;
		}
	}
	float mean = sum / 9.0;
	float deviation = sqrt(max(sum_squares / 9.0 - mean * mean, 0.0));

	// Where this point was last frame, by the camera's motion alone.
	float history_value = 0.0;
	float frames = 0.0;
	vec3 previous = vec3(dot(params.to_previous_x, view), dot(params.to_previous_y, view), dot(params.to_previous_z, view));
	vec4 clip = scene_data.projection_matrix * vec4(previous, 1.0);
	if (params.reset == 0u && clip.w > 0.0) {
		vec2 position = (clip.xy / clip.w * 0.5 + 0.5) * vec2(params.size) - 0.5;
		ivec2 base = ivec2(floor(position));
		vec2 fraction = position - vec2(base);
		float expected_depth = -previous.z;
		float weight_sum = 0.0;
		// Bilinear, without the taps whose depth belongs to another surface.
		for (int i = 0; i < 4; i++) {
			ivec2 offset = ivec2(i & 1, i >> 1);
			ivec2 tap = base + offset;
			if (any(lessThan(tap, ivec2(0))) || any(greaterThanEqual(tap, params.size))) {
				continue;
			}
			vec4 stored = texelFetch(history, tap, 0);
			if (stored.g <= 0.0 || abs(stored.g - expected_depth) > params.depth_tolerance * expected_depth) {
				continue;
			}
			vec2 axis_weights = mix(1.0 - fraction, fraction, vec2(offset));
			float weight = axis_weights.x * axis_weights.y;
			history_value += stored.r * weight;
			frames += stored.b * weight;
			weight_sum += weight;
		}
		if (weight_sum > 0.001) {
			history_value /= weight_sum;
			// Partly matched history counts for less.
			frames = frames / weight_sum * clamp(weight_sum * 2.0, 0.0, 1.0);
		} else {
			frames = 0.0;
		}
	}
	history_value = clamp(history_value, mean - params.clamp_gamma * deviation, mean + params.clamp_gamma * deviation);
	frames = min(floor(frames) + 1.0, params.max_frames);
	float result = mix(history_value, current, 1.0 / frames);

	imageStore(out_ao, pixel, vec4(result));
	imageStore(out_history, pixel, vec4(result, -view.z, frames, 0.0));
}
