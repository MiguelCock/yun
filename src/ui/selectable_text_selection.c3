module yun::ui;

import std::math::geometry;

struct SelectableTextState
{
	TextSelection selection;
	bool dragging;
	float drag_x;
	float drag_y;
	bool drag_moved;
	float preferred_x;
	bool has_preferred_x;
}

fn void selectable_text_state_clear(SelectableTextState* state)
{
	text_selection_clear(&state.selection);
	state.dragging = false;
	state.preferred_x = 0.0f;
	state.has_preferred_x = false;
}

fn void selectable_text_state_clear_selection(SelectableTextState* state)
{
	text_selection_clear(&state.selection);
	state.preferred_x = 0.0f;
	state.has_preferred_x = false;
}

fn bool selectable_text_state_has_selection(SelectableTextState* state, SelectableTextLayout* layout)
{
	if (layout == null) return false;
	usz start = 0;
	usz end   = 0;
	if (!text_selection_bounds(state.selection, &start, &end)) return false;
	usz len = (usz)layout.buffer.len();
	if (start >= len) return false;
	if (end > len) end = len;
	return start < end;
}

fn void selectable_text_state_set(SelectableTextState* state, SelectableTextLayout* layout, usz anchor, usz focus)
{
	String text = layout.buffer.str_view();
	text_selection_set(&state.selection, text, anchor, focus);
	state.has_preferred_x = false;
}

fn void selectable_text_state_set_caret(
	SelectableTextState* state,
	SelectableTextLayout* layout,
	usz offset,
	bool extend
)
{
	String text = layout.buffer.str_view();
	offset = text_utf8_align(text, offset);
	if (!extend) state.selection.anchor = offset;
	state.selection.focus = offset;
	state.has_preferred_x = false;
}

fn void selectable_text_state_select_all(SelectableTextState* state, SelectableTextLayout* layout)
{
	state.selection.anchor = 0;
	state.selection.focus = (usz)layout.buffer.len();
	state.has_preferred_x = false;
}

fn void selectable_text_state_select_word(SelectableTextState* state, SelectableTextLayout* layout, usz offset)
{
	usz start   = 0;
	usz end     = 0;
	String text = layout.buffer.str_view();
	if (!text_word_bounds(text, offset, &start, &end))
	{
		text_selection_set(&state.selection, text, offset, offset);
		state.has_preferred_x = false;
		return;
	}
	text_selection_set(&state.selection, text, start, end);
	state.has_preferred_x = false;
}

fn void selectable_text_state_select_line(SelectableTextState* state, SelectableTextLayout* layout, usz offset)
{
	sz line_index = selectable_text_line_for_offset(layout, offset);
	if (line_index < 0) return;
	SelectableTextLine line = layout.lines.get(line_index);
	String text             = layout.buffer.str_view();
	text_selection_set(&state.selection, text, line.start, line.end);
	state.has_preferred_x = false;
}

fn void selectable_text_state_move(
	SelectableTextState* state,
	SelectableTextLayout* layout,
	TextCaretMove move,
	bool extend
)
{
	if (layout == null) return;
	String text = layout.buffer.str_view();
	usz focus   = text_utf8_align(text, state.selection.focus);
	if (move == TextCaretMove.UP || move == TextCaretMove.DOWN)
	{
		sz line_index = selectable_text_line_for_offset(layout, focus);
		if (line_index < 0) return;
		sz target = line_index + (move == TextCaretMove.DOWN ? 1 : -1);
		if (target < 0 || target >= layout.lines.len()) return;
		if (!extend && text_selection_has(state.selection))
		{
			usz start = 0;
			usz end   = 0;
			text_selection_bounds(state.selection, &start, &end);
			start = text_utf8_align(text, start);
			end = text_utf8_align(text, end);
			usz collapsed = move == TextCaretMove.DOWN ? end : start;
			state.selection.anchor = collapsed;
			state.selection.focus = collapsed;
			state.has_preferred_x = false;
			return;
		}
		if (!text_selection_has(state.selection)) state.selection.anchor = focus;
		if (!state.has_preferred_x)
		{
			state.preferred_x = selectable_text_line_x_for_offset(layout, line_index, focus);
			state.has_preferred_x = true;
		}
		usz next = selectable_text_line_offset_at_x(layout, target, state.preferred_x);
		next = text_utf8_align(text, next);
		state.selection.focus = next;
		if (!extend) state.selection.anchor = next;
		return;
	}
	if (!extend && text_selection_has(state.selection))
	{
		usz start = 0;
		usz end   = 0;
		text_selection_bounds(state.selection, &start, &end);
		start = text_utf8_align(text, start);
		end = text_utf8_align(text, end);
		if (move == TextCaretMove.LEFT || move == TextCaretMove.WORD_LEFT || move == TextCaretMove.LINE_START
			|| move == TextCaretMove.DOC_START)
		{
			state.selection.anchor = start;
			state.selection.focus = start;
			state.has_preferred_x = false;
			return;
		}
		if (move == TextCaretMove.RIGHT || move == TextCaretMove.WORD_RIGHT || move == TextCaretMove.LINE_END
			|| move == TextCaretMove.DOC_END)
		{
			state.selection.anchor = end;
			state.selection.focus = end;
			state.has_preferred_x = false;
			return;
		}
	}
	if (!text_selection_has(state.selection)) state.selection.anchor = focus;
	usz next = text_caret_move(text, focus, move);
	state.selection.focus = next;
	if (!extend) state.selection.anchor = next;
	state.has_preferred_x = false;
}

fn String selectable_text_selected_text(
	SelectableTextLayout* layout,
	TextSelection sel,
	Allocator allocator,
	usz max_bytes = 256 * 1024
)
{
	if (layout == null) return "";
	String text = layout.buffer.str_view();
	usz start   = 0;
	usz end     = 0;
	if (!text_selection_bounds(sel, &start, &end)) return "";
	start = text_utf8_align(text, start);
	end = text_utf8_align(text, end);
	if (end > text.len) end = text.len;
	if (start >= end) return "";
	if (end - start > max_bytes)
	{
		usz cap = start + max_bytes;
		if (cap > text.len) cap = text.len;
		cap = text_utf8_align(text, cap);
		if (cap < text_utf8_align(text, end)) end = cap;
	}
	if (start >= end) return "";
	return text[start:end - start].copy(allocator);
}

fn Rect selectable_text_rect_intersect(Rect a, Rect b)
{
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn bool selectable_text_line_selection_rect(
	SelectableTextLayout* layout,
	TextSelection sel,
	sz line_index,
	Rect view,
	float scroll,
	Rect clip,
	Rect* out
)
{
	if (layout == null || line_index < 0 || line_index >= layout.lines.len()) return false;
	usz sel_start = 0;
	usz sel_end   = 0;
	if (!text_selection_bounds(sel, &sel_start, &sel_end)) return false;
	SelectableTextLine line = layout.lines.get(line_index);
	Rect visible            = selectable_text_rect_intersect(view, clip);
	if (visible.width <= 0.0f || visible.height <= 0.0f) return false;
	float screen_y = view.y + line.y - scroll;
	if (screen_y + line.height <= visible.y || screen_y >= visible.y + visible.height) return false;
	usz a = line.start > sel_start ? line.start : sel_start;
	usz b = line.end < sel_end ? line.end : sel_end;
	if (a >= b) return false;
	float x1 = selectable_text_line_x_for_offset(layout, line_index, a);
	float x2 = selectable_text_line_x_for_offset(layout, line_index, b);
	if (x2 <= x1) x2 = x1 + 1.0f;
	Rect rect = {
		.x = view.x + x1,
		.y = screen_y,
		.width = x2 - x1,
		.height = line.height,
	};
	Rect clipped = selectable_text_rect_intersect(rect, visible);
	if (clipped.width <= 0.0f || clipped.height <= 0.0f) return false;
	*out = clipped;
	return true;
}