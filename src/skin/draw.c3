module yun::skin;

import raylib6::rl;
import std::math;
import yun::theme;
import yun::ui;

float g_surface_alpha_override = 1.0f;

fn void set_surface_alpha_override(float alpha)
{
	g_surface_alpha_override = math::clamp(alpha, 0.0f, 1.0f);
}

struct SurfaceBackdrop
{
	RLColor dark;
	RLColor bright;
}

fn SurfaceBackdrop surface_backdrop_solid(RLColor color)
{
	RLColor opaque = { color[0], color[1], color[2], 255 };
	return { .dark = opaque, .bright = opaque };
}

fn SurfaceBackdrop surface_backdrop_fill(SurfaceBackdrop under, RLColor fill)
{
	return {
		.dark = theme::blend(fill, under.dark),
		.bright = theme::blend(fill, under.bright),
	};
}

fn char surface_max_byte(char a, char b)
{
	return (char)math::max((int)a & 0xFF, (int)b & 0xFF);
}

fn SurfaceBackdrop surface_backdrop_apply(SurfaceBackdrop under, RLColor fill, SurfaceId id)
{
	SurfaceBackdrop result = surface_backdrop_fill(under, fill);
	if (!surface_ready(id)) return result;
	SurfaceConfig cfg  = surface(id);
	RLColor image_tint = surface_image_tint(cfg);
	RLColor dark_px    = { 0, 0, 0, image_tint[3] };
	RLColor bright_px  = { image_tint[0], image_tint[1], image_tint[2], image_tint[3] };
	result.dark = theme::blend(dark_px, result.dark);
	RLColor bright_blend = theme::blend(bright_px, result.bright);
	result.bright = {
		surface_max_byte(result.bright[0], bright_blend[0]),
		surface_max_byte(result.bright[1], bright_blend[1]),
		surface_max_byte(result.bright[2], bright_blend[2]),
		255,
	};
	if (((int)cfg.scrim[3] & 0xFF) > 0)
	{
		result.dark = theme::blend(cfg.scrim, result.dark);
		result.bright = theme::blend(cfg.scrim, result.bright);
	}
	return result;
}

fn Rect cover_source(int width, int height, Rect dest)
{
	float dest_aspect = dest.height > 0.0f ? dest.width / dest.height : 1.0f;
	float tex_aspect  = (float)width / (float)height;
	float sw          = (float)width;
	float sh          = (float)height;
	float sx          = 0.0f;
	float sy          = 0.0f;
	if (tex_aspect > dest_aspect)
	{
		sw = (float)height * dest_aspect;
		sx = ((float)width - sw) * 0.5f;
	}
	else
	{
		sh = (float)width / dest_aspect;
		sy = ((float)height - sh) * 0.5f;
	}
	return { .x = sx, .y = sy, .width = sw, .height = sh };
}

fn void draw_texture(RLTexture2D tex, Rect dest, Rect source, RLColor tint)
{
	rl::draw_texture_pro(tex, source, dest, { 0.0f, 0.0f }, 0.0f, tint);
}

fn float surface_clip_radius_for(Rect dest, float screen_radius, float zoom, int clip_mode)
{
	float z     = zoom > 0.0f ? zoom : 1.0f;
	float limit = clip_mode == 0
		? math::min(dest.width, dest.height) * 0.5f * z
		: math::min(dest.width * 0.5f, dest.height) * z;
	if (limit <= 0.0f) return 0.0f;
	return math::min(math::max(screen_radius, 0.0f), limit);
}

fn float surface_clip_radius(Rect dest, float screen_radius, float zoom)
{
	return surface_clip_radius_for(dest, screen_radius, zoom, 0);
}

fn bool draw_surface(SurfaceId id, Rect dest, float radius, int clip_mode)
{
	SurfaceConfig cfg = g_skin.surfaces[(int)id];
	if (cfg.path.len == 0 || dest.width <= 0.0f || dest.height <= 0.0f) return false;
	Asset* entry = find_asset(cfg.path);
	if (!entry || !entry.ok || entry.frames.len() == 0) return false;
	touch_asset(entry);
	return draw_asset(cfg, entry, dest, radius, clip_mode);
}

fn int animated_frame(double now, int frame_count, float fps, float speed, bool reduced_motion)
{
	if (frame_count <= 1 || reduced_motion || fps <= 0.0f || speed <= 0.0f) return 0;
	double t  = now * (double)fps * (double)speed;
	int frame = (int)t % frame_count;
	if (frame < 0) frame = 0;
	return frame;
}

fn RLColor surface_image_tint(SurfaceConfig cfg)
{
	RLColor tint = cfg.tint;
	float alpha  = (float)((int)tint.a & 0xFF) * cfg.opacity * g_surface_alpha_override;
	alpha = math::clamp(alpha, 0.0f, 255.0f);
	tint.a = (char)((int)alpha);
	return tint;
}

fn bool draw_asset(SurfaceConfig cfg, Asset* entry, Rect dest, float radius, int clip_mode)
{
	if (!entry.ok || entry.frames.len() == 0) return false;
	int frame = animated_frame(rl::get_time(), (int)entry.frames.len(), cfg.fps, cfg.speed, ui::reduced_motion());
	RLTexture2D tex = entry.frames[frame];
	int frame_height = tex.height;
	RLColor tint = surface_image_tint(cfg);
	Rect source = { 0.0f, 0.0f, (float)tex.width, (float)frame_height };
	Rect draw = dest;
	if (cfg.fit == SurfaceFit.COVER)
	{
		Rect crop = cover_source(tex.width, frame_height, dest);
		source = { crop.x, crop.y, crop.width, crop.height };
	}
	else if (cfg.fit == SurfaceFit.CONTAIN)
	{
		float scale = math::min(dest.width / (float)tex.width, dest.height / (float)frame_height);
		float w     = (float)tex.width * scale;
		float h     = (float)frame_height * scale;
		draw = {
			.x = dest.x + (dest.width - w) * 0.5f,
			.y = dest.y + (dest.height - h) * 0.5f,
			.width = w,
			.height = h
		};
	}
	if (g_clip_valid)
	{
		rl::begin_shader_mode(g_clip);
		float[4] rect = { dest.x, dest.y, dest.width, dest.height };
		g_clip.set_value(g_clip_rect, &rect, rl::RLShaderUniformDataType.VEC4);
		float rad = radius;
		g_clip.set_value(g_clip_radius, &rad, rl::RLShaderUniformDataType.FLOAT);
		float mode = (float)clip_mode;
		g_clip.set_value(g_clip_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
	}
	if (cfg.fit == SurfaceFit.TILE)
	{
		float step_x = (float)tex.width;
		float step_y = (float)frame_height;
		if (step_x < 1.0f || step_y < 1.0f)
		{
			step_x = dest.width;
			step_y = dest.height;
		}
		for (float y = dest.y; y < dest.y + dest.height; y += step_y)
		{
			float y0 = math::max(y, dest.y);
			float y1 = math::min(y + step_y, dest.y + dest.height);
			if (y1 <= y0) continue;
			float sy0 = source.y + (y0 - y) / step_y * source.height;
			float sh  = (y1 - y0) / step_y * source.height;
			for (float x = dest.x; x < dest.x + dest.width; x += step_x)
			{
				float x0 = math::max(x, dest.x);
				float x1 = math::min(x + step_x, dest.x + dest.width);
				if (x1 <= x0) continue;
				float sx0 = source.x + (x0 - x) / step_x * source.width;
				float sw  = (x1 - x0) / step_x * source.width;
				rl::draw_texture_pro(
					tex,
					{ .x = sx0, .y = sy0, .width = sw, .height = sh },
					{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 },
					{ 0.0f, 0.0f },
					0.0f,
					tint
				);
			}
		}
	}
	else
	{
		draw_texture(tex, draw, source, tint);
	}
	if (g_clip_valid) rl::end_shader_mode();
	if (((int)cfg.scrim.a & 0xFF) > 0)
	{
		RLColor scrim = cfg.scrim;
		scrim.a = (char)((int)math::round((float)((int)scrim.a & 0xFF) * g_surface_alpha_override));
		if (clip_mode == 1)
		{
			ui::rounded_top(dest, radius, scrim);
		}
		else if (clip_mode == 2)
		{
			ui::rounded_bottom(dest, radius, scrim);
		}
		else
		{
			rl::draw_rectangle_rounded(dest, ui::roundness_for(dest, radius), 16, scrim);
		}
	}
	return true;
}

fn bool draw_screen(SurfaceId id, Rect dest, float radius)
{
	return draw_surface(id, dest, radius, 0);
}

fn bool draw_screen_top(SurfaceId id, Rect dest, float radius)
{
	return draw_surface(id, dest, radius, 1);
}

fn bool draw_screen_bottom(SurfaceId id, Rect dest, float radius)
{
	return draw_surface(id, dest, radius, 2);
}

fn bool draw_world(SurfaceId id, Rect dest, float zoom, float radius)
{
	return draw_surface(id, dest, radius / (zoom > 0.0f ? zoom : 1.0f), 0);
}

fn bool draw_world_top(SurfaceId id, Rect dest, float zoom, float radius)
{
	return draw_surface(id, dest, radius / (zoom > 0.0f ? zoom : 1.0f), 1);
}

fn bool draw_world_bottom(SurfaceId id, Rect dest, float zoom, float radius)
{
	return draw_surface(id, dest, radius / (zoom > 0.0f ? zoom : 1.0f), 2);
}

fn void draw_world_inner_shadow(Rect dest, float zoom, float radius, int clip_mode, RLColor color, float fade)
{
	if (!g_inner_shadow_valid || dest.width <= 0.0f || dest.height <= 0.0f || (((int)color[3]) & 0xFF) <= 0) return;
	float z = zoom > 0.0f ? zoom : 1.0f;
	rl::begin_shader_mode(g_inner_shadow);
	float[4] rect = { dest.x, dest.y, dest.width, dest.height };
	g_inner_shadow.set_value(g_inner_shadow_rect, &rect, rl::RLShaderUniformDataType.VEC4);
	float rad = radius / z;
	g_inner_shadow.set_value(g_inner_shadow_radius, &rad, rl::RLShaderUniformDataType.FLOAT);
	float mode = (float)clip_mode;
	g_inner_shadow.set_value(g_inner_shadow_top_only, &mode, rl::RLShaderUniformDataType.FLOAT);
	float[4] shade = {
		(float)(((int)color[0]) & 0xFF) / 255.0f,
		(float)(((int)color[1]) & 0xFF) / 255.0f,
		(float)(((int)color[2]) & 0xFF) / 255.0f,
		(float)(((int)color[3]) & 0xFF) / 255.0f,
	};
	g_inner_shadow.set_value(g_inner_shadow_color, &shade, rl::RLShaderUniformDataType.VEC4);
	float width = fade / z;
	g_inner_shadow.set_value(g_inner_shadow_fade, &width, rl::RLShaderUniformDataType.FLOAT);
	rl::draw_rectangle_rec(dest, { 255, 255, 255, 255 });
	rl::end_shader_mode();
}