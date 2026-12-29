module yun::markdown;

import std::collections::list;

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