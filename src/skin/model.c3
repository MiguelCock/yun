module yun::skin;

import raylib6::rl;
import std::core::ascii;
import std::io::path;
import std::os::env;
import yun::language;
import yun::settings;
import yun::theme;

fn String surface_name(SurfaceId id)
{
	int index = (int)id;
	if (index < 0 || index >= (int)SURFACE_NAMES.len) return "";
	return SURFACE_NAMES[index];
}

fn int surface_from_name(String name)
{
	for (usz i = 0; i < SURFACE_NAMES.len; i++)
	{
		if (SURFACE_NAMES[i].compare_to(name) == 0) return (int)i;
	}
	return -1;
}

fn String fit_name(SurfaceFit fit)
{
	switch (fit)
	{
		case SurfaceFit.COVER:
			return "cover";
		case SurfaceFit.CONTAIN:
			return "contain";
		case SurfaceFit.STRETCH:
			return "stretch";
		case SurfaceFit.TILE:
			return "tile";
	}
}

fn SurfaceFit fit_for_name(String value)
{
	if (value.compare_to("contain") == 0) return SurfaceFit.CONTAIN;
	if (value.compare_to("stretch") == 0) return SurfaceFit.STRETCH;
	if (value.compare_to("tile") == 0) return SurfaceFit.TILE;
	return SurfaceFit.COVER;
}

fn String card_style_name(CardStyle style)
{
	switch (style)
	{
		case CardStyle.FLAT:
			return "flat";
		case CardStyle.PAPER:
			return "paper";
		case CardStyle.BLUEPRINT:
			return "blueprint";
		case CardStyle.TERMINAL:
			return "terminal";
	}
}

fn CardStyle card_style_for_name(String value)
{
	if (value.compare_to("paper") == 0) return CardStyle.PAPER;
	if (value.compare_to("blueprint") == 0) return CardStyle.BLUEPRINT;
	if (value.compare_to("terminal") == 0) return CardStyle.TERMINAL;
	return CardStyle.FLAT;
}

fn String folder_style_name(FolderStyle style)
{
	switch (style)
	{
		case FolderStyle.CLASSIC:
			return "classic";
		case FolderStyle.EXPLORER:
			return "explorer";
		case FolderStyle.TRAY:
			return "tray";
		case FolderStyle.BOX:
			return "box";
	}
}

fn FolderStyle folder_style_for_name(String value)
{
	if (value.compare_to("explorer") == 0) return FolderStyle.EXPLORER;
	if (value.compare_to("tray") == 0) return FolderStyle.TRAY;
	if (value.compare_to("box") == 0) return FolderStyle.BOX;
	return FolderStyle.CLASSIC;
}

fn StyleProfile style_profile_for_name(String value)
{
	if (value.compare_to("paper") == 0) return StyleProfile.PAPER;
	if (value.compare_to("blueprint") == 0) return StyleProfile.BLUEPRINT;
	if (value.compare_to("terminal") == 0) return StyleProfile.TERMINAL;
	return StyleProfile.MINIMAL;
}

fn StyleProfile style_profile()
{
	return style_profile_for_name(preset());
}

const String[] IMAGE_SCOPE_NAMES = {
	"selected",
	"all",
};

fn String image_scope_name(ImageScope scope)
{
	return IMAGE_SCOPE_NAMES[(int)scope];
}

fn ImageScope image_scope_for_name(String value)
{
	if (value.compare_to("all") == 0) return ImageScope.ALL;
	return ImageScope.SELECTED;
}

fn char hex_value(char c)
{
	if (!ascii::is_xdigit(c)) return 0;
	return c.from_hex();
}

fn bool color_valid(String value)
{
	if (value.len != 7 && value.len != 9) return false;
	if (value[0] != '#') return false;
	for (usz i = 1; i < value.len; i++)
	{
		if (!ascii::is_xdigit(value[i])) return false;
	}
	return true;
}

fn RLColor parse_color(String value, RLColor fallback)
{
	if (!color_valid(value)) return fallback;
	char r = (char)((hex_value(value[1]) << 4) | hex_value(value[2]));
	char g = (char)((hex_value(value[3]) << 4) | hex_value(value[4]));
	char b = (char)((hex_value(value[5]) << 4) | hex_value(value[6]));
	char a = 255;
	if (value.len == 9) a = (char)((hex_value(value[7]) << 4) | hex_value(value[8]));
	return { r, g, b, a };
}

fn void append_color(DString* out, RLColor color)
{
	out.append_char('#');
	(void)out.appendf("%02x%02x%02x", (int)color[0] & 0xFF, (int)color[1] & 0xFF, (int)color[2] & 0xFF);
	if (color[3] != (char)255) (void)out.appendf("%02x", (int)color[3] & 0xFF);
}

fn String format_color(Allocator allocator, RLColor color)
{
	if (color[3] == (char)255)
	{
		return string::format(
			allocator,
			"#%02x%02x%02x",
			(int)color[0] & 0xFF,
			(int)color[1] & 0xFF,
			(int)color[2] & 0xFF
		);
	}
	return string::format(
		allocator,
		"#%02x%02x%02x%02x",
		(int)color[0] & 0xFF,
		(int)color[1] & 0xFF,
		(int)color[2] & 0xFF,
		(int)color[3] & 0xFF
	);
}

fn bool image_path_absolute(String image, bool windows_style)
{
	if (image.len == 0) return false;
	if (!windows_style) return image[0] == '/';
	if (image[0] == '/' || image[0] == '\\') return true;
	return image.len >= 3 && ascii::is_alpha(image[0]) && image[1] == ':' && (image[2] == '/' || image[2] == '\\');
}

fn bool image_path_windows_style()
{
	$if env::WIN32:
		return true;
	$else
		return false;
	$endif
}

fn String resolve_image_path(Allocator allocator, String image, String base, bool windows_style)
{
	if (image.len == 0) return "";
	if (image_path_absolute(image, windows_style)) return image.copy(allocator);
	@pool()
	{
		Path? resolved = ((Path)base).append(tmem, image);
		if (catch err = resolved) return image.copy(allocator);
		return ((String)resolved).copy(allocator);
	};
}

fn void set_image(SurfaceConfig* cfg, String image, String base)
{
	if (cfg.image.len) cfg.image.free(g_allocator);
	if (cfg.path.len) cfg.path.free(g_allocator);
	cfg.image = "";
	cfg.path = "";
	if (image.len == 0) return;
	cfg.image = image.copy(g_allocator);
	cfg.path = resolve_image_path(g_allocator, image, base, image_path_windows_style());
}

fn String surface_layer_path(Allocator allocator, SurfaceId id, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return "";
	SurfaceOverride* over = &target.surfaces[(int)id];
	if (!over.image_set || over.image.len == 0) return "";
	return resolve_image_path(allocator, over.image, target.base, image_path_windows_style());
}

fn void set_layer_base(SkinLayer* layer, String base)
{
	if (layer.base.len) layer.base.free(g_allocator);
	layer.base = base.len > 0 ? base.copy(g_allocator) : "";
}

fn String layer_base(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	return target != null ? target.base : "";
}

fn void set_base(String base, settings::SettingLayer layer)
{
	if (!g_state_ready) return;
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	set_layer_base(target, base);
	rebuild();
}

fn String preset()
{
	return g_skin.preset.len > 0 ? g_skin.preset : "classic";
}

fn String source_label(settings::SettingLayer layer)
{
	switch (layer)
	{
		case settings::SettingLayer.DEFAULT:
			return "default";
		case settings::SettingLayer.GLOBAL:
			return "global";
		case settings::SettingLayer.PROJECT:
			return "project";
	}
}

fn bool surface_field_set(SkinLayer* layer, SurfaceId id, SurfaceField field)
{
	SurfaceOverride* over = &layer.surfaces[(int)id];
	switch (field)
	{
		case SurfaceField.IMAGE:
			return over.image_set;
		case SurfaceField.FIT:
			return over.fit_set;
		case SurfaceField.OPACITY:
			return over.opacity_set;
		case SurfaceField.TINT:
			return over.tint_set;
		case SurfaceField.SCRIM:
			return over.scrim_set;
		case SurfaceField.SPEED:
			return over.speed_set;
		case SurfaceField.FPS:
			return over.fps_set;
		case SurfaceField.COUNT:
			return false;
	}
}

fn settings::SettingLayer surface_source(SurfaceId id, SurfaceField field)
{
	if (surface_field_set(&g_layers[1], id, field)) return settings::SettingLayer.PROJECT;
	if (surface_field_set(&g_layers[0], id, field)) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn bool surface_override_any(SurfaceOverride* over)
{
	return over.image_set || over.fit_set || over.opacity_set || over.tint_set || over.scrim_set || over.speed_set
		|| over.fps_set;
}

fn settings::SettingLayer surface_source_any(SurfaceId id)
{
	if (surface_override_any(&g_layers[1].surfaces[(int)id])) return settings::SettingLayer.PROJECT;
	if (surface_override_any(&g_layers[0].surfaces[(int)id])) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer preset_source()
{
	if (g_layers[1].preset_set) return settings::SettingLayer.PROJECT;
	if (g_layers[0].preset_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer card_style_source()
{
	if (g_layers[1].card_style_set) return settings::SettingLayer.PROJECT;
	settings::SettingLayer preset = preset_source();
	if (preset != settings::SettingLayer.DEFAULT) return preset;
	if (g_layers[0].card_style_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer folder_style_source()
{
	if (g_layers[1].folder_style_set) return settings::SettingLayer.PROJECT;
	settings::SettingLayer preset = preset_source();
	if (preset != settings::SettingLayer.DEFAULT) return preset;
	if (g_layers[0].folder_style_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer closed_height_source()
{
	if (g_layers[1].closed_height_set) return settings::SettingLayer.PROJECT;
	settings::SettingLayer preset = preset_source();
	if (preset != settings::SettingLayer.DEFAULT) return preset;
	if (g_layers[0].closed_height_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer language_colors_source()
{
	if (g_layers[1].language_colors_set) return settings::SettingLayer.PROJECT;
	if (g_layers[0].language_colors_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn settings::SettingLayer image_scope_source()
{
	if (g_layers[1].image_scope_set) return settings::SettingLayer.PROJECT;
	if (g_layers[0].image_scope_set) return settings::SettingLayer.GLOBAL;
	return settings::SettingLayer.DEFAULT;
}

fn RLColor language_color(String path)
{
	Theme* t  = theme::current();
	RLColor c = t.panel_dim;
	switch (language::language_for_path(path))
	{
		case language::Language.C3:
			c = t.palette_blue;
		case language::Language.C:
		case language::Language.CPP:
			c = t.palette_sky;
		case language::Language.PYTHON:
			c = t.palette_yellow;
		case language::Language.JAVASCRIPT:
			c = t.palette_yellow;
		case language::Language.TYPESCRIPT:
		case language::Language.TSX:
			c = t.palette_blue;
		case language::Language.GO:
			c = t.palette_cyan;
		case language::Language.RUST:
			c = t.palette_peach;
		case language::Language.ZIG:
			c = t.palette_orange;
		case language::Language.ODIN:
			c = t.palette_purple;
		case language::Language.V:
			c = t.palette_purple;
		case language::Language.NIM:
			c = t.palette_yellow;
		case language::Language.JAVA:
			c = t.palette_orange;
		case language::Language.KOTLIN:
			c = t.palette_purple;
		case language::Language.SCALA:
			c = t.palette_red;
		case language::Language.C_SHARP:
			c = t.palette_purple;
		case language::Language.CSS:
		case language::Language.SCSS:
		case language::Language.SASS:
		case language::Language.LESS:
			c = t.palette_orange;
		case language::Language.HTML:
		case language::Language.XML:
		case language::Language.VUE:
			c = t.palette_red;
		case language::Language.LUA:
			c = t.palette_blue;
		case language::Language.PHP:
			c = t.palette_purple;
		case language::Language.RUBY:
			c = t.palette_red;
		case language::Language.R:
			c = t.palette_blue;
		case language::Language.JULIA:
			c = t.palette_purple;
		case language::Language.HASKELL:
			c = t.palette_purple;
		case language::Language.GLEAM:
			c = t.palette_pink;
		case language::Language.ERLANG:
			c = t.palette_rose;
		case language::Language.ELIXIR:
			c = t.palette_purple;
		case language::Language.DART:
			c = t.palette_teal;
		case language::Language.MARKDOWN:
		case language::Language.MARKDOWN_INLINE:
			c = t.palette_cyan;
		case language::Language.SOL:
			c = t.palette_yellow;
		case language::Language.JSON:
			c = t.palette_yellow;
		case language::Language.YAML:
			c = t.palette_red;
		case language::Language.TOML:
			c = t.palette_brown;
		case language::Language.SQL:
			c = t.palette_orange;
		case language::Language.BASH:
		case language::Language.DOCKERFILE:
			c = t.palette_green;
		case language::Language.NIX:
			c = t.palette_cyan;
		case language::Language.GRAPHQL:
			c = t.palette_pink;
		case language::Language.LATEX:
			c = t.palette_green;
		case language::Language.DIFF:
			c = t.palette_green;
		default:
			break;
	}
	return c;
}