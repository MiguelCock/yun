module yun::markdown;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;

fn bool is_thematic_break(String s)
{
	char marker = 0;
	int count   = 0;
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c == ' ' || c == '\t' || c == '\r') continue;
		if (marker == 0)
		{
			if (c != '-' && c != '*' && c != '_') return false;
			marker = c;
		}
		else if (c != marker)
		{
			return false;
		}
		count++;
	}
	return count >= 3;
}

fn bool fence_start(String s, char* fence_char, int* fence_len, String* info)
{
	String t = trim_view(s);
	if (t.len < 3) return false;
	char c = t[0];
	if (c != '`' && c != '~') return false;
	usz i = 0;
	while (i < t.len && t[i] == c) i++;
	if (i < 3) return false;
	*fence_char = c;
	*fence_len = (int)i;
	*info = trim_view(t[i:t.len - i]);
	return true;
}

fn bool fence_end(String s, char fence_char, int fence_len)
{
	String t = trim_view(s);
	usz i    = 0;
	while (i < t.len && t[i] == fence_char) i++;
	if ((int)i < fence_len) return false;
	while (i < t.len)
	{
		if (t[i] != ' ' && t[i] != '\t') return false;
		i++;
	}
	return true;
}

fn bool list_marker(String s, bool* ordered, int* index, usz* content_start, int* indent)
{
	usz i   = 0;
	int ind = 0;
	while (i < s.len && (s[i] == ' ' || s[i] == '\t'))
	{
		ind += (s[i] == '\t') ? 4 : 1;
		i++;
	}
	if (i >= s.len) return false;
	char c = s[i];
	if ((c == '-' || c == '*' || c == '+') && i + 1 < s.len && (s[i + 1] == ' ' || s[i + 1] == '\t'))
	{
		usz j = i + 1;
		while (j < s.len && (s[j] == ' ' || s[j] == '\t')) j++;
		*ordered = false;
		*index = 0;
		*indent = ind;
		*content_start = j;
		return true;
	}
	usz j = i;
	while (j < s.len && s[j] >= '0' && s[j] <= '9') j++;
	if (j > i && j < s.len && (s[j] == '.' || s[j] == ')') && j + 1 < s.len && (s[j + 1] == ' ' || s[j + 1] == '\t'))
	{
		int n = 0;
		for (usz k = i; k < j; k++) n = n * 10 + (int)(s[k] - '0');
		usz k2 = j + 1;
		while (k2 < s.len && (s[k2] == ' ' || s[k2] == '\t')) k2++;
		*ordered = true;
		*index = n;
		*indent = ind;
		*content_start = k2;
		return true;
	}
	return false;
}

fn bool has_table_pipe(String line)
{
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] == '\\')
		{
			i++;
			continue;
		}
		if (line[i] == '|') return true;
	}
	return false;
}

fn void split_table_row(String line, List{String}* cells)
{
	cells.clear();
	String t = trim_view(line);
	if (t.len == 0) return;
	usz start = 0;
	usz end   = t.len;
	if (t[start] == '|') start++;
	if (end > start && t[end - 1] == '|') end--;
	if (start >= end) return;

	usz cell_start = start;
	for (usz i = start; i < end; i++)
	{
		if (t[i] == '\\')
		{
			i++;
			continue;
		}
		if (t[i] != '|') continue;
		cells.push(trim_view(t[cell_start:i - cell_start]));
		cell_start = i + 1;
	}
	cells.push(trim_view(t[cell_start:end - cell_start]));
}

fn bool table_delimiter(List{String}* cells, List{MdAlign}* aligns)
{
	aligns.clear();
	foreach (String raw : cells)
	{
		String c = trim_view(raw);
		if (c.len == 0) return false;

		usz start = 0;
		usz end   = c.len;
		bool left = false;
		bool right;
		if (c[start] == ':')
		{
			left = true;
			start++;
		}
		right = end > start && c[end - 1] == ':';
		if (right) end--;
		if (end <= start) return false;
		for (usz i = start; i < end; i++)
		{
			if (c[i] != '-') return false;
		}
		if (left && right)
		{
			aligns.push(MdAlign.CENTER);
		}
		else if (right)
		{
			aligns.push(MdAlign.RIGHT);
		}
		else
		{
			aligns.push(MdAlign.LEFT);
		}
	}
	return aligns.len() > 0;
}

fn void push_block(
	MdDocument* doc,
	MdBlockKind kind,
	int level,
	bool ordered,
	int index,
	String text,
	String language,
	uint start,
	uint end
)
{
	MdBlock b;
	b.kind = kind;
	b.level = level;
	b.ordered = ordered;
	b.index = index;
	b.text = text.copy(doc.allocator);
	b.language = language.copy(doc.allocator);
	b.start = start;
	b.end = end;
	doc.blocks.push(b);
}

fn void flush_paragraph(MdDocument* doc, DString* para, uint* start, bool* have)
{
	if (!*have) return;
	push_block(doc, MdBlockKind.PARAGRAPH, 0, false, 0, para.str_view(), "", *start, *start + (uint)para.len());
	para.clear();
	*have = false;
}

fn MdDocument* parse(Allocator allocator, String text)
{
	MdDocument* doc = alloc::new(allocator, MdDocument);
	doc.allocator = allocator;
	doc.blocks.init(allocator);

	DString para;
	para.init(allocator, 128);
	uint para_start = 0;
	bool have_para  = false;

	usz i = 0;
	while (i < text.len)
	{
		usz e       = line_end_at(text, i);
		String line = text[i:e - i];
		uint off    = (uint)i;
		usz next    = e < text.len ? e + 1 : e;

		char fc;
		int fl;
		String info;
		if (fence_start(line, &fc, &fl, &info))
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			DString code;
			code.init(allocator, 128);
			uint content_start = (uint)next;
			uint content_end   = content_start;
			usz j              = next;
			while (j < text.len)
			{
				usz je    = line_end_at(text, j);
				String l2 = text[j:je - j];
				usz after = je < text.len ? je + 1 : je;
				if (fence_end(l2, fc, fl))
				{
					content_end = (uint)j;
					j = after;
					break;
				}
				code.append_string(l2);
				code.append_char('\n');
				content_end = (uint)after;
				j = after;
			}
			push_block(doc, MdBlockKind.CODE, 0, false, 0, code.str_view(), info, content_start, content_end);
			code.free();
			i = j;
			continue;
		}

		if (is_blank(line))
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			i = next;
			continue;
		}

		usz hs;
		int hl = heading_level(line, &hs);
		if (hl > 0)
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			push_block(doc, MdBlockKind.HEADING, hl, false, 0, trim_view(line[hs:line.len - hs]), "", off, (uint)e);
			i = next;
			continue;
		}

		if (is_thematic_break(line))
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			push_block(doc, MdBlockKind.RULE, 0, false, 0, "", "", off, (uint)e);
			i = next;
			continue;
		}

		String t = trim_view(line);
		if (t.len > 0 && t[0] == '>')
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			DString q;
			q.init(allocator, 64);
			usz k = i;
			while (k < text.len)
			{
				usz ke    = line_end_at(text, k);
				String l2 = text[k:ke - k];
				String t2 = trim_view(l2);
				if (t2.len == 0 || t2[0] != '>') break;
				usz c = 1;
				if (c < t2.len && t2[c] == ' ') c++;
				if (q.len() > 0) q.append_char(' ');
				q.append_string(trim_view(t2[c:t2.len - c]));
				k = ke < text.len ? ke + 1 : ke;
			}
			push_block(doc, MdBlockKind.QUOTE, 1, false, 0, q.str_view(), "", off, (uint)e);
			q.free();
			i = k;
			continue;
		}

		bool ordered;
		int idx;
		usz cs;
		int indent;
		if (list_marker(line, &ordered, &idx, &cs, &indent))
		{
			flush_paragraph(doc, &para, &para_start, &have_para);
			push_block(
				doc,
				MdBlockKind.LIST_ITEM,
				indent / 2 + 1,
				ordered,
				idx,
				trim_view(line[cs:line.len - cs]),
				"",
				off,
				(uint)e
			);
			i = next;
			continue;
		}

		if (has_table_pipe(line))
		{
			usz ne           = next < text.len ? line_end_at(text, next) : next;
			String next_line = ne > next ? text[next:ne - next] : "";
			bool table_found = false;
			usz table_next   = next;
			@pool()
			{
				List{String} header;
				header.init(tmem);
				List{String} delim;
				delim.init(tmem);
				List{MdAlign} aligns;
				aligns.init(tmem);
				split_table_row(line, &header);
				split_table_row(next_line, &delim);
				if (header.len() > 0 && delim.len() == header.len() && table_delimiter(&delim, &aligns))
				{
					flush_paragraph(doc, &para, &para_start, &have_para);
					DString table;
					table.init(allocator, 128);
					table.append_string(trim_view(line));
					table.append_char('\n');
					table.append_string(trim_view(next_line));
					table.append_char('\n');
					uint table_end = (uint)ne;
					usz j          = ne < text.len ? ne + 1 : ne;
					while (j < text.len)
					{
						usz je     = line_end_at(text, j);
						String row = text[j:je - j];
						if (is_blank(row) || !has_table_pipe(row)) break;
						table.append_string(trim_view(row));
						table.append_char('\n');
						table_end = (uint)je;
						j = je < text.len ? je + 1 : je;
					}
					push_block(doc, MdBlockKind.TABLE, 0, false, 0, table.str_view(), "", off, table_end);
					table.free();
					table_found = true;
					table_next = j;
				}
			};
			if (table_found)
			{
				i = table_next;
				continue;
			}
		}

		if (!have_para)
		{
			para_start = off;
			have_para = true;
		}
		else
		{
			para.append_char(' ');
		}
		para.append_string(trim_view(line));
		i = next;
	}

	flush_paragraph(doc, &para, &para_start, &have_para);
	para.free();
	return doc;
}

fn void free_document(MdDocument* doc, Allocator allocator)
{
	if (!doc) return;
	for (sz i = 0; i < doc.blocks.len(); i++)
	{
		doc.blocks[i].text.free(allocator);
		doc.blocks[i].language.free(allocator);
	}
	doc.blocks.free();
	alloc::free(allocator, doc);
}

fn usz find_char(String s, usz from, char ch)
{
	usz i = from;
	while (i < s.len)
	{
		if (s[i] == ch) return i;
		i++;
	}
	return s.len;
}

fn usz find_pair(String s, usz from, char a, char b)
{
	usz i = from;
	while (i + 1 < s.len)
	{
		if (s[i] == a && s[i + 1] == b) return i;
		i++;
	}
	return s.len;
}

fn void flush_plain(List{MdInline}* out, String text, usz* plain, usz end)
{
	if (end > *plain) out.push({ .text = text[*plain:end - *plain], .style = MdStyle.TEXT });
	*plain = end;
}

fn void parse_inlines(Allocator allocator, String text, List{MdInline}* out)
{
	out.init(allocator);
	usz i     = 0;
	usz plain = 0;
	while (i < text.len)
	{
		char c = text[i];

		if (c == '`')
		{
			usz close = find_char(text, i + 1, '`');
			if (close < text.len)
			{
				flush_plain(out, text, &plain, i);
				out.push({ .text = text[i + 1:close - i - 1], .style = MdStyle.CODE });
				i = close + 1;
				plain = i;
				continue;
			}
		}

		if ((c == '*' || c == '_') && i + 1 < text.len && text[i + 1] == c)
		{
			usz close = find_pair(text, i + 2, c, c);
			if (close < text.len)
			{
				flush_plain(out, text, &plain, i);
				out.push({ .text = text[i + 2:close - i - 2], .style = MdStyle.STRONG });
				i = close + 2;
				plain = i;
				continue;
			}
		}

		if (c == '*' || c == '_')
		{
			usz close = find_char(text, i + 1, c);
			if (close < text.len)
			{
				flush_plain(out, text, &plain, i);
				out.push({ .text = text[i + 1:close - i - 1], .style = MdStyle.EM });
				i = close + 1;
				plain = i;
				continue;
			}
		}

		if (c == '[')
		{
			usz close = find_char(text, i + 1, ']');
			if (close < text.len && close + 1 < text.len && text[close + 1] == '(')
			{
				usz paren = find_char(text, close + 2, ')');
				if (paren < text.len)
				{
					flush_plain(out, text, &plain, i);
					out.push({ .text = text[i + 1:close - i - 1], .style = MdStyle.LINK });
					i = paren + 1;
					plain = i;
					continue;
				}
			}
		}

		i++;
	}
	flush_plain(out, text, &plain, text.len);
}