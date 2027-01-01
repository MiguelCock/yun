#version 450

layout(binding = 0) uniform sampler2D u_texture;

layout(push_constant) uniform MaterialParams
{
	vec4 u_rect;
	vec4 u_color;
	vec4 u_params;
	vec4 u_extra;
} material;

layout(location = 0) in vec2 in_uv;
layout(location = 1) in vec4 in_color;

layout(location = 0) out vec4 out_color;

void main()
{
	if (material.u_rect.z <= 0.0 || material.u_rect.w <= 0.0) discard;
	vec2 half_size = material.u_rect.zw * 0.5;
	vec2 p = gl_FragCoord.xy - material.u_rect.xy - half_size;
	if (abs(p.x) > half_size.x || abs(p.y) > half_size.y) discard;
	float radius = material.u_params.x;
	float clip_mode = material.u_params.y;
	if (radius > 0.0)
	{
		if (clip_mode > 0.5)
		{
			float r = min(radius, min(half_size.x, half_size.y * 2.0));
			vec2 corner = vec2(half_size.x - r, -(half_size.y - r));
			float edge_y = clip_mode < 1.5 ? p.y : -p.y;
			vec2 tp = vec2(abs(p.x), edge_y);
			if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;
		}
		else
		{
			vec2 q = abs(p) - (half_size - vec2(radius));
			float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
			if (d > 0.0) discard;
		}
	}
	out_color = texture(u_texture, in_uv) * in_color * material.u_color;
}
