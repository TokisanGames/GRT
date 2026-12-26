#[compute]
#version 450

// Counts the pixels of one frame into the four scopes' bins. One invocation
// per sample; samples are spread evenly over the measured rectangle.

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D source_image;
layout(set = 0, binding = 1, std430) restrict buffer Counts {
	uint counts[];
};

layout(push_constant, std430) uniform Params {
	ivec2 origin; // Measured rectangle, in source pixels.
	ivec2 size;
	ivec2 grid; // Samples across and down.
	int flags; // 1 waveform, 2 parade, 4 vector, 8 histogram, 16 zebra stripes drawn on the source.
	int linear_source; // 1: the source holds linear values, convert to sRGB.
	ivec4 clip_levels; // Luma, red, green, blue level (0-255) that counts as clipped.
	vec4 excluded[4]; // Rectangles (x, y, w, h) left out, e.g. the scopes themselves.
} params;

// Offsets into counts; rtg_scopes.gd uses the same layout.
const uint WAVEFORM = 0u; // 256 columns x 256 levels
const uint PARADE = 65536u; // 3 channels x 128 columns x 256 levels
const uint VECTOR = 163840u; // 256 x 256 Cb/Cr bins
const uint HISTOGRAM = 229376u; // 256 levels
const uint CLIPPED = 229632u; // luma, red, green, blue: 1 when any sample reached its clip level
const int ZEBRA_PERIOD = 8; // Pixels; rtg_scopes.gd uses the same.

vec3 to_srgb(vec3 linear) {
	vec3 low = linear * 12.92;
	vec3 high = 1.055 * pow(linear, vec3(1.0 / 2.4)) - 0.055;
	return mix(high, low, lessThan(linear, vec3(0.0031308)));
}

uint level(float value) {
	return uint(clamp(value * 255.0 + 0.5, 0.0, 255.0));
}

void main() {
	ivec2 id = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(id, params.grid))) {
		return;
	}
	vec2 pixel = vec2(params.origin) + (vec2(id) + 0.5) * vec2(params.size) / vec2(params.grid);
	if ((params.flags & 16) != 0) {
		// Zebra stripes cover every pixel with (x + y) % ZEBRA_PERIOD in the
		// first half (rtg_scopes.gd): sample the pixel between them instead.
		ivec2 p = ivec2(pixel);
		if ((p.x + p.y) % ZEBRA_PERIOD < ZEBRA_PERIOD / 2) {
			pixel.x += float(ZEBRA_PERIOD / 2);
			if (pixel.x >= float(params.origin.x + params.size.x)) {
				pixel.x -= float(ZEBRA_PERIOD);
			}
		}
	}
	for (int i = 0; i < 4; i++) {
		vec4 r = params.excluded[i];
		if (r.z > 0.0 && pixel.x >= r.x && pixel.y >= r.y && pixel.x < r.x + r.z && pixel.y < r.y + r.w) {
			return;
		}
	}
	vec3 rgb = texelFetch(source_image, ivec2(pixel), 0).rgb;
	if (params.linear_source == 1) {
		rgb = to_srgb(max(rgb, vec3(0.0)));
	}
	rgb = clamp(rgb, 0.0, 1.0);
	// Rec. 709 luma of the encoded values, as video scopes measure it.
	float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));

	if ((params.flags & 1) != 0) {
		uint column = uint(id.x * 256 / params.grid.x);
		atomicAdd(counts[WAVEFORM + column * 256u + level(luma)], 1u);
	}
	if ((params.flags & 2) != 0) {
		uint column = uint(id.x * 128 / params.grid.x);
		for (uint c = 0u; c < 3u; c++) {
			atomicAdd(counts[PARADE + (c * 128u + column) * 256u + level(rgb[c])], 1u);
		}
	}
	if ((params.flags & 4) != 0) {
		// Cb to the right, Cr up; +-0.5 reaches the edge.
		float cb = (rgb.b - luma) / 1.8556;
		float cr = (rgb.r - luma) / 1.5748;
		uint u = uint(clamp((cb + 0.5) * 256.0, 0.0, 255.0));
		uint v = uint(clamp((0.5 - cr) * 256.0, 0.0, 255.0));
		atomicAdd(counts[VECTOR + v * 256u + u], 1u);
	}
	if ((params.flags & 8) != 0) {
		atomicAdd(counts[HISTOGRAM + level(luma)], 1u);
	}
	if (level(luma) >= uint(params.clip_levels.x)) {
		atomicOr(counts[CLIPPED], 1u);
	}
	for (uint c = 0u; c < 3u; c++) {
		if (level(rgb[c]) >= uint(params.clip_levels[c + 1])) {
			atomicOr(counts[CLIPPED + 1u + c], 1u);
		}
	}
}
