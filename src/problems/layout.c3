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

fn float Problems.row_height(&self)
{
	(void)self;
	return (float)ROW_HEIGHT * ui::scale();
}

fn float Problems.pad_size(&self)
{
	(void)self;
	return (float)PADDING * ui::scale();
}

fn float Problems.title_height(&self)
{
	(void)self;
	return TITLE_HEIGHT * ui::scale();
}

fn Rect Problems.content_bounds(&self)
{
	float s      = ui::scale();
	float pad    = (float)PADDING * s;
	float title  = TITLE_HEIGHT * s;
	float row_h  = (float)ROW_HEIGHT * s;
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f) content.width = (float)PANEL_WIDTH * s + pad * 2.0f;
	if (content.height <= 0.0f)
	{
		content.height = (float)TOP_MARGIN + pad * 2.0f + title + (float)MAX_VISIBLE_ROWS * row_h;
	}
	return content;
}

fn Rect Problems.panel_rect(&self)
{
	float s     = ui::scale();
	float pad   = self.pad_size();
	float title = self.title_height();
	float row_h = self.row_height();
	if (row_h < 1.0f) row_h = 1.0f;
	float width  = (float)PANEL_WIDTH * s;
	Rect content = self.content_bounds();
	if (width > content.width - pad * 2.0f) width = content.width - pad * 2.0f;
	if (width < 1.0f) width = 1.0f;

	int max_rows = self.max_visible_rows();
	int rows     = (int)self.rows.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows > max_rows) rows = max_rows;
	if (rows < 1) rows = 1;
	float height = pad * 2.0f + title + (float)rows * row_h;
	float x      = content.x + (content.width - width) * 0.5f;
	float y      = content.y + (float)TOP_MARGIN;
	return { .x = x, .y = y, .width = width, .height = height };
}

fn float Problems.list_y(&self)
{
	return self.panel_rect().y + self.pad_size() + self.title_height();
}

fn int problems_visible_rows_for_content(float content_height, float scale)
{
	float pad   = (float)PADDING * scale;
	float title = TITLE_HEIGHT * scale;
	float row_h = (float)ROW_HEIGHT * scale;
	if (row_h <= 0.0f) return 1;
	float avail = content_height - (float)TOP_MARGIN - pad * 2.0f - title;
	int rows    = (int)(avail / row_h + 0.001f);
	if (rows < 1) rows = 1;
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	return rows;
}

fn int Problems.max_visible_rows(&self)
{
	Rect content = self.content_bounds();
	return problems_visible_rows_for_content(content.height, ui::scale());
}

fn Rect Problems.list_bounds(&self)
{
	Rect panel    = self.panel_rect();
	float row_h   = self.row_height();
	int max_rows  = self.max_visible_rows();
	int remaining = (int)self.rows.len() - self.scroll;
	int shown     = remaining > max_rows ? max_rows : remaining;
	if (shown < 0) shown = 0;
	return {
		.x = panel.x + 2.0f,
		.y = self.list_y(),
		.width = panel.width - 4.0f,
		.height = (float)shown * row_h + 0.001f,
	};
}

fn ui::ScrollList Problems.scroll_list(&self)
{
	float row_h = self.row_height();
	int visible = self.max_visible_rows();
	Rect list   = self.list_bounds();
	return {
		.bounds = {
			.x = list.x,
			.y = list.y,
			.width = list.width,
			.height = (float)visible * row_h + 0.001f,
		},
		.row_height = row_h,
		.row_count = (int)self.rows.len(),
		.scroll = self.scroll,
	};
}

fn Rect Problems.row_hit_rect(&self, int index)
{
	Rect bounds = self.list_bounds();
	float row_h = self.row_height();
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
	ui::ScrollList list = self.scroll_list();
	list.bounds.height = self.list_bounds().height;
	return list.row_at(mouse);
}

fn void Problems.register_targets(&self)
{
	ui::interaction_unregister_target_prefix("problems");
	ui::interaction_register_target(self.widget, "problems", self.panel_rect());
	Rect list = self.list_bounds();
	ui::interaction_register_target(self.widget, "problems.list", list);
	int max_rows  = self.max_visible_rows();
	int remaining = (int)self.rows.len() - self.scroll;
	int shown     = remaining > max_rows ? max_rows : remaining;
	if (shown < 0) shown = 0;
	for (int slot = 0; slot < shown; slot++)
	{
		int index = self.scroll + slot;
		ui::interaction_register_target_indexed(
			self.row_widget(index),
			"problems.row.",
			index,
			self.row_hit_rect(index)
		);
	}
}