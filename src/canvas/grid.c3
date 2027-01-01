module yun::canvas;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::render;
import yun::theme;

fn float snap_step(float zoom)
{
	if (g_canvas_settings.snap_step > 0.0f) return g_canvas_settings.snap_step;
	return grid_step(zoom);
}

fn float snap_value(float value, float step)
{
	if (step <= 0.0f) return value;
	return math::round(value / step) * step;
}

fn float grid_step(float zoom)
{
	if (zoom <= 0.0f) return g_canvas_settings.grid_cell;
	float step = g_canvas_settings.grid_cell;
	while (step * zoom < g_canvas_settings.grid_min_px) step *= 2.0f;
	while (step * zoom > g_canvas_settings.grid_max_px) step *= 0.5f;
	return step;
}

fn GridStyle grid_style_for_name(String name)
{
	if (name.compare_to("dots") == 0) return GridStyle.DOTS;
	if (name.compare_to("crosses") == 0) return GridStyle.CROSSES;
	if (name.compare_to("diamonds") == 0) return GridStyle.DIAMONDS;
	return GridStyle.LINES;
}

fn bool grid_major_index(sz index)
{
	sz rem = index % MAJOR_EVERY;
	if (rem < 0) rem += MAJOR_EVERY;
	return rem == 0;
}

fn float grid_line_width_world(float zoom)
{
	return g_canvas_settings.grid_line_width / zoom;
}

fn float grid_marker_width_world(float zoom, bool major)
{
	float width = g_canvas_settings.grid_line_width;
	if (major) width *= GRID_MAJOR_STROKE_SCALE;
	return width / zoom;
}

fn float grid_dot_radius_world(float zoom, bool major)
{
	float radius = g_canvas_settings.grid_dot_radius;
	if (major) radius *= GRID_MAJOR_MARKER_SCALE;
	return radius / zoom;
}

fn float grid_cross_arm_world(float zoom, bool major)
{
	float arm = g_canvas_settings.grid_cross_size;
	if (major) arm *= GRID_MAJOR_MARKER_SCALE;
	return arm / zoom;
}

fn void Canvas.draw_grid_markers(&self, Rect world, float step, float zoom, bool major_only)
{
	float spacing       = major_only ? step * (float)MAJOR_EVERY : step;
	sz ix0              = (sz)math::floor(world.x / spacing);
	sz ix1              = (sz)math::floor((world.x + world.width) / spacing);
	sz iy0              = (sz)math::floor(world.y / spacing);
	sz iy1              = (sz)math::floor((world.y + world.height) / spacing);
	float dot_minor     = grid_dot_radius_world(zoom, false);
	float dot_major     = grid_dot_radius_world(zoom, true);
	RLColor minor_color = theme::current().grid_minor;
	RLColor major_color = theme::current().grid_major;

	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float y = (float)iy * spacing;
		bool my = major_only || grid_major_index(iy);
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			bool mx       = major_only || grid_major_index(ix);
			bool major    = my && mx;
			float x       = (float)ix * spacing;
			float radius  = major ? dot_major : dot_minor;
			RLColor color = major ? major_color : minor_color;
			render::render_workspace_circle({ x, y }, radius, color);
		}
	}
}

fn float grid_cross_snap(float value, int thickness)
{
	if ((thickness & 1) != 0) return math::floor(value) + 0.5f;
	return math::round(value);
}

fn void grid_cross_quad(List{RenderQuad}* quads, float x0, float y0, float w, float h, RenderColor color)
{
	float x1 = x0 + w;
	float y1 = y0 + h;
	RenderQuad quad;
	quad.positions[0] = { x0, y0 };
	quad.positions[1] = { x0, y1 };
	quad.positions[2] = { x1, y1 };
	quad.positions[3] = { x1, y0 };
	for (int i = 0; i < 4; i++) quad.colors[i] = color;
	quads.push(quad);
}

fn void grid_cross_emit(List{RenderQuad}* quads, float px, float py, int thick, float arm, RenderColor color)
{
	float half_t = (float)thick * 0.5f;
	float cx     = grid_cross_snap(px, thick);
	float cy     = grid_cross_snap(py, thick);
	grid_cross_quad(quads, cx - arm, cy - half_t, arm * 2.0f, (float)thick, color);
	grid_cross_quad(quads, cx - half_t, cy - arm, (float)thick, arm * 2.0f, color);
}

fn void Canvas.draw_grid_crosses(&self)
{
	if (!g_canvas_settings.grid) return;
	Rect world = self.visible_world_rect();
	if (world.width <= 0.0f || world.height <= 0.0f) return;
	float step       = grid_step(self.camera.zoom);
	float line_count = world.width / step + world.height / step;
	if (line_count > MAX_GRID_LINES) return;
	sz ix0          = (sz)math::floor(world.x / step);
	sz ix1          = (sz)math::floor((world.x + world.width) / step);
	sz iy0          = (sz)math::floor(world.y / step);
	sz iy1          = (sz)math::floor((world.y + world.height) / step);
	sz count        = (ix1 - ix0 + 1) * (iy1 - iy0 + 1);
	bool major_only = count > MAX_GRID_POINTS;
	float spacing   = major_only ? step * (float)MAJOR_EVERY : step;
	if (major_only)
	{
		ix0 = (sz)math::floor(world.x / spacing);
		ix1 = (sz)math::floor((world.x + world.width) / spacing);
		iy0 = (sz)math::floor(world.y / spacing);
		iy1 = (sz)math::floor((world.y + world.height) / spacing);
	}
	Theme* t            = theme::current();
	RLColor minor_color = t.grid_minor;
	RLColor major_color = t.grid_major;
	float base_thick    = math::max(1.0f, math::round(g_canvas_settings.grid_line_width));
	float base_arm      = math::max(1.0f, g_canvas_settings.grid_cross_size);
	int minor_thick     = (int)math::round(base_thick);
	if (minor_thick < 1) minor_thick = 1;
	int major_thick = (int)math::round(base_thick * GRID_MAJOR_STROKE_SCALE);
	if (major_thick < 1) major_thick = 1;
	float minor_arm = math::round(base_arm);
	if (minor_arm < (float)minor_thick * 0.5f) minor_arm = (float)minor_thick * 0.5f;
	float major_arm = math::round(base_arm * GRID_MAJOR_MARKER_SCALE);
	if (major_arm < (float)major_thick * 0.5f) major_arm = (float)major_thick * 0.5f;
	float zoom       = self.camera.zoom > 0.0f ? self.camera.zoom : 1.0f;
	float rotation   = self.camera.rotation * math::PI / 180.0f;
	float sin_rot    = math::sin(rotation);
	float cos_rot    = math::cos(rotation);
	RLVector2 target = self.camera.target;
	RLVector2 offset = self.camera.offset;
	bool rotated     = rotation != 0.0f;
	List{RenderQuad} quads;
	quads.init(tmem);
	defer quads.free();
	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float wy = (float)iy * spacing;
		bool my  = !major_only && grid_major_index(iy);
		float dy = (wy - target[1]) * zoom;
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			if (!major_only && grid_major_index(ix) && my) continue;
			float wx = (float)ix * spacing;
			float dx = (wx - target[0]) * zoom;
			float px;
			float py;
			if (rotated)
			{
				px = dx * cos_rot - dy * sin_rot + offset[0];
				py = dx * sin_rot + dy * cos_rot + offset[1];
			}
			else
			{
				px = dx + offset[0];
				py = dy + offset[1];
			}
			grid_cross_emit(&quads, px, py, minor_thick, minor_arm, minor_color);
		}
	}
	for (sz iy = iy0; iy <= iy1; iy++)
	{
		float wy = (float)iy * spacing;
		bool my  = major_only || grid_major_index(iy);
		if (!my) continue;
		float dy = (wy - target[1]) * zoom;
		for (sz ix = ix0; ix <= ix1; ix++)
		{
			if (!major_only && !grid_major_index(ix)) continue;
			float wx = (float)ix * spacing;
			float dx = (wx - target[0]) * zoom;
			float px;
			float py;
			if (rotated)
			{
				px = dx * cos_rot - dy * sin_rot + offset[0];
				py = dx * sin_rot + dy * cos_rot + offset[1];
			}
			else
			{
				px = dx + offset[0];
				py = dy + offset[1];
			}
			grid_cross_emit(&quads, px, py, major_thick, major_arm, major_color);
		}
	}
	render::render_workspace_quads(quads.array_view());
}

fn void Canvas.draw_grid_diamonds(&self, Rect world, float step, float zoom)
{
	float x0            = world.x;
	float x1            = world.x + world.width;
	float y0            = world.y;
	float y1            = world.y + world.height;
	float thick         = grid_line_width_world(zoom);
	RLColor minor_color = theme::current().grid_minor;
	RLColor major_color = theme::current().grid_major;

	sz sum0 = (sz)math::floor((x0 + y0) / step);
	sz sum1 = (sz)math::ceil((x1 + y1) / step);
	for (sz k = sum0; k <= sum1; k++)
	{
		float c  = (float)k * step;
		float sx = math::max(x0, c - y1);
		float ex = math::min(x1, c - y0);
		if (sx >= ex) continue;
		render::render_workspace_line(
			{ sx, c - sx },
			{ ex, c - ex },
			thick,
			grid_major_index(k) ? major_color : minor_color
		);
	}

	sz diff0 = (sz)math::floor((x0 - y1) / step);
	sz diff1 = (sz)math::ceil((x1 - y0) / step);
	for (sz k = diff0; k <= diff1; k++)
	{
		float c  = (float)k * step;
		float sx = math::max(x0, y0 + c);
		float ex = math::min(x1, y1 + c);
		if (sx >= ex) continue;
		render::render_workspace_line(
			{ sx, sx - c },
			{ ex, ex - c },
			thick,
			grid_major_index(k) ? major_color : minor_color
		);
	}
}

fn void Canvas.draw_grid(&self)
{
	if (!g_canvas_settings.grid) return;
	Rect world = self.visible_world_rect();
	if (world.width <= 0.0f || world.height <= 0.0f) return;

	float step       = grid_step(self.camera.zoom);
	float major      = step * (float)MAJOR_EVERY;
	float thick      = grid_line_width_world(self.camera.zoom);
	float line_count = world.width / step + world.height / step;
	if (line_count > MAX_GRID_LINES) return;

	if (g_canvas_settings.grid_style == GridStyle.DOTS)
	{
		sz ix0   = (sz)math::floor(world.x / step);
		sz ix1   = (sz)math::floor((world.x + world.width) / step);
		sz iy0   = (sz)math::floor(world.y / step);
		sz iy1   = (sz)math::floor((world.y + world.height) / step);
		sz count = (ix1 - ix0 + 1) * (iy1 - iy0 + 1);
		self.draw_grid_markers(world, step, self.camera.zoom, count > MAX_GRID_POINTS);
		return;
	}
	if (g_canvas_settings.grid_style == GridStyle.DIAMONDS)
	{
		self.draw_grid_diamonds(world, step, self.camera.zoom);
		return;
	}

	float x0 = math::floor(world.x / step) * step;
	for (float x = x0; x <= world.x + world.width; x += step)
	{
		render::render_workspace_line(
			{ x, world.y },
			{ x, world.y + world.height },
			thick,
			theme::current().grid_minor
		);
	}
	float y0 = math::floor(world.y / step) * step;
	for (float y = y0; y <= world.y + world.height; y += step)
	{
		render::render_workspace_line({ world.x, y }, { world.x + world.width, y }, thick, theme::current().grid_minor);
	}

	float major_x0 = math::floor(world.x / major) * major;
	for (float x = major_x0; x <= world.x + world.width; x += major)
	{
		render::render_workspace_line(
			{ x, world.y },
			{ x, world.y + world.height },
			thick,
			theme::current().grid_major
		);
	}
	float major_y0 = math::floor(world.y / major) * major;
	for (float y = major_y0; y <= world.y + world.height; y += major)
	{
		render::render_workspace_line({ world.x, y }, { world.x + world.width, y }, thick, theme::current().grid_major);
	}
}