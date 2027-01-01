module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;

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

enum StackAxis : int
{
	ROW,
	COLUMN,
}

struct Stack
{
	Rect bounds;
	StackAxis axis;
	float gap;
	float cursor;
}

fn Stack stack_begin(Rect bounds, StackAxis axis, float gap)
{
	return {
		.bounds = bounds,
		.axis = axis,
		.gap = gap > 0.0f ? gap : 0.0f,
		.cursor = 0.0f,
	};
}

fn float Stack.main_size(&self)
{
	return self.axis == StackAxis.ROW ? self.bounds.width : self.bounds.height;
}

fn float Stack.remaining(&self)
{
	float remaining = self.main_size() - self.cursor;
	return remaining > 0.0f ? remaining : 0.0f;
}

fn Rect Stack.next(&self, float extent)
{
	if (extent <= 0.0f) return { };
	float available = self.remaining();
	if (available <= 0.0f) return { };
	float actual = extent < available ? extent : available;
	Rect slot;
	if (self.axis == StackAxis.ROW)
	{
		slot = {
			.x = self.bounds.x + self.cursor,
			.y = self.bounds.y,
			.width = actual,
			.height = self.bounds.height,
		};
	}
	else
	{
		slot = {
			.x = self.bounds.x,
			.y = self.bounds.y + self.cursor,
			.width = self.bounds.width,
			.height = actual,
		};
	}
	self.cursor += actual;
	if (self.cursor < self.main_size()) self.cursor = math::min(self.main_size(), self.cursor + self.gap);
	return slot;
}

fn Rect stack_equal_slot(Rect bounds, StackAxis axis, float gap, int index, int count)
{
	if (count <= 0 || index < 0 || index >= count) return { };
	float main       = axis == StackAxis.ROW ? bounds.width : bounds.height;
	float total_gaps = gap * (float)(count - 1);
	float extent     = math::max(0.0f, (main - total_gaps) / (float)count);
	if (extent <= 0.0f) return { };
	if (axis == StackAxis.ROW)
	{
		return {
			.x = bounds.x + (float)index * (extent + gap),
			.y = bounds.y,
			.width = extent,
			.height = bounds.height,
		};
	}
	return {
		.x = bounds.x,
		.y = bounds.y + (float)index * (extent + gap),
		.width = bounds.width,
		.height = extent,
	};
}

fn void layout_equal_slots(Rect bounds, StackAxis axis, float gap, int count, Rect* out, int out_count)
{
	if (out == null || out_count <= 0) return;
	int limit = count < out_count ? count : out_count;
	for (int i = 0; i < out_count; i++)
	{
		out[i] = i < limit ? stack_equal_slot(bounds, axis, gap, i, count) : (Rect) { };
	}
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

fn Rect scroll_offset_rect(Rect item, float scroll)
{
	return {
		.x = item.x,
		.y = item.y - scroll,
		.width = item.width,
		.height = item.height,
	};
}

struct ScrollArea
{
	Rect viewport;
	float content;
	float scroll;
	float step;
}

fn ScrollArea scroll_area(Rect viewport, float content, float scroll = 0.0f, float step = 0.0f)
{
	return {
		.viewport = viewport,
		.content = content > 0.0f ? content : 0.0f,
		.scroll = scroll,
		.step = step > 0.0f ? step : 0.0f,
	};
}

fn float ScrollArea.max_scroll(&self)
{
	float max_scroll = self.content - self.viewport.height;
	return max_scroll > 0.0f ? max_scroll : 0.0f;
}

fn void ScrollArea.clamp(&self)
{
	self.scroll = scroll_clamp(self.scroll, self.content, self.viewport.height);
}

fn bool ScrollArea.scroll_by(&self, float delta)
{
	float before = self.scroll;
	self.scroll = scroll_clamp(self.scroll + delta, self.content, self.viewport.height);
	return self.scroll != before;
}

fn bool ScrollArea.handle_wheel(&self, float wheel)
{
	if (wheel == 0.0f || self.step <= 0.0f) return false;
	if (!interaction_pointer_over(self.viewport)) return false;
	return self.scroll_by(-wheel * self.step);
}

fn void ScrollArea.ensure_visible(&self, float top, float bottom)
{
	self.scroll = scroll_reveal(self.scroll, top, bottom, self.viewport.height);
	self.clamp();
}

fn void ScrollArea.push_clip(&self)
{
	interaction_push_clip(self.viewport);
}

fn void ScrollArea.pop_clip(&self)
{
	(void)self;
	interaction_pop_clip();
}

fn Rect ScrollArea.visible_rect(&self, Rect item)
{
	return scroll_offset_rect(item, self.scroll);
}

fn void clip_draw_push(Rect r)
{
	rl::begin_scissor_mode((int)r.x, (int)r.y, (int)r.width, (int)r.height);
}

fn void clip_draw_pop()
{
	rl::end_scissor_mode();
}

enum TextElideMode : int
{
	END,
	START,
	MIDDLE,
}

fn String text_truncate_utf8(String text, usz max_bytes)
{
	if (text.len <= max_bytes) return text;
	return text[0:utf8_prefix_len(text, max_bytes)];
}

fn String elide_text_mode(RLFont font, String text, float size, float max_width, TextElideMode mode)
{
	if (text.len == 0 || max_width <= 0.0f) return "";
	if (mode == TextElideMode.END) return elide_text(font, text, size, max_width);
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
	usz head_end   = 0;
	usz tail_start = text.len;
	while (head_end < tail_start)
	{
		usz next = next_utf8(text, head_end);
		if (next > tail_start) break;
		if (measure_text(font, text[0:next], size) + ellipsis_width > max_width) break;
		head_end = next;
	}
	while (tail_start > head_end)
	{
		usz start = prev_utf8(text, tail_start);
		if (start < head_end) break;
		float width = measure_text(
			font,
			text[0:head_end],
			size
		) + ellipsis_width + measure_text(font, text[start:text.len - start], size);
		if (width > max_width) break;
		tail_start = start;
	}
	if (head_end == 0 && tail_start >= text.len) return "";
	return string::format(tmem, "%s...%s", text[0:head_end], text[tail_start:text.len - tail_start]);
}

fn Rect rect_clamp_within(Rect inner, Rect outer)
{
	if (inner.width > outer.width)
	{
		inner.x = outer.x;
		inner.width = outer.width;
	}
	else
	{
		if (inner.x < outer.x) inner.x = outer.x;
		if (inner.x + inner.width > outer.x + outer.width) inner.x = outer.x + outer.width - inner.width;
	}
	if (inner.height > outer.height)
	{
		inner.y = outer.y;
		inner.height = outer.height;
	}
	else
	{
		if (inner.y < outer.y) inner.y = outer.y;
		if (inner.y + inner.height > outer.y + outer.height) inner.y = outer.y + outer.height - inner.height;
	}
	return inner;
}

fn Rect rect_centered_in_bounds(Rect outer, float width, float height)
{
	return {
		.x = outer.x + (outer.width - width) * 0.5f,
		.y = outer.y + (outer.height - height) * 0.5f,
		.width = width,
		.height = height,
	};
}