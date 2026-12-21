module yun::vim_bar;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::editor;
import yun::findbar;
import yun::theme;
import yun::ui;
import yun::vim;
import yun::vim_command;

const float BAR_PADDING_Y  = 4.0f;
const float BAR_PADDING_X  = 6.0f;
const float BAR_GAP        = 8.0f;
const float BAR_TEXT_SCALE = 0.82f;

fn bool visible(bool vim_mode, bool editing, bool card_open, bool has_buffer)
{
	return vim_mode && editing && card_open && has_buffer;
}

fn float bar_height(EditorMetrics metrics)
{
	return metrics.line_height + ui::pxf(BAR_PADDING_Y);
}

fn float bar_text_size(EditorMetrics metrics)
{
	return metrics.font_size * BAR_TEXT_SCALE;
}

fn Rect bar_rect(Rect card_rect, EditorMetrics metrics)
{
	Rect inner   = editor::inner_rect(card_rect, metrics);
	float height = bar_height(metrics);
	if (height > inner.height) height = math::max(0.0f, inner.height);
	if (height < 0.0f) height = 0.0f;
	return {
		.x = inner.x,
		.y = inner.y + inner.height - height,
		.width = math::max(0.0f, inner.width),
		.height = height,
	};
}

fn bool contains(Rect card_rect, EditorMetrics metrics, RLVector2 point)
{
	Rect bar = bar_rect(card_rect, metrics);
	if (bar.width <= 0.0f || bar.height <= 0.0f) return false;
	return point[0] >= bar.x && point[0] <= bar.x + bar.width && point[1] >= bar.y && point[1] <= bar.y + bar.height;
}

fn bool prompt_active(vim_command::CommandLine* command, findbar::FindBar* find_bar)
{
	if (command != null && command.open) return true;
	return find_bar != null && find_bar.open && find_bar.vim_search;
}

fn String prompt_prefix(vim_command::CommandLine* command, findbar::FindBar* find_bar)
{
	if (command != null && command.open) return ":";
	if (find_bar != null && find_bar.open && find_bar.vim_search)
	{
		return find_bar.backward ? "?" : "/";
	}
	return "";
}

fn String prompt_text(vim_command::CommandLine* command, findbar::FindBar* find_bar)
{
	if (command != null && command.open) return command.text_view();
	if (find_bar != null && find_bar.open && find_bar.vim_search) return find_bar.query_view();
	return "";
}

fn int prompt_cursor(vim_command::CommandLine* command, findbar::FindBar* find_bar)
{
	if (command != null && command.open) return command.cursor;
	if (find_bar != null && find_bar.open && find_bar.vim_search) return find_bar.query_len;
	return 0;
}

fn float prompt_scroll(float caret_x, float view_width)
{
	float margin = ui::pxf(2.0f);
	if (view_width <= margin) return 0.0f;
	if (caret_x <= view_width - margin) return 0.0f;
	return caret_x - view_width + margin;
}

fn float prompt_caret_x(float text_x, float scroll, float caret_x, float view_width)
{
	float x     = text_x - scroll + caret_x;
	float max_x = text_x + math::max(0.0f, view_width - ui::pxf(2.0f));
	if (x > max_x) x = max_x;
	if (x < text_x) x = text_x;
	return x;
}

fn Rect rect_clip(Rect a, Rect b)
{
	float x0 = math::max(a.x, b.x);
	float y0 = math::max(a.y, b.y);
	float x1 = math::min(a.x + a.width, b.x + b.width);
	float y1 = math::min(a.y + a.height, b.y + b.height);
	if (x1 <= x0 || y1 <= y0) return { };
	return { .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
}

fn RLColor mode_color(vim::Mode mode)
{
	Theme* t = theme::current();
	switch (mode)
	{
		case vim::Mode.NORMAL:
			return t.card_focus;
		case vim::Mode.INSERT:
			return t.success;
		case vim::Mode.VISUAL:
			return t.diag_warning;
		case vim::Mode.VISUAL_LINE:
			return t.diag_warning;
		case vim::Mode.REPLACE:
			return t.diag_error;
	}
}

fn void prompt_draw(
	RLFont font,
	Rect bar,
	Rect clip_world,
	RLCamera2D camera,
	float content_x,
	float right,
	float text_size,
	float text_y,
	vim_command::CommandLine* command,
	findbar::FindBar* find_bar
)
{
	Theme* t      = theme::current();
	String prefix = prompt_prefix(command, find_bar);
	String text   = prompt_text(command, find_bar);
	int cursor    = prompt_cursor(command, find_bar);
	if (cursor < 0) cursor = 0;
	if ((usz)cursor > text.len) cursor = (int)text.len;
	float prefix_w = ui::measure_text(font, prefix, text_size);
	float text_x   = content_x + prefix_w + ui::pxf(2.0f);
	float view_w   = right - text_x;
	if (view_w <= 0.0f) return;
	float caret_text_x = ui::measure_text_prefix(font, text, text_size, (usz)cursor);
	float scroll       = prompt_scroll(caret_text_x, view_w);
	Rect view_world    = { .x = text_x, .y = bar.y, .width = view_w, .height = bar.height };
	Rect view_clip     = rect_clip(view_world, clip_world);
	if (view_clip.width <= 0.0f || view_clip.height <= 0.0f) return;
	Rect view_screen = editor::world_rect_to_screen(view_clip, camera);
	if (view_screen.width < 1.0f || view_screen.height < 1.0f) return;
	rl::begin_scissor_mode((int)view_screen.x, (int)view_screen.y, (int)view_screen.width, (int)view_screen.height);
	if (text.len > 0) ui::text_draw(font, text, text_x - scroll, text_y, text_size, t.panel_text);
	if (ui::caret_visible(rl::get_time(), editor::settings().caret_blink_ms))
	{
		float caret_x = prompt_caret_x(text_x, scroll, caret_text_x, view_w);
		float caret_w = math::max(1.0f, ui::pxf(2.0f));
		RLColor color = t.panel_caret;
		rl::draw_rectangle_rec({ .x = caret_x, .y = text_y, .width = caret_w, .height = text_size }, color);
	}
	rl::end_scissor_mode();
}

fn void draw(
	RLFont font,
	Rect card_rect,
	EditorMetrics metrics,
	RLCamera2D camera,
	vim::State* state,
	vim_command::CommandLine* command,
	findbar::FindBar* find_bar
)
{
	if (state == null) return;
	Rect bar = bar_rect(card_rect, metrics);
	if (bar.width <= 0.0f || bar.height <= 0.0f) return;
	Rect clip_world = rect_clip(bar, card_rect);
	if (clip_world.width <= 0.0f || clip_world.height <= 0.0f) return;
	Rect clip_screen = editor::world_rect_to_screen(clip_world, camera);
	if (clip_screen.width < 1.0f || clip_screen.height < 1.0f) return;

	Theme* t           = theme::current();
	float text_size    = bar_text_size(metrics);
	float text_y       = bar.y + (bar.height - text_size) * 0.5f;
	float pad_x        = ui::pxf(BAR_PADDING_X);
	float badge_pad    = ui::pxf(5.0f);
	String badge       = vim::mode_badge(state.mode);
	float badge_text_w = ui::measure_text(font, badge, text_size);
	float badge_w      = badge_text_w + badge_pad * 2.0f;
	float available_w  = math::max(0.0f, bar.width - pad_x * 2.0f);
	if (badge_w > available_w) badge_w = available_w;
	float badge_h = math::max(0.0f, bar.height - ui::pxf(BAR_PADDING_Y));
	Rect badge_rect = {
		.x = bar.x + pad_x,
		.y = bar.y + (bar.height - badge_h) * 0.5f,
		.width = badge_w,
		.height = badge_h,
	};
	RLColor badge_bg = mode_color(state.mode);
	RLColor badge_fg = theme::best_ink(badge_bg);
	float content_x  = badge_rect.x + badge_rect.width + ui::pxf(BAR_GAP);
	float right      = bar.x + bar.width - pad_x;
	if (content_x > right) content_x = right;

	rl::begin_scissor_mode((int)clip_screen.x, (int)clip_screen.y, (int)clip_screen.width, (int)clip_screen.height);
	rl::draw_rectangle_rec(bar, t.panel_bg_alt);
	float border_h = camera.zoom > 0.0f ? 1.0f / camera.zoom : 1.0f;
	rl::draw_rectangle_rec({ .x = bar.x, .y = bar.y, .width = bar.width, .height = border_h }, t.panel_border);
	if (badge_rect.width > 0.0f && badge_rect.height > 0.0f)
	{
		ui::rounded_rect(badge_rect, ui::row_radius(), badge_bg);
		float shown_w = math::min(badge_text_w, badge_rect.width);
		ui::text_draw(font, badge, badge_rect.x + (badge_rect.width - shown_w) * 0.5f, text_y, text_size, badge_fg);
	}
	if (prompt_active(command, find_bar))
	{
		String prefix = prompt_prefix(command, find_bar);
		ui::text_draw(font, prefix, content_x, text_y, text_size, t.panel_text);
		rl::end_scissor_mode();
		prompt_draw(font, bar, clip_world, camera, content_x, right, text_size, text_y, command, find_bar);
		return;
	}
	@pool()
	{
		String pending = state.pending_text(tmem);
		if (pending.len > 0 && content_x < right)
		{
			float avail = right - content_x;
			ui::text_draw_elided(font, pending, content_x, text_y, text_size, avail, t.panel_text);
			content_x += math::min(ui::measure_text(font, pending, text_size), avail) + ui::pxf(BAR_GAP);
		}
		String message = command != null ? command.message_view() : "";
		if (message.len > 0 && content_x < right)
		{
			RLColor message_color = command.message_is_error
				? theme::ensure_contrast(t.diag_error, t.panel_bg_alt, 4.5f)
				: t.panel_dim;
			ui::text_draw_elided(font, message, content_x, text_y, text_size, right - content_x, message_color);
		}
	};
	rl::end_scissor_mode();
}