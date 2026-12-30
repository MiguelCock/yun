module yun;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;
import yun::ai;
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
	Rect input_text;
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
	max_cols = math::max(1, max_cols);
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
	return math::max(1, cols);
}

fn Rect ai_panel_panel_rect(App* app)
{
	ai_panel_style_apply(app);
	float screen_w = (float)rl::get_screen_width();
	float screen_h = (float)rl::get_screen_height();
	if (screen_w < 1.0f) screen_w = 1280.0f;
	if (screen_h < 1.0f) screen_h = 720.0f;
	Rect content = topbar::content_rect();
	if (content.width < 1.0f || content.height < 1.0f)
	{
		content = topbar::content_rect_for(topbar::position(), screen_w, screen_h);
	}
	float bottom_reserve = 0.0f;
	if (app.console_manager && app.console_manager.visible && app.console_panel)
	{
		bottom_reserve += ai_panel_pxf(app.console_panel.height);
	}
	if (topbar::position() == topbar::TopBarPosition.BOTTOM)
	{
		bottom_reserve += topbar::thickness_for(topbar::TopBarPosition.BOTTOM);
	}
	float area_top = content.y;
	float area_h   = content.height - bottom_reserve;
	if (area_h < 0.0f) area_h = 0.0f;
	float margin    = ai_panel_pxf(AI_PANEL_PAD);
	float width     = ui::pxf(ai_panel_width_setting());
	float max_width = content.width * 0.48f;
	if (width > max_width) width = max_width;
	float min_width = ai_panel_pxf(AI_PANEL_MIN_WIDTH);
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
	if (session.status.len > 0 || ai::ai_panel_session_active_work(session)) return true;
	return ai::ai_panel_session_has_usage(session);
}

fn AiPanelLayout ai_panel_layout(App* app)
{
	AiPanelLayout l = { };
	l.panel = ai_panel_panel_rect(app);
	float pad  = ai_panel_pxf(AI_PANEL_PAD);
	float gap  = ai_panel_pxf(2.0f);
	Rect inner = ai_inset_rect(l.panel, pad, pad, pad, pad);
	l.header = { .x = inner.x, .y = inner.y, .width = inner.width, .height = ai_panel_pxf(AI_PANEL_HEADER_H) };
	float btn = math::max(ai_panel_pxf(18.0f), l.header.height - ai_panel_pxf(2.0f));
	l.close_button = {
		.x = l.header.x + l.header.width - btn,
		.y = l.header.y + ai_panel_pxf(1.0f),
		.width = btn,
		.height = btn
	};
	float diff_w = ai_panel_pxf(50.0f);
	l.diff_button = {
		.x = l.close_button.x - diff_w - ai_panel_pxf(3.0f),
		.y = l.close_button.y,
		.width = diff_w,
		.height = btn,
	};
	float y                     = l.header.y + l.header.height + gap;
	ai::AiPanelSession* session = app.ai_panel ? app.ai_panel.active_session() : null;
	l.tabs = { .x = inner.x, .y = y, .width = inner.width, .height = ai_panel_pxf(AI_PANEL_TABS_H) };

	l.tab_new = {
		.x = l.tabs.x + l.tabs.width - ai_panel_pxf(26.0f),
		.y = l.tabs.y,
		.width = ai_panel_pxf(26.0f),
		.height = l.tabs.height,
	};
	y += l.tabs.height + gap;
	l.chips = { .x = inner.x, .y = y, .width = inner.width, .height = ai_panel_pxf(AI_PANEL_CHIPS_H) };
	y += l.chips.height + gap;
	float inner_bottom  = inner.y + inner.height;
	bool enabled        = app.ai != null && app.ai.enabled();
	bool status_visible = ai_panel_status_visible(session, enabled);
	float status_h      = status_visible ? ai_panel_pxf(AI_PANEL_STATUS_H) : 0.0f;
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
		float diff_footer_h = ai_panel_pxf(AI_PANEL_DIFF_FOOTER_H);
		float by            = below - diff_footer_h;
		float bw            = (inner.width - ai_panel_pxf(6.0f) * 3.0f) / 4.0f;
		if (bw < ai_panel_pxf(40.0f)) bw = ai_panel_pxf(40.0f);
		float bh    = ai_panel_pxf(24.0f);
		float btn_y = by + (diff_footer_h - bh) * 0.5f;
		l.diff_apply = { .x = inner.x, .y = btn_y, .width = bw, .height = bh };
		l.diff_reject = { .x = l.diff_apply.x + bw + ai_panel_pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		l.diff_undo = { .x = l.diff_reject.x + bw + ai_panel_pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		l.diff_close = { .x = l.diff_undo.x + bw + ai_panel_pxf(2.0f), .y = btn_y, .width = bw, .height = bh };
		footer_top = by;
	}
	else
	{
		float sel_h      = ai_panel_pxf(AI_PANEL_SELECTOR_H);
		float selector_h = sel_h * 2.0f + gap;
		float input_h    = ai_panel_pxf(88.0f) + selector_h;
		float button_h   = ai_panel_pxf(22.0f);
		float button_gap = ai_panel_pxf(4.0f);
		float button_pad = ai_panel_pxf(5.0f);
		float input_y    = below - input_h;
		l.input = { .x = inner.x, .y = input_y, .width = inner.width, .height = input_h };
		float action_h = button_h + button_pad * 2.0f;
		l.input_text = {
			.x = inner.x,
			.y = input_y,
			.width = inner.width,
			.height = math::max(0.0f, input_h - action_h - selector_h),
		};
		l.selector = {
			.x = inner.x + button_pad,
			.y = l.input_text.y + l.input_text.height,
			.width = math::max(0.0f, inner.width - button_pad * 2.0f),
			.height = selector_h,
		};
		l.input_buttons = {
			.x = inner.x,
			.y = l.selector.y + l.selector.height,
			.width = inner.width,
			.height = action_h,
		};
		float row_split = math::max(0.0f, l.selector.width - gap);
		if (session != null && session.mode == ai::AiPanelMode.AGENT)
		{
			bool has_mode    = ai::acp_config_options_find_mode(&session.config_options) != null;
			bool has_variant = ai::acp_config_options_find_variant(&session.config_options) != null;
			if (has_mode)
			{
				float a_w = row_split * 0.55f;
				l.selector_a = {
					.x = l.selector.x,
					.y = l.selector.y,
					.width = a_w,
					.height = sel_h,
				};
				l.selector_c = {
					.x = l.selector_a.x + a_w + gap,
					.y = l.selector.y,
					.width = math::max(1.0f, row_split - a_w),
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
				float b_w = row_split * 0.62f;
				l.selector_b = {
					.x = l.selector.x,
					.y = row2_y,
					.width = b_w,
					.height = sel_h,
				};
				l.selector_d = {
					.x = l.selector_b.x + b_w + gap,
					.y = row2_y,
					.width = math::max(1.0f, row_split - b_w),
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
		float bw        = ai_panel_pxf(58.0f);
		float available = inner.width - button_pad * 2.0f - button_gap * 2.0f;
		if (available / 3.0f < bw) bw = math::max(ai_panel_pxf(34.0f), available / 3.0f);
		float btn_y = l.input_buttons.y + action_h - button_pad - button_h;
		float bx    = inner.x + inner.width - button_pad - (bw * 3.0f + button_gap * 2.0f);
		l.send_button = { .x = bx, .y = btn_y, .width = bw, .height = button_h };
		l.stop_button = { .x = bx + bw + button_gap, .y = btn_y, .width = bw, .height = button_h };
		l.retry_button = { .x = bx + (bw + button_gap) * 2.0f, .y = btn_y, .width = bw, .height = button_h };
		footer_top = input_y;
	}
	float body_bottom = footer_top - gap;
	if (app.ai_panel && app.ai_panel.permissions.len() > 0)
	{
		float perm_h = ai_panel_pxf(AI_PANEL_PERMISSION_H);
		float perm_y = footer_top - gap - perm_h;
		l.permission = { .x = inner.x, .y = perm_y, .width = inner.width, .height = perm_h };
		float pw = (l.permission.width - ai_panel_pxf(6.0f) * 3.0f) / 3.0f;
		float py = l.permission.y + l.permission.height - ai_panel_pxf(26.0f);
		l.perm_allow_once = {
			.x = l.permission.x + ai_panel_pxf(6.0f),
			.y = py,
			.width = pw - ai_panel_pxf(8.0f),
			.height = ai_panel_pxf(22.0f)
		};
		l.perm_allow_session = {
			.x = l.perm_allow_once.x + pw,
			.y = py,
			.width = pw - ai_panel_pxf(8.0f),
			.height = ai_panel_pxf(22.0f)
		};
		l.perm_deny = {
			.x = l.perm_allow_session.x + pw,
			.y = py,
			.width = pw - ai_panel_pxf(8.0f),
			.height = ai_panel_pxf(22.0f)
		};
		body_bottom = perm_y - gap;
	}
	if (body_bottom < y) body_bottom = y;
	l.body = { .x = inner.x, .y = y, .width = inner.width, .height = body_bottom - y };
	if (show_diff) l.diff = l.body;
	return l;
}