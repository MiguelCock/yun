module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;

const float AI_PANEL_WIDTH              = 392.0f;
const float AI_PANEL_MIN_WIDTH          = 280.0f;
const float AI_PANEL_PAD                = 8.0f;
const float AI_PANEL_HEADER_H           = 32.0f;
const float AI_PANEL_SELECTOR_H         = 26.0f;
const float AI_PANEL_TABS_H             = 28.0f;
const float AI_PANEL_CHIPS_H            = 44.0f;
const float AI_PANEL_PERMISSION_H       = 156.0f;
const float AI_PANEL_FOOTER_H           = 120.0f;
const float AI_PANEL_DIFF_FOOTER_H      = 34.0f;
const float AI_PANEL_STATUS_H           = 20.0f;
const int AI_PANEL_TRANSCRIPT_MAX_LINES = 4000;

struct AiLineSpan
{
	usz start;
	usz len;
}

struct AiPanelLayout
{
	Rect panel;
	Rect header;
	Rect new_button;
	Rect close_button;
	Rect diff_button;
	Rect selector;
	Rect mode_button;
	Rect selector_a;
	Rect selector_b;
	Rect tabs;
	Rect tab_new;
	Rect chips;
	Rect body;
	Rect permission;
	Rect perm_allow_once;
	Rect perm_allow_session;
	Rect perm_deny;
	Rect diff;
	Rect input;
	Rect input_buttons;
	Rect send_button;
	Rect stop_button;
	Rect retry_button;
	Rect diff_apply;
	Rect diff_reject;
	Rect diff_undo;
	Rect diff_close;
	Rect status;
}

struct AiDisplayLine
{
	String text;
	RLColor color;
	float size;
}

fn void ai_wrap_spans(Allocator allocator, String text, int max_cols, List{AiLineSpan}* out)
{
	if (max_cols < 1) max_cols = 1;
	usz line_start = 0;
	int cols       = 0;
	usz i          = 0;
	while (i < text.len)
	{
		if (text[i] == '\n')
		{
			out.push({ .start = line_start, .len = i - line_start });
			i++;
			line_start = i;
			cols = 0;
			continue;
		}
		usz next = i + 1;
		if (((int)text[i] & 0xC0) == 0xC0)
		{
			while (next < text.len && (((int)text[next] & 0xC0) == 0x80)) next++;
		}
		int width = text[i] == '\t' ? 4 : 1;
		if (cols + width > max_cols && i > line_start)
		{
			out.push({ .start = line_start, .len = i - line_start });
			line_start = i;
			cols = 0;
			if (text[i] == ' ' || text[i] == '\t')
			{
				i = next;
				line_start = i;
				continue;
			}
		}
		cols += width;
		i = next;
	}
	if (line_start <= text.len) out.push({ .start = line_start, .len = text.len - line_start });
	if (out.len() == 0) out.push({ .start = 0, .len = 0 });
	(void)allocator;
}

fn float ai_panel_char_width(RLFont font, float text_size)
{
	float width = ui::measure_text(font, "M", text_size);
	return width > 0.5f ? width : text_size * 0.6f;
}

fn int ai_panel_cols_for(float width, float char_width)
{
	if (width <= 0.0f || char_width <= 0.0f) return 1;
	int cols = (int)(width / char_width);
	return cols > 0 ? cols : 1;
}

fn Rect ai_panel_panel_rect(App* app)
{
	float screen_w       = (float)rl::get_screen_width();
	float screen_h       = (float)rl::get_screen_height();
	Rect content         = topbar::content_rect();
	float bottom_reserve = 0.0f;
	if (app.console_manager && app.console_manager.visible && app.console_panel)
	{
		bottom_reserve += ui::pxf(app.console_panel.height);
	}
	if (topbar::position() == topbar::TopBarPosition.BOTTOM)
	{
		bottom_reserve += topbar::thickness_for(topbar::TopBarPosition.BOTTOM);
	}
	float area_top = content.y;
	float area_h   = content.height - bottom_reserve;
	if (area_h < 0.0f) area_h = 0.0f;
	float margin    = ui::pxf(AI_PANEL_PAD);
	float width     = ui::pxf(AI_PANEL_WIDTH);
	float max_width = content.width * 0.48f;
	if (width > max_width) width = max_width;
	float min_width = ui::pxf(AI_PANEL_MIN_WIDTH);
	if (width < min_width && content.width >= min_width + margin * 2.0f) width = min_width;
	if (width > content.width - margin * 2.0f) width = content.width - margin * 2.0f;
	if (width < 1.0f) width = 1.0f;
	float x = content.x + content.width - width - margin;
	float y = area_top + margin;
	float h = area_h - margin * 2.0f;
	if (h < 0.0f) h = 0.0f;
	(void)screen_w;
	(void)screen_h;
	return { .x = x, .y = y, .width = width, .height = h };
}

fn Rect ai_inset_rect(Rect r, float left, float top, float right, float bottom)
{
	return {
		.x = r.x + left,
		.y = r.y + top,
		.width = math::max(0.0f, r.width - left - right),
		.height = math::max(0.0f, r.height - top - bottom),
	};
}

fn AiPanelLayout ai_panel_layout(App* app)
{
	AiPanelLayout l = { };
	l.panel = ai_panel_panel_rect(app);
	float pad  = ui::pxf(AI_PANEL_PAD);
	float gap  = ui::pxf(4.0f);
	Rect inner = ai_inset_rect(l.panel, pad, pad, pad, pad);
	l.header = { .x = inner.x, .y = inner.y, .width = inner.width, .height = ui::pxf(AI_PANEL_HEADER_H) };
	float btn = l.header.height - ui::pxf(4.0f);
	l.close_button = {
		.x = l.header.x + l.header.width - btn,
		.y = l.header.y + ui::pxf(2.0f),
		.width = btn,
		.height = btn
	};
	l.new_button = {
		.x = l.close_button.x - btn - ui::pxf(4.0f),
		.y = l.close_button.y,
		.width = btn,
		.height = btn,
	};
	float diff_w = ui::pxf(50.0f);
	l.diff_button = {
		.x = l.new_button.x - diff_w - ui::pxf(4.0f),
		.y = l.new_button.y,
		.width = diff_w,
		.height = btn,
	};
	float y = l.header.y + l.header.height + gap;
	l.selector = { .x = inner.x, .y = y, .width = inner.width, .height = ui::pxf(AI_PANEL_SELECTOR_H) };
	float sel_h  = l.selector.height;
	float mode_w = ui::pxf(70.0f);
	l.mode_button = { .x = l.selector.x, .y = l.selector.y, .width = mode_w, .height = sel_h };
	float rest = math::max(0.0f, l.selector.width - mode_w - ui::pxf(4.0f));
	l.selector_a = {
		.x = l.selector.x + mode_w + ui::pxf(4.0f),
		.y = l.selector.y,
		.width = rest,
		.height = sel_h,
	};
	l.selector_b = l.selector_a;
	y += l.selector.height + gap;
	l.tabs = { .x = inner.x, .y = y, .width = inner.width, .height = ui::pxf(AI_PANEL_TABS_H) };
	l.tab_new = {
		.x = l.tabs.x + l.tabs.width - ui::pxf(26.0f),
		.y = l.tabs.y,
		.width = ui::pxf(26.0f),
		.height = l.tabs.height,
	};
	y += l.tabs.height + gap;
	l.chips = { .x = inner.x, .y = y, .width = inner.width, .height = ui::pxf(AI_PANEL_CHIPS_H) };
	y += l.chips.height + gap;
	float footer_h = ui::pxf(
		app.ai_panel && app.ai_panel.show_diff
			? AI_PANEL_DIFF_FOOTER_H + AI_PANEL_STATUS_H
			: AI_PANEL_FOOTER_H + AI_PANEL_STATUS_H
	);
	float bottom_y = inner.y + inner.height;
	l.status = {
		.x = inner.x,
		.y = bottom_y - ui::pxf(AI_PANEL_STATUS_H),
		.width = inner.width,
		.height = ui::pxf(AI_PANEL_STATUS_H),
	};
	float perm_h = 0.0f;
	if (app.ai_panel && app.ai_panel.permissions.len() > 0) perm_h = ui::pxf(AI_PANEL_PERMISSION_H);
	float body_bottom = l.status.y - footer_h - (perm_h > 0.0f ? perm_h + gap : 0.0f);
	if (body_bottom < y) body_bottom = y;
	l.body = { .x = inner.x, .y = y, .width = inner.width, .height = body_bottom - y };
	if (app.ai_panel && app.ai_panel.show_diff)
	{
		l.diff = l.body;
		float bw = (l.selector.width - ui::pxf(6.0f) * 3.0f) / 4.0f;
		if (bw < ui::pxf(40.0f)) bw = ui::pxf(40.0f);
		float by = l.status.y - ui::pxf(AI_PANEL_DIFF_FOOTER_H);
		l.diff_apply = { .x = inner.x, .y = by + ui::pxf(3.0f), .width = bw, .height = ui::pxf(26.0f) };
		l.diff_reject = {
			.x = l.diff_apply.x + bw + ui::pxf(2.0f),
			.y = l.diff_apply.y,
			.width = bw,
			.height = ui::pxf(26.0f)
		};
		l.diff_undo = {
			.x = l.diff_reject.x + bw + ui::pxf(2.0f),
			.y = l.diff_apply.y,
			.width = bw,
			.height = ui::pxf(26.0f)
		};
		l.diff_close = {
			.x = l.diff_undo.x + bw + ui::pxf(2.0f),
			.y = l.diff_apply.y,
			.width = bw,
			.height = ui::pxf(26.0f)
		};
	}
	else
	{
		float input_h   = ui::pxf(76.0f);
		float buttons_h = ui::pxf(30.0f);
		l.input_buttons = {
			.x = inner.x,
			.y = l.status.y - ui::pxf(AI_PANEL_STATUS_H) - buttons_h,
			.width = inner.width,
			.height = buttons_h,
		};
		l.input = {
			.x = inner.x,
			.y = l.input_buttons.y - input_h - gap,
			.width = inner.width,
			.height = input_h,
		};
		float bw = ui::pxf(70.0f);
		l.send_button = { .x = inner.x, .y = l.input_buttons.y + ui::pxf(3.0f), .width = bw, .height = ui::pxf(24.0f) };
		l.stop_button = {
			.x = l.send_button.x + bw + ui::pxf(4.0f),
			.y = l.send_button.y,
			.width = bw,
			.height = ui::pxf(24.0f)
		};
		l.retry_button = {
			.x = l.stop_button.x + bw + ui::pxf(4.0f),
			.y = l.send_button.y,
			.width = bw,
			.height = ui::pxf(24.0f)
		};
	}
	if (perm_h > 0.0f)
	{
		float perm_y = l.body.y + l.body.height + gap;
		l.permission = { .x = inner.x, .y = perm_y, .width = inner.width, .height = perm_h };
		float pw = (l.permission.width - ui::pxf(6.0f) * 3.0f) / 3.0f;
		float py = l.permission.y + l.permission.height - ui::pxf(28.0f);
		l.perm_allow_once = {
			.x = l.permission.x + ui::pxf(6.0f),
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(23.0f)
		};
		l.perm_allow_session = {
			.x = l.perm_allow_once.x + pw,
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(23.0f)
		};
		l.perm_deny = {
			.x = l.perm_allow_session.x + pw,
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(23.0f)
		};
	}
	return l;
}

fn float ai_panel_tab_width(Rect tabs, Rect tab_new, int count)
{
	if (count <= 0) return 0.0f;
	float available = math::max(0.0f, tabs.width - tab_new.width - ui::pxf(6.0f));
	float gap       = ui::pxf(3.0f);
	float width     = (available - gap * (float)(count > 0 ? count - 1 : 0)) / (float)count;
	if (width > ui::pxf(126.0f)) width = ui::pxf(126.0f);
	if (width < ui::pxf(46.0f)) width = ui::pxf(46.0f);
	return width;
}

fn int ai_panel_tab_visible_count(Rect tabs, Rect tab_new, int count)
{
	if (count <= 0) return 0;
	float available = math::max(0.0f, tabs.width - tab_new.width - ui::pxf(6.0f));
	float gap       = ui::pxf(3.0f);
	float width     = ai_panel_tab_width(tabs, tab_new, count);
	int visible     = (int)((available + gap) / (width + gap));
	if (visible < 1) visible = 1;
	if (visible > count) visible = count;
	return visible;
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
	int max_first = count - visible;
	if (max_first < 0) max_first = 0;
	if (panel.tabs_scroll > max_first) panel.tabs_scroll = max_first;
	if (panel.tabs_scroll < 0) panel.tabs_scroll = 0;
}

fn Rect ai_panel_tab_rect(Rect tabs, Rect tab_new, int index, int count, int first)
{
	if (count <= 0 || index < first) return { };
	float available = math::max(0.0f, tabs.width - tab_new.width - ui::pxf(6.0f));
	float gap       = ui::pxf(3.0f);
	float width     = ai_panel_tab_width(tabs, tab_new, count);
	float x         = tabs.x + (float)(index - first) * (width + gap);
	if (x + width > tabs.x + available + 0.5f) return { };
	return { .x = x, .y = tabs.y + ui::pxf(1.0f), .width = width, .height = tabs.height - ui::pxf(2.0f) };
}

fn Rect ai_panel_chip_rect(Rect chips, RLFont font, ai::AiPanelSession* session, int index)
{
	if (!session || index < 0 || index >= (int)session.chips.len()) return { };
	float size = (float)ui::tpx(11);
	float pad  = ui::pxf(6.0f);
	float gap  = ui::pxf(4.0f);
	float x    = chips.x;
	for (int i = 0; i < index; i++)
	{
		ai::AiPanelChip* chip = session.chips.get_ref((sz)i);
		x += ui::measure_text(font, chip.label, size) + pad * 2.0f + gap;
	}
	ai::AiPanelChip* chip = session.chips.get_ref((sz)index);
	float width           = ui::measure_text(font, chip.label, size) + pad * 2.0f + ui::pxf(12.0f);
	return { .x = x, .y = chips.y, .width = width, .height = ui::pxf(20.0f) };
}

fn Rect ai_panel_chip_add_rect(Rect chips, int which)
{
	float row_y = chips.y + ui::pxf(23.0f);
	float gap   = ui::pxf(4.0f);
	float width = (chips.width - gap * 3.0f) / 4.0f;
	if (width < ui::pxf(30.0f)) width = ui::pxf(30.0f);
	return { .x = chips.x + (float)which * (width + gap), .y = row_y, .width = width, .height = ui::pxf(19.0f) };
}

fn Rect ai_panel_diff_file_rect(Rect diff, int index, int count)
{
	float top = diff.y + ui::pxf(28.0f);
	if (count <= 0) return { };
	float width = (diff.width - ui::pxf(4.0f) * 3.0f - (float)(count - 1) * ui::pxf(3.0f)) / (float)count;
	if (width < ui::pxf(52.0f)) width = ui::pxf(52.0f);
	return {
		.x = diff.x + ui::pxf(4.0f) + (float)index * (width + ui::pxf(3.0f)),
		.y = top,
		.width = width,
		.height = ui::pxf(20.0f)
	};
}

fn void ai_draw_button(RLFont font, Rect r, String label, bool enabled, bool selected = false)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	ui::ControlState state = ui::control_state_full(
		r,
		rl::get_mouse_position(),
		rl::is_mouse_button_down(rl::RLMouseButton.LEFT),
		enabled,
		false,
		selected,
		selected
	);
	ui::ButtonStyle style = ui::button_style();
	ui::Control control   = { .state = state };
	reason_draw_button(font, r, label, (float)ui::tpx(12), control, style);
}

fn void reason_draw_button(
	RLFont font,
	Rect r,
	String label,
	float text_size,
	ui::Control control,
	ui::ButtonStyle style
)
{
	ui::button_draw(font, r, label, text_size, control.state, style);
	if (control.state != ui::ControlState.DISABLED && ui::pointer_in(r, rl::get_mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn void ai_draw_chip_button(RLFont font, Rect r, String label, bool active, bool enabled)
{
	ui::ChipStyle style = ui::chip_style();
	ui::ControlState state = ui::control_state_full(
		r,
		rl::get_mouse_position(),
		rl::is_mouse_button_down(rl::RLMouseButton.LEFT),
		enabled,
		false,
		active,
		active
	);
	ui::chip_draw(font, r, label, (float)ui::tpx(11), state, style);
	if (enabled && ui::pointer_in(r, rl::get_mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn String ai_session_mode_label(ai::AiPanelSession* session)
{
	return session && session.mode == ai::AiPanelMode.MODEL ? "Model" : "Agent";
}

fn String ai_session_selector_a(ai::AiPanelSession* session)
{
	if (!session) return "";
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		String name = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
		if (name.len == 0) return "Agent: (not configured)";
		return string::format(tmem, "Agent: %s", name);
	}
	String name = session.provider_name.len > 0 ? session.provider_name : session.provider_id;
	if (name.len == 0) return "Provider: (not configured)";
	return string::format(tmem, "Provider: %s", name);
}

fn String ai_session_selector_b(ai::AiPanelSession* session)
{
	if (!session) return "";
	if (session.mode == ai::AiPanelMode.AGENT) return "";
	if (session.model_id.len == 0) return "Model: (not configured)";
	return string::format(tmem, "Model: %s", session.model_id);
}

fn void ai_panel_draw_header(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	ui::panel_header_surface(layout.header, style);
	rl::draw_rectangle_rec(
		{
			.x = layout.header.x,
			.y = layout.header.y + layout.header.height - 1.0f,
			.width = layout.header.width,
			.height = 1.0f,
		},
		style.separator
	);
	float title_size    = (float)ui::tpx(14);
	float pad           = ui::pxf(8.0f);
	float title_y       = layout.header.y + (layout.header.height - title_size) * 0.5f;
	RLColor title_color = theme::ensure_contrast(t.header_text, t.header_bg, 4.5f);
	float title_room    = math::max(0.0f, layout.diff_button.x - layout.header.x - pad - ui::pxf(4.0f));
	ui::text_draw_elided(font, "AI ASSISTANT", layout.header.x + pad, title_y, title_size, title_room, title_color);
	ai_draw_button(font, layout.new_button, "+", app.ai && app.ai.enabled(), false);
	ai_draw_button(font, layout.close_button, "x", true, false);
	bool has_proposals = app.ai_panel && app.ai_panel.proposals.len() > 0;
	String diff_label  = has_proposals
		? string::format(tmem, "Diff %d", (long)(app.ai_panel ? app.ai_panel.proposals.len() : 0))
		: "Diff";
	ai_draw_button(
		font,
		layout.diff_button,
		diff_label,
		has_proposals && app.ai && app.ai.enabled(),
		app.ai_panel && app.ai_panel.show_diff
	);
	if (!session || !app.ai || !app.ai.enabled()) return;
	Rect selector = layout.selector;
	ui::rounded_rect(selector, ui::row_radius(), t.panel_field);
	ai_draw_button(
		font,
		layout.mode_button,
		ai_session_mode_label(session),
		true,
		session.mode == ai::AiPanelMode.AGENT
	);
	float rest  = math::max(0.0f, selector.width - layout.mode_button.width - ui::pxf(4.0f));
	Rect a_rect = layout.selector_a;
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		a_rect.width = rest;
		ai_draw_button(font, a_rect, ai_session_selector_a(session), true, false);
	}
	else
	{
		a_rect.width = (rest - ui::pxf(3.0f)) * 0.52f;
		Rect b_rect = a_rect;
		b_rect.x = a_rect.x + a_rect.width + ui::pxf(3.0f);
		b_rect.width = rest - a_rect.width - ui::pxf(3.0f);
		ai_draw_button(font, a_rect, ai_session_selector_a(session), true, false);
		ai_draw_button(font, b_rect, ai_session_selector_b(session), true, false);
	}
}

fn void ai_panel_draw_tabs(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel         = app.ai_panel;
	Theme* t                   = theme::current();
	int count                  = (int)panel.sessions.len();
	ui::ListRowStyle row_style = ui::list_row_style();
	ai_panel_tabs_update_scroll(panel, layout);
	int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, count);
	for (int i = panel.tabs_scroll; i < count && i < panel.tabs_scroll + visible; i++)
	{
		Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, count, panel.tabs_scroll);
		if (tab.width <= 0.0f) break;
		ai::AiPanelSession* session = panel.session_at(i);
		bool selected               = i == panel.selected_session;
		ui::ControlState state = ui::control_state_full(
			tab,
			rl::get_mouse_position(),
			rl::is_mouse_button_down(rl::RLMouseButton.LEFT),
			true,
			false,
			selected,
			selected
		);
		RLColor fill = ui::list_row_fill(state, row_style);
		if (fill[3] != 0) ui::row(tab, fill);
		if (selected)
		{
			RLColor ring = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
			ui::rounded_rect_lines(tab, ui::row_radius(), 1.0f, ring);
		}
		String raw_title = session ? session.title : "";
		String title     = ai_panel_sanitize_line(tmem, raw_title);
		RLColor color    = ui::list_row_text_color(state, row_style);
		ui::text_draw_elided(
			font,
			title,
			tab.x + ui::pxf(6.0f),
			tab.y + ui::pxf(5.0f),
			(float)ui::tpx(11),
			tab.width - ui::pxf(12.0f),
			color
		);
	}
	ai_draw_button(font, layout.tab_new, "+", app.ai && app.ai.enabled(), false);
}

fn void ai_panel_draw_chips(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t = theme::current();
	ui::rounded_rect(layout.chips, ui::row_radius(), t.panel_bg_alt);
	if (session != null)
	{
		rl::begin_scissor_mode((int)layout.chips.x, (int)layout.chips.y, (int)layout.chips.width, (int)ui::pxf(21.0f));
		for (int i = 0; i < (int)session.chips.len(); i++)
		{
			Rect chip = ai_panel_chip_rect(layout.chips, font, session, i);
			if (chip.x >= layout.chips.x + layout.chips.width) break;
			ai_draw_chip_button(font, chip, session.chips.get((sz)i).label, false, true);
			ui::text_draw_elided(
				font,
				"x",
				chip.x + chip.width - ui::pxf(12.0f),
				chip.y + ui::pxf(4.0f),
				(float)ui::tpx(11),
				ui::pxf(10.0f),
				t.panel_dim
			);
		}
		rl::end_scissor_mode();
	}
	String[4] labels = { "+ File", "+ Selection", "+ Diagnostics", "+ Open" };
	for (int i = 0; i < 4; i++)
	{
		Rect r = ai_panel_chip_add_rect(layout.chips, i);
		ai_draw_chip_button(font, r, labels[i], false, session != null);
	}
}

fn void ai_panel_draw(App* app, RLFont font)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelLayout layout = ai_panel_layout(app);
	if (layout.panel.width <= 1.0f || layout.panel.height <= 1.0f) return;
	@pool()
	{
		Theme* t             = theme::current();
		ui::PanelStyle style = ui::panel_style();
		style.shadow_enabled = true;
		ui::panel_draw(layout.panel, style);
		if (panel.focused)
		{
			ui::rounded_rect_lines(layout.panel, style.radius, 1.0f, t.focus_ring);
		}
		ai::AiPanelSession* session = panel.active_session();
		bool enabled                = app.ai != null && app.ai.enabled();
		ai_panel_draw_header(app, &layout, font, session);
		ai_panel_draw_tabs(app, &layout, font);
		ai_panel_draw_chips(app, &layout, font, session);
		if (!enabled)
		{
			ai_panel_draw_disabled_hint(app, &layout, font);
		}
		else if (panel.show_diff && panel.active_proposal() != null)
		{
			ai_panel_draw_diff(app, &layout, font);
		}
		else
		{
			ai_panel_draw_transcript(app, &layout, font, session);
		}
		if (enabled) ai_panel_draw_permission(app, &layout, font);
		ai_panel_draw_footer(app, &layout, font, session, enabled);
	};
}

fn bool ai_panel_contains_screen(App* app, RLVector2 point)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	return ui::pointer_in(layout.panel, point);
}