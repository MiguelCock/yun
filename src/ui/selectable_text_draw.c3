module yun::ui;

import raylib6::rl;
import std::math::geometry;

fn float selectable_text_measure_font(void* ctx, String text, float size, bool bold)
{
	if (text.len == 0) return 0.0f;
	RLFont use_font = ctx != null ? *(RLFont*)ctx : font();
	return bold ? measure_text_bold(use_font, text, size) : measure_text(use_font, text, size);
}

fn SelectableTextMetrics selectable_text_font_metrics(RLFont* font_ctx = null)
{
	return {
		.ctx = font_ctx,
		.measure = &selectable_text_measure_font,
	};
}

fn void selectable_text_draw_selection(
	SelectableTextLayout* layout,
	SelectableTextState* state,
	Rect view,
	float scroll,
	Rect clip,
	RLColor color
)
{
	if (layout == null || state == null) return;
	Rect rect;
	for (sz i = 0; i < layout.lines.len(); i++)
	{
		if (!selectable_text_line_selection_rect(layout, state.selection, i, view, scroll, clip, &rect)) continue;
		rl::draw_rectangle_rec(rect, color);
	}
}

fn void selectable_text_draw(
	SelectableTextLayout* layout,
	SelectableTextState* state,
	Rect view,
	float scroll,
	Rect clip,
	RLFont font,
	RLColor selection_color
)
{
	if (layout == null) return;
	Rect visible = selectable_text_rect_intersect(view, clip);
	if (visible.width <= 0.0f || visible.height <= 0.0f) return;
	if (state != null) selectable_text_draw_selection(layout, state, view, scroll, clip, selection_color);
	rl::begin_scissor_mode((int)visible.x, (int)visible.y, (int)visible.width, (int)visible.height);
	for (sz i = 0; i < layout.lines.len(); i++)
	{
		SelectableTextLine line = layout.lines.get((sz)i);
		float y                 = view.y + line.y - scroll;
		if (y + line.height <= visible.y || y >= visible.y + visible.height) continue;
		for (usz si = 0; si < line.segment_count; si++)
		{
			usz index = line.first_segment + si;
			if (index >= (usz)layout.segments.len()) break;
			SelectableTextSegment seg = layout.segments.get((sz)index);
			float x                   = view.x + seg.x;
			float ty                  = y + (line.height - seg.style.size) * 0.5f;
			if (ty < y) ty = y;
			if (seg.style.has_bg)
			{
				rl::draw_rectangle_rec(
					{ .x = x - 1.0f, .y = y + 1.0f, .width = seg.width + 2.0f, .height = line.height - 2.0f },
					seg.style.bg
				);
			}
			if (x + seg.width < visible.x || x > visible.x + visible.width) continue;
			RLColor color = seg.style.fg;
			float fsize   = seg.style.size;
			if (seg.style.bold)
			{
				text_draw_bold(font, layout.buffer.str_view()[seg.start:seg.len], x, ty, fsize, color);
			}
			else
			{
				text_draw(font, layout.buffer.str_view()[seg.start:seg.len], x, ty, fsize, color);
			}
			if (seg.style.underline)
			{
				rl::draw_rectangle_rec({ .x = x, .y = ty + fsize + 1.0f, .width = seg.width, .height = 1.0f }, color);
			}
		}
	}
	rl::end_scissor_mode();
}