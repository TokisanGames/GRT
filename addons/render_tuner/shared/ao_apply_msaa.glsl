#[vertex]
#version 450

void main() {
	vec2 uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
	gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0);
}

#[fragment]
#version 450

// Outputs the occlusion, which blending multiplies into the multisampled
// color. The sky (reverse-Z depth 0.0) is left alone.

layout(set = 0, binding = 0) uniform sampler2D ao_texture;
layout(set = 0, binding = 1) uniform sampler2D depth_buffer;

layout(location = 0) out vec4 color;

void main() {
	ivec2 pixel = ivec2(gl_FragCoord.xy);
	float ao = texelFetch(depth_buffer, pixel, 0).r <= 0.0 ? 1.0 : texelFetch(ao_texture, pixel, 0).r;
	color = vec4(vec3(ao), 1.0);
}
