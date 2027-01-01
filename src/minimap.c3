module yun::minimap;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::input;
import yun::project;
import yun::render;
import yun::text;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;

const int MINIMAP_WIDTH               = 220;
const int MINIMAP_HEIGHT              = 160;
const int MINIMAP_MARGIN              = 16;
const int MINIMAP_MAX_CARDS           = 600;
const float MINIMAP_VIEWPORT_MIN_SIZE = 4.0f;

struct MinimapSettings
{
	bool enabled;
	float size;
	float zoom_threshold;
}

const MinimapSettings DEFAULT_SETTINGS = {
	.enabled = true,
	.size = 1.0f,
	.zoom_threshold = 0.0f,
};

MinimapSettings g_minimap_settings = DEFAULT_SETTINGS;

fn void reset_settings()
{
	g_minimap_settings = DEFAULT_SETTINGS;
}

fn MinimapSettings settings()
{
	return g_minimap_settings;
}

fn void set_settings(MinimapSettings value)
{
	if (value.size < 0.25f) value.size = 0.25f;
	if (value.size > 4.0f) value.size = 4.0f;
	if (value.zoom_threshold < 0.0f) value.zoom_threshold = 0.0f;
	g_minimap_settings = value;
}

fn Rect minimap_panel(int screen_w, int screen_h)
{
	float desired_w = math::round((float)MINIMAP_WIDTH * g_minimap_settings.size);
	float desired_h = math::round((float)MINIMAP_HEIGHT * g_minimap_settings.size);
	Rect content    = topbar::content_rect_for(topbar::position(), (float)screen_w, (float)screen_h);
	if (content.width <= 0.0f || content.height <= 0.0f)
	{
		return { .x = content.x, .y = content.y, .width = 0.0f, .height = 0.0f };
	}
	float margin      = (float)MINIMAP_MARGIN;
	float available_w = math::max(0.0f, content.width - margin * 2.0f);
	float available_h = math::max(0.0f, content.height - margin * 2.0f);
	float width       = math::min(desired_w, available_w);
	float height      = math::min(desired_h, available_h);
	float x           = content.x + content.width - width - margin;
	float y           = content.y + content.height - height - margin;
	if (x < content.x) x = content.x;
	if (y < content.y) y = content.y;
	return { .x = x, .y = y, .width = width, .height = height };
}

fn float minimap_scale(Rect content, Rect panel)
{
	if (content.width <= 0.0f || content.height <= 0.0f) return 1.0f;
	return math::min(panel.width / content.width, panel.height / content.height);
}

fn float minimap_offset_x(Rect content, Rect panel, float scale)
{
	return panel.x + (panel.width - content.width * scale) / 2.0f - content.x * scale;
}

fn float minimap_offset_y(Rect content, Rect panel, float scale)
{
	return panel.y + (panel.height - content.height * scale) / 2.0f - content.y * scale;
}

fn ui::PanelStyle minimap_panel_style()
{
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style_for(skin::SurfaceId.MINIMAP);
	style.fill = t.minimap_bg;
	style.border = t.minimap_border;
	return style;
}

fn RLVector2 world_to_minimap(RLVector2 world, Rect content, Rect panel)
{
	float scale = minimap_scale(content, panel);
	float off_x = minimap_offset_x(content, panel, scale);
	float off_y = minimap_offset_y(content, panel, scale);
	return { off_x + world[0] * scale, off_y + world[1] * scale };
}

fn RLVector2 minimap_to_world(RLVector2 point, Rect content, Rect panel)
{
	float scale = minimap_scale(content, panel);
	if (scale <= 0.0f) return { content.x, content.y };
	float off_x = minimap_offset_x(content, panel, scale);
	float off_y = minimap_offset_y(content, panel, scale);
	return { (point[0] - off_x) / scale, (point[1] - off_y) / scale };
}

fn bool panel_contains(Rect panel, RLVector2 screen)
{
	if (panel.width <= 0.0f || panel.height <= 0.0f) return false;
	return ui::pointer_in(panel, screen);
}

fn bool visible(project::Project* project, canvas::Canvas* canvas)
{
	if (!g_minimap_settings.enabled) return false;
	if (!project || !canvas) return false;
	if (g_minimap_settings.zoom_threshold > 0.0f
		&& canvas.camera.zoom >= g_minimap_settings.zoom_threshold) return false;
	Rect bounds;
	return project.content_bounds(&bounds);
}

fn bool contains_screen(project::Project* project, canvas::Canvas* canvas, RLVector2 screen)
{
	if (!visible(project, canvas)) return false;
	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	return panel_contains(panel, screen);
}

fn bool over_screen_for(project::Project* project, canvas::Canvas* canvas, RLVector2 screen, int screen_w, int screen_h)
{
	if (!project) return false;
	if (project.focus_card >= 0)
	{
		if (!file_visible(project)) return false;
		return panel_contains(minimap_panel(screen_w, screen_h), screen);
	}
	if (!visible(project, canvas)) return false;
	return panel_contains(minimap_panel(screen_w, screen_h), screen);
}

fn bool over_screen(project::Project* project, canvas::Canvas* canvas, RLVector2 screen)
{
	return over_screen_for(project, canvas, screen, rl::get_screen_width(), rl::get_screen_height());
}

fn void update(project::Project* project, canvas::Canvas* canvas)
{
	if (!visible(project, canvas)) return;
	RLVector2 mouse = input::mouse_position();
	if (!contains_screen(project, canvas, mouse)) return;
	if (!input::mouse_button_down(rl::RLMouseButton.LEFT)) return;

	Rect content;
	if (!project.content_bounds(&content)) return;
	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	canvas.free_camera();
	canvas.target.target = minimap_to_world(mouse, content, panel);
}

fn Rect to_minimap_rect(Rect world, Rect content, Rect panel)
{
	RLVector2 tl = world_to_minimap({ world.x, world.y }, content, panel);
	RLVector2 br = world_to_minimap({ world.x + world.width, world.y + world.height }, content, panel);
	return { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
}

fn Rect clip_rect_to_panel(Rect r, Rect panel)
{
	Rect? overlap = r.intersection(panel);
	if (try clipped = overlap) return clipped;
	return {
		.x = math::max(r.x, panel.x),
		.y = math::max(r.y, panel.y),
		.width = 0.0f,
		.height = 0.0f,
	};
}

fn Rect minimap_viewport_marker(Rect viewport, Rect panel)
{
	if (panel.width <= 0.0f || panel.height <= 0.0f)
	{
		return { .x = panel.x, .y = panel.y, .width = 0.0f, .height = 0.0f };
	}
	Rect clipped = clip_rect_to_panel(viewport, panel);
	float min_w  = math::min(MINIMAP_VIEWPORT_MIN_SIZE, panel.width);
	float min_h  = math::min(MINIMAP_VIEWPORT_MIN_SIZE, panel.height);
	bool empty   = clipped.width <= 0.0f || clipped.height <= 0.0f;
	float width  = empty ? min_w : math::max(clipped.width, min_w);
	float height = empty ? min_h : math::max(clipped.height, min_h);
	if (width > panel.width) width = panel.width;
	if (height > panel.height) height = panel.height;
	float cx = empty ? viewport.x + viewport.width * 0.5f : clipped.x + clipped.width * 0.5f;
	float cy = empty ? viewport.y + viewport.height * 0.5f : clipped.y + clipped.height * 0.5f;
	if (cx < panel.x) cx = panel.x;
	if (cx > panel.x + panel.width) cx = panel.x + panel.width;
	if (cy < panel.y) cy = panel.y;
	if (cy > panel.y + panel.height) cy = panel.y + panel.height;
	float x = cx - width * 0.5f;
	float y = cy - height * 0.5f;
	if (x < panel.x) x = panel.x;
	if (y < panel.y) y = panel.y;
	if (x + width > panel.x + panel.width) x = panel.x + panel.width - width;
	if (y + height > panel.y + panel.height) y = panel.y + panel.height - height;
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect minimap_card_block(card::FileCard* c, Rect content, Rect panel)
{
	Rect block = to_minimap_rect(c.effective_rect(), content, panel);
	block.width = math::max(block.width, 1.0f);
	block.height = math::max(block.height, 1.0f);
	return block;
}

fn void draw(project::Project* project, canvas::Canvas* canvas)
{
	if (!visible(project, canvas)) return;
	Rect content;
	if (!project.content_bounds(&content)) return;

	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	if (panel.width <= 0.0f || panel.height <= 0.0f) return;
	if (skin::surface_ready(skin::SurfaceId.MINIMAP))
	{
		render::render_workspace_legacy_begin();
		ui::panel_draw(panel, minimap_panel_style());
		render::render_workspace_legacy_end();
	}
	else
	{
		ui::panel_draw(panel, minimap_panel_style());
	}

	for (sz i = 0; i < project.folders.len(); i++)
	{
		if (!project.cluster_visible((int)i)) continue;
		render::render_workspace_rect(
			to_minimap_rect(project.cluster_visual_bounds((int)i), content, panel),
			theme::current().minimap_cluster
		);
	}

	for (sz i = 0; i < project.cards.len(); i++)
	{
		if (!project.card_visible((int)i)) continue;
		render::render_workspace_rect(
			minimap_card_block(&project.cards[i], content, panel),
			theme::current().minimap_card
		);
	}

	Rect viewport = to_minimap_rect(canvas.visible_world_rect(), content, panel);
	Rect marker   = minimap_viewport_marker(viewport, panel);
	if (marker.width > 0.0f && marker.height > 0.0f)
	{
		ui::rounded_rect_lines(
			marker,
			math::min(ui::row_radius(), math::min(marker.width, marker.height) * 0.5f),
			1.0f,
			theme::current().minimap_viewport
		);
	}
}

const int FILE_MINIMAP_REF_COLS = 120;
const int FILE_MINIMAP_SAMPLES  = 4;

fn bool file_visible(project::Project* project)
{
	if (!g_minimap_settings.enabled) return false;
	int index = project.focus_card;
	if (index < 0 || index >= (int)project.cards.len()) return false;
	return project.cards[index].buffer != null;
}

fn int file_minimap_line_at(Rect panel, float y, usz line_count)
{
	if (line_count == 0 || panel.height <= 0.0f) return 0;
	float t = (y - panel.y) / panel.height;
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
	int line = (int)(t * (float)line_count);
	int last = (int)line_count - 1;
	if (line > last) line = last;
	return line;
}

fn Rect file_minimap_band(Rect panel, usz line, usz line_count)
{
	if (line_count == 0) return { .x = panel.x, .y = panel.y, .width = panel.width, .height = 1.0f };
	float top    = panel.y + (float)line / (float)line_count * panel.height;
	float bottom = panel.y + (float)(line + 1) / (float)line_count * panel.height;
	float height = bottom - top;
	if (height < 1.0f) height = 1.0f;
	return { .x = panel.x, .y = top, .width = panel.width, .height = height };
}

fn Rect file_minimap_viewport(Rect panel, usz first_line, usz visible_lines, usz line_count)
{
	if (panel.height <= 0.0f) return { .x = panel.x, .y = panel.y, .width = panel.width, .height = 0.0f };
	if (line_count == 0)
	{
		return { .x = panel.x, .y = panel.y, .width = panel.width, .height = math::min(1.0f, panel.height) };
	}
	float panel_bottom = panel.y + panel.height;
	float top;
	if (first_line >= line_count)
	{
		top = panel_bottom;
	}
	else
	{
		top = panel.y + (float)first_line / (float)line_count * panel.height;
	}
	float bottom;
	if (first_line >= line_count || visible_lines >= line_count - first_line)
	{
		bottom = panel_bottom;
	}
	else
	{
		bottom = panel.y + (float)(first_line + visible_lines) / (float)line_count * panel.height;
	}
	if (top < panel.y) top = panel.y;
	if (top > panel_bottom) top = panel_bottom;
	if (bottom < top) bottom = top;
	if (bottom > panel_bottom) bottom = panel_bottom;
	float min_height = math::min(2.0f, panel.height);
	float height     = bottom - top;
	if (height < min_height) height = min_height;
	if (height > panel.height) height = panel.height;
	if (top + height > panel_bottom) top = panel_bottom - height;
	if (top < panel.y) top = panel.y;
	return { .x = panel.x, .y = top, .width = panel.width, .height = height };
}

fn bool file_contains_screen(project::Project* project, RLVector2 screen)
{
	if (!file_visible(project)) return false;
	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	return panel_contains(panel, screen);
}

fn usz file_line_length(PieceTable* table, usz line, usz line_count)
{
	usz start = table.line_start(line);
	usz end   = line + 1 < line_count ? table.line_start(line + 1) : table.length();
	return end > start ? end - start : 0;
}

fn void draw_file(project::Project* project, editor::EditorMetrics metrics)
{
	if (!file_visible(project)) return;
	card::FileCard* card = &project.cards[project.focus_card];
	usz line_count       = card.buffer.line_count();
	usz visible_count    = card.folds ? card.folds.visible_count(line_count) : line_count;

	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	if (panel.width <= 0.0f || panel.height <= 0.0f) return;
	if (skin::surface_ready(skin::SurfaceId.MINIMAP))
	{
		render::render_workspace_legacy_begin();
		ui::panel_draw(panel, minimap_panel_style());
		render::render_workspace_legacy_end();
	}
	else
	{
		ui::panel_draw(panel, minimap_panel_style());
	}
	if (line_count == 0 || metrics.line_height <= 0.0f) return;

	int rows = (int)panel.height;
	if (rows < 1) rows = 1;
	float bar_x = panel.x + 3.0f;
	float bar_w = panel.width - 6.0f;
	for (int row = 0; row < rows; row++)
	{
		usz first = (usz)((long)row * (long)line_count / rows);
		usz last  = (usz)((long)(row + 1) * (long)line_count / rows);
		if (last <= first) last = first + 1;
		if (last > line_count) last = line_count;

		usz max_len = 0;
		for (int s = 0; s < FILE_MINIMAP_SAMPLES; s++)
		{
			usz line = first + (usz)((long)(last - first) * s / FILE_MINIMAP_SAMPLES);
			if (line >= line_count) break;
			usz len = file_line_length(card.buffer, line, line_count);
			if (len > max_len) max_len = len;
		}
		if (max_len == 0) continue;
		float frac = (float)max_len / (float)FILE_MINIMAP_REF_COLS;
		if (frac > 1.0f) frac = 1.0f;
		Rect bar = { .x = bar_x, .y = panel.y + (float)row, .width = bar_w * frac, .height = 1.0f };
		render::render_workspace_rect(bar, theme::current().minimap_card);
	}

	Rect text = editor::text_rect(
		card.rect,
		metrics,
		line_count,
		project.editor_bottom_reserve(project.focus_card, metrics, project.editing)
	);
	usz first_visible = (usz)(card.scroll / metrics.line_height);
	usz visible_lines = (usz)(text.height / metrics.line_height) + 1;
	Rect viewport     = file_minimap_viewport(panel, first_visible, visible_lines, visible_count);
	ui::rounded_rect_lines(viewport, ui::row_radius(), 1.0f, theme::current().minimap_viewport);
}

fn void update_file(project::Project* project, editor::EditorMetrics metrics)
{
	if (!file_visible(project)) return;
	Rect panel = minimap_panel(rl::get_screen_width(), rl::get_screen_height());
	if (panel.width <= 0.0f || panel.height <= 0.0f) return;
	RLVector2 mouse = input::mouse_position();
	if (!panel_contains(panel, mouse)) return;
	if (!input::mouse_button_down(rl::RLMouseButton.LEFT)) return;

	card::FileCard* card = &project.cards[project.focus_card];
	usz line_count       = card.buffer.line_count();
	if (line_count == 0 || metrics.line_height <= 0.0f) return;

	usz visible_count = card.folds ? card.folds.visible_count(line_count) : line_count;
	int line          = file_minimap_line_at(panel, mouse[1], visible_count);
	Rect text = editor::text_rect(
		card.rect,
		metrics,
		line_count,
		project.editor_bottom_reserve(project.focus_card, metrics, project.editing)
	);
	float value = (float)line * metrics.line_height;
	float max   = editor::max_scroll(line_count, metrics, text.height, card.folds);
	if (value < 0.0f) value = 0.0f;
	if (value > max) value = max;
	card.scroll = value;
}