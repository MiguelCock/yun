module yun::settings_panel;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::keymap;
import yun::settings;
import yun::topbar;
import yun::ui;

fn Rect Panel.outer_rect(&self)
{
	Rect content = topbar::content_rect();
	float width  = math::min((float)ui::px(PANEL_WIDTH), content.width - (float)ui::px(40));
	float y      = content.y + (float)ui::px(18);
	float height = math::min((float)ui::px(700), content.y + content.height - y - (float)ui::px(24));
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = y,
		.width = width,
		.height = height,
	};
}

fn Rect Panel.sidebar_rect(&self)
{
	Rect outer = self.outer_rect();
	return { .x = outer.x, .y = outer.y, .width = (float)ui::px(SIDEBAR_WIDTH), .height = outer.height };
}

fn Rect Panel.panel_rect(&self)
{
	Rect outer = self.outer_rect();
	return {
		.x = outer.x + (float)ui::px(SIDEBAR_WIDTH),
		.y = outer.y,
		.width = outer.width - (float)ui::px(SIDEBAR_WIDTH),
		.height = outer.height,
	};
}

fn Rect Panel.field_rect(&self)
{
	Rect panel        = self.panel_rect();
	float scope_width = (float)ui::px(210);
	return {
		.x = panel.x + (float)ui::px(PADDING),
		.y = panel.y + (float)ui::px(PADDING),
		.width = panel.width - (float)(ui::px(PADDING) * 2) - scope_width,
		.height = (float)ui::px(FIELD_HEIGHT),
	};
}

fn float Panel.list_y(&self)
{
	Rect field = self.field_rect();
	return field.y + field.height + (float)ui::px(6);
}

fn float Panel.keys_list_top(&self)
{
	return self.list_y() + (float)ui::px(KEY_FILTER_HEIGHT + KEY_FILTER_GAP);
}

fn float Panel.keys_view_height(&self)
{
	Rect panel   = self.panel_rect();
	float footer = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
	float height = footer - self.keys_list_top();
	return height > 1.0f ? height : 1.0f;
}

fn float Panel.list_top(&self)
{
	return self.page == settings::SettingPage.KEYS ? self.keys_list_top() : self.list_y();
}

fn float Panel.view_height(&self)
{
	return self.page == settings::SettingPage.KEYS ? self.keys_view_height() : self.rows_view_height();
}

fn float Panel.list_limit(&self)
{
	Rect panel = self.panel_rect();
	return panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
}

fn Rect Panel.scroll_track(&self)
{
	Rect panel  = self.panel_rect();
	float top   = self.list_top();
	float limit = self.list_limit();
	return {
		.x = panel.x + panel.width - (float)ui::px(6),
		.y = top,
		.width = (float)ui::px(3),
		.height = math::max(0.0f, limit - top),
	};
}

fn Rect Panel.filter_rect(&self, int filter)
{
	Rect panel = self.panel_rect();
	float x    = panel.x + (float)ui::px(PADDING);
	float y    = self.list_y();
	float gap  = (float)ui::px(6);
	float size = (float)ui::tpx(14);
	for (int i = 0; i < filter; i++)
	{
		float width = ui::measure_text(ui::font(), KEY_FILTER_LABELS[i], size) + (float)ui::px(20);
		x += width + gap;
	}
	float width = ui::measure_text(ui::font(), KEY_FILTER_LABELS[filter], size) + (float)ui::px(20);
	return { .x = x, .y = y, .width = width, .height = (float)ui::px(KEY_FILTER_HEIGHT) };
}

fn int Panel.filter_at(&self, RLVector2 mouse)
{
	for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
	{
		if (ui::pointer_in(self.filter_rect(i), mouse)) return i;
	}
	return -1;
}

fn Rect Panel.key_rect(&self, int index)
{
	Rect panel = self.panel_rect();
	if (index < 0 || index >= (int)self.rows.len()) return { .x = panel.x, .y = panel.y };
	Row row     = self.rows[index];
	float top   = self.keys_list_top() + row.grid_y - self.scroll_px;
	float width = panel.width - (float)ui::px(PADDING * 2);
	if (row.kind == RowKind.HEADER)
	{
		return {
			.x = panel.x + (float)ui::px(PADDING),
			.y = top,
			.width = width,
			.height = (float)ui::px(HEADER_HEIGHT),
		};
	}
	if (row.kind == RowKind.ACTION)
	{
		return {
			.x = panel.x + (float)ui::px(PADDING),
			.y = top,
			.width = width,
			.height = (float)ui::px(KEY_ACTION_HEIGHT),
		};
	}
	int columns = self.key_columns > 0 ? self.key_columns : 1;
	float gap   = (float)ui::px(CARD_GAP);
	float card  = (width - gap * (float)(columns - 1)) / (float)columns;
	return {
		.x = panel.x + (float)ui::px(PADDING) + (card + gap) * (float)row.grid_col,
		.y = top,
		.width = card,
		.height = (float)ui::px(CARD_HEIGHT),
	};
}

fn String Panel.key_chip_text(&self, commands::CommandId id, keymap::Keymap* keymap)
{
	if (self.capturing && (int)id == (int)self.capture_id) return "Press a chord...";
	String text = keymap != null ? keymap.shortcut(id) : commands::command_def(id).shortcut;
	if (text.len == 0) return "(unbound)";
	return text;
}

fn Rect Panel.key_chip_rect(&self, int index, keymap::Keymap* keymap)
{
	Rect card = self.key_rect(index);
	if (index < 0 || index >= (int)self.rows.len()) return card;
	if (self.rows[index].kind != RowKind.COMMAND) return card;
	String text = self.key_chip_text(self.rows[index].command, keymap);
	float size  = (float)ui::tpx(15);
	float width = ui::measure_text(ui::font(), text, size) + (float)ui::px(16);
	if (width < (float)ui::px(54)) width = (float)ui::px(54);
	float max_width = card.width - (float)ui::px(20);
	if (width > max_width) width = max_width;
	return {
		.x = card.x + (float)ui::px(10),
		.y = card.y + (float)ui::px(44),
		.width = width,
		.height = (float)ui::px(KEY_CHIP_HEIGHT),
	};
}

fn Rect Panel.scope_rect(&self, bool project)
{
	Rect panel = self.panel_rect();
	float w    = (float)ui::px(96);
	float x    = panel.x + panel.width - (float)ui::px(PADDING) - w * 2.0f - (float)ui::px(4);
	return {
		.x = project ? x + w + (float)ui::px(4) : x,
		.y = panel.y + (float)ui::px(PADDING) + (float)ui::px(3),
		.width = w,
		.height = (float)ui::px(30),
	};
}

fn Rect Panel.page_rect(&self, int page)
{
	Rect sidebar = self.sidebar_rect();
	return {
		.x = sidebar.x + (float)ui::px(8),
		.y = sidebar.y + (float)ui::px(64) + (float)ui::px(34) * (float)page,
		.width = sidebar.width - (float)ui::px(16),
		.height = (float)ui::px(30),
	};
}

fn int Panel.page_at(&self, RLVector2 mouse)
{
	for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
	{
		if (ui::pointer_in(self.page_rect(i), mouse)) return i;
	}
	return -1;
}

fn void Panel.set_page(&self, settings::SettingPage page)
{
	if (page == settings::SettingPage.COUNT) return;
	self.page = page;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll_px = 0.0f;
	self.key_filter = KeyFilter.ALL;
	self.rebuild();
}

fn int Panel.key_row_at(&self, RLVector2 mouse)
{
	Rect panel  = self.panel_rect();
	float top   = self.keys_list_top();
	float limit = panel.y + panel.height - (float)ui::px(FOOTER_HEIGHT);
	if (mouse[1] < top || mouse[1] > limit) return -1;
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		if (self.rows[i].kind == RowKind.HEADER) continue;
		if (ui::pointer_in(self.key_rect(i), mouse)) return i;
	}
	return -1;
}

fn int Panel.row_at(&self, RLVector2 mouse)
{
	Rect panel = self.panel_rect();
	if (mouse[0] < panel.x || mouse[0] > panel.x + panel.width) return -1;
	if (self.page == settings::SettingPage.KEYS) return self.key_row_at(mouse);
	float top   = self.list_top();
	float limit = self.list_limit();
	if (mouse[1] < top || mouse[1] > limit) return -1;
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		float y = top + self.rows[i].grid_y - self.scroll_px;
		float h = row_view_height(self.rows[i].kind);
		if (mouse[1] >= y && mouse[1] < y + h) return i;
	}
	return -1;
}

fn float Panel.value_x(&self, Rect panel)
{
	return panel.x + panel.width - (float)ui::px(240);
}