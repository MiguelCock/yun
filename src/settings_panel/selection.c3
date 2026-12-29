module yun::settings_panel;

import std::math;
import yun::ui;

fn float clamp_list_scroll(float scroll, float content_height, float view)
{
	if (view <= 0.0f) return 0.0f;
	float max_scroll = math::max(0.0f, content_height - view);
	return math::clamp(scroll, 0.0f, max_scroll);
}

fn float reveal_list_scroll(float scroll, float top, float bottom, float view)
{
	if (view <= 0.0f) return 0.0f;
	if (top < scroll) return top;
	if (bottom > scroll + view) return bottom - view;
	return scroll;
}

fn float scroll_list_by(float scroll, float wheel_delta, float step, float content_height, float view)
{
	return clamp_list_scroll(scroll - wheel_delta * step, content_height, view);
}

fn void Panel.clamp_selection(&self)
{
	int rows = (int)self.rows.len();
	if (rows == 0)
	{
		self.selected = 0;
		self.scroll_px = 0.0f;
		return;
	}
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= rows) self.selected = rows - 1;
	if (self.is_header(self.selected)) self.move_selection(1);
	self.clamp_scroll();
}

fn void Panel.clamp_scroll_bounds(&self)
{
	self.scroll_px = clamp_list_scroll(self.scroll_px, self.content_height, self.view_height());
}

fn void Panel.reveal_selected(&self)
{
	int index = self.selected_row();
	if (index < 0) return;
	float top    = self.rows[index].grid_y;
	float bottom = top + row_view_height(self.rows[index].kind);
	self.scroll_px = reveal_list_scroll(self.scroll_px, top, bottom, self.view_height());
}

fn float Panel.rows_view_height(&self)
{
	Rect panel   = self.panel_rect();
	float height = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT) - self.list_y();
	return height > 0.0f ? height : 0.0f;
}

fn bool row_fits_viewport(float y, float row_height, float limit)
{
	return y < limit && y + row_height <= limit + 0.5f;
}

fn void Panel.clamp_scroll(&self)
{
	self.clamp_scroll_bounds();
	self.reveal_selected();
	self.clamp_scroll_bounds();
}

fn void Panel.move_selection(&self, int delta)
{
	int rows = (int)self.rows.len();
	if (rows == 0) return;
	int step      = delta > 0 ? 1 : -1;
	int remaining = delta > 0 ? delta : -delta;
	int current   = self.selected;
	if (current < 0 || current >= rows) current = step > 0 ? -1 : rows;
	for (int k = 0; k < remaining; k++)
	{
		int next = current;
		for (int guard = 0; guard < rows; guard++)
		{
			next += step;
			if (next < 0) next = rows - 1;
			if (next >= rows) next = 0;
			if (self.rows[next].kind != RowKind.HEADER) break;
		}
		current = next;
	}
	self.selected = current;
	self.clamp_scroll();
}

fn int Panel.visible_selection_rows(&self)
{
	float view = self.view_height();
	if (view <= 0.0f) return 1;
	int rows = (int)(view / (float)ui::px(ROW_HEIGHT));
	return rows < 1 ? 1 : rows;
}

fn void Panel.move_selection_page(&self, int dir)
{
	self.move_selection(dir * self.visible_selection_rows());
}

fn void Panel.move_selection_edge(&self, bool end)
{
	int rows = (int)self.rows.len();
	if (rows == 0) return;
	if (end)
	{
		for (int i = rows - 1; i >= 0; i--)
		{
			if (self.rows[i].kind == RowKind.HEADER) continue;
			self.selected = i;
			self.clamp_scroll();
			return;
		}
	}
	else
	{
		for (int i = 0; i < rows; i++)
		{
			if (self.rows[i].kind == RowKind.HEADER) continue;
			self.selected = i;
			self.clamp_scroll();
			return;
		}
	}
}

fn void Panel.move_keys_horizontal(&self, int dir)
{
	int rows = (int)self.rows.len();
	if (rows == 0 || dir == 0) return;
	int step    = dir > 0 ? 1 : -1;
	int current = self.selected;
	if (current < 0 || current >= rows) current = dir > 0 ? -1 : rows;
	for (int guard = 0; guard < rows; guard++)
	{
		current += step;
		if (current < 0) current = rows - 1;
		if (current >= rows) current = 0;
		if (self.rows[current].kind == RowKind.COMMAND)
		{
			self.selected = current;
			self.clamp_scroll();
			return;
		}
	}
}

fn int Panel.key_vertical_target(&self, int dir)
{
	int current = self.selected_row();
	if (current < 0) return -1;
	float y       =  self.rows[current].grid_y;
	int col       =  self.rows[current].grid_col;
	int best      = -1;
	float best_dy =  0.0f;
	int best_dx   =  0;
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		if (i == current) continue;
		if (self.rows[i].kind == RowKind.HEADER) continue;
		float dy = self.rows[i].grid_y - y;
		if (dir > 0 && dy <= 0.5f) continue;
		if (dir < 0 && dy >= -0.5f) continue;
		float ady = dy < 0.0f ? -dy : dy;
		int dx    = self.rows[i].grid_col - col;
		if (dx < 0) dx = -dx;
		if (best < 0 || ady < best_dy - 0.5f || ((ady - best_dy <= 0.5f && best_dy - ady <= 0.5f) && dx < best_dx))
		{
			best = i;
			best_dy = ady;
			best_dx = dx;
		}
	}
	return best;
}

fn void Panel.move_keys_vertical(&self, int dir)
{
	int target = self.key_vertical_target(dir);
	if (target < 0) return;
	self.selected = target;
	self.clamp_scroll();
}

fn void Panel.move_keys_page(&self, int dir)
{
	float page = self.view_height();
	int steps  = (int)(page / ((float)ui::px(CARD_HEIGHT + CARD_GAP)));
	if (steps < 1) steps = 1;
	for (int i = 0; i < steps; i++) self.move_keys_vertical(dir);
}

fn void Panel.move_keys_edge(&self, bool end)
{
	if (end)
	{
		for (int i = (int)self.rows.len() - 1; i >= 0; i--)
		{
			if (self.rows[i].kind != RowKind.COMMAND) continue;
			self.selected = i;
			self.clamp_scroll();
			return;
		}
		return;
	}
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		if (self.rows[i].kind != RowKind.COMMAND) continue;
		self.selected = i;
		self.clamp_scroll();
		return;
	}
}