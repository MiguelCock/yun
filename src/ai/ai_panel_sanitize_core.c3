module yun::ai;

import std::core::dstring;
import yun::fonts;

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
	if (!ai_ci_starts_at(tag, i, lower_name)) return false;
	usz after = i + lower_name.len;
	if (after >= tag.len) return true;
	char c = tag[after];
	return c == '>' || c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '/';
}

fn String ai_sanitize_core_m(Allocator allocator, String text, bool preserve_sgr)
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
			if (preserve_sgr)
			{
				bool valid = false;
				usz len    = ai_sanitize_sgr_len(text, i, &valid);
				if (valid)
				{
					out.append_bytes(text[i:len]);
					i += len;
					continue;
				}
			}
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
		if (cp >= 0x80 && !fonts::font_glyph_supported(cp))
		{
			ai_sanitize_append_cp(&out, 0xFFFD);
			continue;
		}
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

fn String ai_sanitize_core(Allocator allocator, String text)
{
	return ai_sanitize_core_m(allocator, text, false);
}