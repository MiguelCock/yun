module yun::skin;

import raylib6::rl;
import std::math;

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