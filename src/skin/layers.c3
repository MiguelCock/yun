module yun::skin;

import raylib6::rl;
import std::math;
import yun::settings;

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