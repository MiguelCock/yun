module yun::connections;

import std::math;
import std::math::geometry;
import yun::connection_details;
import yun::ui;

const uint CONNECTIONS_DOCK_BASE       = 200000;
const uint CONNECTIONS_ROW_BASE        = 210000;
const uint CONNECTIONS_DETAIL_ROW_BASE = 220000;
const uint CONNECTIONS_DETAIL_DEF_BASE = 230000;

fn ui::WidgetId connections_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_DOCK_BASE);
}

fn ui::WidgetId connections_list_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_DOCK_BASE + 1);
}

fn ui::WidgetId connections_detail_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_DOCK_BASE + 2);
}

fn ui::WidgetId connections_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_ROW_BASE + (uint)row);
}

fn ui::WidgetId connections_detail_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_DETAIL_ROW_BASE + (uint)row);
}

fn ui::WidgetId connections_detail_def_widget(int symbol_index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, CONNECTIONS_DETAIL_DEF_BASE + (uint)symbol_index);
}

fn void Connections.release_focus_targets(&self)
{
	if (self.focus_capture != 0)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
	ui::interaction_unregister_target_prefix("connections");
}

fn Rect Connections.content_panel_rect(&self)
{
	Rect panel = self.panel_rect();
	panel.x += self.motion.offset(ui::pxf(12.0f));
	return panel;
}

fn Rect Connections.list_clip_rect(&self, Rect panel)
{
	ui::ScrollList list = scroll_list_for(panel, (int)self.rows.len(), self.scroll);
	float list_w        = LIST_WIDTH * ui::scale();
	float list_y        = panel.y + HEADER_HEIGHT * ui::scale();
	int visible         = list.visible_rows();
	int shown           = (int)self.rows.len() - self.scroll;
	if (shown > visible) shown = visible;
	if (shown < 0) shown = 0;
	return {
		.x = (float)((int)panel.x + 2),
		.y = (float)((int)list_y),
		.width = (float)((int)list_w - 4),
		.height = (float)((int)((float)shown * list.row_height)),
	};
}

struct ConnectionDetailLayout
{
	Rect card;
	float detail_x;
	float detail_y;
	float inner_w;
	float content_top;
	float available_h;
}

fn ConnectionDetailLayout Connections.detail_layout(&self, Rect panel)
{
	float scale       = ui::scale();
	float list_w      = LIST_WIDTH * scale;
	Rect body         = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float list_y      = body.y;
	float detail_left = panel.x + list_w + (float)ui::px(8);
	float detail_w    = panel.width - list_w - (float)ui::px(16);
	float detail_top  = list_y + (float)ui::px(8);
	float detail_h    = panel.y + panel.height - detail_top - (float)ui::px(8);
	Rect card = {
		.x = detail_left - 4.0f,
		.y = detail_top - 4.0f,
		.width = detail_w + 8.0f,
		.height = detail_h + 8.0f,
	};
	float detail_x    = detail_left + (float)ui::px(4);
	float detail_y    = detail_top + (float)ui::px(4);
	float inner_w     = detail_w - (float)ui::px(8);
	float content_top = detail_y + (float)ui::px(44);
	float available_h = card.y + card.height - content_top - (float)ui::px(8);
	return {
		.card = card,
		.detail_x = detail_x,
		.detail_y = detail_y,
		.inner_w = inner_w,
		.content_top = content_top,
		.available_h = available_h,
	};
}

fn Rect Connections.detail_clip_rect(&self, Rect panel)
{
	ConnectionDetailLayout layout = self.detail_layout(panel);
	return {
		.x = (float)((int)layout.detail_x),
		.y = (float)((int)layout.content_top),
		.width = (float)((int)layout.inner_w),
		.height = (float)((int)layout.available_h),
	};
}

fn Rect connections_clip_rect(Rect rect, Rect clip)
{
	Rect? overlap = rect.intersection(clip);
	if (try result = overlap) return result;
	return { };
}

fn void Connections.rebuild_hits(&self, Rect panel)
{
	self.hits.clear();
	if (!self.selected_valid()) return;
	ConnectionDetailLayout layout = self.detail_layout(panel);
	Rect detail_clip              = self.detail_clip_rect(panel);
	float scale                   = ui::scale();
	float y                       = layout.content_top - self.detail_scroll * USAGE_ROW * scale;
	int detail_row_index          = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback)
		{
			Rect def_rect = {
				.x = layout.detail_x,
				.y = y,
				.width = layout.inner_w - (float)ui::px(4),
				.height = DETAIL_ROW * scale,
			};
			Rect clipped = connections_clip_rect(def_rect, detail_clip);
			if (clipped.width > 0.0f && clipped.height > 0.0f && symbol.has_target && symbol.target_path.len > 0)
			{
				self.hits.push(
					{
						.rect = clipped,
						.path = symbol.target_path,
						.line = symbol.line,
						.column = symbol.column,
						.detail_row = -1,
						.widget = connections_detail_def_widget((int)i),
						.symbol_index = (int)i,
					}
				);
			}
			y += DETAIL_ROW * scale;
		}
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			connection_details::DetailUsage usage = symbol.usages.get(u);
			int current_detail_row                = detail_row_index;
			detail_row_index++;
			Rect usage_rect = {
				.x = layout.detail_x + (float)ui::px(4),
				.y = y,
				.width = layout.inner_w - (float)ui::px(8),
				.height = USAGE_ROW * scale,
			};
			Rect clipped = connections_clip_rect(usage_rect, detail_clip);
			if (clipped.width > 0.0f && clipped.height > 0.0f)
			{
				self.hits.push(
					{
						.rect = clipped,
						.path = usage.source_path,
						.line = usage.line,
						.column = usage.column,
						.detail_row = current_detail_row,
						.widget = connections_detail_row_widget(current_detail_row),
						.symbol_index = (int)i,
					}
				);
			}
			y += USAGE_ROW * scale;
		}
	}
}

fn void Connections.register_targets(&self, Rect panel)
{
	ui::interaction_unregister_target_prefix("connections");
	if (!self.open) return;
	ui::interaction_register_target(connections_panel_widget(), "connections", panel);
	ui::ScrollList list = scroll_list_for(panel, (int)self.rows.len(), self.scroll);
	Rect list_clip      = self.list_clip_rect(panel);
	ui::interaction_register_target(connections_list_widget(), "connections.list", list_clip);
	int visible = list.visible_rows();
	int last    = math::min(self.scroll + visible, (int)self.rows.len());
	for (int i = self.scroll; i < last; i++)
	{
		if (self.rows.get((sz)i).kind != ConnectionRowKind.MODULE) continue;
		ui::interaction_register_target_indexed(connections_row_widget(i), "connections.row.", i, list.row_rect(i));
	}
	if (!self.selected_valid() || self.details.symbols.len() == 0) return;
	Rect detail_clip = self.detail_clip_rect(panel);
	ui::interaction_register_target(connections_detail_widget(), "connections.detail", detail_clip);
	for (sz h = 0; h < self.hits.len(); h++)
	{
		ConnectionHit hit = self.hits.get(h);
		if (hit.detail_row >= 0)
		{
			ui::interaction_register_target_indexed(hit.widget, "connections.detail.row.", hit.detail_row, hit.rect);
		}
		else
		{
			ui::interaction_register_target_indexed(hit.widget, "connections.detail.def.", hit.symbol_index, hit.rect);
		}
	}
}