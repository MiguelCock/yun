module yun::ui;

import raylib6::rl;
import std::math;

struct Insets
{
	float left;
	float top;
	float right;
	float bottom;
}

fn Insets insets_all(float amount)
{
	return { .left = amount, .top = amount, .right = amount, .bottom = amount };
}

fn Insets insets_xy(float horizontal, float vertical)
{
	return { .left = horizontal, .top = vertical, .right = horizontal, .bottom = vertical };
}

fn Insets insets_sides(float left, float top, float right, float bottom)
{
	return { .left = left, .top = top, .right = right, .bottom = bottom };
}

fn Rect rect_content(Rect r, Insets insets)
{
	float width  = r.width - insets.left - insets.right;
	float height = r.height - insets.top - insets.bottom;
	return {
		.x = r.x + insets.left,
		.y = r.y + insets.top,
		.width = width > 0.0f ? width : 0.0f,
		.height = height > 0.0f ? height : 0.0f,
	};
}

fn Rect rect_inset_sides(Rect r, float left, float top, float right, float bottom)
{
	return rect_content(r, insets_sides(left, top, right, bottom));
}

fn float scroll_clamp(float scroll, float content, float view)
{
	if (view <= 0.0f) return 0.0f;
	float max_scroll = content - view;
	if (max_scroll < 0.0f) max_scroll = 0.0f;
	if (scroll < 0.0f) scroll = 0.0f;
	if (scroll > max_scroll) scroll = max_scroll;
	return scroll;
}

fn float scroll_by_wheel(float scroll, float wheel, float step, float content, float view)
{
	return scroll_clamp(scroll - wheel * step, content, view);
}

fn float scroll_reveal(float scroll, float top, float bottom, float view)
{
	if (view <= 0.0f) return 0.0f;
	if (top < scroll) scroll = top;
	if (bottom > scroll + view) scroll = bottom - view;
	return scroll;
}

const int CLIP_DRAW_MAX = 8;

Rect[CLIP_DRAW_MAX] g_clip_draw_rects;
int g_clip_draw_count;
int g_clip_draw_overflow;

fn Rect clip_draw_intersect(Rect a, Rect b)
{
	float x1 = math::max(a.x, b.x);
	float y1 = math::max(a.y, b.y);
	float x2 = math::min(a.x + a.width, b.x + b.width);
	float y2 = math::min(a.y + a.height, b.y + b.height);
	return {
		.x = x1,
		.y = y1,
		.width = math::max(0.0f, x2 - x1),
		.height = math::max(0.0f, y2 - y1),
	};
}

fn void clip_draw_apply(Rect r)
{
	if (rl::is_window_ready()) rl::begin_scissor_mode((int)r.x, (int)r.y, (int)r.width, (int)r.height);
}

fn void clip_draw_push(Rect r)
{
	if (g_clip_draw_count >= CLIP_DRAW_MAX)
	{
		g_clip_draw_overflow++;
		return;
	}
	Rect clip = r;
	if (g_clip_draw_count > 0)
	{
		clip = clip_draw_intersect(g_clip_draw_rects[g_clip_draw_count - 1], clip);
	}
	g_clip_draw_rects[g_clip_draw_count] = clip;
	g_clip_draw_count++;
	clip_draw_apply(clip);
}

fn void clip_draw_pop()
{
	if (g_clip_draw_overflow > 0)
	{
		g_clip_draw_overflow--;
		return;
	}
	if (g_clip_draw_count <= 0) return;
	g_clip_draw_count--;
	if (g_clip_draw_count > 0)
	{
		clip_draw_apply(g_clip_draw_rects[g_clip_draw_count - 1]);
	}
	else if (rl::is_window_ready())
	{
		rl::end_scissor_mode();
	}
}

fn void clip_draw_reset()
{
	if (g_clip_draw_count > 0 && rl::is_window_ready()) rl::end_scissor_mode();
	g_clip_draw_count = 0;
	g_clip_draw_overflow = 0;
}

fn int clip_draw_depth()
{
	return g_clip_draw_count + g_clip_draw_overflow;
}

fn Rect clip_draw_current()
{
	if (g_clip_draw_count <= 0) return { };
	return g_clip_draw_rects[g_clip_draw_count - 1];
}

enum TextElideMode : int
{
	END,
	START,
	MIDDLE,
}

fn String elide_text_mode(RLFont font, String text, float size, float max_width, TextElideMode mode)
{
	if (text.len == 0 || max_width <= 0.0f) return "";
	if (mode == TextElideMode.END)
	{
		if (measure_text(font, text, size) <= max_width) return text;
		String ellipsis      = "...";
		float ellipsis_width = measure_text(font, ellipsis, size);
		if (max_width <= ellipsis_width) return "";
		usz end       = 0;
		usz last_good = 0;
		while (end < text.len)
		{
			end = next_utf8(text, end);
			if (measure_text(font, text[0:end], size) + ellipsis_width > max_width) break;
			last_good = end;
		}
		if (last_good == 0) return "";
		return string::format(tmem, "%s...", text[0:last_good]);
	}
	if (measure_text(font, text, size) <= max_width) return text;
	String ellipsis      = "...";
	float ellipsis_width = measure_text(font, ellipsis, size);
	if (max_width <= ellipsis_width) return "";
	if (mode == TextElideMode.START)
	{
		usz best = text.len;
		usz at   = text.len;
		while (at > 0)
		{
			at = prev_utf8(text, at);
			if (measure_text(font, text[at:text.len - at], size) + ellipsis_width > max_width) break;
			best = at;
		}
		if (best >= text.len) return "";
		return string::format(tmem, "...%s", text[best:text.len - best]);
	}
	float content_budget = max_width - ellipsis_width;
	usz head_end         = 0;
	usz tail_start       = text.len;
	float head_w         = 0.0f;
	float tail_w         = 0.0f;
	while (true)
	{
		bool can_head     = false;
		bool can_tail     = false;
		usz next_head     = head_end;
		float next_head_w = head_w;
		usz next_tail     = tail_start;
		float next_tail_w = tail_w;
		if (head_end < tail_start)
		{
			next_head = next_utf8(text, head_end);
			next_head_w = measure_text(font, text[0:next_head], size);
			can_head = next_head_w + tail_w <= content_budget;
		}
		if (tail_start > head_end)
		{
			next_tail = prev_utf8(text, tail_start);
			if (next_tail >= head_end)
			{
				next_tail_w = measure_text(font, text[next_tail:text.len - next_tail], size);
				can_tail = head_w + next_tail_w <= content_budget;
			}
		}
		if (!can_head && !can_tail) break;
		if (can_head && can_tail)
		{
			if (head_w <= tail_w)
			{
				head_end = next_head;
				head_w = next_head_w;
			}
			else
			{
				tail_start = next_tail;
				tail_w = next_tail_w;
			}
		}
		else if (can_head)
		{
			head_end = next_head;
			head_w = next_head_w;
		}
		else
		{
			tail_start = next_tail;
			tail_w = next_tail_w;
		}
	}
	if (head_end == 0 && tail_start >= text.len) return "";
	return string::format(tmem, "%s...%s", text[0:head_end], text[tail_start:text.len - tail_start]);
}