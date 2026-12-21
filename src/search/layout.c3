module yun::search;

import raylib6::rl;
import std::math::geometry;
import yun::topbar;
import yun::ui;

fn float Search.list_y(&self)
{
	float s    = ui::scale();
	Rect panel = self.panel_rect();
	float pad  = 10.0f * s;
	Rect case_rect;
	Rect word_rect;
	self.chip_rects(&case_rect, &word_rect);
	float status_y = case_rect.y + case_rect.height + 6.0f * s;
	return status_y + 20.0f * s;
}

fn int Search.visible_rows(&self)
{
	float s      = ui::scale();
	Rect panel   = self.panel_rect();
	float pad    = 10.0f * s;
	float list_y = self.list_y();
	float list_h = panel.y + panel.height - list_y - pad;
	float row_h  = 20.0f * s;
	int visible  = (int)(list_h / row_h);
	if (visible < 1) visible = 1;
	return visible;
}

fn void Search.ensure_visible(&self)
{
	int ordinal = self.selected_ordinal();
	int visible = self.visible_rows();
	if (ordinal < self.scroll) self.scroll = ordinal;
	if (ordinal >= self.scroll + visible) self.scroll = ordinal - visible + 1;
	if (self.scroll < 0) self.scroll = 0;
}

fn int Search.row_at_mouse(&self, RLVector2 mouse)
{
	float s      = ui::scale();
	Rect panel   = self.panel_rect();
	float list_y = self.list_y();
	if (mouse[1] < list_y) return -1;
	float row_h    = 20.0f * s;
	float header_h = 22.0f * s;
	float y        = list_y;
	int flat       = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		y += header_h;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			if (mouse[1] >= y && mouse[1] < y + row_h) return flat;
			y += row_h;
			flat++;
		}
	}
	return -1;
}

fn Rect Search.panel_rect(&self)
{
	float s      = ui::scale();
	Rect content = topbar::content_rect();
	float width  = 780.0f * s;
	if (width > content.width - 24.0f) width = content.width - 24.0f;
	float height = 460.0f * s;
	if (height > content.height - TOP_MARGIN - 24.0f) height = content.height - TOP_MARGIN - 24.0f;
	if (height < 120.0f) height = 120.0f;
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = content.y + TOP_MARGIN,
		.width = width,
		.height = height
	};
}

fn void Search.chip_rects(&self, Rect* case_rect, Rect* word_rect)
{
	float s    = ui::scale();
	Rect panel = self.panel_rect();
	float pad  = 10.0f * s;
	float y    = panel.y + pad + 30.0f * s + 8.0f * s;
	if (self.replace_open) y += 30.0f * s + 6.0f * s;
	float h = 22.0f * s;
	float w = 58.0f * s;
	*case_rect = { .x = panel.x + pad, .y = y, .width = w, .height = h };
	*word_rect = { .x = panel.x + pad + w + 6.0f * s, .y = y, .width = w, .height = h };
}

fn Rect Search.query_rect(&self)
{
	float s    = ui::scale();
	Rect panel = self.panel_rect();
	float pad  = 10.0f * s;
	return {
		.x = panel.x + pad,
		.y = panel.y + pad,
		.width = panel.width - pad * 2.0f,
		.height = 30.0f * s,
	};
}

fn Rect Search.replace_rect(&self)
{
	float s    = ui::scale();
	Rect panel = self.panel_rect();
	float pad  = 10.0f * s;
	return {
		.x = panel.x + pad,
		.y = panel.y + pad + 30.0f * s + 6.0f * s,
		.width = panel.width - pad * 2.0f,
		.height = 30.0f * s,
	};
}