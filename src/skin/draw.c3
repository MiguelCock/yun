module yun::skin;

import raylib6::rl;
import std::math;
import yun::ui;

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

fn float surface_clip_radius(Rect dest, float screen_radius, float zoom)
{
	float z     = zoom > 0.0f ? zoom : 1.0f;
	float limit = math::min(dest.width, dest.height) * 0.5f * z;
	if (limit <= 0.0f) return 0.0f;
	return math::min(math::max(screen_radius, 0.0f), limit);
}

fn bool draw_surface(SurfaceId id, Rect dest, float radius, bool top_only)
{
	SurfaceConfig cfg = g_skin.surfaces[(int)id];
	if (cfg.path.len == 0 || dest.width <= 0.0f || dest.height <= 0.0f) return false;
	Asset* entry = find_asset(cfg.path);
	if (!entry || !entry.ok || entry.frames.len() == 0) return false;
	touch_asset(entry);
	return draw_asset(cfg, entry, dest, radius, top_only);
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
	float alpha  = (float)((int)tint.a & 0xFF) * cfg.opacity;
	if (alpha < 0.0f) alpha = 0.0f;
	if (alpha > 255.0f) alpha = 255.0f;
	tint.a = (char)((int)alpha);
	return tint;
}

fn bool draw_asset(SurfaceConfig cfg, Asset* entry, Rect dest, float radius, bool top_only)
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
		float top = top_only ? 1.0f : 0.0f;
		g_clip.set_value(g_clip_top_only, &top, rl::RLShaderUniformDataType.FLOAT);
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
			for (float x = dest.x; x < dest.x + dest.width; x += step_x)
			{
				rl::draw_texture_pro(
					tex,
					source,
					{ .x = x, .y = y, .width = step_x, .height = step_y },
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
	if (cfg.scrim.a > 0)
	{
		if (top_only)
		{
			ui::rounded_top(dest, radius, cfg.scrim);
		}
		else
		{
			rl::draw_rectangle_rounded(
				dest,
				radius > 0.0f ? math::min(1.0f, radius / math::min(dest.width, dest.height) * 2.0f) : 0.0f,
				16,
				cfg.scrim
			);
		}
	}
	return true;
}

fn bool draw_screen(SurfaceId id, Rect dest, float radius)
{
	return draw_surface(id, dest, radius, false);
}

fn bool draw_screen_top(SurfaceId id, Rect dest, float radius)
{
	return draw_surface(id, dest, radius, true);
}

fn bool draw_world(SurfaceId id, Rect dest, float zoom, float radius)
{
	return draw_surface(id, dest, radius / (zoom > 0.0f ? zoom : 1.0f), false);
}

fn bool draw_world_top(SurfaceId id, Rect dest, float zoom, float radius)
{
	return draw_surface(id, dest, radius / (zoom > 0.0f ? zoom : 1.0f), true);
}