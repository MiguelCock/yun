module yun::ai;

import std::core::dstring;

const usz AI_SANITIZE_MAX_LINE_BYTES = 2048;
const usz AI_SANITIZE_MAX_TAG_BYTES  = 128;

enum AiSanitizeEscape : int
{
	NONE,
	ESC,
	CSI,
	OSC,
	OSC_ESC,
	STRING,
	STRING_ESC,
	HTML,
}

struct AiSanitizer
{
	AiSanitizeEscape state;
	bool html_tag;
	bool skip_script;
	bool skip_style;
	char[AI_SANITIZE_MAX_TAG_BYTES] tag;
	usz tag_len;
	char[4] pending_utf8;
	usz pending_utf8_len;
}

fn void AiSanitizer.init(&self)
{
	*self = (AiSanitizer) { };
}

fn bool ai_sanitize_is_bidi_or_hidden(int cp)
{
	if (cp >= 0x200B && cp <= 0x200F) return true;
	if (cp >= 0x202A && cp <= 0x202E) return true;
	if (cp >= 0x2060 && cp <= 0x206F) return true;
	if (cp == 0x061C) return true;
	if (cp == 0xFEFF) return true;
	if (cp >= 0xFFF9 && cp <= 0xFFFB) return true;
	return false;
}

fn bool ai_sanitize_is_control(int cp)
{
	if (cp == '\n' || cp == '\t') return false;
	if (cp >= 0 && cp < 32) return true;
	if (cp == 127) return true;
	if (cp >= 0x80 && cp <= 0x9F) return true;
	return false;
}

fn int ai_sanitize_utf8_decode(String text, usz* index, int* out_cp)
{
	if (*index >= text.len) return 0;
	usz start = *index;
	int b0    = (int)text[*index] & 0xFF;
	if (b0 == 0) return 0;
	if (b0 < 0x80)
	{
		*out_cp = b0;
		*index += 1;
		return 1;
	}
	int need   = 0;
	int cp     = 0;
	int min_cp = 0;
	if ((b0 & 0xE0) == 0xC0)
	{
		need = 1;
		cp = b0 & 0x1F;
		min_cp = 0x80;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		need = 2;
		cp = b0 & 0x0F;
		min_cp = 0x800;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		need = 3;
		cp = b0 & 0x07;
		min_cp = 0x10000;
	}
	else
	{
		*index += 1;
		return -1;
	}
	if (*index + (usz)need >= text.len)
	{
		*index += 1;
		return -1;
	}
	for (int i = 1; i <= need; i++)
	{
		int b = (int)text[*index + (usz)i] & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*index = start + 1;
			return -1;
		}
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
	{
		*index = start + 1;
		return -1;
	}
	*out_cp = cp;
	*index = start + (usz)need + 1;
	return need + 1;
}

fn char ai_sanitize_lower(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn bool ai_sanitize_starts_ci(String text, usz index, String lower)
{
	if (index + lower.len > text.len) return false;
	for (usz i = 0; i < lower.len; i++)
	{
		if (ai_sanitize_lower(text[index + i]) != lower[i]) return false;
	}
	return true;
}

fn bool ai_sanitize_contains_ci(String text, String lower)
{
	if (lower.len == 0) return true;
	if (text.len < lower.len) return false;
	for (usz i = 0; i + lower.len <= text.len; i++)
	{
		if (ai_sanitize_starts_ci(text, i, lower)) return true;
	}
	return false;
}

fn void ai_sanitize_append_cp(DString* out, int cp)
{
	if (cp < 0x80)
	{
		out.append_char((char)cp);
	}
	else if (cp < 0x800)
	{
		out.append_char((char)(0xC0 | (cp >> 6)));
		out.append_char((char)(0x80 | (cp & 0x3F)));
	}
	else if (cp < 0x10000)
	{
		out.append_char((char)(0xE0 | (cp >> 12)));
		out.append_char((char)(0x80 | ((cp >> 6) & 0x3F)));
		out.append_char((char)(0x80 | (cp & 0x3F)));
	}
	else
	{
		out.append_char((char)(0xF0 | (cp >> 18)));
		out.append_char((char)(0x80 | ((cp >> 12) & 0x3F)));
		out.append_char((char)(0x80 | ((cp >> 6) & 0x3F)));
		out.append_char((char)(0x80 | (cp & 0x3F)));
	}
}

fn usz ai_sanitize_escape_end(String text, usz index)
{
	usz i = index + 1;
	if (i >= text.len) return i;
	char kind = text[i];
	if (kind == '[')
	{
		i++;
		while (i < text.len)
		{
			int b = (int)text[i] & 0xFF;
			i++;
			if (b >= 0x40 && b <= 0x7E) break;
		}
		return i;
	}
	if (kind == ']')
	{
		i++;
		while (i < text.len)
		{
			if (text[i] == 0x07)
			{
				i++;
				break;
			}
			if (text[i] == 0x1B && i + 1 < text.len && text[i + 1] == '\\')
			{
				i += 2;
				break;
			}
			i++;
		}
		return i;
	}
	if (kind == 'P' || kind == '^' || kind == '_' || kind == 'X')
	{
		i++;
		while (i < text.len)
		{
			if (text[i] == 0x1B && i + 1 < text.len && text[i + 1] == '\\')
			{
				i += 2;
				break;
			}
			i++;
		}
		return i;
	}
	return i + 1;
}

fn usz ai_sanitize_html_tag_end(String text, usz index, bool* is_tag)
{
	*is_tag = false;
	if (index + 1 >= text.len)
	{
		return index + 1;
	}
	char next      = text[index + 1];
	bool tag_start = (next >= 'a' && next <= 'z') || (next >= 'A' && next <= 'Z') || next == '/' || next == '!'
		|| next == '?';
	if (!tag_start) return index + 1;
	*is_tag = true;
	usz i = index + 2;
	while (i < text.len && i - index < AI_SANITIZE_MAX_TAG_BYTES)
	{
		if (text[i] == '>')
		{
			i++;
			break;
		}
		i++;
	}
	return i;
}

fn bool ai_sanitize_tag_is(String tag, String lower_name, bool* closing)
{
	*closing = false;
	usz i = 0;
	if (i < tag.len && tag[i] == '<') i++;
	if (i < tag.len && tag[i] == '/')
	{
		*closing = true;
		i++;
	}
	if (i + lower_name.len > tag.len) return false;
	for (usz j = 0; j < lower_name.len; j++)
	{
		if (ai_sanitize_lower(tag[i + j]) != lower_name[j]) return false;
	}
	usz after = i + lower_name.len;
	if (after >= tag.len) return true;
	char c = tag[after];
	return c == '>' || c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '/';
}

fn String ai_sanitize_core(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	DString out;
	out.init(allocator, (sz)text.len);
	usz i            = 0;
	bool skip_script = false;
	bool skip_style  = false;
	while (i < text.len)
	{
		char c = text[i];
		if (c == 0x1B)
		{
			i = ai_sanitize_escape_end(text, i);
			continue;
		}
		if (c == '<')
		{
			bool is_tag = false;
			usz tag_end = ai_sanitize_html_tag_end(text, i, &is_tag);
			if (!is_tag)
			{
				if (!skip_script && !skip_style) out.append_char('<');
				i = tag_end;
				continue;
			}
			String tag   = text[i:tag_end - i];
			bool closing = false;
			if (ai_sanitize_tag_is(tag, "script", &closing))
			{
				skip_script = !closing;
			}
			else if (ai_sanitize_tag_is(tag, "style", &closing))
			{
				skip_style = !closing;
			}
			i = tag_end;
			continue;
		}
		if (skip_script || skip_style)
		{
			i++;
			continue;
		}
		if (c == '\n')
		{
			out.append_char('\n');
			i++;
			continue;
		}
		if (c == '\r')
		{
			if (i + 1 < text.len && text[i + 1] == '\n') i++;
			out.append_char('\n');
			i++;
			continue;
		}
		if (c == '\t')
		{
			out.append_string("    ");
			i++;
			continue;
		}
		if (((int)c >= 0 && (int)c < 32) || c == 127)
		{
			i++;
			continue;
		}
		int cp       = 0;
		int consumed = ai_sanitize_utf8_decode(text, &i, &cp);
		if (consumed <= 0) continue;
		if (ai_sanitize_is_control(cp) || ai_sanitize_is_bidi_or_hidden(cp)) continue;
		ai_sanitize_append_cp(&out, cp);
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

fn bool ai_sanitize_scheme_dangerous(String url)
{
	usz start = 0;
	while (start < url.len && (url[start] == ' ' || url[start] == '\t' || url[start] == '\n')) start++;
	String clean = url[start:url.len - start];
	if (ai_sanitize_starts_ci(clean, 0, "javascript:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "vbscript:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "file:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "jar:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "data:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "blob:")) return true;
	if (ai_sanitize_starts_ci(clean, 0, "about:")) return true;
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
	if (ai_sanitize_starts_ci(
		clean,
		0,
		"http://"
	) || ai_sanitize_starts_ci(clean, 0, "https://") || ai_sanitize_starts_ci(clean, 0, "mailto:")) return true;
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

fn String ai_sanitize_links(Allocator allocator, String text)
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
						out.append_string(" (");
						if (ai_sanitize_url_is_safe(url))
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
					i = end + 1;
					continue;
				}
			}
		}
		bool dangerous_at = false;
		bool word_before  = i > 0 && ai_sanitize_lower(text[i - 1]) >= 'a' && ai_sanitize_lower(text[i - 1]) <= 'z';
		if (!word_before)
		{
			if (ai_sanitize_starts_ci(
				text,
				i,
				"javascript:"
			) || ai_sanitize_starts_ci(
				text,
				i,
				"vbscript:"
			) || ai_sanitize_starts_ci(
				text,
				i,
				"file:"
			) || ai_sanitize_starts_ci(text, i, "jar:") || ai_sanitize_starts_ci(text, i, "blob:"))
			{
				dangerous_at = true;
				out.append_string("[blocked-link]");
				if (ai_sanitize_starts_ci(text, i, "javascript:"))
				{
					i += 11;
				}
				else if (ai_sanitize_starts_ci(text, i, "vbscript:"))
				{
					i += 9;
				}
				else if (ai_sanitize_starts_ci(text, i, "file:"))
				{
					i += 5;
				}
				else if (ai_sanitize_starts_ci(text, i, "jar:"))
				{
					i += 4;
				}
				else
				{
					i += 5;
				}
			}
			else if (ai_sanitize_starts_ci(text, i, "data:text/html"))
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