module yun::problems;

import raylib6::rl;
import std::math;
import yun::topbar;
import yun::ui;

const uint PROBLEMS_PANEL_WIDGET    = 13000;
const uint PROBLEMS_ROW_WIDGET_BASE = 23000;

fn ui::WidgetId Problems.row_widget(&self, int index)
{
	(void)self;
	if (index < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, PROBLEMS_ROW_WIDGET_BASE + (uint)index);
}

fn Rect Problems.panel_rect(&self)
{
	float s     = ui::scale();
	int pad     = (int)((float)PADDING * s);
	int title_h = (int)(TITLE_HEIGHT * s);
	int row_h   = (int)((float)ROW_HEIGHT * s);
	if (row_h < 1) row_h = 1;

	Rect content = topbar::content_rect();
	int width    = (int)((float)PANEL_WIDTH * s);
	if (content.width <= 0.0f) content.width = (float)(width + pad * 2);
	if (content.height <= 0.0f)
	{
		content.height = (float)(TOP_MARGIN + pad * 2 + title_h + MAX_VISIBLE_ROWS * row_h);
	}
	if (width > (int)content.width - pad * 2) width = (int)content.width - pad * 2;

	int rows = (int)self.rows.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	int avail    = (int)content.height - (int)TOP_MARGIN - pad * 2 - title_h;
	int max_rows = avail / row_h;
	if (max_rows < 1) max_rows = 1;
	if (rows > max_rows) rows = max_rows;
	if (rows < 1) rows = 1;

	int height = pad * 2 + title_h + rows * row_h;
	int x      = (int)content.x + ((int)content.width - width) / 2;
	int y      = (int)content.y + (int)TOP_MARGIN;
	return { .x = (float)x, .y = (float)y, .width = (float)width, .height = (float)height };
}

fn float Problems.list_y(&self)
{
	float s = ui::scale();
	return self.panel_rect().y + (float)PADDING * s + TITLE_HEIGHT * s;
}

fn int Problems.max_visible_rows(&self)
{
	float s     = ui::scale();
	float row_h = (float)ROW_HEIGHT * s;
	if (row_h <= 0.0f) return 1;
	Rect panel   = self.panel_rect();
	float list_y = self.list_y();
	int max_rows = (int)((panel.y + panel.height - list_y) / row_h) + 1;
	if (max_rows < 1) max_rows = 1;
	return max_rows;
}

fn Rect Problems.list_bounds(&self)
{
	Rect panel    = self.panel_rect();
	float row_h   = (float)ROW_HEIGHT * ui::scale();
	int max_rows  = self.max_visible_rows();
	int remaining = (int)self.rows.len() - self.scroll;
	int shown     = remaining > max_rows ? max_rows : remaining;
	if (shown < 0) shown = 0;
	return {
		.x = panel.x + 2.0f,
		.y = self.list_y(),
		.width = panel.width - 4.0f,
		.height = (float)shown * row_h,
	};
}

fn ui::ScrollList Problems.scroll_list(&self)
{
	int row_h = (int)((float)ROW_HEIGHT * ui::scale());
	if (row_h < 1) row_h = 1;
	return {
		.bounds = {
			.x = 0.0f,
			.y = 0.0f,
			.width = 0.0f,
			.height = (float)MAX_VISIBLE_ROWS * (float)row_h,
		},
		.row_height = (float)row_h,
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
}

fn Rect Problems.row_hit_rect(&self, int index)
{
	Rect bounds = self.list_bounds();
	float row_h = (float)ROW_HEIGHT * ui::scale();
	return {
		.x = bounds.x,
		.y = bounds.y + (float)(index - self.scroll) * row_h,
		.width = bounds.width,
		.height = row_h,
	};
}

fn int Problems.row_at(&self, RLVector2 mouse)
{
	if (!ui::interaction_point_in_clip(mouse)) return -1;
	ui::ScrollList list = {
		.bounds = self.list_bounds(),
		.row_height = (float)ROW_HEIGHT * ui::scale(),
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
	return list.row_at(mouse);
}