module yun::markdown;

import std::collections::list;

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