module yun::symbols;

import raylib6::rl;
import std::math::geometry;
import yun::topbar;
import yun::ui;

const uint SYMBOLS_PANEL_WIDGET    = 12000;
const uint SYMBOLS_FIELD_WIDGET    = 12100;
const uint SYMBOLS_ROW_WIDGET_BASE = 22000;

fn ui::WidgetId Symbols.field_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SYMBOLS_FIELD_WIDGET);
}

fn ui::WidgetId Symbols.row_widget(&self, int index)
{
	(void)self;
	if (index < 0) return 0;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SYMBOLS_ROW_WIDGET_BASE + (uint)index);
}

fn Rect Symbols.panel_rect(&self)
{
	float s     = ui::scale();
	float width = 640.0f * s;
	int count   = (int)self.matches.len();
	if (count > MAX_VISIBLE_ROWS) count = MAX_VISIBLE_ROWS;
	if (count < 1) count = 1;
	float height = 90.0f * s + (float)count * 22.0f * s;
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f) content.width = width + 24.0f;
	if (content.height <= 0.0f) content.height = height + TOP_MARGIN + 24.0f;
	if (width > content.width - 24.0f) width = content.width - 24.0f;
	if (height > content.height - TOP_MARGIN - 24.0f) height = content.height - TOP_MARGIN - 24.0f;
	return {
		.x = content.x + (content.width - width) / 2.0f,
		.y = content.y + TOP_MARGIN,
		.width = width,
		.height = height
	};
}

fn Rect Symbols.field_rect_for(&self, Rect panel)
{
	(void)self;
	float s       = ui::scale();
	float pad     = 10.0f * s;
	float field_h = 30.0f * s;
	return {
		.x = panel.x + pad,
		.y = panel.y + pad,
		.width = panel.width - pad * 2.0f,
		.height = field_h,
	};
}

fn Rect Symbols.field_rect(&self)
{
	return self.field_rect_for(self.panel_rect());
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
	if (!ui::interaction_point_in_clip(mouse)) return -1;
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}

fn Rect Symbols.row_hit_rect(&self, int row)
{
	ui::ScrollList list = self.list_scroll();
	return list.row_rect(row);
}

fn Rect Symbols.list_bounds(&self)
{
	return self.list_scroll().bounds;
}

fn void Symbols.register_targets(&self)
{
	ui::interaction_unregister_target_prefix("symbols");
	ui::interaction_register_target(self.widget, "symbols", self.panel_rect());
	ui::interaction_register_target(self.field_widget(), "symbols.field", self.field_rect());
	ui::ScrollList list = self.list_scroll();
	ui::interaction_register_target(self.widget, "symbols.list", list.bounds);
	int visible = list.visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = self.scroll + slot;
		if (index >= (int)self.matches.len()) break;
		ui::interaction_register_target_indexed(self.row_widget(index), "symbols.row.", index, list.row_rect(index));
	}
}