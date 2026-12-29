module yun::ai;

import std::core::ascii;
import std::core::dstring;

fn bool ai_sanitize_scheme_dangerous(String url)
{
	usz start = 0;
	while (start < url.len && (url[start] == ' ' || url[start] == '\t' || url[start] == '\n')) start++;
	String clean = url[start:url.len - start];
	if (ai_ci_starts_at(clean, 0, "javascript:")) return true;
	if (ai_ci_starts_at(clean, 0, "vbscript:")) return true;
	if (ai_ci_starts_at(clean, 0, "file:")) return true;
	if (ai_ci_starts_at(clean, 0, "jar:")) return true;
	if (ai_ci_starts_at(clean, 0, "data:")) return true;
	if (ai_ci_starts_at(clean, 0, "blob:")) return true;
	if (ai_ci_starts_at(clean, 0, "about:")) return true;
	return false;
}

fn bool ai_sanitize_url_is_safe(String url)
{
	usz start = 0;
	usz end   = url.len;
	while (start < end && (url[start] == ' ' || url[start] == '\t')) start++;
	while (end > start && (url[end - 1] == ' ' || url[end - 1] == '\t')) end--;
	if (start >= end) return false;
	String clean = url[start:end - start];
	if (ai_sanitize_scheme_dangerous(clean)) return false;
	if (ai_ci_starts_at(
		clean,
		0,
		"http://"
	) || ai_ci_starts_at(clean, 0, "https://") || ai_ci_starts_at(clean, 0, "mailto:")) return true;
	if (clean.contains(":"))
	{
		for (usz i = 0; i < clean.len; i++)
		{
			char c = clean[i];
			if (c == '/' || c == '?' || c == '#') return true;
			if (c == ':') return false;
			if (c == ' ') return false;
		}
	}
	return true;
}

fn String ai_sanitize_links_m(Allocator allocator, String text, bool preserve_markdown)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz i = 0;
	while (i < text.len)
	{
		if (text[i] == '!' && i + 1 < text.len && text[i + 1] == '[')
		{
			usz close = i + 2;
			while (close < text.len && text[close] != ']' && close - i < 256) close++;
			if (close < text.len && close + 1 < text.len && text[close + 1] == '(')
			{
				usz end = close + 2;
				while (end < text.len && text[end] != ')' && end - close < 512) end++;
				if (end < text.len)
				{
					out.append_string("[image: ");
					out.append_string(text[i + 2:close - i - 2]);
					out.append_char(']');
					i = end + 1;
					continue;
				}
			}
		}
		if (text[i] == '[')
		{
			usz close = i + 1;
			while (close < text.len && text[close] != ']' && text[close] != '\n' && close - i < 256) close++;
			if (close + 1 < text.len && text[close] == ']' && text[close + 1] == '(')
			{
				usz end = close + 2;
				while (end < text.len && text[end] != ')' && text[end] != '\n' && end - close < 512) end++;
				if (end < text.len && text[end] == ')')
				{
					String label = text[i + 1:close - i - 1];
					String url   = text[close + 2:end - close - 2];
					out.append_char('[');
					out.append_string(label);
					out.append_char(']');
					if (url.len > 0)
					{
						bool safe_url = ai_sanitize_url_is_safe(url);
						if (preserve_markdown)
						{
							if (safe_url)
							{
								usz us = 0;
								usz ue = url.len;
								while (us < ue && (url[us] == ' ' || url[us] == '\t')) us++;
								while (ue > us && (url[ue - 1] == ' ' || url[ue - 1] == '\t')) ue--;
								out.append_char('(');
								out.append_string(url[us:ue - us]);
								out.append_char(')');
							}
							else
							{
								out.append_string(" ([blocked link])");
							}
						}
						else
						{
							out.append_string(" (");
							if (safe_url)
							{
								usz us = 0;
								usz ue = url.len;
								while (us < ue && (url[us] == ' ' || url[us] == '\t')) us++;
								while (ue > us && (url[ue - 1] == ' ' || url[ue - 1] == '\t')) ue--;
								out.append_string(url[us:ue - us]);
							}
							else
							{
								out.append_string("[blocked link]");
							}
							out.append_char(')');
						}
					}
					i = end + 1;
					continue;
				}
			}
		}
		bool dangerous_at = false;
		bool word_before  = i > 0 && ascii::is_alpha(text[i - 1]);
		if (!word_before)
		{
			if (ai_ci_starts_at(
				text,
				i,
				"javascript:"
			) || ai_ci_starts_at(
				text,
				i,
				"vbscript:"
			) || ai_ci_starts_at(
				text,
				i,
				"file:"
			) || ai_ci_starts_at(text, i, "jar:") || ai_ci_starts_at(text, i, "blob:"))
			{
				dangerous_at = true;
				out.append_string("[blocked-link]");
				if (ai_ci_starts_at(text, i, "javascript:"))
				{
					i += 11;
				}
				else if (ai_ci_starts_at(text, i, "vbscript:"))
				{
					i += 9;
				}
				else if (ai_ci_starts_at(text, i, "file:"))
				{
					i += 5;
				}
				else if (ai_ci_starts_at(text, i, "jar:"))
				{
					i += 4;
				}
				else
				{
					i += 5;
				}
			}
			else if (ai_ci_starts_at(text, i, "data:text/html"))
			{
				dangerous_at = true;
				out.append_string("[blocked-link]");
				i += 14;
			}
		}
		if (dangerous_at) continue;
		out.append_char(text[i]);
		i++;
	}
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String ai_sanitize_links(Allocator allocator, String text)
{
	return ai_sanitize_links_m(allocator, text, false);
}

fn String ai_sanitize_cap_lines(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz line_start      = 0;
	usz line_bytes      = 0;
	usz i               = 0;
	bool truncated_line = false;
	while (i < text.len)
	{
		if (text[i] == 0x1B)
		{
			usz seq_end = ai_sanitize_escape_end(text, i);
			if (seq_end <= i) seq_end = i + 1;
			usz seq_len = seq_end - i;
			if (!truncated_line)
			{
				if (line_bytes + seq_len > AI_SANITIZE_MAX_LINE_BYTES)
				{
					truncated_line = true;
				}
				else
				{
					out.append_bytes(text[i:seq_len]);
					line_bytes += seq_len;
				}
			}
			i = seq_end;
			continue;
		}
		usz start    = i;
		int cp       = 0;
		int consumed = ai_sanitize_utf8_decode(text, &i, &cp);
		if (consumed <= 0) continue;
		if (cp == '\n')
		{
			if (truncated_line) out.append_string("...");
			out.append_char('\n');
			line_start = i;
			line_bytes = 0;
			truncated_line = false;
			continue;
		}
		if (truncated_line) continue;
		if (line_bytes + (usz)consumed > AI_SANITIZE_MAX_LINE_BYTES)
		{
			truncated_line = true;
			continue;
		}
		out.append_bytes(text[start:consumed]);
		line_bytes += (usz)consumed;
	}
	if (truncated_line) out.append_string("...");
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

<*
 Sanitizes untrusted model/agent text for display: strips escape/control sequences, HTML and script/style blocks,
 dangerous link schemes, hidden/bidi controls, and caps line length.
*>
fn String ai_sanitize_display(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	String core  = ai_sanitize_core(allocator, text);
	String links = ai_sanitize_links(allocator, core);
	core.free(allocator);
	String capped = ai_sanitize_cap_lines(allocator, links);
	links.free(allocator);
	return capped;
}

<*
 Sanitizes untrusted model/agent text for the rich transcript: preserves validated SGR styling and safe Markdown
 links while stripping HTML, script/style blocks, unsafe escapes/controls/bidi, and dangerous link schemes.
*>
fn String ai_sanitize_rich_display(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	String core  = ai_sanitize_core_m(allocator, text, true);
	String links = ai_sanitize_links_m(allocator, core, true);
	core.free(allocator);
	String capped = ai_sanitize_cap_lines(allocator, links);
	links.free(allocator);
	return capped;
}

fn String ai_sanitize_strip_ansi(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz i = 0;
	while (i < text.len)
	{
		if (text[i] == 0x1B)
		{
			i = ai_sanitize_escape_end(text, i);
			continue;
		}
		out.append_char(text[i]);
		i++;
	}
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

<*
 Strips escape sequences, non-printable controls, and hidden/bidi controls while preserving markup/code characters for
 proposal parsing.
*>
fn String ai_sanitize_controls(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz i = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (c == 0x1B)
		{
			i = ai_sanitize_escape_end(text, i);
			continue;
		}
		if (c == '\r')
		{
			if (i + 1 < text.len && text[i + 1] == '\n') i++;
			out.append_char('\n');
			i++;
			continue;
		}
		if (c != '\n' && c != '\t' && ((int)c >= 0 && (int)c < 32 || c == 127))
		{
			i++;
			continue;
		}
		int cp       = 0;
		usz before   = i;
		int consumed = ai_sanitize_utf8_decode(text, &i, &cp);
		if (consumed <= 0) continue;
		if (ai_sanitize_is_control(cp) || ai_sanitize_is_bidi_or_hidden(cp)) continue;
		out.append_bytes(text[before:consumed]);
	}
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}