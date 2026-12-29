module yun::markdown;

import std::collections::list;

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