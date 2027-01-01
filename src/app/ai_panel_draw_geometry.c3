module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::ui;

fn float ai_panel_tab_width(Rect tabs, Rect tab_new, int count)
{
	if (count <= 0) return 0.0f;
	float available = math::max(0.0f, tabs.width - tab_new.width - ai_panel_pxf(6.0f));
	float gap       = ai_panel_pxf(3.0f);
	float width     = (available - gap * (float)(count > 0 ? count - 1 : 0)) / (float)count;
	if (width > ai_panel_pxf(126.0f)) width = ai_panel_pxf(126.0f);
	if (width < ai_panel_pxf(46.0f)) width = ai_panel_pxf(46.0f);
	return width;
}

fn int ai_panel_tab_visible_count(Rect tabs, Rect tab_new, int count)
{
	if (count <= 0) return 0;
	float available = math::max(0.0f, tabs.width - tab_new.width - ai_panel_pxf(6.0f));
	float gap       = ai_panel_pxf(3.0f);
	float width     = ai_panel_tab_width(tabs, tab_new, count);
	int visible     = (int)((available + gap) / (width + gap));
	return math::clamp(visible, 1, count);
}

fn void ai_panel_tabs_update_scroll(ai::AiPanel* panel, AiPanelLayout* layout)
{
	if (!panel || !layout) return;
	int count = (int)panel.sessions.len();
	if (count <= 0)
	{
		panel.tabs_scroll = 0;
		return;
	}
	int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, count);
	if (panel.selected_session >= 0)
	{
		if (panel.selected_session < panel.tabs_scroll) panel.tabs_scroll = panel.selected_session;
		if (panel.selected_session >= panel.tabs_scroll + visible)
		{
			panel.tabs_scroll = panel.selected_session - visible + 1;
		}
	}
	int max_first = math::max(count - visible, 0);
	panel.tabs_scroll = math::clamp(panel.tabs_scroll, 0, max_first);
}

fn Rect ai_panel_tab_rect(Rect tabs, Rect tab_new, int index, int count, int first)
{
	if (count <= 0 || index < first) return { };
	float available = math::max(0.0f, tabs.width - tab_new.width - ai_panel_pxf(6.0f));
	float gap       = ai_panel_pxf(3.0f);
	float width     = ai_panel_tab_width(tabs, tab_new, count);
	float x         = tabs.x + (float)(index - first) * (width + gap);
	if (x + width > tabs.x + available + 0.5f) return { };
	return { .x = x, .y = tabs.y + ai_panel_pxf(1.0f), .width = width, .height = tabs.height - ai_panel_pxf(2.0f) };
}

fn Rect ai_panel_chip_rect(Rect chips, RLFont font, ai::AiPanelSession* session, int index)
{
	if (!session || index < 0 || index >= (int)session.chips.len()) return { };
	float size = (float)ai_panel_tpx(ui::TYPE_CAPTION);
	float pad  = ai_panel_pxf(5.0f);
	float gap  = ai_panel_pxf(3.0f);
	float x    = chips.x;
	for (int i = 0; i < index; i++)
	{
		ai::AiPanelChip* chip = session.chips.get_ref((sz)i);
		x += ui::measure_text(font, chip.label, size) + pad * 2.0f + gap;
	}
	ai::AiPanelChip* chip = session.chips.get_ref((sz)index);
	float width           = ui::measure_text(font, chip.label, size) + pad * 2.0f + ai_panel_pxf(12.0f);
	return { .x = x, .y = chips.y, .width = width, .height = ai_panel_pxf(18.0f) };
}

fn Rect ai_panel_chip_add_rect(Rect chips, int which)
{
	float row_y = chips.y + ai_panel_pxf(21.0f);
	float gap   = ai_panel_pxf(3.0f);
	float width = (chips.width - gap * 3.0f) / 4.0f;
	if (width < ai_panel_pxf(30.0f)) width = ai_panel_pxf(30.0f);
	return { .x = chips.x + (float)which * (width + gap), .y = row_y, .width = width, .height = ai_panel_pxf(18.0f) };
}

fn void ai_panel_layout_selector_slots(
	AiPanelLayout* l,
	ai::AiPanelSession* session,
	float left_x,
	float left_width,
	float y,
	float height,
	float gap
)
{
	String[4] labels = { "-", "-", "", "" };
	bool[4] present  = { true, true, false, false };
	if (session != null && session.mode == ai::AiPanelMode.AGENT)
	{
		labels[0] = ai_session_selector_a(session);
		labels[1] = ai_session_selector_b(session);
		if (ai::acp_config_options_find_mode(&session.config_options) != null)
		{
			labels[2] = ai_session_selector_c(session);
			present[2] = true;
		}
		if (ai::acp_config_options_find_variant(&session.config_options) != null)
		{
			labels[3] = ai_session_selector_d(session);
			present[3] = true;
		}
	}
	else if (session != null)
	{
		labels[0] = ai_session_selector_a(session);
		labels[1] = ai_session_selector_b(session);
	}
	int count = 0;
	for (int i = 0; i < 4; i++)
	{
		if (present[i]) count++;
	}
	if (count <= 0 || left_width <= 0.0f) return;
	RLFont font      = ui::font();
	float label_size = (float)ai_panel_tpx(ui::TYPE_MICRO);
	float pad        = ai_panel_pxf(2.0f);
	float dots_w     = ui::measure_text(font, "...", label_size);
	if (dots_w <= 0.0f) dots_w = label_size * 1.8f;
	float min_slot = dots_w + pad * 2.0f;
	float[4] desired;
	float[4] widths;
	float total    = 0.0f;
	for (int i = 0; i < 4; i++)
	{
		desired[i] = 0.0f;
		widths[i] = 0.0f;
		if (!present[i]) continue;
		float wanted = ui::measure_text(font, labels[i], label_size) + pad * 2.0f;
		if (wanted < min_slot) wanted = min_slot;
		desired[i] = wanted;
		total += wanted;
	}
	float available = math::max(0.0f, left_width - gap * (float)(count - 1));
	if (total <= available)
	{
		for (int i = 0; i < 4; i++)
		{
			if (present[i]) widths[i] = desired[i];
		}
	}
	else
	{
		float min_w = math::min(min_slot, available / (float)count);
		float scale = total > 0.0f ? available / total : 0.0f;
		float sum   = 0.0f;
		for (int i = 0; i < 4; i++)
		{
			if (!present[i]) continue;
			widths[i] = desired[i] * scale;
			if (widths[i] < min_w) widths[i] = min_w;
			sum += widths[i];
		}
		int guard = 0;
		while (sum > available + 0.01f && guard < 8)
		{
			int widest = -1;
			for (int i = 0; i < 4; i++)
			{
				if (!present[i]) continue;
				if (widest < 0 || widths[i] > widths[widest]) widest = i;
			}
			if (widest < 0) break;
			float reducible = widths[widest] - min_w;
			if (reducible <= 0.0f) break;
			float excess = sum - available;
			float cut    = excess < reducible ? excess : reducible;
			widths[widest] -= cut;
			sum -= cut;
			guard++;
		}
	}
	float x = left_x;
	for (int i = 0; i < 4; i++)
	{
		if (!present[i]) continue;
		Rect rect = { .x = x, .y = y, .width = widths[i], .height = height };
		if (i == 0)
		{
			l.selector_a = rect;
		}
		else if (i == 1)
		{
			l.selector_b = rect;
		}
		else if (i == 2)
		{
			l.selector_c = rect;
		}
		else
		{
			l.selector_d = rect;
		}
		x += widths[i] + gap;
	}
}

fn Rect ai_panel_diff_file_rect(Rect diff, int index, int count)
{
	float top = diff.y + ai_panel_pxf(20.0f);
	if (count <= 0) return { };
	float width = (diff.width - ai_panel_pxf(4.0f) * 3.0f - (float)(count - 1) * ai_panel_pxf(3.0f)) / (float)count;
	if (width < ai_panel_pxf(52.0f)) width = ai_panel_pxf(52.0f);
	return {
		.x = diff.x + ai_panel_pxf(4.0f) + (float)index * (width + ai_panel_pxf(3.0f)),
		.y = top,
		.width = width,
		.height = ai_panel_pxf(18.0f)
	};
}

fn Rect ai_panel_context_menu_rect(App* app, ai::AiPanel* panel, AiPanelLayout* layout, AiPanelMenuSpec* spec_out)
{
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (spec_out != null) *spec_out = spec;
	if (spec.count <= 0) return { };
	float row_h      = ai_panel_pxf(24.0f);
	float pad_x      = ai_panel_pxf(10.0f);
	float pad_y      = ai_panel_pxf(4.0f);
	float label_size = (float)ai_panel_tpx(ui::TYPE_CAPTION);
	float width      = ai_panel_pxf(140.0f);
	RLFont font      = ui::font();
	for (int i = 0; i < spec.count; i++)
	{
		float w = ui::measure_text(font, spec.labels[i], label_size) + pad_x * 2.0f;
		if (w > width) width = w;
	}
	float max_width = math::max(ai_panel_pxf(80.0f), layout.panel.width - ai_panel_pxf(8.0f));
	if (width > max_width) width = max_width;
	float height = (float)spec.count * row_h + pad_y * 2.0f;
	float x      = panel.context_menu_x;
	float y      = panel.context_menu_y;
	if (x + width > layout.panel.x + layout.panel.width - ai_panel_pxf(2.0f))
	{
		x = layout.panel.x + layout.panel.width - ai_panel_pxf(2.0f) - width;
	}
	if (y + height > layout.panel.y + layout.panel.height - ai_panel_pxf(2.0f))
	{
		y = layout.panel.y + layout.panel.height - ai_panel_pxf(2.0f) - height;
	}
	if (x < layout.panel.x + ai_panel_pxf(2.0f)) x = layout.panel.x + ai_panel_pxf(2.0f);
	if (y < layout.panel.y + ai_panel_pxf(2.0f)) y = layout.panel.y + ai_panel_pxf(2.0f);
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect ai_panel_menu_row_rect(Rect menu, int index)
{
	return ui::menu_list_row_rect(menu, index, ai_panel_pxf(4.0f), ai_panel_pxf(24.0f), ai_panel_pxf(2.0f));
}

fn int ai_panel_chooser_visible_rows(int count)
{
	return ui::overlay_visible_rows(count, AI_PANEL_CHOOSER_MAX_VISIBLE);
}

fn void ai_panel_chooser_sync_scroll(ai::AiPanel* panel, int count)
{
	if (!panel) return;
	ui::OverlayList list = {
		.row_height = ai_panel_pxf(30.0f),
		.count = count,
		.selected = panel.chooser_selected,
		.scroll = panel.chooser_scroll,
		.max_visible = AI_PANEL_CHOOSER_MAX_VISIBLE,
	};
	list.clamp();
	panel.chooser_selected = list.selected;
	panel.chooser_scroll = list.scroll;
}

fn float ai_panel_chooser_filter_height(ai::AiPanelChooserKind kind)
{
	return ai_panel_chooser_filterable(kind) ? ai_panel_pxf(24.0f) : 0.0f;
}

fn Rect ai_panel_chooser_filter_rect(Rect popup, ai::AiPanelChooserKind kind)
{
	if (!ai_panel_chooser_filterable(kind)) return { };
	return {
		.x = popup.x + ai_panel_pxf(4.0f),
		.y = popup.y + ai_panel_pxf(21.0f),
		.width = math::max(0.0f, popup.width - ai_panel_pxf(8.0f)),
		.height = ai_panel_pxf(19.0f),
	};
}

fn Rect ai_panel_chooser_rect(App* app, AiPanelLayout* layout, int count)
{
	ai::AiPanel* panel = app.ai_panel;
	Rect anchor        = layout.selector;
	if (panel.chooser_kind == ai::AiPanelChooserKind.CONTEXT) anchor = layout.chips;
	float pad   = ai_panel_pxf(3.0f);
	float width = layout.selector.width;
	float x     = anchor.x;
	if (x + width > layout.panel.x + layout.panel.width - ai_panel_pxf(4.0f))
	{
		x = layout.panel.x + layout.panel.width - ai_panel_pxf(4.0f) - width;
	}
	if (x < layout.panel.x + ai_panel_pxf(4.0f)) x = layout.panel.x + ai_panel_pxf(4.0f);
	int visible    = ai_panel_chooser_visible_rows(count);
	float title_h  = ai_panel_pxf(20.0f);
	float filter_h = ai_panel_chooser_filter_height(panel.chooser_kind);
	float row_h    = ai_panel_pxf(30.0f);
	float height   = title_h + filter_h + (float)visible * row_h + ai_panel_pxf(6.0f);
	float y        = anchor.y + anchor.height + pad;
	if (y + height > layout.panel.y + layout.panel.height - ai_panel_pxf(4.0f))
	{
		y = anchor.y - height - pad;
	}
	if (y < layout.panel.y + ai_panel_pxf(4.0f)) y = layout.panel.y + ai_panel_pxf(4.0f);
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect ai_panel_chooser_row_rect(Rect popup, int visible_index, ai::AiPanelChooserKind kind)
{
	float title_h  = ai_panel_pxf(20.0f);
	float filter_h = ai_panel_chooser_filter_height(kind);
	float row_h    = ai_panel_pxf(30.0f);
	ui::OverlayList list = {
		.viewport = {
			.x = popup.x,
			.y = popup.y + title_h + filter_h,
			.width = popup.width,
			.height = row_h,
		},
		.row_height = row_h,
		.count = 1,
		.max_visible = 1,
	};
	return list.row_rect(visible_index, ai_panel_pxf(3.0f));
}

fn ui::OverlayList ai_panel_chooser_overlay_list(Rect popup, ai::AiPanelChooserKind kind, int count)
{
	float title_h  = ai_panel_pxf(20.0f);
	float filter_h = ai_panel_chooser_filter_height(kind);
	float row_h    = ai_panel_pxf(30.0f);
	int visible    = ai_panel_chooser_visible_rows(count);
	ui::OverlayList list = ui::overlay_list(
		{
			.x = popup.x,
			.y = popup.y + title_h + filter_h,
			.width = popup.width,
			.height = (float)visible * row_h,
		},
		row_h,
		count,
		AI_PANEL_CHOOSER_MAX_VISIBLE
	);
	return list;
}

fn void ai_panel_slash_sync_scroll(ai::AiPanel* panel, int count)
{
	if (!panel) return;
	ui::OverlayList list = {
		.row_height = ai_panel_pxf(32.0f),
		.count = count,
		.selected = panel.slash_selected,
		.scroll = panel.slash_scroll,
		.max_visible = AI_PANEL_SLASH_MAX_VISIBLE,
	};
	list.clamp();
	panel.slash_selected = list.selected;
	panel.slash_scroll = list.scroll;
}

fn void ai_panel_slash_scroll_by(ai::AiPanel* panel, int count, int delta)
{
	if (!panel) return;
	ui::OverlayList list = {
		.row_height = ai_panel_pxf(32.0f),
		.count = count,
		.scroll = panel.slash_scroll,
		.max_visible = AI_PANEL_SLASH_MAX_VISIBLE,
	};
	list.scroll_view(delta);
	panel.slash_scroll = list.scroll;
}

fn Rect ai_panel_slash_popup_rect(AiPanelLayout* layout, int count)
{
	int visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	if (visible < 1) visible = 1;
	float row_h  = ai_panel_pxf(32.0f);
	float pad    = ai_panel_pxf(2.0f);
	float height = (float)visible * row_h + pad * 2.0f;
	float width  = layout.input.width;
	float x      = layout.input.x;
	float y      = layout.input.y - height - ai_panel_pxf(2.0f);
	if (y < layout.panel.y + ai_panel_pxf(4.0f)) y = layout.panel.y + ai_panel_pxf(4.0f);
	if (y + height > layout.panel.y + layout.panel.height - ai_panel_pxf(4.0f))
	{
		y = layout.panel.y + layout.panel.height - ai_panel_pxf(4.0f) - height;
	}
	return { .x = x, .y = y, .width = width, .height = height };
}

fn ui::OverlayList ai_panel_slash_overlay_list(Rect popup, int count)
{
	float row_h = ai_panel_pxf(32.0f);
	float pad   = ai_panel_pxf(2.0f);
	int visible = ui::overlay_visible_rows(count, AI_PANEL_SLASH_MAX_VISIBLE);
	ui::OverlayList list = ui::overlay_list(
		{
			.x = popup.x,
			.y = popup.y + pad,
			.width = popup.width,
			.height = (float)visible * row_h,
		},
		row_h,
		count,
		AI_PANEL_SLASH_MAX_VISIBLE
	);
	return list;
}

fn Rect ai_panel_slash_row_rect(Rect popup, int visible_index)
{
	ui::OverlayList list = {
		.viewport = {
			.x = popup.x,
			.y = popup.y + ai_panel_pxf(2.0f),
			.width = popup.width,
			.height = ai_panel_pxf(32.0f),
		},
		.row_height = ai_panel_pxf(32.0f),
		.count = 1,
		.max_visible = 1,
	};
	return list.row_rect(visible_index, ai_panel_pxf(2.0f));
}

fn bool ai_panel_chooser_wheel(
	ai::AiPanel* panel,
	Rect popup,
	ai::AiPanelChooserKind kind,
	int count,
	Vec2 mouse,
	float wheel
)
{
	if (!panel || count <= 0 || wheel == 0.0f) return false;
	ui::OverlayList list = ai_panel_chooser_overlay_list(popup, kind, count);
	list.selected = panel.chooser_selected;
	list.scroll = panel.chooser_scroll;
	list.wheel_accum = panel.chooser_wheel_accum;
	bool stepped = list.handle_wheel(mouse, wheel, 1);
	panel.chooser_wheel_accum = list.wheel_accum;
	if (!stepped) return false;
	panel.chooser_selected = list.selected;
	panel.chooser_scroll = list.scroll;
	return true;
}

fn bool ai_panel_slash_wheel(ai::AiPanel* panel, Rect popup, int count, Vec2 mouse, float wheel)
{
	if (!panel || count <= 0 || wheel == 0.0f) return false;
	ui::OverlayList list = ai_panel_slash_overlay_list(popup, count);
	list.selected = panel.slash_selected;
	list.scroll = panel.slash_scroll;
	list.wheel_accum = panel.slash_wheel_accum;
	bool stepped = list.handle_wheel(mouse, wheel, 1);
	panel.slash_wheel_accum = list.wheel_accum;
	if (!stepped) return false;
	panel.slash_scroll = list.scroll;
	return true;
}