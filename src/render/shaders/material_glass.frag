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
	float radius = max(material.u_params.x, 0.0);
	float clip_mode = material.u_params.y;
	float blur = clamp(material.u_params.z, 0.0, 16.0);
	float refraction = clamp(material.u_params.w, 0.0, 8.0);
	float edge_highlight = clamp(material.u_extra.x, 0.0, 1.0);
	float dist = 0.0;
	if (radius > 0.0)
	{
		if (clip_mode > 0.5)
		{
			float r = min(radius, min(half_size.x, half_size.y * 2.0));
			vec2 corner = vec2(half_size.x - r, -(half_size.y - r));
			float edge_y = clip_mode < 1.5 ? p.y : -p.y;
			vec2 tp = vec2(abs(p.x), edge_y);
			if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;
			vec2 q = abs(p) - (half_size - vec2(min(radius, min(half_size.x, half_size.y))));
			dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - min(radius, min(half_size.x, half_size.y));
		}
		else
		{
			vec2 q = abs(p) - (half_size - vec2(radius));
			dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
			if (dist > 0.0) discard;
		}
	}
	else
	{
		vec2 q = abs(p) - half_size;
		dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
		if (dist > 0.0) discard;
	}

	vec2 size = max(material.u_rect.zw, vec2(1.0));
	float rim_width = max(1.0, min(half_size.x, half_size.y) * 0.18);
	float rim = clamp(1.0 + dist / rim_width, 0.0, 1.0);
	rim = rim * rim * (3.0 - 2.0 * rim);

	vec2 normalized_p = p / max(half_size, vec2(1.0));
	vec2 direction = normalized_p;
	if (dot(direction, direction) > 1.0) direction = normalize(direction);
	vec2 uv = in_uv;
	if (refraction > 0.0)
	{
		vec2 n = normalize(direction + vec2(0.0001, 0.0001));
		uv += n * (refraction * rim) / size;
	}

	vec3 blurred;
	if (blur > 0.0)
	{
		vec2 blur_step = min(vec2(blur) / size, vec2(0.25));
		vec2 axis = blur_step;
		blurred = texture(u_texture, uv).rgb * 0.36;
		blurred += texture(u_texture, uv + vec2(axis.x, 0.0)).rgb * 0.16;
		blurred += texture(u_texture, uv - vec2(axis.x, 0.0)).rgb * 0.16;
		blurred += texture(u_texture, uv + vec2(0.0, axis.y)).rgb * 0.16;
		blurred += texture(u_texture, uv - vec2(0.0, axis.y)).rgb * 0.16;
	}
	else
	{
		blurred = texture(u_texture, uv).rgb;
	}

	vec3 tint = material.u_color.rgb;
	float strength = clamp(material.u_color.a, 0.0, 1.0);
	vec3 color = mix(blurred, tint, strength);
	vec3 edge_color = material.u_extra.yzw;
	vec3 highlight = mix(tint, vec3(1.0), 0.55);
	if (edge_color.r + edge_color.g + edge_color.b > 0.001)
	{
		highlight = edge_color;
	}
	color = mix(color, highlight, rim * edge_highlight * 0.6);
	out_color = vec4(color * in_color.rgb, in_color.a);
}
