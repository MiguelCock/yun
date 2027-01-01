module yun::ui;

import std::collections::list;

struct SelectableTextStyleSpan
{
	usz start;
	usz end;
	SelectableTextStyle style;
}

struct SelectableWrapState
{
	SelectableTextLayout* layout;
	usz first_segment;
	usz start;
	usz end;
	float width;
	float max_size;
	bool has_content;
}

fn void selectable_wrap_add_range(SelectableWrapState* state, List{SelectableTextStyleSpan}* spans, usz start, usz end)
{
	if (start >= end) return;
	SelectableTextLayout* layout = state.layout;
	String text                  = layout.buffer.str_view();
	usz pos                      = start;
	for (sz i = 0; i < spans.len() && pos < end; i++)
	{
		SelectableTextStyleSpan sp = spans.get(i);
		if (sp.end <= pos) continue;
		if (sp.start >= end) break;
		usz a = sp.start > pos ? sp.start : pos;
		usz z = sp.end < end ? sp.end : end;
		if (a >= z) continue;
		String piece = text[a:z - a];
		float width  = selectable_text_layout_measure(layout, piece, sp.style.size, sp.style.bold);
		if (!state.has_content)
		{
			state.start = a;
			state.has_content = true;
		}
		layout.segments.push(
			{
				.start = a,
				.len = z - a,
				.style = sp.style,
				.x = state.width,
				.width = width,
			}
		);
		state.width += width;
		state.end = z;
		if (sp.style.size > state.max_size) state.max_size = sp.style.size;
		pos = z;
	}
}

fn float selectable_wrap_measure_range(
	SelectableTextLayout* layout,
	List{SelectableTextStyleSpan}* spans,
	usz start,
	usz end
)
{
	if (start >= end) return 0.0f;
	String text = layout.buffer.str_view();
	usz pos     = start;
	float total = 0.0f;
	for (sz i = 0; i < spans.len() && pos < end; i++)
	{
		SelectableTextStyleSpan sp = spans.get(i);
		if (sp.end <= pos) continue;
		if (sp.start >= end) break;
		usz a = sp.start > pos ? sp.start : pos;
		usz z = sp.end < end ? sp.end : end;
		if (a >= z) continue;
		total += selectable_text_layout_measure(layout, text[a:z - a], sp.style.size, sp.style.bold);
		pos = z;
	}
	return total;
}

fn void selectable_wrap_flush(SelectableWrapState* state, usz empty_start)
{
	SelectableTextLayout* layout = state.layout;
	usz first                    = state.first_segment;
	usz count                    = (usz)layout.segments.len() - first;
	float height                 = selectable_text_layout_line_height(layout, state.max_size);
	SelectableTextLine line = {
		.start = state.has_content ? state.start : empty_start,
		.end = state.has_content ? state.end : empty_start,
		.first_segment = first,
		.segment_count = count,
		.x_offset = 0.0f,
		.y = layout.height,
		.width = state.width,
		.height = height,
	};
	layout.height += height;
	layout.lines.push(line);
	state.first_segment = (usz)layout.segments.len();
	state.start = 0;
	state.end = 0;
	state.width = 0.0f;
	state.max_size = 0.0f;
	state.has_content = false;
}

fn void selectable_text_layout_build_runs(SelectableTextLayout* layout, SelectableTextRun[] runs)
{
	selectable_text_layout_clear(layout);
	List{SelectableTextStyleSpan} spans;
	spans.init(layout.allocator);
	defer spans.free();

	for (usz i = 0; i < runs.len; i++)
	{
		SelectableTextRun run = runs[i];
		if (run.text.len == 0) continue;
		SelectableTextStyle style = run.style;
		if (style.size <= 0.0f) style.size = layout.default_size;
		usz start = (usz)layout.buffer.len();
		text_plain_sanitize_append(&layout.buffer, run.text);
		usz end = (usz)layout.buffer.len();
		if (end == start) continue;
		spans.push({ .start = start, .end = end, .style = style });
	}
	String text = layout.buffer.str_view();
	usz len     = text.len;
	if (len == 0)
	{
		SelectableWrapState empty_state = { .layout = layout };
		selectable_wrap_flush(&empty_state, 0);
		return;
	}
	SelectableWrapState state = { .layout = layout };
	usz p                     = 0;
	while (true)
	{
		usz para_start = p;
		while (p < len && text[p] != '\n') p++;
		usz para_end = p;
		if (para_start == para_end)
		{
			selectable_wrap_flush(&state, para_start);
		}
		else if (!layout.wrap)
		{
			selectable_wrap_add_range(&state, &spans, para_start, para_end);
			selectable_wrap_flush(&state, para_end);
		}
		else
		{
			usz t = para_start;
			while (t < para_end)
			{
				bool space = text[t] == ' ' || text[t] == '\t';
				usz q      = t;
				if (space)
				{
					while (q < para_end && (text[q] == ' ' || text[q] == '\t')) q++;
				}
				else
				{
					while (q < para_end && text[q] != ' ' && text[q] != '\t') q++;
				}
				if (space)
				{
					float w = selectable_wrap_measure_range(layout, &spans, t, q);
					if (layout.max_width <= 0.0f || state.width + w <= layout.max_width + 0.01f)
					{
						selectable_wrap_add_range(&state, &spans, t, q);
					}
					else
					{
						usz c = t;
						while (c < q)
						{
							usz next = text_utf8_next(text, c);
							float cw = selectable_wrap_measure_range(layout, &spans, c, next);
							if (layout.max_width > 0.0f && state.has_content
								&& state.width + cw > layout.max_width + 0.01f)
							{
								selectable_wrap_flush(&state, c);
							}
							selectable_wrap_add_range(&state, &spans, c, next);
							c = next;
						}
					}
				}
				else
				{
					float w = selectable_wrap_measure_range(layout, &spans, t, q);
					if (state.has_content && layout.max_width > 0.0f && state.width + w > layout.max_width + 0.01f)
					{
						selectable_wrap_flush(&state, t);
					}
					if (layout.max_width > 0.0f && w > layout.max_width + 0.01f)
					{
						usz c = t;
						while (c < q)
						{
							usz next = text_utf8_next(text, c);
							float cw = selectable_wrap_measure_range(layout, &spans, c, next);
							if (state.has_content && state.width + cw > layout.max_width + 0.01f)
							{
								selectable_wrap_flush(&state, c);
							}
							selectable_wrap_add_range(&state, &spans, c, next);
							c = next;
						}
					}
					else
					{
						selectable_wrap_add_range(&state, &spans, t, q);
					}
				}
				t = q;
			}
			if (state.has_content)
			{
				selectable_wrap_flush(&state, para_end);
			}
			else
			{
				selectable_wrap_flush(&state, para_start);
			}
		}
		if (p >= len) break;
		p++;
	}
}