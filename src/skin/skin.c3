module yun::skin;

import raylib6::rl;
import std::math;
import yun::settings;

enum SurfaceId : int
{
	APP,
	CARD,
	CARD_TITLE,
	CARD_EDITOR,
	CLOSED_CARD,
	FOLDER,
	FOLDER_TITLE,
	TOPBAR,
	PANEL,
	PANEL_HEADER,
	MINIMAP,
	FOCUS_BACKDROP,
	MENU,
	CONSOLE,
	COUNT,
}

enum SurfaceFit : int
{
	COVER,
	CONTAIN,
	STRETCH,
	TILE,
}

enum SurfaceField : int
{
	IMAGE,
	FIT,
	OPACITY,
	TINT,
	SCRIM,
	SPEED,
	FPS,
	COUNT,
}

enum CardStyle : int
{
	FLAT,
	PAPER,
	BLUEPRINT,
	TERMINAL,
}

enum FolderStyle : int
{
	CLASSIC,
	EXPLORER,
	TRAY,
	BOX,
}

enum StyleProfile : int
{
	MINIMAL,
	PAPER,
	BLUEPRINT,
	TERMINAL,
}

enum ImageScope : int
{
	SELECTED,
	ALL,
}

const int MAX_GIF_FRAMES          = 120;
const int MAX_GIF_DIM             = 1024;
const float SURFACE_OPACITY_MIN   = 0.0f;
const float SURFACE_OPACITY_MAX   = 1.0f;
const float SURFACE_FPS_MIN       = 1.0f;
const float SURFACE_FPS_MAX       = 120.0f;
const float SURFACE_IMAGE_OPACITY = 0.25f;
const float SURFACE_IMAGE_FPS     = 24.0f;
const float DEFAULT_CLOSED_HEIGHT = 96.0f;
const float MIN_CLOSED_HEIGHT     = 40.0f;
const float MAX_CLOSED_HEIGHT     = 240.0f;

const String[] SURFACE_NAMES = {
	"app",
	"card",
	"card_title",
	"card_editor",
	"closed_card",
	"folder",
	"folder_title",
	"topbar",
	"panel",
	"panel_header",
	"minimap",
	"focus_backdrop",
	"menu",
	"console",
};

const String[] PRESET_NAMES       = { "classic", "paper", "blueprint", "terminal" };
const String[] FIT_NAMES          = { "cover", "contain", "stretch", "tile" };
const String[] CARD_STYLE_NAMES   = { "flat", "paper", "blueprint", "terminal" };
const String[] FOLDER_STYLE_NAMES = { "classic", "explorer", "tray", "box" };

struct SurfaceConfig
{
	String image;
	String path;
	SurfaceFit fit;
	float opacity;
	RLColor tint;
	RLColor scrim;
	float speed;
	float fps;
}

struct SurfaceOverride
{
	bool image_set;
	String image;
	bool fit_set;
	SurfaceFit fit;
	bool opacity_set;
	float opacity;
	bool tint_set;
	RLColor tint;
	bool scrim_set;
	RLColor scrim;
	bool speed_set;
	float speed;
	bool fps_set;
	float fps;
}

struct SkinLayer
{
	String base;
	bool preset_set;
	String preset;
	bool card_style_set;
	CardStyle card_style;
	bool folder_style_set;
	FolderStyle folder_style;
	bool closed_height_set;
	float closed_height;
	bool language_colors_set;
	bool language_colors;
	bool image_scope_set;
	ImageScope image_scope;
	SurfaceOverride[SurfaceId.COUNT] surfaces;
}

struct Skin
{
	SurfaceConfig[SurfaceId.COUNT] surfaces;
	CardStyle card_style;
	FolderStyle folder_style;
	float closed_height;
	bool language_colors;
	ImageScope image_scope;
	String preset;
}

Allocator g_allocator;
Skin g_skin;
SkinLayer[2] g_layers;
RLShader g_clip;
bool g_clip_valid;
bool g_state_ready;
bool g_graphics_ready;
int g_clip_rect;
int g_clip_radius;
int g_clip_top_only;
RLShader g_inner_shadow;
bool g_inner_shadow_valid;
int g_inner_shadow_rect;
int g_inner_shadow_radius;
int g_inner_shadow_top_only;
int g_inner_shadow_color;
int g_inner_shadow_fade;

fn float clamp_surface_opacity(float opacity)
{
	if (math::is_nan(opacity)) return SURFACE_IMAGE_OPACITY;
	if (opacity < SURFACE_OPACITY_MIN) return SURFACE_OPACITY_MIN;
	if (opacity > SURFACE_OPACITY_MAX) return SURFACE_OPACITY_MAX;
	return opacity;
}

fn float clamp_surface_fps(float fps)
{
	if (math::is_nan(fps)) return SURFACE_IMAGE_FPS;
	if (fps < SURFACE_FPS_MIN) return SURFACE_FPS_MIN;
	if (fps > SURFACE_FPS_MAX) return SURFACE_FPS_MAX;
	return fps;
}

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

fn int layer_index(settings::SettingLayer layer)
{
	if (layer == settings::SettingLayer.GLOBAL) return 0;
	if (layer == settings::SettingLayer.PROJECT) return 1;
	return -1;
}

fn SkinLayer* layer_for(settings::SettingLayer layer)
{
	if (!g_state_ready) return null;
	int index = layer_index(layer);
	if (index < 0) return null;
	return &g_layers[index];
}

fn SurfaceConfig default_surface()
{
	return {
		.image = "",
		.path = "",
		.fit = SurfaceFit.COVER,
		.opacity = SURFACE_IMAGE_OPACITY, // Identity tint and transparent scrim are color-neutral image defaults.
		.tint = { 255, 255, 255, 255 },
		.scrim = { 0, 0, 0, 0 },
		.speed = 1.0f,
		.fps = SURFACE_IMAGE_FPS,
	};
}

fn Skin default_skin()
{
	Skin skin;
	for (int i = 0; i < (int)SurfaceId.COUNT; i++) skin.surfaces[i] = default_surface();
	skin.card_style = CardStyle.FLAT;
	skin.folder_style = FolderStyle.CLASSIC;
	skin.closed_height = DEFAULT_CLOSED_HEIGHT;
	skin.language_colors = true;
	skin.image_scope = ImageScope.SELECTED;
	skin.preset = "classic".copy(g_allocator);
	return skin;
}

fn String preset_name_for(String name)
{
	if (name.compare_to("paper") == 0) return "paper";
	if (name.compare_to("blueprint") == 0) return "blueprint";
	if (name.compare_to("terminal") == 0) return "terminal";
	return "classic";
}

fn void apply_preset_to(Skin* skin, String name)
{
	String chosen = preset_name_for(name);
	if (skin.preset.len) skin.preset.free(g_allocator);
	skin.preset = chosen.copy(g_allocator);
	skin.card_style = CardStyle.FLAT;
	skin.folder_style = FolderStyle.CLASSIC;
	skin.closed_height = DEFAULT_CLOSED_HEIGHT;
	if (chosen.compare_to("paper") == 0)
	{
		skin.card_style = CardStyle.PAPER;
		skin.folder_style = FolderStyle.EXPLORER;
		skin.closed_height = 112.0f;
	}
	else if (chosen.compare_to("blueprint") == 0)
	{
		skin.card_style = CardStyle.BLUEPRINT;
		skin.folder_style = FolderStyle.BOX;
	}
	else if (chosen.compare_to("terminal") == 0)
	{
		skin.card_style = CardStyle.TERMINAL;
		skin.folder_style = FolderStyle.BOX;
	}
}

fn void apply_layer_to_skin(Skin* skin, SkinLayer* layer)
{
	if (layer.preset_set) apply_preset_to(skin, layer.preset);
	if (layer.card_style_set) skin.card_style = layer.card_style;
	if (layer.folder_style_set) skin.folder_style = layer.folder_style;
	if (layer.closed_height_set) skin.closed_height = math::clamp(
		layer.closed_height,
		MIN_CLOSED_HEIGHT,
		MAX_CLOSED_HEIGHT
	);
	if (layer.language_colors_set) skin.language_colors = layer.language_colors;
	if (layer.image_scope_set) skin.image_scope = layer.image_scope;
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		SurfaceOverride over = layer.surfaces[i];
		SurfaceConfig* cfg   = &skin.surfaces[i];
		if (over.image_set) set_image(cfg, over.image, layer.base);
		if (over.fit_set) cfg.fit = over.fit;
		if (over.opacity_set) cfg.opacity = clamp_surface_opacity(over.opacity);
		if (over.tint_set) cfg.tint = over.tint;
		if (over.scrim_set) cfg.scrim = over.scrim;
		if (over.speed_set) cfg.speed = math::max(0.0f, over.speed);
		if (over.fps_set) cfg.fps = clamp_surface_fps(over.fps);
	}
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

fn void set_preset(String name, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	String chosen = preset_name_for(name);
	if (target.preset.len) target.preset.free(g_allocator);
	target.preset = chosen.copy(g_allocator);
	target.preset_set = true;
	rebuild();
}

fn void clear_preset(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	if (target.preset.len) target.preset.free(g_allocator);
	target.preset = "";
	target.preset_set = false;
	rebuild();
}

fn void set_card_style(CardStyle style, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.card_style = style;
	target.card_style_set = true;
	rebuild();
}

fn void clear_card_style(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.card_style_set = false;
	rebuild();
}

fn void set_folder_style(FolderStyle style, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.folder_style = style;
	target.folder_style_set = true;
	rebuild();
}

fn void clear_folder_style(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.folder_style_set = false;
	rebuild();
}

fn void set_closed_height(float height, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.closed_height = math::clamp(height, MIN_CLOSED_HEIGHT, MAX_CLOSED_HEIGHT);
	target.closed_height_set = true;
	rebuild();
}

fn void clear_closed_height(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.closed_height_set = false;
	rebuild();
}

fn void set_language_colors(bool enabled, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.language_colors = enabled;
	target.language_colors_set = true;
	rebuild();
}

fn void clear_language_colors(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.language_colors_set = false;
	rebuild();
}

fn void set_image_scope(ImageScope scope, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.image_scope = scope;
	target.image_scope_set = true;
	rebuild();
}

fn void clear_image_scope(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.image_scope_set = false;
	rebuild();
}

fn void set_surface_image(SurfaceId id, String image, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	SurfaceOverride* over = &target.surfaces[(int)id];
	if (over.image.len) over.image.free(g_allocator);
	over.image = "";
	over.image_set = false;
	if (image.len > 0)
	{
		over.image = image.copy(g_allocator);
		over.image_set = true;
	}
	retry_failed_assets();
	forget_failed_assets();
	rebuild();
}

fn void set_surface_fit(SurfaceId id, SurfaceFit fit, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].fit = fit;
	target.surfaces[(int)id].fit_set = true;
	rebuild();
}

fn void set_surface_opacity(SurfaceId id, float opacity, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].opacity = clamp_surface_opacity(opacity);
	target.surfaces[(int)id].opacity_set = true;
	rebuild();
}

fn void set_surface_tint(SurfaceId id, RLColor tint, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].tint = tint;
	target.surfaces[(int)id].tint_set = true;
	rebuild();
}

fn void set_surface_scrim(SurfaceId id, RLColor scrim, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].scrim = scrim;
	target.surfaces[(int)id].scrim_set = true;
	rebuild();
}

fn void set_surface_speed(SurfaceId id, float speed, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].speed = math::max(0.0f, speed);
	target.surfaces[(int)id].speed_set = true;
	rebuild();
}

fn void set_surface_fps(SurfaceId id, float fps, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	target.surfaces[(int)id].fps = clamp_surface_fps(fps);
	target.surfaces[(int)id].fps_set = true;
	rebuild();
}

fn void clear_surface_field(SurfaceId id, SurfaceField field, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	SurfaceOverride* over = &target.surfaces[(int)id];
	switch (field)
	{
		case SurfaceField.IMAGE:
			if (over.image.len) over.image.free(g_allocator);
			over.image = "";
			over.image_set = false;
		case SurfaceField.FIT:
			over.fit_set = false;
		case SurfaceField.TINT:
			over.tint_set = false;
		case SurfaceField.SCRIM:
			over.scrim_set = false;
		case SurfaceField.SPEED:
			over.speed_set = false;
		case SurfaceField.OPACITY:
			over.opacity_set = false;
		case SurfaceField.FPS:
			over.fps_set = false;
		case SurfaceField.COUNT:
			break;
	}
	rebuild();
}

fn void clear_surface(SurfaceId id, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	SurfaceOverride* over = &target.surfaces[(int)id];
	if (over.image.len) over.image.free(g_allocator);
	*over = { };
	rebuild();
}

fn void clear_layer(settings::SettingLayer layer)
{
	if (layer == settings::SettingLayer.DEFAULT)
	{
		for (int i = 0; i < 2; i++) free_layer(&g_layers[i]);
	}
	else
	{
		SkinLayer* target = layer_for(layer);
		if (target == null) return;
		free_layer(target);
	}
	rebuild();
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