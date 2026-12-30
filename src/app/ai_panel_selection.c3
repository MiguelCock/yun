module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::theme;
import yun::ui;

fn Rect ai_panel_transcript_inner(AiPanelLayout* layout)
{
	return ai_inset_rect(layout.body, ai_panel_pxf(5.0f), ai_panel_pxf(4.0f), ai_panel_pxf(8.0f), ai_panel_pxf(4.0f));
}

fn Rect ai_panel_transcript_build(
	AiRichBuilder* b,
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	ai::AiPanelSession* session
)
{
	Rect inner      = ai_panel_transcript_inner(layout);
	float base_size = (float)ai_panel_tpx(13);
	float char_w    = ai_panel_char_width(font, base_size);
	ai_rich_init(b, tmem, theme::current(), inner.width, base_size, char_w);
	if (session != null) ai_panel_build_rich_transcript(b, app, session);
	return inner;
}

fn float ai_panel_rich_total_height(AiRichBuilder* b)
{
	float total_h = 0.0f;
	for (sz i = 0; i < b.lines.len(); i++) total_h += b.lines.get(i).height;
	return total_h;
}

fn float ai_panel_transcript_scroll_value(AiRichBuilder* b, Rect inner, ai::AiPanel* panel)
{
	float total_h    = ai_panel_rich_total_height(b);
	float max_scroll = math::max(0.0f, total_h - inner.height);
	if (panel.transcript_pinned) return max_scroll;
	float scroll = panel.transcript_scroll;
	if (scroll < 0.0f) scroll = 0.0f;
	if (scroll > max_scroll) scroll = max_scroll;
	return scroll;
}

fn usz ai_panel_rich_line_bytes(AiRichBuilder* b, AiRichLine* line)
{
	usz total = 0;
	for (usz si = 0; si < line.span_count; si++)
	{
		usz index = line.first_span + si;
		if (index >= (usz)b.spans.len()) break;
		total += b.spans.get((sz)index).text.len;
	}
	return total;
}

fn ulong ai_panel_hash_mix(ulong hash, ulong value)
{
	return (hash ^ value) * 1099511628211;
}

fn ulong ai_panel_transcript_signature(AiRichBuilder* b)
{
	ulong hash = 14695981039346656037;
	hash = ai_panel_hash_mix(hash, (ulong)(long)(b.max_width * 16.0f));
	hash = ai_panel_hash_mix(hash, (ulong)(long)(b.base_size * 16.0f));
	hash = ai_panel_hash_mix(hash, (ulong)b.lines.len());
	for (sz i = 0; i < b.lines.len(); i++)
	{
		AiRichLine line = b.lines.get(i);
		hash = ai_panel_hash_mix(hash, (ulong)(long)(line.height * 16.0f));
		hash = ai_panel_hash_mix(hash, (ulong)(long)(line.x_offset * 16.0f));
		hash = ai_panel_hash_mix(hash, (ulong)line.span_count);
		hash = ai_panel_hash_mix(hash, line.rule ? 1 : 2);
		for (usz si = 0; si < line.span_count; si++)
		{
			usz index = line.first_span + si;
			if (index >= (usz)b.spans.len()) break;
			AiRichSpan sp = b.spans.get((sz)index);
			hash = ai_panel_hash_mix(hash, (ulong)(long)(sp.size * 16.0f));
			hash = ai_panel_hash_mix(hash, sp.bold ? 3 : 4);
			hash = ai_panel_hash_mix(hash, (ulong)sp.text.len);
			for (usz c = 0; c < sp.text.len; c++)
			{
				hash = ai_panel_hash_mix(hash, (ulong)(int)(sp.text[c] & 0xFF));
			}
		}
	}
	return hash;
}

fn void ai_panel_transcript_sync_selection(ai::AiPanel* panel, AiRichBuilder* builder)
{
	if (!panel || !builder) return;
	ulong signature = ai_panel_transcript_signature(builder);
	if (panel.transcript_selection_hash != signature)
	{
		if (panel.transcript_has_selection || panel.transcript_selecting)
		{
			panel.clear_transcript_selection();
		}
	}
	panel.transcript_selection_hash = signature;
}

fn int ai_panel_text_pos_compare(ai::AiPanelTextPos a, ai::AiPanelTextPos b)
{
	if (a.line < b.line) return -1;
	if (a.line > b.line) return 1;
	if (a.offset < b.offset) return -1;
	if (a.offset > b.offset) return 1;
	return 0;
}

fn bool ai_panel_selection_bounds(ai::AiPanel* panel, ai::AiPanelTextPos* start_out, ai::AiPanelTextPos* end_out)
{
	if (!panel || !panel.transcript_has_selection) return false;
	ai::AiPanelTextPos a = panel.transcript_sel_anchor;
	ai::AiPanelTextPos b = panel.transcript_sel_focus;
	if (ai_panel_text_pos_compare(a, b) > 0)
	{
		ai::AiPanelTextPos tmp = a;
		a = b;
		b = tmp;
	}
	if (ai_panel_text_pos_compare(a, b) == 0) return false;
	*start_out = a;
	*end_out = b;
	return true;
}

fn float ai_panel_rich_span_width(RLFont font, AiRichSpan* sp)
{
	return sp.bold ? ui::measure_text_bold(font, sp.text, sp.size) : ui::measure_text(font, sp.text, sp.size);
}

fn usz ai_panel_line_offset_at_x(AiRichBuilder* b, AiRichLine* line, float cx_start, float x, RLFont font)
{
	usz offset = 0;
	float cx   = cx_start;
	for (usz si = 0; si < line.span_count; si++)
	{
		usz index = line.first_span + si;
		if (index >= (usz)b.spans.len()) break;
		AiRichSpan sp = b.spans.get((sz)index);
		float width   = ai_panel_rich_span_width(font, &sp);
		if (width <= 0.0f)
		{
			width = (float)ai_rich_columns(sp.text) * (b.base_char_w * sp.size / b.base_size);
		}
		bool last = si + 1 >= line.span_count;
		if (x < cx + width || last)
		{
			if (x <= cx) return offset;
			float char_w = b.base_char_w * sp.size / b.base_size;
			if (char_w < 0.5f) char_w = sp.size * 0.6f;
			int target = (int)math::round((x - cx) / char_w);
			if (target < 0) target = 0;
			usz i   = 0;
			int col = 0;
			while (i < sp.text.len && col < target)
			{
				i = ai_rich_utf8_next(sp.text, i);
				col++;
			}
			return offset + i;
		}
		cx += width;
		offset += sp.text.len;
	}
	return offset;
}

fn ai::AiPanelTextPos ai_panel_transcript_pos_at(
	AiRichBuilder* b,
	Rect inner,
	float scroll,
	RLFont font,
	RLVector2 mouse
)
{
	ai::AiPanelTextPos pos = { .line = 0, .offset = 0 };
	if (b.lines.len() == 0) return pos;
	float top = inner.y - scroll;
	if (mouse[1] < top) return pos;
	sz found_line = b.lines.len() - 1;
	float found_y = top;
	float y       = top;
	for (sz i = 0; i < b.lines.len(); i++)
	{
		AiRichLine line = b.lines.get(i);
		found_line = i;
		found_y = y;
		if (mouse[1] < y + line.height || i + 1 == b.lines.len()) break;
		y += line.height;
	}
	AiRichLine line = b.lines.get(found_line);
	if (line.rule || line.span_count == 0)
	{
		pos.line = (int)found_line;
		return pos;
	}
	pos.line = (int)found_line;
	pos.offset = ai_panel_line_offset_at_x(b, &line, inner.x + line.x_offset, mouse[0], font);
	return pos;
}

fn RLVector2 ai_panel_transcript_clamp_mouse(Rect inner, RLVector2 mouse)
{
	float mx = mouse[0];
	float my = mouse[1];
	if (mx < inner.x) mx = inner.x;
	if (mx > inner.x + inner.width) mx = inner.x + inner.width;
	if (my < inner.y) my = inner.y;
	float bottom = inner.y + math::max(0.0f, inner.height - 0.01f);
	if (my > bottom) my = bottom;
	return { mx, my };
}

fn bool ai_panel_transcript_selection_start(App* app, AiPanelLayout* layout, RLFont font, RLVector2 mouse)
{
	if (!app || !app.ai_panel || app.ai_panel.show_diff) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	AiRichBuilder builder;
	Rect inner = ai_panel_transcript_build(&builder, app, layout, font, session);
	if (!ui::pointer_in(inner, mouse) || builder.lines.len() == 0)
	{
		ai_rich_free(&builder);
		return false;
	}
	float scroll           = ai_panel_transcript_scroll_value(&builder, inner, panel);
	ai::AiPanelTextPos pos = ai_panel_transcript_pos_at(&builder, inner, scroll, font, mouse);
	panel.clear_transcript_selection();
	panel.transcript_selecting = true;
	panel.transcript_selection_dragging = false;
	panel.transcript_sel_anchor = pos;
	panel.transcript_sel_focus = pos;
	panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
	panel.anchor = panel.caret;
	ai_rich_free(&builder);
	return true;
}

fn bool ai_panel_transcript_selection_update(App* app, AiPanelLayout* layout, RLFont font, RLVector2 mouse)
{
	if (!app || !app.ai_panel || !app.ai_panel.transcript_selecting) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	AiRichBuilder builder;
	Rect inner = ai_panel_transcript_build(&builder, app, layout, font, session);
	if (builder.lines.len() == 0)
	{
		ai_rich_free(&builder);
		return false;
	}
	ai_panel_transcript_sync_selection(panel, &builder);
	if (!panel.transcript_selecting)
	{
		ai_rich_free(&builder);
		return false;
	}
	float scroll = ai_panel_transcript_scroll_value(&builder, inner, panel);
	mouse = ai_panel_transcript_clamp_mouse(inner, mouse);
	ai::AiPanelTextPos pos = ai_panel_transcript_pos_at(&builder, inner, scroll, font, mouse);
	if (ai_panel_text_pos_compare(pos, panel.transcript_sel_anchor) != 0)
	{
		panel.transcript_selection_dragging = true;
	}
	panel.transcript_sel_focus = pos;
	panel.transcript_has_selection = ai_panel_text_pos_compare(
		panel.transcript_sel_anchor,
		panel.transcript_sel_focus
	) != 0;
	panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
	ai_rich_free(&builder);
	return true;
}

fn void ai_panel_transcript_draw_span_selection(
	ai::AiPanel* panel,
	sz line_index,
	usz span_start,
	AiRichSpan* sp,
	float cx,
	float y,
	float line_height,
	RLFont font,
	RLColor color
)
{
	ai::AiPanelTextPos start;
	ai::AiPanelTextPos end;
	if (!ai_panel_selection_bounds(panel, &start, &end)) return;
	if (line_index < start.line || line_index > end.line) return;
	usz span_end = span_start + sp.text.len;
	usz line_a   = line_index == start.line ? start.offset : 0;
	usz line_b   = line_index == end.line ? end.offset : span_end;
	usz a        = math::max(line_a, span_start);
	usz b        = math::min(line_b, span_end);
	if (a >= b) return;
	usz prefix_len  = a - span_start;
	usz sel_len     = b - a;
	String prefix   = sp.text[0:prefix_len];
	String selected = sp.text[prefix_len:sel_len];
	float x1        = cx + (sp.bold
		? ui::measure_text_bold(font, prefix, sp.size)
		: ui::measure_text(font, prefix, sp.size));
	float x2        = x1 + (sp.bold
		? ui::measure_text_bold(font, selected, sp.size)
		: ui::measure_text(font, selected, sp.size));
	rl::draw_rectangle_rec(
		{
			.x = x1,
			.y = y,
			.width = math::max(1.0f, x2 - x1),
			.height = line_height,
		},
		color
	);
}

fn void ai_panel_append_line_slice(DString* out, AiRichBuilder* b, AiRichLine* line, usz from, usz to)
{
	if (from >= to) return;
	usz pos = 0;
	for (usz si = 0; si < line.span_count; si++)
	{
		usz index = line.first_span + si;
		if (index >= (usz)b.spans.len()) break;
		AiRichSpan sp = b.spans.get((sz)index);
		usz sp_end    = pos + sp.text.len;
		if (sp_end > from && pos < to)
		{
			usz a = math::max(from, pos);
			usz z = math::min(to, sp_end);
			if (a < z) out.append_bytes(sp.text[a - pos:z - a]);
		}
		pos = sp_end;
		if (pos >= to) break;
	}
}

fn String ai_panel_transcript_selected_text(App* app, Allocator allocator)
{
	if (!app || !app.ai_panel || !app.ai_panel.transcript_has_selection) return "";
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return "";
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	AiRichBuilder builder;
	ai_panel_transcript_build(&builder, app, &layout, font, session);
	ai_panel_transcript_sync_selection(panel, &builder);
	ai::AiPanelTextPos start;
	ai::AiPanelTextPos end;
	if (!ai_panel_selection_bounds(panel, &start, &end) || start.line < 0 || end.line >= (int)builder.lines.len())
	{
		ai_rich_free(&builder);
		return "";
	}
	DString out;
	out.init(allocator, 256);
	for (int li = start.line; li <= end.line; li++)
	{
		if (li > start.line) out.append_char('\n');
		AiRichLine line = builder.lines.get((sz)li);
		usz line_bytes  = ai_panel_rich_line_bytes(&builder, &line);
		usz from        = li == start.line ? start.offset : 0;
		usz to          = li == end.line ? end.offset : line_bytes;
		if (from > line_bytes) from = line_bytes;
		if (to > line_bytes) to = line_bytes;
		if (to > from) ai_panel_append_line_slice(&out, &builder, &line, from, to);
		if (out.len() >= 256 * 1024) break;
	}
	String result = out.len() > 0 ? out.str_view().copy(allocator) : "";
	out.free();
	ai_rich_free(&builder);
	return result;
}

fn bool ai_panel_copy_transcript_selection(App* app)
{
	if (!app || !app.ai_panel || !app.ai_panel.transcript_has_selection) return false;
	String text = ai_panel_transcript_selected_text(app, tmem);
	if (text.len == 0) return false;
	ai_panel_clipboard_store(app.ai_panel, text);
	return true;
}

fn int ai_panel_find_substring(String haystack, String needle)
{
	if (needle.len == 0 || needle.len > haystack.len) return -1;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			if (haystack[i + j] != needle[j])
			{
				match = false;
				break;
			}
		}
		if (match) return (int)i;
	}
	return -1;
}

fn bool ai_panel_transcript_select_phrase(App* app, String phrase)
{
	if (!app || !app.ai_panel || phrase.len == 0) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	AiRichBuilder builder;
	ai_panel_transcript_build(&builder, app, &layout, font, session);
	for (sz li = 0; li < builder.lines.len(); li++)
	{
		AiRichLine line = builder.lines.get(li);
		usz span_offset = 0;
		for (usz si = 0; si < line.span_count; si++)
		{
			usz index = line.first_span + si;
			if (index >= (usz)builder.spans.len()) break;
			AiRichSpan sp = builder.spans.get((sz)index);
			int found     = ai_panel_find_substring(sp.text, phrase);
			if (found >= 0)
			{
				panel.clear_transcript_selection();
				panel.transcript_has_selection = true;
				panel.transcript_sel_anchor = {
					.line = (int)li,
					.offset = span_offset + (usz)found,
				};
				panel.transcript_sel_focus = {
					.line = (int)li,
					.offset = span_offset + (usz)found + phrase.len,
				};
				panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
				ai_rich_free(&builder);
				return true;
			}
			span_offset += sp.text.len;
		}
	}
	ai_rich_free(&builder);
	return false;
}