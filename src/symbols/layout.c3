module yun::symbols;

import raylib6::rl;
import std::math::geometry;
import yun::topbar;
import yun::ui;

fn Rect Symbols.panel_rect(&self)
{
	float s      = ui::scale();
	Rect content = topbar::content_rect();
	float width  = 640.0f * s;
	if (width > content.width - 24.0f) width = content.width - 24.0f;
	int rows = (int)self.matches.len();
	if (rows > MAX_VISIBLE_ROWS) rows = MAX_VISIBLE_ROWS;
	if (rows < 1) rows = 1;
	float height = 90.0f * s + (float)rows * 22.0f * s;
	if (height > content.height - TOP_MARGIN - 24.0f) height = content.height - TOP_MARGIN - 24.0f;
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = content.y + TOP_MARGIN,
		.width = width,
		.height = height
	};
}

fn ui::ScrollList scroll_list_for(Rect panel, int count, int scroll)
{
	float s      = ui::scale();
	float list_y = panel.y + 62.0f * s;
	float list_h = panel.y + panel.height - list_y - 10.0f * s;
	return {
		.bounds = { .x = panel.x + 2.0f, .y = list_y, .width = panel.width - 4.0f, .height = list_h },
		.row_height = 22.0f * s,
		.row_count = count,
		.scroll = scroll,
	};
}

fn ui::ScrollList Symbols.list_scroll(&self)
{
	return scroll_list_for(self.panel_rect(), (int)self.matches.len(), self.scroll);
}

fn int Symbols.visible_rows(&self)
{
	ui::ScrollList list = self.list_scroll();
	int visible         = list.visible_rows();
	if (visible < 1) visible = 1;
	return visible;
}

fn int Symbols.row_at_mouse(&self, RLVector2 mouse)
{
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}