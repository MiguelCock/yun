module yun::problems;

import raylib6::rl;
import std::math;
import yun::topbar;
import yun::ui;

fn Rect Problems.panel_rect(&self)
{
	float s     = ui::scale();
	int pad     = (int)((float)PADDING * s);
	int title_h = (int)(TITLE_HEIGHT * s);
	int row_h   = (int)((float)ROW_HEIGHT * s);
	if (row_h < 1) row_h = 1;

	Rect content = topbar::content_rect();
	int width    = (int)((float)PANEL_WIDTH * s);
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

fn int Problems.row_at(&self, RLVector2 mouse)
{
	float list_y = self.list_y();
	if (mouse[1] < list_y) return -1;
	int row = (int)((mouse[1] - list_y) / ((float)ROW_HEIGHT * ui::scale())) + self.scroll;
	if (row < 0 || row >= (int)self.rows.len()) return -1;
	return row;
}