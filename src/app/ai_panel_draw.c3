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
const float AI_PANEL_PAD                = 4.0f;
const float AI_PANEL_HEADER_H           = 28.0f;
const float AI_PANEL_SELECTOR_H         = 24.0f;
const float AI_PANEL_TABS_H             = 26.0f;
const float AI_PANEL_CHIPS_H            = 40.0f;
const float AI_PANEL_PERMISSION_H       = 150.0f;
const float AI_PANEL_DIFF_FOOTER_H      = 28.0f;
const float AI_PANEL_STATUS_H           = 18.0f;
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
	Rect close_button;
	Rect diff_button;
	Rect selector;
	Rect selector_a;
	Rect selector_b;
	Rect selector_c;
	Rect selector_d;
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

fn bool ai_panel_status_visible(ai::AiPanelSession* session, bool enabled)
{
	if (!enabled) return true;
	if (!session) return false;
	if (session.status.len > 0 || session.streaming) return true;
	return ai::ai_panel_session_has_usage(session);
}

fn AiPanelLayout ai_panel_layout(App* app)
{
	AiPanelLayout l = { };
	l.panel = ai_panel_panel_rect(app);
	float pad  = ui::pxf(AI_PANEL_PAD);
	float gap  = ui::pxf(2.0f);
	Rect inner = ai_inset_rect(l.panel, pad, pad, pad, pad);
	l.header = { .x = inner.x, .y = inner.y, .width = inner.width, .height = ui::pxf(AI_PANEL_HEADER_H) };
	float btn = math::max(ui::pxf(18.0f), l.header.height - ui::pxf(2.0f));
	l.close_button = {
		.x = l.header.x + l.header.width - btn,
		.y = l.header.y + ui::pxf(1.0f),
		.width = btn,
		.height = btn
	};
	float diff_w = ui::pxf(50.0f);
	l.diff_button = {
		.x = l.close_button.x - diff_w - ui::pxf(3.0f),
		.y = l.close_button.y,
		.width = diff_w,
		.height = btn,
	};
	float y          = l.header.y + l.header.height + gap;
	float sel_h      = ui::pxf(AI_PANEL_SELECTOR_H);
	float selector_h = sel_h * 2.0f + gap;
	l.selector = { .x = inner.x, .y = y, .width = inner.width, .height = selector_h };
	ai::AiPanelSession* session = app.ai_panel ? app.ai_panel.active_session() : null;
	if (session != null && session.mode == ai::AiPanelMode.AGENT)
	{
		bool has_mode    = ai::acp_config_options_find_mode(&session.config_options) != null;
		bool has_variant = ai::acp_config_options_find_variant(&session.config_options) != null;
		float row1_split = math::max(0.0f, inner.width - gap);
		if (has_mode)
		{
			float a_w = row1_split * 0.55f;
			l.selector_a = {
				.x = l.selector.x,
				.y = l.selector.y,
				.width = a_w,
				.height = sel_h,
			};
			l.selector_c = {
				.x = l.selector_a.x + a_w + gap,
				.y = l.selector.y,
				.width = math::max(1.0f, row1_split - a_w),
				.height = sel_h,
			};
		}
		else
		{
			l.selector_a = {
				.x = l.selector.x,
				.y = l.selector.y,
				.width = l.selector.width,
				.height = sel_h,
			};
		}
		float row2_y = l.selector.y + sel_h + gap;
		if (has_variant)
		{
			float b_w = row1_split * 0.62f;
			l.selector_b = {
				.x = l.selector.x,
				.y = row2_y,
				.width = b_w,
				.height = sel_h,
			};
			l.selector_d = {
				.x = l.selector_b.x + b_w + gap,
				.y = row2_y,
				.width = math::max(1.0f, row1_split - b_w),
				.height = sel_h,
			};
		}
		else
		{
			l.selector_b = {
				.x = l.selector.x,
				.y = row2_y,
				.width = l.selector.width,
				.height = sel_h,
			};
		}
	}
	else
	{
		l.selector_a = {
			.x = l.selector.x,
			.y = l.selector.y,
			.width = l.selector.width,
			.height = sel_h,
		};
		l.selector_b = {
			.x = l.selector.x,
			.y = l.selector.y + sel_h + gap,
			.width = l.selector.width,
			.height = sel_h,
		};
	}
	y += selector_h + gap;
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
	float inner_bottom  = inner.y + inner.height;
	bool enabled        = app.ai != null && app.ai.enabled();
	bool status_visible = ai_panel_status_visible(session, enabled);
	float status_h      = status_visible ? ui::pxf(AI_PANEL_STATUS_H) : 0.0f;
	l.status = {
		.x = inner.x,
		.y = inner_bottom - status_h,
		.width = inner.width,
		.height = status_h,
	};
	float below      = l.status.y - (status_visible ? gap : 0.0f);
	bool show_diff   = app.ai_panel && app.ai_panel.show_diff && app.ai_panel.active_proposal() != null;
	float footer_top = below;
	if (show_diff)
	{
		float diff_footer_h = ui::pxf(AI_PANEL_DIFF_FOOTER_H);
		float by            = below - diff_footer_h;
		float bw            = (l.selector.width - ui::pxf(6.0f) * 3.0f) / 4.0f;
		if (bw < ui::pxf(40.0f)) bw = ui::pxf(40.0f);
		float bh    = ui::pxf(24.0f);
		float btn_y = by + (diff_footer_h - bh) * 0.5f;
		l.diff_apply = { .x = inner.x, .y = btn_y, .width = bw, .height = bh };
		l.diff_reject = { .x = l.diff_apply.x + bw + ui::pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		l.diff_undo = { .x = l.diff_reject.x + bw + ui::pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		l.diff_close = { .x = l.diff_undo.x + bw + ui::pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		footer_top = by;
	}
	else
	{
		float input_h   = ui::pxf(64.0f);
		float buttons_h = ui::pxf(28.0f);
		float input_y   = below - input_h;
		float buttons_y = input_y - gap - buttons_h;
		l.input = { .x = inner.x, .y = input_y, .width = inner.width, .height = input_h };
		l.input_buttons = { .x = inner.x, .y = buttons_y, .width = inner.width, .height = buttons_h };
		float bw = ui::pxf(66.0f);
		if (inner.width < ui::pxf(200.0f)) bw = math::max(ui::pxf(40.0f), (inner.width - gap * 2.0f) / 3.0f);
		float bh    = ui::pxf(24.0f);
		float btn_y = buttons_y + (buttons_h - bh) * 0.5f;
		l.send_button = { .x = inner.x, .y = btn_y, .width = bw, .height = bh };
		l.stop_button = { .x = l.send_button.x + bw + ui::pxf(4.0f), .y = btn_y, .width = bw, .height = bh };
		l.retry_button = { .x = l.stop_button.x + bw + ui::pxf(4.0f), .y = btn_y, .width = bw, .height = bh };
		footer_top = buttons_y;
	}
	float body_bottom = footer_top - gap;
	if (app.ai_panel && app.ai_panel.permissions.len() > 0)
	{
		float perm_h = ui::pxf(AI_PANEL_PERMISSION_H);
		float perm_y = footer_top - gap - perm_h;
		l.permission = { .x = inner.x, .y = perm_y, .width = inner.width, .height = perm_h };
		float pw = (l.permission.width - ui::pxf(6.0f) * 3.0f) / 3.0f;
		float py = l.permission.y + l.permission.height - ui::pxf(26.0f);
		l.perm_allow_once = {
			.x = l.permission.x + ui::pxf(6.0f),
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(22.0f)
		};
		l.perm_allow_session = {
			.x = l.perm_allow_once.x + pw,
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(22.0f)
		};
		l.perm_deny = {
			.x = l.perm_allow_session.x + pw,
			.y = py,
			.width = pw - ui::pxf(8.0f),
			.height = ui::pxf(22.0f)
		};
		body_bottom = perm_y - gap;
	}
	if (body_bottom < y) body_bottom = y;
	l.body = { .x = inner.x, .y = y, .width = inner.width, .height = body_bottom - y };
	if (show_diff) l.diff = l.body;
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
	float pad  = ui::pxf(5.0f);
	float gap  = ui::pxf(3.0f);
	float x    = chips.x;
	for (int i = 0; i < index; i++)
	{
		ai::AiPanelChip* chip = session.chips.get_ref((sz)i);
		x += ui::measure_text(font, chip.label, size) + pad * 2.0f + gap;
	}
	ai::AiPanelChip* chip = session.chips.get_ref((sz)index);
	float width           = ui::measure_text(font, chip.label, size) + pad * 2.0f + ui::pxf(12.0f);
	return { .x = x, .y = chips.y, .width = width, .height = ui::pxf(18.0f) };
}

fn Rect ai_panel_chip_add_rect(Rect chips, int which)
{
	float row_y = chips.y + ui::pxf(21.0f);
	float gap   = ui::pxf(3.0f);
	float width = (chips.width - gap * 3.0f) / 4.0f;
	if (width < ui::pxf(30.0f)) width = ui::pxf(30.0f);
	return { .x = chips.x + (float)which * (width + gap), .y = row_y, .width = width, .height = ui::pxf(18.0f) };
}

fn Rect ai_panel_diff_file_rect(Rect diff, int index, int count)
{
	float top = diff.y + ui::pxf(20.0f);
	if (count <= 0) return { };
	float width = (diff.width - ui::pxf(4.0f) * 3.0f - (float)(count - 1) * ui::pxf(3.0f)) / (float)count;
	if (width < ui::pxf(52.0f)) width = ui::pxf(52.0f);
	return {
		.x = diff.x + ui::pxf(4.0f) + (float)index * (width + ui::pxf(3.0f)),
		.y = top,
		.width = width,
		.height = ui::pxf(18.0f)
	};
}

fn void ai_draw_button(RLFont font, Rect r, String label, bool enabled, bool selected = false, float text_size = 0.0f)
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
	float size            = text_size > 0.0f ? text_size : (float)ui::tpx(12);
	reason_draw_button(font, r, label, size, control, style);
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

fn String ai_session_selector_a(ai::AiPanelSession* session)
{
	if (!session) return "";
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		String name = session.agent_name.len > 0 ? session.agent_name : session.agent_id;
		if (name.len == 0) return "Agent: -";
		String safe = ai_panel_sanitize_line(tmem, name);
		return string::format(tmem, "Agent: %s", safe);
	}
	String name = session.provider_name.len > 0 ? session.provider_name : session.provider_id;
	if (name.len == 0) return "Provider: -";
	String safe = ai_panel_sanitize_line(tmem, name);
	return string::format(tmem, "Provider: %s", safe);
}

fn String ai_session_selector_b(ai::AiPanelSession* session)
{
	if (!session) return "";
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		String value               = session.model_id;
		ai::AcpConfigOption* model = ai::acp_config_options_find_model(&session.config_options);
		if (model != null && model.current_value.len > 0)
		{
			value = model.current_value;
			for (sz i = 0; i < model.values.len(); i++)
			{
				ai::AcpConfigOptionValue item = model.values.get(i);
				if (item.value.compare_to(model.current_value) == 0 && item.name.len > 0)
				{
					value = item.name;
					break;
				}
			}
		}
		if (value.len == 0) return "Model: -";
		String safe = ai_panel_sanitize_line(tmem, value);
		return string::format(tmem, "Model: %s", safe);
	}
	if (session.model_id.len == 0) return "Model: -";
	String safe = ai_panel_sanitize_line(tmem, session.model_id);
	return string::format(tmem, "Model: %s", safe);
}

fn String ai_config_option_display_name(Allocator allocator, ai::AcpConfigOption* option, String fallback)
{
	if (option == null) return fallback;
	String value = option.current_value.len > 0 ? option.current_value : fallback;
	if (value.len == 0) return "-";
	return ai_panel_sanitize_line(allocator, value);
}

fn String ai_session_selector_c(ai::AiPanelSession* session)
{
	if (!session || session.mode != ai::AiPanelMode.AGENT) return "";
	ai::AcpConfigOption* mode = ai::acp_config_options_find_mode(&session.config_options);
	String value              = ai_config_option_display_name(tmem, mode, "build");
	return string::format(tmem, "Mode: %s", value);
}

fn String ai_session_selector_d(ai::AiPanelSession* session)
{
	if (!session || session.mode != ai::AiPanelMode.AGENT) return "";
	ai::AcpConfigOption* variant = ai::acp_config_options_find_variant(&session.config_options);
	bool effort                  = false;
	if (variant != null)
	{
		effort = ai::acp_str_equals_ci(
			variant.id,
			"effort"
		) || ai::acp_str_equals_ci(
			variant.id,
			"thought_level"
		) || ai::acp_str_equals_ci(
			variant.id,
			"reasoning_effort"
		) || ai::acp_str_equals_ci(
			variant.category,
			"effort"
		) || ai::acp_str_equals_ci(
			variant.category,
			"thought_level"
		) || ai::acp_str_equals_ci(variant.category, "reasoning");
	}
	String value = ai_config_option_display_name(tmem, variant, "");
	return string::format(tmem, "%s: %s", effort ? "Effort" : "Variant", value);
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
	float title_size    = (float)ui::tpx(13);
	float pad           = ui::pxf(6.0f);
	float title_y       = layout.header.y + (layout.header.height - title_size) * 0.5f;
	RLColor title_color = theme::ensure_contrast(t.header_text, t.header_bg, 4.5f);
	float title_room    = math::max(0.0f, layout.diff_button.x - layout.header.x - pad - ui::pxf(4.0f));
	ui::text_draw_elided(font, "AGENTS", layout.header.x + pad, title_y, title_size, title_room, title_color);
	ai_draw_button(font, layout.close_button, "x", true, false, (float)ui::tpx(12));
	bool has_proposals = app.ai_panel && app.ai_panel.proposals.len() > 0;
	String diff_label  = has_proposals
		? string::format(tmem, "Diff %d", (long)(app.ai_panel ? app.ai_panel.proposals.len() : 0))
		: "Diff";
	ai_draw_button(
		font,
		layout.diff_button,
		diff_label,
		has_proposals && app.ai && app.ai.enabled(),
		app.ai_panel && app.ai_panel.show_diff,
		(float)ui::tpx(11)
	);
	if (!session || !app.ai || !app.ai.enabled()) return;
	Rect selector = layout.selector;
	ui::rounded_rect(selector, ui::row_radius(), t.panel_field);
	float sel_size = (float)ui::tpx(11);
	ai_draw_button(font, layout.selector_a, ai_session_selector_a(session), true, false, sel_size);
	ai_draw_button(font, layout.selector_b, ai_session_selector_b(session), true, false, sel_size);
	if (session.mode == ai::AiPanelMode.AGENT)
	{
		if (layout.selector_c.width > 0.0f)
		{
			ai_draw_button(font, layout.selector_c, ai_session_selector_c(session), true, false, sel_size);
		}
		if (layout.selector_d.width > 0.0f)
		{
			ai_draw_button(font, layout.selector_d, ai_session_selector_d(session), true, false, sel_size);
		}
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
		if (panel.renaming && session != null && i == panel.rename_session_index)
		{
			ui::TextFieldStyle field_style = ui::text_field_style();
			field_style.padding_x = ui::pxf(4.0f);
			field_style.padding_y = ui::pxf(3.0f);
			ui::TextFieldView view = {
				.text = panel.rename_text,
				.caret = panel.rename_caret,
				.active = true,
			};
			ui::text_field_draw(
				font,
				{
					.x = tab.x + 1.0f,
					.y = tab.y + 1.0f,
					.width = math::max(0.0f, tab.width - 2.0f),
					.height = math::max(0.0f, tab.height - 2.0f),
				},
				view,
				(float)ui::tpx(11),
				ui::ControlState.FOCUSED,
				field_style
			);
			continue;
		}
		String title  = ai_panel_sanitize_line(tmem, raw_title);
		RLColor color = ui::list_row_text_color(state, row_style);
		ui::text_draw_elided(
			font,
			title,
			tab.x + ui::pxf(5.0f),
			tab.y + ui::pxf(4.0f),
			(float)ui::tpx(11),
			tab.width - ui::pxf(10.0f),
			color
		);
	}
	ai_draw_button(font, layout.tab_new, "+", app.ai && app.ai.enabled(), false, (float)ui::tpx(11));
}

fn void ai_panel_draw_chips(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session)
{
	Theme* t = theme::current();
	ui::rounded_rect(layout.chips, ui::row_radius(), t.panel_bg_alt);
	if (session != null)
	{
		rl::begin_scissor_mode((int)layout.chips.x, (int)layout.chips.y, (int)layout.chips.width, (int)ui::pxf(19.0f));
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
		ai_panel_draw_body_surface(layout.body);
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
		ai_panel_draw_popups(app, &layout, font, session, enabled);
	};
}

fn bool ai_panel_contains_screen(App* app, RLVector2 point)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	return ui::pointer_in(layout.panel, point);
}
const int AI_PANEL_MENU_MAX_ITEMS      = 8;
const int AI_PANEL_CHOOSER_MAX_VISIBLE = 6;
const int AI_PANEL_SLASH_MAX_MATCHES   = 96;
const int AI_PANEL_SLASH_MAX_VISIBLE   = 6;
const int AI_SLASH_BUILTIN_COUNT       = 11;

enum AiSlashBuiltin : int
{
	NEW,
	CLEAR,
	MODEL,
	MODE,
	VARIANT,
	AGENT,
	RETRY,
	STOP,
	DIFF,
	CONTEXT,
	HELP,
}

struct AiPanelMenuSpec
{
	String[AI_PANEL_MENU_MAX_ITEMS] labels;
	bool[AI_PANEL_MENU_MAX_ITEMS] enabled;
	int count;
}

struct AiSlashMatch
{
	bool builtin;
	int builtin_id;
	int acp_index;
	String name;
	String input_hint;
	String description;
}

fn String ai_slash_builtin_name(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.NEW:
			return "new";
		case AiSlashBuiltin.CLEAR:
			return "clear";
		case AiSlashBuiltin.MODEL:
			return "model";
		case AiSlashBuiltin.MODE:
			return "mode";
		case AiSlashBuiltin.VARIANT:
			return "variant";
		case AiSlashBuiltin.AGENT:
			return "agent";
		case AiSlashBuiltin.RETRY:
			return "retry";
		case AiSlashBuiltin.STOP:
			return "stop";
		case AiSlashBuiltin.DIFF:
			return "diff";
		case AiSlashBuiltin.CONTEXT:
			return "context";
		case AiSlashBuiltin.HELP:
			return "help";
	}
}

fn String ai_slash_builtin_args(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.MODEL:
			return "[model]";
		case AiSlashBuiltin.MODE:
			return "[mode]";
		case AiSlashBuiltin.VARIANT:
			return "[effort]";
		case AiSlashBuiltin.AGENT:
			return "[agent]";
		case AiSlashBuiltin.CONTEXT:
			return "[item]";
		default:
			return "";
	}
}

fn String ai_slash_builtin_description(int id)
{
	switch ((AiSlashBuiltin)id)
	{
		case AiSlashBuiltin.NEW:
			return "Start a new session";
		case AiSlashBuiltin.CLEAR:
			return "Clear the transcript";
		case AiSlashBuiltin.MODEL:
			return "Choose or change the model";
		case AiSlashBuiltin.MODE:
			return "Choose the session mode";
		case AiSlashBuiltin.VARIANT:
			return "Choose effort or variant";
		case AiSlashBuiltin.AGENT:
			return "Choose the ACP agent";
		case AiSlashBuiltin.RETRY:
			return "Retry the last prompt";
		case AiSlashBuiltin.STOP:
			return "Stop the active request";
		case AiSlashBuiltin.DIFF:
			return "Open the latest diff preview";
		case AiSlashBuiltin.CONTEXT:
			return "Add context items";
		case AiSlashBuiltin.HELP:
			return "Show slash commands";
	}
}

fn bool ai_slash_is_space(char c)
{
	return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

fn bool ai_slash_token_bounds(String prompt, usz caret, usz* start_out, usz* end_out)
{
	if (caret > prompt.len) caret = prompt.len;
	if (prompt.len == 0) return false;
	usz start = caret;
	while (start > 0 && !ai_slash_is_space(prompt[start - 1])) start--;
	usz end = caret;
	while (end < prompt.len && !ai_slash_is_space(prompt[end])) end++;
	if (start >= end) return false;
	if (prompt[start] != '/') return false;
	*start_out = start;
	*end_out = end;
	return true;
}

fn int ai_panel_slash_matches(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	String prompt,
	usz caret,
	AiSlashMatch* out,
	int max_out
)
{
	if (!panel || max_out <= 0) return 0;
	usz token_start = 0;
	usz token_end   = 0;
	if (!ai_slash_token_bounds(prompt, caret, &token_start, &token_end)) return 0;
	usz query_start = token_start + 1;
	usz query_len   = caret > query_start ? caret - query_start : 0;
	String query    = prompt[query_start:query_len];
	int count       = 0;
	for (int id = 0; id < AI_SLASH_BUILTIN_COUNT && count < max_out; id++)
	{
		String name = ai_slash_builtin_name(id);
		if (!ai::acp_str_starts_with_ci(name, query)) continue;
		out[count] = {
			.builtin = true,
			.builtin_id = id,
			.acp_index = -1,
			.name = name,
			.input_hint = ai_slash_builtin_args(id),
			.description = ai_slash_builtin_description(id),
		};
		count++;
	}
	if (session != null)
	{
		for (sz i = 0; i < session.available_commands.commands.len() && count < max_out; i++)
		{
			ai::AcpAvailableCommand cmd = session.available_commands.commands.get(i);
			if (!ai::acp_str_starts_with_ci(cmd.name, query)) continue;
			bool duplicate = false;
			for (int j = 0; j < count; j++)
			{
				if (ai::acp_str_equals_ci(out[j].name, cmd.name))
				{
					duplicate = true;
					break;
				}
			}
			if (duplicate) continue;
			out[count] = {
				.builtin = false,
				.builtin_id = -1,
				.acp_index = (int)i,
				.name = cmd.name,
				.input_hint = cmd.input_hint,
				.description = cmd.description,
			};
			count++;
		}
	}
	(void)app;
	return count;
}

fn AiPanelMenuSpec ai_panel_context_menu_spec(App* app, ai::AiPanel* panel)
{
	AiPanelMenuSpec spec = { };
	if (!panel) return spec;
	bool enabled      = app != null && app.ai != null && app.ai.enabled();
	int session_index = panel.context_menu_session_index;
	if (session_index < 0 || session_index >= (int)panel.sessions.len())
	{
		session_index = panel.selected_session;
	}
	ai::AiPanelSession* session = panel.session_at(session_index);
	switch (panel.context_menu_target)
	{
		case ai::AiPanelMenuTarget.SESSION:
			spec.labels[0] = "New session";
			spec.labels[1] = "Rename session";
			spec.labels[2] = "Delete session";
			spec.labels[3] = "Clear transcript";
			spec.labels[4] = "Close panel";
			spec.count = 5;
			spec.enabled[0] = enabled;
			spec.enabled[1] = session != null;
			spec.enabled[2] = session != null;
			spec.enabled[3] = session != null && session.entries.len() > 0;
			spec.enabled[4] = true;
		case ai::AiPanelMenuTarget.TRANSCRIPT:
			spec.labels[0] = "Copy transcript";
			spec.labels[1] = "Copy last message";
			spec.labels[2] = "Retry";
			spec.labels[3] = "Stop";
			spec.labels[4] = "Clear transcript";
			spec.labels[5] = "Scroll to top";
			spec.labels[6] = "Scroll to bottom";
			spec.count = 7;
			bool busy = session != null && (session.streaming || session.has_pending_prompt);
			spec.enabled[0] = session != null && session.entries.len() > 0;
			spec.enabled[1] = session != null && session.entries.len() > 0;
			spec.enabled[2] = session != null && session.last_prompt.len > 0 && !busy && enabled;
			spec.enabled[3] = session != null && enabled;
			spec.enabled[4] = session != null && session.entries.len() > 0;
			spec.enabled[5] = session != null;
			spec.enabled[6] = session != null;
		case ai::AiPanelMenuTarget.PROMPT:
			spec.labels[0] = "Cut";
			spec.labels[1] = "Copy";
			spec.labels[2] = "Paste";
			spec.labels[3] = "Select all";
			spec.labels[4] = "Clear prompt";
			spec.labels[5] = "Add context items";
			spec.count = 6;
			spec.enabled[0] = panel.prompt.len > 0;
			spec.enabled[1] = panel.prompt.len > 0;
			spec.enabled[2] = enabled;
			spec.enabled[3] = panel.prompt.len > 0;
			spec.enabled[4] = panel.prompt.len > 0;
			spec.enabled[5] = enabled;
		case ai::AiPanelMenuTarget.NONE:
			break;
	}
	return spec;
}

fn int ai_panel_menu_first_enabled(AiPanelMenuSpec* spec, int from)
{
	if (!spec) return 0;
	for (int i = from; i < spec.count; i++)
	{
		if (spec.enabled[i]) return i;
	}
	return 0;
}

fn void ai_panel_menu_move(ai::AiPanel* panel, AiPanelMenuSpec* spec, int delta)
{
	if (!panel || !spec || spec.count <= 0) return;
	int step    = delta > 0 ? 1 : -1;
	int count   = delta > 0 ? delta : -delta;
	int current = panel.context_menu_selected;
	for (int i = 0; i < count; i++)
	{
		int next = current;
		for (int j = 0; j < spec.count; j++)
		{
			next += step;
			if (next < 0) next = spec.count - 1;
			if (next >= spec.count) next = 0;
			if (spec.enabled[next]) break;
		}
		current = next;
	}
	panel.context_menu_selected = current;
}

fn Rect ai_panel_context_menu_rect(App* app, ai::AiPanel* panel, AiPanelLayout* layout, AiPanelMenuSpec* spec_out)
{
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (spec_out != null) *spec_out = spec;
	if (spec.count <= 0) return { };
	float row_h      = ui::pxf(24.0f);
	float pad_x      = ui::pxf(10.0f);
	float pad_y      = ui::pxf(4.0f);
	float label_size = (float)ui::tpx(11);
	float width      = ui::pxf(140.0f);
	RLFont font      = ui::font();
	for (int i = 0; i < spec.count; i++)
	{
		float w = ui::measure_text(font, spec.labels[i], label_size) + pad_x * 2.0f;
		if (w > width) width = w;
	}
	float max_width = math::max(ui::pxf(80.0f), layout.panel.width - ui::pxf(8.0f));
	if (width > max_width) width = max_width;
	float height = (float)spec.count * row_h + pad_y * 2.0f;
	float x      = panel.context_menu_x;
	float y      = panel.context_menu_y;
	if (x + width > layout.panel.x + layout.panel.width - ui::pxf(2.0f))
	{
		x = layout.panel.x + layout.panel.width - ui::pxf(2.0f) - width;
	}
	if (y + height > layout.panel.y + layout.panel.height - ui::pxf(2.0f))
	{
		y = layout.panel.y + layout.panel.height - ui::pxf(2.0f) - height;
	}
	if (x < layout.panel.x + ui::pxf(2.0f)) x = layout.panel.x + ui::pxf(2.0f);
	if (y < layout.panel.y + ui::pxf(2.0f)) y = layout.panel.y + ui::pxf(2.0f);
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect ai_panel_menu_row_rect(Rect menu, int index)
{
	float row_h = ui::pxf(24.0f);
	float pad_y = ui::pxf(4.0f);
	return {
		.x = menu.x + ui::pxf(2.0f),
		.y = menu.y + pad_y + (float)index * row_h,
		.width = math::max(0.0f, menu.width - ui::pxf(4.0f)),
		.height = row_h,
	};
}

fn int ai_panel_chooser_visible_rows(int count)
{
	if (count <= 0) return 1;
	return count < AI_PANEL_CHOOSER_MAX_VISIBLE ? count : AI_PANEL_CHOOSER_MAX_VISIBLE;
}

fn void ai_panel_chooser_sync_scroll(ai::AiPanel* panel, int count)
{
	if (!panel) return;
	int visible = ai_panel_chooser_visible_rows(count);
	if (panel.chooser_selected < 0) panel.chooser_selected = 0;
	if (panel.chooser_selected >= count) panel.chooser_selected = count > 0 ? count - 1 : 0;
	if (panel.chooser_selected < panel.chooser_scroll) panel.chooser_scroll = panel.chooser_selected;
	if (panel.chooser_selected >= panel.chooser_scroll + visible)
	{
		panel.chooser_scroll = panel.chooser_selected - visible + 1;
	}
	int max_scroll = count - visible;
	if (max_scroll < 0) max_scroll = 0;
	if (panel.chooser_scroll > max_scroll) panel.chooser_scroll = max_scroll;
	if (panel.chooser_scroll < 0) panel.chooser_scroll = 0;
}

fn float ai_panel_chooser_filter_height(ai::AiPanelChooserKind kind)
{
	return ai_panel_chooser_filterable(kind) ? ui::pxf(24.0f) : 0.0f;
}

fn Rect ai_panel_chooser_filter_rect(Rect popup, ai::AiPanelChooserKind kind)
{
	if (!ai_panel_chooser_filterable(kind)) return { };
	return {
		.x = popup.x + ui::pxf(4.0f),
		.y = popup.y + ui::pxf(21.0f),
		.width = math::max(0.0f, popup.width - ui::pxf(8.0f)),
		.height = ui::pxf(19.0f),
	};
}

fn Rect ai_panel_chooser_rect(App* app, AiPanelLayout* layout, int count)
{
	ai::AiPanel* panel = app.ai_panel;
	Rect anchor        = layout.selector;
	if (panel.chooser_kind == ai::AiPanelChooserKind.CONTEXT) anchor = layout.chips;
	float pad   = ui::pxf(3.0f);
	float width = layout.selector.width;
	float x     = anchor.x;
	if (x + width > layout.panel.x + layout.panel.width - ui::pxf(4.0f))
	{
		x = layout.panel.x + layout.panel.width - ui::pxf(4.0f) - width;
	}
	if (x < layout.panel.x + ui::pxf(4.0f)) x = layout.panel.x + ui::pxf(4.0f);
	int visible    = ai_panel_chooser_visible_rows(count);
	float title_h  = ui::pxf(20.0f);
	float filter_h = ai_panel_chooser_filter_height(panel.chooser_kind);
	float row_h    = ui::pxf(30.0f);
	float height   = title_h + filter_h + (float)visible * row_h + ui::pxf(6.0f);
	float y        = anchor.y + anchor.height + pad;
	if (y + height > layout.panel.y + layout.panel.height - ui::pxf(4.0f))
	{
		y = anchor.y - height - pad;
	}
	if (y < layout.panel.y + ui::pxf(4.0f)) y = layout.panel.y + ui::pxf(4.0f);
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect ai_panel_chooser_row_rect(Rect popup, int visible_index, ai::AiPanelChooserKind kind)
{
	float title_h  = ui::pxf(20.0f);
	float filter_h = ai_panel_chooser_filter_height(kind);
	float row_h    = ui::pxf(30.0f);
	return {
		.x = popup.x + ui::pxf(3.0f),
		.y = popup.y + title_h + filter_h + (float)visible_index * row_h,
		.width = math::max(0.0f, popup.width - ui::pxf(6.0f)),
		.height = row_h,
	};
}

fn int ai_panel_slash_first(int selected, int visible)
{
	if (selected < 0) selected = 0;
	if (selected < visible) return 0;
	return selected - visible + 1;
}

fn Rect ai_panel_slash_popup_rect(AiPanelLayout* layout, int count)
{
	int visible = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	if (visible < 1) visible = 1;
	float row_h  = ui::pxf(32.0f);
	float pad    = ui::pxf(2.0f);
	float height = (float)visible * row_h + pad * 2.0f;
	float width  = layout.input.width;
	float x      = layout.input.x;
	float y      = layout.input.y - height - ui::pxf(2.0f);
	if (y < layout.panel.y + ui::pxf(4.0f)) y = layout.panel.y + ui::pxf(4.0f);
	if (y + height > layout.panel.y + layout.panel.height - ui::pxf(4.0f))
	{
		y = layout.panel.y + layout.panel.height - ui::pxf(4.0f) - height;
	}
	return { .x = x, .y = y, .width = width, .height = height };
}

fn Rect ai_panel_slash_row_rect(Rect popup, int visible_index)
{
	float row_h = ui::pxf(32.0f);
	float pad   = ui::pxf(2.0f);
	return {
		.x = popup.x + pad,
		.y = popup.y + pad + (float)visible_index * row_h,
		.width = math::max(0.0f, popup.width - pad * 2.0f),
		.height = row_h,
	};
}

fn bool ai_panel_slash_visible(
	App* app,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	String prompt,
	usz caret,
	int* count_out,
	usz* start_out,
	usz* end_out
)
{
	if (count_out != null) *count_out = 0;
	if (!app || !panel || !app.ai || !app.ai.enabled()) return false;
	if (!panel.focused) return false;
	if (panel.show_diff && panel.active_proposal() != null) return false;
	usz start = 0;
	usz end   = 0;
	if (!ai_slash_token_bounds(prompt, caret, &start, &end)) return false;
	if (panel.slash_dismissed)
	{
		if (panel.slash_dismissed_start == start) return false;
		panel.slash_dismissed = false;
	}
	AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
	int count = ai_panel_slash_matches(app, panel, session, prompt, caret, &matches[0], AI_PANEL_SLASH_MAX_MATCHES);
	if (count <= 0) return false;
	if (count_out != null) *count_out = count;
	if (start_out != null) *start_out = start;
	if (end_out != null) *end_out = end;
	return true;
}