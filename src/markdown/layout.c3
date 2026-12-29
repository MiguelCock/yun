module yun::markdown;

import std::collections::list;
import std::core::mem::alloc;

fn void add_run(MdLayout* out, String text, float x, float y, float size, MdStyle style, bool bold)
{
	if (text.len == 0) return;
	out.runs.push({ .text = text, .x = x, .y = y, .size = size, .style = style, .bold = bold });
}

fn void layout_inline(
	MdLayout* out,
	List{MdInline}* inlines,
	float x0,
	float* y,
	float cw,
	float lh,
	float size,
	float max_x,
	MdStyle base,
	bool bold
)
{
	float max_cols = (max_x - x0) / cw;
	if (max_cols < 1.0f) max_cols = 1.0f;
	float col      = 0.0f;
	bool line_used = false;

	foreach (MdInline in : inlines)
	{
		MdStyle st = in.style;
		if (base == MdStyle.HEADING && st == MdStyle.TEXT) st = MdStyle.HEADING;
		String s = in.text;
		usz p    = 0;
		while (p < s.len)
		{
			usz ws = p;
			while (p < s.len && s[p] == ' ') p++;
			if (p > ws)
			{
				col += (float)utf8_columns(s[ws:p - ws]);
				if (col > max_cols)
				{
					*y += lh;
					col = 0.0f;
					line_used = false;
				}
			}
			usz w0 = p;
			while (p < s.len && s[p] != ' ') p++;
			if (p == w0) continue;
			String word = s[w0:p - w0];
			float wlen  = (float)utf8_columns(word);
			if (line_used && col + wlen > max_cols)
			{
				*y += lh;
				col = 0.0f;
				line_used = false;
			}
			if (wlen > max_cols)
			{
				usz off = 0;
				while (off < word.len)
				{
					float room    = max_cols - col;
					usz max_take  = room > 1.0f ? (usz)room : 1;
					usz take      = off;
					usz take_cols = 0;
					while (take < word.len && take_cols < max_take)
					{
						take = utf8_next(word, take);
						take_cols++;
					}
					if (take == off) take = utf8_next(word, off);
					add_run(out, word[off:take - off], x0 + col * cw, *y, size, st, bold);
					off = take;
					col += (float)take_cols;
					line_used = true;
					if (off < word.len)
					{
						*y += lh;
						col = 0.0f;
						line_used = false;
					}
				}
			}
			else
			{
				add_run(out, word, x0 + col * cw, *y, size, st, bold);
				col += wlen;
				line_used = true;
			}
		}
	}
	*y += lh;
}

fn void layout_code_block(
	MdLayout* out,
	MdBlock* block,
	float x0,
	float* y,
	float cw,
	float lh,
	float size,
	float max_x
)
{
	float top    = *y;
	float code_x = x0 + CODE_PAD;
	String text  = block.text;
	usz i        = 0;
	uint src     = block.start;
	bool first   = true;
	while (i < text.len)
	{
		usz e = line_end_at(text, i);
		if (!first) *y += lh;
		sz before = out.runs.len();
		add_run(out, text[i:e - i], code_x, *y, size, MdStyle.CODE, false);
		if (out.runs.len() > before)
		{
			out.runs[out.runs.len() - 1].src_start = src;
			out.runs[out.runs.len() - 1].src_end = src + (uint)(e - i);
		}
		src += (uint)(e - i) + 1;
		first = false;
		i = e < text.len ? e + 1 : e;
	}
	*y += lh;
	float bottom = *y;
	out.rects.push(
		{
			.rect = { .x = x0, .y = top, .width = max_x - x0, .height = bottom - top + CODE_PAD },
			.kind = MdRectKind.CODE_BG,
		}
	);
}

fn usz inline_columns(Allocator allocator, String text)
{
	List{MdInline} inlines;
	parse_inlines(allocator, text, &inlines);
	usz columns = 0;
	foreach (MdInline in : inlines) columns += utf8_columns(in.text);
	inlines.free();
	return columns;
}

fn void align_runs(MdLayout* out, usz first, float x0, float width, MdAlign align, float cw)
{
	if (align == MdAlign.LEFT) return;
	sz i = (sz)first;
	while (i < out.runs.len())
	{
		float y        = out.runs[i].y;
		float line_end = out.runs[i].x + (float)utf8_columns(out.runs[i].text) * cw;
		sz j           = i + 1;
		while (j < out.runs.len() && out.runs[j].y == y)
		{
			float end = out.runs[j].x + (float)utf8_columns(out.runs[j].text) * cw;
			if (end > line_end) line_end = end;
			j++;
		}
		float line_width = line_end - x0;
		float shift      = align == MdAlign.CENTER ? (width - line_width) * 0.5f : width - line_width;
		if (shift > 0.0f)
		{
			for (sz k = i; k < j; k++) out.runs[k].x += shift;
		}
		i = j;
	}
}

fn void layout_table(MdLayout* out, MdBlock* block, float x0, float* y, float cw, float lh, float size, float max_x)
{
	@pool()
	{
		List{MdTableRow} rows;
		rows.init(tmem);
		usz pos = 0;
		while (pos < block.text.len)
		{
			usz e       = line_end_at(block.text, pos);
			String line = block.text[pos:e - pos];
			MdTableRow row;
			row.cells.init(tmem);
			split_table_row(line, &row.cells);
			rows.push(row);
			pos = e < block.text.len ? e + 1 : e;
		}
		if (rows.len() < 2) return;

		sz columns = 0;
		foreach (MdTableRow row : rows)
		{
			if (row.cells.len() > columns) columns = row.cells.len();
		}
		if (columns == 0) return;

		List{MdAlign} aligns;
		aligns.init(tmem);
		if (!table_delimiter(&rows[1].cells, &aligns)) return;
		while (aligns.len() < columns) aligns.push(MdAlign.LEFT);

		List{float} widths;
		widths.init(tmem);
		for (sz c = 0; c < columns; c++) widths.push(0.0f);
		for (sz r = 0; r < rows.len(); r++)
		{
			if (r == 1) continue;
			for (sz c = 0; c < rows[r].cells.len(); c++)
			{
				float width = (float)inline_columns(tmem, rows[r].cells[c]) + TABLE_PAD_COLS * 2.0f;
				if (width > widths[c]) widths[c] = width;
			}
		}

		float gap   = TABLE_GAP_COLS;
		float avail = (max_x - x0) / cw;
		if (avail < 1.0f) avail = 1.0f;
		float gaps       = gap * (float)(columns - 1);
		float avail_text = avail - gaps;
		if (avail_text < 1.0f) avail_text = 1.0f;

		float total = 0.0f;
		for (sz c = 0; c < columns; c++) total += widths[c];
		if (total > avail_text && total > 0.0f)
		{
			float scale = avail_text / total;
			float used  = 0.0f;
			for (sz c = 0; c < columns; c++)
			{
				widths[c] *= scale;
				if (widths[c] < 3.0f) widths[c] = 3.0f;
				used += widths[c];
			}
			if (used > avail_text)
			{
				float equal = avail_text / (float)columns;
				if (equal < 1.0f) equal = 1.0f;
				for (sz c = 0; c < columns; c++) widths[c] = equal;
			}
		}
		else
		{
			for (sz c = 0; c < columns; c++)
			{
				if (widths[c] < 3.0f) widths[c] = 3.0f;
			}
		}

		float table_width = gaps;
		for (sz c = 0; c < columns; c++) table_width += widths[c];
		table_width *= cw;

		float row_y = *y;
		for (sz r = 0; r < rows.len(); r++)
		{
			if (r == 1) continue;
			bool header   = r == 0;
			float row_top = row_y;
			float row_h   = lh;
			float cell_x  = x0;
			for (sz c = 0; c < columns; c++)
			{
				String cell = c < rows[r].cells.len() ? rows[r].cells[c] : "";
				List{MdInline} inlines;
				parse_inlines(tmem, cell, &inlines);
				usz first    = (usz)out.runs.len();
				float cell_y = row_y;
				layout_inline(
					out,
					&inlines,
					cell_x + TABLE_PAD_COLS * cw,
					&cell_y,
					cw,
					lh,
					size,
					cell_x + widths[c] * cw - TABLE_PAD_COLS * cw,
					MdStyle.TEXT,
					header
				);
				align_runs(
					out,
					first,
					cell_x + TABLE_PAD_COLS * cw,
					(widths[c] - TABLE_PAD_COLS * 2.0f) * cw,
					aligns[c],
					cw
				);
				inlines.free();
				float cell_h = cell_y - row_y;
				if (cell_h > row_h) row_h = cell_h;
				cell_x += (widths[c] + gap) * cw;
			}

			if (header)
			{
				out.rects.push(
					{
						.rect = { .x = x0, .y = row_top, .width = table_width, .height = row_h },
						.kind = MdRectKind.TABLE_HEADER,
					}
				);
			}

			for (sz c = 0; c <= columns; c++)
			{
				float line_x = x0 + table_width;
				if (c < columns)
				{
					line_x = x0;
					for (sz k = 0; k < c; k++) line_x += (widths[k] + gap) * cw;
				}
				out.rects.push(
					{
						.rect = { .x = line_x - 0.5f, .y = row_top, .width = 1.0f, .height = row_h },
						.kind = MdRectKind.TABLE_BORDER,
					}
				);
			}
			if (header)
			{
				out.rects.push(
					{
						.rect = { .x = x0, .y = row_top + row_h - 1.0f, .width = table_width, .height = 1.0f },
						.kind = MdRectKind.TABLE_BORDER,
					}
				);
			}
			row_y += row_h;
		}
		*y = row_y;
	};
}

fn MdLayout* layout(
	Allocator allocator,
	MdDocument* doc,
	float width,
	float char_width,
	float font_size,
	float line_height
)
{
	MdLayout* out = alloc::new(allocator, MdLayout);
	out.allocator = allocator;
	out.runs.init(allocator);
	out.rects.init(allocator);
	out.anchors.init(allocator);
	out.owned_text.init(allocator);
	out.max_rect_height = 0.0f;
	out.max_run_size = 0.0f;
	out.runs_sorted = true;
	out.rects_sorted = true;

	float y = 0.0f;
	foreach (MdBlock block : doc.blocks)
	{
		float block_y = y;
		switch (block.kind)
		{
			case MdBlockKind.HEADING:
				{
					float size = font_size * HEADING_SCALE[(block.level - 1) % 6];
					float cw   = char_width * size / font_size;
					float lh   = line_height * size / font_size;
					y += line_height * 0.5f;
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(out, &inlines, 0.0f, &y, cw, lh, size, width, MdStyle.HEADING, true);
					inlines.free();
					y += line_height * 0.25f;
				}
			case MdBlockKind.PARAGRAPH:
				{
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						0.0f,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.TEXT,
						false
					);
					inlines.free();
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.LIST_ITEM:
				{
					float indent = LIST_INDENT * (float)block.level;
					if (block.ordered)
					{
						@pool()
						{
							String marker = string::format(tmem, "%d.", block.index);
							String owned  = marker.copy(allocator);
							out.owned_text.push(owned);
							add_run(out, owned, indent - LIST_INDENT + 2.0f, y, font_size, MdStyle.TEXT, false);
						};
					}
					else
					{
						out.rects.push(
							{
								.rect = {
									.x = indent - LIST_INDENT + 4.0f,
									.y = y + line_height * 0.35f,
									.width = char_width * 0.6f,
									.height = char_width * 0.6f
								},
								.kind = MdRectKind.BULLET,
							}
						);
					}
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						indent,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.TEXT,
						false
					);
					inlines.free();
					y += line_height * 0.2f;
				}
			case MdBlockKind.CODE:
				{
					y += line_height * 0.3f;
					layout_code_block(out, &block, 0.0f, &y, char_width, line_height, font_size, width);
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.QUOTE:
				{
					float top = y;
					out.rects.push(
						{
							.rect = { .x = 2.0f, .y = top, .width = 3.0f, .height = line_height },
							.kind = MdRectKind.QUOTE_BAR,
						}
					);
					List{MdInline} inlines;
					parse_inlines(allocator, block.text, &inlines);
					layout_inline(
						out,
						&inlines,
						QUOTE_INDENT,
						&y,
						char_width,
						line_height,
						font_size,
						width,
						MdStyle.QUOTE,
						false
					);
					inlines.free();
					out.rects[out.rects.len() - 1].rect.height = y - top;
					y += line_height * BLOCK_GAP;
				}
			case MdBlockKind.RULE:
				{
					y += line_height * 0.5f;
					out.rects.push(
						{
							.rect = { .x = 0.0f, .y = y, .width = width, .height = 1.0f },
							.kind = MdRectKind.RULE,
						}
					);
					y += line_height * 0.5f;
				}
			case MdBlockKind.TABLE:
				{
					y += line_height * 0.3f;
					layout_table(out, &block, 0.0f, &y, char_width, line_height, font_size, width);
					y += line_height * BLOCK_GAP;
				}
		}
		out.anchors.push({ .y = block_y, .offset = block.start });
	}

	out.height = y;
	for (sz i = 0; i < out.runs.len(); i++)
	{
		MdRun run = out.runs[i];
		if (run.size > out.max_run_size) out.max_run_size = run.size;
		if (i > 0 && run.y < out.runs[i - 1].y) out.runs_sorted = false;
	}
	for (sz i = 0; i < out.rects.len(); i++)
	{
		MdRect rect = out.rects[i];
		if (rect.rect.height > out.max_rect_height) out.max_rect_height = rect.rect.height;
		if (i > 0 && rect.rect.y < out.rects[i - 1].rect.y) out.rects_sorted = false;
	}
	return out;
}

fn void free_layout(MdLayout* out, Allocator allocator)
{
	if (!out) return;
	for (sz i = 0; i < out.owned_text.len(); i++)
	{
		if (out.owned_text[i].len) out.owned_text[i].free(allocator);
	}
	out.owned_text.free();
	out.runs.free();
	out.rects.free();
	out.anchors.free();
	alloc::free(allocator, out);
}