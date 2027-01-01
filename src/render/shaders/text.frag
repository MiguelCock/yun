#version 450

layout(binding = 0) uniform sampler2D u_texture;

layout(location = 0) in vec2 in_uv;
layout(location = 1) in vec4 in_color;

layout(location = 0) out vec4 out_color;

void main()
{
	float coverage = texture(u_texture, in_uv).a;
	out_color = vec4(in_color.rgb, in_color.a * coverage);
}
