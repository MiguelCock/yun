module yun::skin;

import raylib6::rl;

fn void init(Allocator allocator)
{
	g_allocator = allocator;
	g_assets.init(allocator);
	g_asset_texture_bytes = 0;
	g_asset_tick = 0;
	g_state_ready = true;
	g_graphics_ready = false;
	for (int i = 0; i < 2; i++) g_layers[i] = { };
	g_skin = { };
	rebuild();
	ZString vs = "#version 330\n"
		"in vec3 vertexPosition;\n"
		"in vec2 vertexTexCoord;\n"
		"in vec4 vertexColor;\n"
		"uniform mat4 mvp;\n"
		"out vec2 fragTexCoord;\n"
		"out vec4 fragColor;\n"
		"out vec2 fragPos;\n"
		"void main() {\n"
		"  fragTexCoord = vertexTexCoord;\n"
		"  fragColor = vertexColor;\n"
		"  fragPos = vertexPosition.xy;\n"
		"  gl_Position = mvp * vec4(vertexPosition, 1.0);\n"
		"}\n";
	ZString fs = "#version 330\n"
		"in vec2 fragTexCoord;\n"
		"in vec4 fragColor;\n"
		"in vec2 fragPos;\n"
		"uniform sampler2D texture0;\n"
		"uniform vec4 colDiffuse;\n"
		"uniform vec4 u_rect;\n"
		"uniform float u_radius;\n"
		"uniform float u_top_only;\n"
		"out vec4 finalColor;\n"
		"void main() {\n"
		"  vec2 halfSize = u_rect.zw * 0.5;\n"
		"  vec2 p = fragPos - u_rect.xy - halfSize;\n"
		"  if (abs(p.x) > halfSize.x || abs(p.y) > halfSize.y) discard;\n"
		"  if (u_radius > 0.0) {\n"
		"    if (u_top_only > 0.5) {\n"
		"      float r = min(u_radius, min(halfSize.x, halfSize.y * 2.0));\n"
		"      vec2 corner = vec2(halfSize.x - r, -(halfSize.y - r));\n"
		"      float edge_y = u_top_only < 1.5 ? p.y : -p.y;\n"
		"      vec2 tp = vec2(abs(p.x), edge_y);\n"
		"      if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;\n"
		"    } else {\n"
		"      vec2 q = abs(p) - (halfSize - vec2(u_radius));\n"
		"      float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - u_radius;\n"
		"      if (d > 0.0) discard;\n"
		"    }\n"
		"  }\n"
		"  finalColor = texture(texture0, fragTexCoord) * fragColor * colDiffuse;\n"
		"}\n";
	g_clip = rl::load_shader_from_memory(vs, fs);
	g_clip_valid = g_clip.is_valid();
	if (g_clip_valid)
	{
		g_clip_rect = g_clip.get_location("u_rect");
		g_clip_radius = g_clip.get_location("u_radius");
		g_clip_top_only = g_clip.get_location("u_top_only");
	}
	ZString inner_fs = "#version 330\n"
		"in vec2 fragTexCoord;\n"
		"in vec4 fragColor;\n"
		"in vec2 fragPos;\n"
		"uniform sampler2D texture0;\n"
		"uniform vec4 colDiffuse;\n"
		"uniform vec4 u_rect;\n"
		"uniform float u_radius;\n"
		"uniform float u_top_only;\n"
		"uniform vec4 u_color;\n"
		"uniform float u_fade;\n"
		"out vec4 finalColor;\n"
		"void main() {\n"
		"  vec2 halfSize = u_rect.zw * 0.5;\n"
		"  vec2 p = fragPos - u_rect.xy - halfSize;\n"
		"  if (abs(p.x) > halfSize.x || abs(p.y) > halfSize.y) discard;\n"
		"  if (u_radius > 0.0) {\n"
		"    if (u_top_only > 0.5) {\n"
		"      float r = min(u_radius, min(halfSize.x, halfSize.y * 2.0));\n"
		"      vec2 corner = vec2(halfSize.x - r, -(halfSize.y - r));\n"
		"      float edge_y = u_top_only < 1.5 ? p.y : -p.y;\n"
		"      vec2 tp = vec2(abs(p.x), edge_y);\n"
		"      if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;\n"
		"    } else {\n"
		"      vec2 q = abs(p) - (halfSize - vec2(u_radius));\n"
		"      float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - u_radius;\n"
		"      if (d > 0.0) discard;\n"
		"    }\n"
		"  }\n"
		"  float fade = clamp(u_fade, 0.0001, min(halfSize.x, halfSize.y));\n"
		"  float edge = min(halfSize.x - p.x, halfSize.y - p.y);\n"
		"  float t = clamp(edge / fade, 0.0, 1.0);\n"
		"  float falloff = (1.0 - t) * (1.0 - t);\n"
		"  float alpha = u_color.a * falloff;\n"
		"  if (alpha <= 0.0) discard;\n"
		"  finalColor = vec4(u_color.rgb, alpha);\n"
		"}\n";
	g_inner_shadow = rl::load_shader_from_memory(vs, inner_fs);
	g_inner_shadow_valid = g_inner_shadow.is_valid();
	if (g_inner_shadow_valid)
	{
		g_inner_shadow_rect = g_inner_shadow.get_location("u_rect");
		g_inner_shadow_radius = g_inner_shadow.get_location("u_radius");
		g_inner_shadow_top_only = g_inner_shadow.get_location("u_top_only");
		g_inner_shadow_color = g_inner_shadow.get_location("u_color");
		g_inner_shadow_fade = g_inner_shadow.get_location("u_fade");
	}
	g_graphics_ready = true;
}

fn void init_headless(Allocator allocator)
{
	g_allocator = allocator;
	g_assets.init(allocator);
	g_asset_texture_bytes = 0;
	g_asset_tick = 0;
	g_state_ready = true;
	g_graphics_ready = false;
	for (int i = 0; i < 2; i++) g_layers[i] = { };
	g_skin = { };
	rebuild();
}

fn bool is_ready()
{
	return g_state_ready;
}

fn void free_surface(SurfaceConfig* cfg)
{
	if (cfg.image.len) cfg.image.free(g_allocator);
	if (cfg.path.len) cfg.path.free(g_allocator);
	cfg.image = "";
	cfg.path = "";
}

fn void free_skin(Skin* skin)
{
	for (int i = 0; i < (int)SurfaceId.COUNT; i++) free_surface(&skin.surfaces[i]);
	if (skin.preset.len) skin.preset.free(g_allocator);
	skin.preset = "";
}

fn void free_layer(SkinLayer* layer)
{
	if (layer.base.len) layer.base.free(g_allocator);
	if (layer.preset.len) layer.preset.free(g_allocator);
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		if (layer.surfaces[i].image.len) layer.surfaces[i].image.free(g_allocator);
	}
	*layer = { };
}

fn void rebuild()
{
	if (!g_state_ready) return;
	Skin next = default_skin();
	apply_layer_to_skin(&next, &g_layers[0]);
	apply_layer_to_skin(&next, &g_layers[1]);
	free_skin(&g_skin);
	g_skin = next;
	sync_assets();
}

fn void reset()
{
	if (!g_state_ready) return;
	for (int i = 0; i < 2; i++) free_layer(&g_layers[i]);
	rebuild();
	forget_failed_assets();
}

fn void shutdown()
{
	if (!g_state_ready) return;
	clear_assets();
	g_assets.free();
	free_skin(&g_skin);
	for (int i = 0; i < 2; i++) free_layer(&g_layers[i]);
	if (g_clip_valid) rl::unload_shader(g_clip);
	g_clip_valid = false;
	if (g_inner_shadow_valid) rl::unload_shader(g_inner_shadow);
	g_inner_shadow_valid = false;
	g_graphics_ready = false;
	g_state_ready = false;
	g_asset_texture_bytes = 0;
	g_asset_tick = 0;
	for (int i = 0; i < 2; i++) g_layers[i] = { };
	g_skin = { };
}

fn ImageScope image_scope()
{
	return g_skin.image_scope;
}

fn bool show_image(bool selected)
{
	return g_skin.image_scope == ImageScope.ALL || selected;
}

fn bool has_image(SurfaceId id)
{
	return g_skin.surfaces[(int)id].path.len > 0;
}

fn bool surface_ready(SurfaceId id)
{
	String path = g_skin.surfaces[(int)id].path;
	if (path.len == 0) return false;
	return asset_ready(find_asset(path));
}

fn SurfaceId focus_backdrop_surface()
{
	return surface_ready(SurfaceId.FOCUS_BACKDROP) ? SurfaceId.FOCUS_BACKDROP : SurfaceId.APP;
}

fn SurfaceConfig surface(SurfaceId id)
{
	return g_skin.surfaces[(int)id];
}

fn CardStyle card_style()
{
	return g_skin.card_style;
}

fn FolderStyle folder_style()
{
	return g_skin.folder_style;
}

fn float closed_height()
{
	return g_skin.closed_height > 0.0f ? g_skin.closed_height : 96.0f;
}

fn bool language_colors()
{
	return g_skin.language_colors;
}