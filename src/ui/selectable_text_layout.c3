module yun::ui;

import std::collections::list;
import std::core::dstring;

alias SelectableTextMeasureFn = fn float(void* ctx, String text, float size, bool bold);

struct SelectableTextMetrics
{
	void* ctx;
	SelectableTextMeasureFn measure;
}

struct SelectableTextStyle
{
	char[4] fg;
	char[4] bg;
	bool has_bg;
	bool bold;
	bool underline;
	float size;
}

struct SelectableTextRun
{
	String text;
	SelectableTextStyle style;
}

struct SelectableTextPositionedRun
{
	String text;
	SelectableTextStyle style;
	float x;
	float width;
}

struct SelectableTextSegment
{
	usz start;
	usz len;
	SelectableTextStyle style;
	float x;
	float width;
}

struct SelectableTextLine
{
	usz start;
	usz end;
	usz first_segment;
	usz segment_count;
	float x_offset;
	float y;
	float width;
	float height;
}

struct SelectableTextLayout
{
	Allocator allocator;
	DString buffer;
	List{SelectableTextSegment} segments;
	List{SelectableTextLine} lines;
	SelectableTextMetrics metrics;
	float max_width;
	float default_size;
	float line_height_factor;
	float min_line_height;
	float height;
	bool wrap;
}

fn void selectable_text_layout_init(
	SelectableTextLayout* layout,
	Allocator allocator,
	SelectableTextMetrics metrics,
	float max_width = 1000000.0f,
	float default_size = 13.0f,
	float line_height_factor = 1.25f,
	float min_line_height = 0.0f,
	bool wrap = true
)
{
	*layout = { };
	layout.allocator = allocator;
	layout.metrics = metrics;
	layout.max_width = max_width;
	layout.default_size = default_size > 0.0f ? default_size : 13.0f;
	layout.line_height_factor = line_height_factor > 0.0f ? line_height_factor : 1.25f;
	layout.min_line_height = min_line_height;
	layout.height = 0.0f;
	layout.wrap = wrap;
	layout.buffer.init(allocator, 64);
	layout.segments.init(allocator);
	layout.lines.init(allocator);
}

fn void selectable_text_layout_clear(SelectableTextLayout* layout)
{
	layout.buffer.clear();
	layout.segments.clear();
	layout.lines.clear();
	layout.height = 0.0f;
}

fn void selectable_text_layout_destroy(SelectableTextLayout* layout)
{
	layout.segments.free();
	layout.lines.free();
	layout.buffer.free();
	*layout = { };
}

fn float selectable_text_layout_measure(SelectableTextLayout* layout, String text, float size, bool bold)
{
	if (text.len == 0) return 0.0f;
	if (layout.metrics.measure == null)
	{
		return (float)text_utf8_count(text) * (size > 0.0f ? size : layout.default_size) * 0.6f;
	}
	float width = layout.metrics.measure(layout.metrics.ctx, text, size > 0.0f ? size : layout.default_size, bold);
	if (width > 0.0f) return width;
	return (float)text_utf8_count(text) * (size > 0.0f ? size : layout.default_size) * 0.6f;
}

fn float selectable_text_layout_line_height(SelectableTextLayout* layout, float max_size)
{
	float size = max_size > 0.0f ? max_size : layout.default_size;
	float h    = size * layout.line_height_factor;
	if (h < layout.min_line_height) h = layout.min_line_height;
	if (h < 1.0f) h = 1.0f;
	return h;
}

fn void selectable_text_layout_add_line_at(
	SelectableTextLayout* layout,
	float x_offset,
	float y,
	float height,
	SelectableTextRun[] runs
)
{
	if (layout.lines.len() > 0) layout.buffer.append_char('\n');
	usz first_segment = (usz)layout.segments.len();
	float cx          = x_offset;
	float max_size    = 0.0f;
	for (usz i = 0; i < runs.len; i++)
	{
		SelectableTextRun run = runs[i];
		if (run.text.len == 0) continue;
		SelectableTextStyle style = run.style;
		if (style.size <= 0.0f) style.size = layout.default_size;
		usz start = (usz)layout.buffer.len();
		text_plain_sanitize_append(&layout.buffer, run.text);
		usz len = (usz)layout.buffer.len() - start;
		if (len == 0) continue;
		String clean = layout.buffer.str_view()[start:len];
		float width  = selectable_text_layout_measure(layout, clean, style.size, style.bold);
		layout.segments.push(
			{
				.start = start,
				.len = len,
				.style = style,
				.x = cx,
				.width = width,
			}
		);
		cx += width;
		if (style.size > max_size) max_size = style.size;
	}
	if (height <= 0.0f) height = selectable_text_layout_line_height(layout, max_size);
	SelectableTextLine line = {
		.first_segment = first_segment,
		.segment_count = (usz)layout.segments.len() - first_segment,
		.x_offset = x_offset,
		.width = cx - x_offset,
		.height = height,
		.y = y,
	};
	if (line.segment_count > 0)
	{
		SelectableTextSegment first = layout.segments.get((sz)first_segment);
		SelectableTextSegment last  = layout.segments.get((sz)(layout.segments.len() - 1));
		line.start = first.start;
		line.end = last.start + last.len;
	}
	else
	{
		line.start = (usz)layout.buffer.len();
		line.end = line.start;
	}
	if (y + height > layout.height) layout.height = y + height;
	layout.lines.push(line);
}

fn void selectable_text_layout_add_line(
	SelectableTextLayout* layout,
	float x_offset,
	float height,
	SelectableTextRun[] runs
)
{
	selectable_text_layout_add_line_at(layout, x_offset, layout.height, height, runs);
}

fn void selectable_text_layout_add_line_positioned_at(
	SelectableTextLayout* layout,
	float y,
	float height,
	SelectableTextPositionedRun[] runs
)
{
	if (layout.lines.len() > 0) layout.buffer.append_char('\n');
	usz first_segment = (usz)layout.segments.len();
	float max_x       = 0.0f;
	float max_size    = 0.0f;
	for (usz i = 0; i < runs.len; i++)
	{
		SelectableTextPositionedRun run = runs[i];
		if (run.text.len == 0) continue;
		SelectableTextStyle style = run.style;
		if (style.size <= 0.0f) style.size = layout.default_size;
		usz start = (usz)layout.buffer.len();
		text_plain_sanitize_append(&layout.buffer, run.text);
		usz len = (usz)layout.buffer.len() - start;
		if (len == 0) continue;
		String clean = layout.buffer.str_view()[start:len];
		float width  = run.width >= 0.0f
			? run.width
			: selectable_text_layout_measure(layout, clean, style.size, style.bold);
		layout.segments.push(
			{
				.start = start,
				.len = len,
				.style = style,
				.x = run.x,
				.width = width,
			}
		);
		if (run.x + width > max_x) max_x = run.x + width;
		if (style.size > max_size) max_size = style.size;
	}
	if (height <= 0.0f) height = selectable_text_layout_line_height(layout, max_size);
	SelectableTextLine line = {
		.first_segment = first_segment,
		.segment_count = (usz)layout.segments.len() - first_segment,
		.x_offset = 0.0f,
		.width = max_x,
		.height = height,
		.y = y,
	};
	if (line.segment_count > 0)
	{
		SelectableTextSegment first = layout.segments.get((sz)first_segment);
		SelectableTextSegment last  = layout.segments.get((sz)(layout.segments.len() - 1));
		line.start = first.start;
		line.end = last.start + last.len;
	}
	else
	{
		line.start = (usz)layout.buffer.len();
		line.end = line.start;
	}
	if (y + height > layout.height) layout.height = y + height;
	layout.lines.push(line);
}

fn String selectable_text_layout_text(SelectableTextLayout* layout)
{
	return layout.buffer.str_view();
}

fn usz selectable_text_line_offset_at_x(SelectableTextLayout* layout, sz line_index, float x)
{
	if (line_index < 0 || line_index >= layout.lines.len()) return 0;
	SelectableTextLine line = layout.lines.get(line_index);
	if (line.segment_count == 0) return line.start;
	String text = layout.buffer.str_view();
	for (usz i = 0; i < line.segment_count; i++)
	{
		usz seg_index = line.first_segment + i;
		if (seg_index >= (usz)layout.segments.len()) break;
		SelectableTextSegment seg = layout.segments.get((sz)seg_index);
		bool last                 = i + 1 >= line.segment_count;
		if (x < seg.x)
		{
			return seg.start;
		}
		if (x <= seg.x + seg.width || last)
		{
			if (x <= seg.x) return seg.start;
			if (x >= seg.x + seg.width) return seg.start + seg.len;
			float local  = x - seg.x;
			String slice = text[seg.start:seg.len];
			usz index    = 0;
			float prev   = 0.0f;
			while (index < slice.len)
			{
				usz next     = text_utf8_next(slice, index);
				float prefix = selectable_text_layout_measure(layout, slice[0:next], seg.style.size, seg.style.bold);
				if (local < (prev + prefix) * 0.5f) return seg.start + index;
				if (local < prefix || next >= slice.len) return seg.start + next;
				prev = prefix;
				index = next;
			}
			return seg.start + seg.len;
		}
	}
	return line.end;
}

fn sz selectable_text_line_at_y(SelectableTextLayout* layout, float y)
{
	if (layout.lines.len() == 0) return -1;
	if (y <= 0.0f) return 0;
	for (sz i = 0; i < layout.lines.len(); i++)
	{
		SelectableTextLine line = layout.lines.get(i);
		if (y < line.y + line.height) return i;
	}
	return layout.lines.len() - 1;
}

fn usz selectable_text_offset_at(SelectableTextLayout* layout, float x, float y)
{
	if (layout == null || layout.lines.len() == 0) return 0;
	if (y < 0.0f) y = 0.0f;
	if (y > layout.height) y = layout.height;
	sz line_index = selectable_text_line_at_y(layout, y);
	return selectable_text_line_offset_at_x(layout, line_index, x);
}

fn sz selectable_text_line_for_offset(SelectableTextLayout* layout, usz offset)
{
	if (layout == null || layout.lines.len() == 0) return -1;
	usz text_len = (usz)layout.buffer.len();
	if (offset > text_len) offset = text_len;
	offset = text_utf8_align(layout.buffer.str_view(), offset);
	for (sz i = 0; i < layout.lines.len(); i++)
	{
		SelectableTextLine line = layout.lines.get(i);
		if (offset < line.end) return i;
		if (offset == line.end)
		{
			if (i + 1 < layout.lines.len() && layout.lines.get(i + 1).start == offset) return i + 1;
			return i;
		}
	}
	return layout.lines.len() - 1;
}

fn float selectable_text_line_x_for_offset(SelectableTextLayout* layout, sz line_index, usz offset)
{
	if (line_index < 0 || line_index >= layout.lines.len()) return 0.0f;
	SelectableTextLine line = layout.lines.get(line_index);
	if (line.segment_count == 0) return line.x_offset;
	String text = layout.buffer.str_view();
	if (offset <= line.start)
	{
		if (line.segment_count > 0 && line.first_segment < (usz)layout.segments.len())
		{
			return layout.segments.get((sz)line.first_segment).x;
		}
		return line.x_offset;
	}
	usz local_offset = offset;
	if (local_offset > line.end) local_offset = line.end;
	for (usz i = 0; i < line.segment_count; i++)
	{
		usz seg_index = line.first_segment + i;
		if (seg_index >= (usz)layout.segments.len()) break;
		SelectableTextSegment seg = layout.segments.get((sz)seg_index);
		if (local_offset <= seg.start) return seg.x;
		if (local_offset <= seg.start + seg.len)
		{
			usz bytes = local_offset - seg.start;
			if (bytes == 0) return seg.x;
			String prefix  = text[seg.start:bytes];
			float prefix_w = selectable_text_layout_measure(layout, prefix, seg.style.size, seg.style.bold);
			if (seg.width >= 0.0f && prefix_w > seg.width) prefix_w = seg.width;
			return seg.x + prefix_w;
		}
	}
	SelectableTextSegment last = layout.segments.get((sz)(line.first_segment + line.segment_count - 1));
	return last.x + last.width;
}

fn float selectable_text_x_for_offset(SelectableTextLayout* layout, usz offset, float* y_out, float* height_out)
{
	sz line_index = selectable_text_line_for_offset(layout, offset);
	if (line_index < 0)
	{
		*y_out = 0.0f;
		*height_out = layout.default_size;
		return 0.0f;
	}
	SelectableTextLine line = layout.lines.get(line_index);
	*y_out = line.y;
	*height_out = line.height;
	return selectable_text_line_x_for_offset(layout, line_index, offset);
}