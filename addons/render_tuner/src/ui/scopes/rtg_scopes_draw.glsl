#[compute]
#version 450

// Draws one scope's trace from the counted bins: white, with the pixel count
// as alpha. The graticule and labels are drawn by RTGScopeView on top.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict readonly buffer Counts {
	uint counts[];
};
layout(rgba8, set = 0, binding = 1) uniform restrict writeonly image2D trace;

layout(push_constant, std430) uniform Params {
	int mode; // 0 waveform, 1 parade, 2 vector, 3 histogram
	float gain;
	float norm; // Samples behind one column (waveform, parade) or in all (vector).
	float pad;
} params;

const uint WAVEFORM = 0u;
const uint PARADE = 65536u;
const uint VECTOR = 163840u;
const uint HISTOGRAM = 229376u;

float glow(uint count) {
	return 1.0 - exp(-float(count) * params.gain / max(params.norm, 1.0));
}

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(trace);
	if (any(greaterThanEqual(pixel, size))) {
		return;
	}
	float alpha = 0.0;
	uint up = uint(size.y - 1 - pixel.y); // Level, bottom up.
	if (params.mode == 0) {
		alpha = glow(counts[WAVEFORM + uint(pixel.x) * 256u + up]);
	} else if (params.mode == 1) {
		uint channel = uint(pixel.x) / 128u;
		uint column = uint(pixel.x) % 128u;
		alpha = glow(counts[PARADE + (channel * 128u + column) * 256u + up]);
	} else if (params.mode == 2) {
		// Each bin spreads over its neighbours, so a flat color still shows as
		// a dot once the trace is scaled down.
		for (int y = -2; y <= 2; y++) {
			for (int x = -2; x <= 2; x++) {
				ivec2 bin = pixel + ivec2(x, y);
				if (any(lessThan(bin, ivec2(0))) || any(greaterThan(bin, ivec2(255)))) {
					continue;
				}
				float weight = max(0.0, 1.0 - length(vec2(x, y)) / 3.0);
				alpha = max(alpha, weight * glow(counts[VECTOR + uint(bin.y) * 256u + uint(bin.x)]));
			}
		}
	} else {
		// A filled histogram scaled to its tallest bin.
		uint highest = 1u;
		for (uint i = 0u; i < 256u; i++) {
			highest = max(highest, counts[HISTOGRAM + i]);
		}
		float height = float(counts[HISTOGRAM + uint(pixel.x)]) / float(highest);
		float y = (float(up) + 0.5) / float(size.y);
		alpha = y <= height ? 0.92 : 0.0;
	}
	imageStore(trace, pixel, vec4(1.0, 1.0, 1.0, alpha));
}
