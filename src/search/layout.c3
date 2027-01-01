module yun::search;

import raylib6::rl;
import std::math::geometry;
import yun::topbar;
import yun::ui;

const uint SEARCH_PANEL_WIDGET    = 11000;
const uint SEARCH_QUERY_WIDGET    = 11100;
const uint SEARCH_REPLACE_WIDGET  = 11101;
const uint SEARCH_CASE_WIDGET     = 11200;
const uint SEARCH_WORD_WIDGET     = 11201;
const uint SEARCH_ROW_WIDGET_BASE = 21000;

fn ui::WidgetId Search.query_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_QUERY_WIDGET);
}

fn ui::WidgetId Search.replace_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_REPLACE_WIDGET);
}

fn ui::WidgetId Search.case_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_CASE_WIDGET);
}

fn ui::WidgetId Search.word_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_WORD_WIDGET);
}

fn ui::WidgetId Search.row_widget(&self, int index)
{
	(void)self;
	if (index < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_ROW_WIDGET_BASE + (uint)index);
}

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
	int max_scroll = self.max_scroll();
	if (self.scroll > max_scroll) self.scroll = max_scroll;
}

fn Rect Search.panel_rect(&self)
{
	float s      = ui::scale();
	float width  = 780.0f * s;
	float height = 460.0f * s;
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f) content.width = width + 24.0f;
	if (content.height <= 0.0f) content.height = height + TOP_MARGIN + 24.0f;
	if (width > content.width - 24.0f) width = content.width - 24.0f;
	if (height > content.height - TOP_MARGIN - 24.0f) height = content.height - TOP_MARGIN - 24.0f;
	if (height < 120.0f) height = 120.0f;
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = content.y + TOP_MARGIN,
		.width = width,
		.height = height
	};
}

fn Rect Search.list_bounds(&self)
{
	Rect panel   = self.panel_rect();
	float pad    = 10.0f * ui::scale();
	float list_y = self.list_y();
	float height = panel.y + panel.height - list_y - pad;
	if (height < 0.0f) height = 0.0f;
	return {
		.x = panel.x + 2.0f,
		.y = list_y,
		.width = panel.width - 4.0f,
		.height = height,
	};
}

fn int Search.row_at_mouse(&self, RLVector2 mouse)
{
	Rect unused;
	return self.row_at_point(mouse, &unused);
}

fn int Search.row_at_point(&self, RLVector2 point, Rect* out_rect)
{
	*out_rect = { };
	if (!ui::interaction_point_in_clip(point)) return -1;
	Rect bounds = self.list_bounds();
	if (!ui::interaction_point_in_rect(bounds, point)) return -1;
	float s        = ui::scale();
	float row_h    = 20.0f * s;
	float header_h = 22.0f * s;
	float y        = bounds.y;
	float bottom   = bounds.y + bounds.height;
	int ordinal    = 0;
	int flat       = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		if (ordinal >= self.scroll)
		{
			y += header_h;
			if (y > bottom) return -1;
		}
		ordinal++;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			if (ordinal >= self.scroll)
			{
				if (point[1] >= y && point[1] < y + row_h)
				{
					*out_rect = { .x = bounds.x, .y = y, .width = bounds.width, .height = row_h };
					return flat;
				}
				y += row_h;
				if (y > bottom) return -1;
			}
			ordinal++;
			flat++;
		}
	}
	return -1;
}

fn int Search.entry_count(&self)
{
	int count = (int)self.groups.len();
	for (sz g = 0; g < self.groups.len(); g++) count += (int)self.groups[g].matches.len();
	return count;
}

fn void Search.register_targets(&self)
{
	ui::interaction_unregister_target_prefix("search");
	Rect panel = self.panel_rect();
	ui::interaction_register_target(self.widget, "search", panel);
	ui::interaction_register_target(self.query_widget(), "search.query", self.query_rect());
	if (self.replace_open) ui::interaction_register_target(
		self.replace_widget(),
		"search.replace",
		self.replace_rect()
	);
	Rect case_rect;
	Rect word_rect;
	self.chip_rects(&case_rect, &word_rect);
	ui::interaction_register_target(self.case_widget(), "search.case", case_rect);
	ui::interaction_register_target(self.word_widget(), "search.word", word_rect);
	Rect list = self.list_bounds();
	ui::interaction_register_target(self.widget, "search.list", list);
	float s        = ui::scale();
	float row_h    = 20.0f * s;
	float header_h = 22.0f * s;
	float y        = list.y;
	float bottom   = list.y + list.height;
	int ordinal    = 0;
	int flat       = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		if (ordinal >= self.scroll)
		{
			y += header_h;
			if (y >= bottom) return;
		}
		ordinal++;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			if (ordinal >= self.scroll)
			{
				if (y + row_h > bottom + 0.001f) return;
				Rect row_rect = { .x = list.x, .y = y, .width = list.width, .height = row_h };
				ui::interaction_register_target_indexed(self.row_widget(flat), "search.row.", flat, row_rect);
				y += row_h;
			}
			ordinal++;
			flat++;
		}
	}
}

fn int Search.max_scroll(&self)
{
	Rect bounds  = self.list_bounds();
	float view_h = bounds.height;
	if (view_h <= 0.0f) return 0;
	float s         = ui::scale();
	float row_h     = 20.0f * s;
	float header_h  = 22.0f * s;
	float remaining = 0.0f;
	int count       = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		remaining += header_h;
		count++;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			remaining += row_h;
			count++;
		}
	}
	if (count == 0 || remaining <= view_h + 0.001f) return 0;
	int ordinal = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		remaining -= header_h;
		ordinal++;
		if (remaining <= view_h + 0.001f) return ordinal < count ? ordinal : count - 1;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			remaining -= row_h;
			ordinal++;
			if (remaining <= view_h + 0.001f) return ordinal < count ? ordinal : count - 1;
		}
	}
	return 0;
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