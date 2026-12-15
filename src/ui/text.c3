module yun::ui;

import raylib6::rl;
import std::math::geometry;

fn usz prev_utf8(String text, usz i)
{
	if (i == 0 || text.len == 0) return 0;
	if (i > text.len) i = text.len;
	i--;
	while (i > 0 && ((int)text[i] & 0xC0) == 0x80) i--;
	return i;
}

fn usz utf8_caret_index(String text, usz i)
{
	if (text.len == 0 || i == 0) return 0;
	if (i >= text.len) return text.len;
	while (i > 0 && ((int)text[i] & 0xC0) == 0x80) i--;
	return i;
}

fn usz utf8_count(String text)
{
	usz count = 0;
	usz i     = 0;
	while (i < text.len)
	{
		i = next_utf8(text, i);
		count++;
	}
	return count;
}

fn RLVector2 measure_text_size(RLFont font, String text, float size)
{
	RLVector2 result = { 0.0f, 0.0f };
	if (text.len == 0) return result;
	@pool()
	{
		result = rl::measure_text_ex(font, text.zstr_tcopy(), size, 0.0f);
	};
	return result;
}

fn float measure_text_prefix(RLFont font, String text, float size, usz end)
{
	usz at = utf8_caret_index(text, end);
	if (at == 0) return 0.0f;
	return measure_text(font, text[0:at], size);
}

fn float text_caret_x(RLFont font, String text, float size, usz caret)
{
	return measure_text_prefix(font, text, size, caret);
}

fn usz text_caret_index_at_x(RLFont font, String text, float size, float x)
{
	if (text.len == 0 || x <= 0.0f) return 0;
	float total = measure_text(font, text, size);
	if (x >= total) return text.len;
	usz index  = 0;
	float prev = 0.0f;
	while (index < text.len)
	{
		usz next     = next_utf8(text, index);
		float next_x = measure_text(font, text[0:next], size);
		if (x < next_x)
		{
			float mid = (prev + next_x) * 0.5f;
			return x < mid ? index : next;
		}
		prev = next_x;
		index = next;
	}
	return text.len;
}

fn float text_scroll_to_caret(float caret_x, float view_width, float scroll)
{
	if (view_width <= 0.0f) return 0.0f;
	if (caret_x < scroll) scroll = caret_x;
	if (caret_x > scroll + view_width) scroll = caret_x - view_width;
	if (scroll < 0.0f) scroll = 0.0f;
	return scroll;
}

fn void text_draw(RLFont font, String text, float x, float y, float size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		rl::draw_text_ex(font, text.zstr_tcopy(), { x, y }, size, 0.0f, color);
	};
}

fn void text_draw_elided(RLFont font, String text, float x, float y, float size, float max_width, RLColor color)
{
	if (text.len == 0 || max_width <= 0.0f) return;
	@pool()
	{
		String shown = elide_text(font, text, size, max_width);
		if (shown.len > 0) text_draw(font, shown, x, y, size, color);
	};
}

fn void text_draw_in_rect(RLFont font, String text, Rect clip, float x, float y, float size, RLColor color)
{
	if (text.len == 0 || clip.width <= 0.0f || clip.height <= 0.0f) return;
	rl::begin_scissor_mode((int)clip.x, (int)clip.y, (int)clip.width, (int)clip.height);
	text_draw(font, text, x, y, size, color);
	rl::end_scissor_mode();
}