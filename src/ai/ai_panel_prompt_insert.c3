module yun::ai;

import std::core::dstring;

enum AiPromptEscape : int
{
	NONE,
	ESC,
	ESC_INTERMEDIATE,
	CSI,
	OSC,
	OSC_ESC,
	STRING,
	STRING_ESC,
}

fn void AiPanel.prompt_insert_text(&self, String text)
{
	if (text.len == 0) return;
	AiPromptEscape state = AiPromptEscape.NONE;
	DString out;
	out.init(self.allocator, (sz)text.len);
	usz i = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (state == AiPromptEscape.ESC)
		{
			i++;
			if (c == '[')
			{
				state = AiPromptEscape.CSI;
			}
			else if (c == ']')
			{
				state = AiPromptEscape.OSC;
			}
			else if (c == 'P' || c == 'X' || c == '^' || c == '_')
			{
				state = AiPromptEscape.STRING;
			}
			else if (((int)c & 0xFF) >= 0x20 && ((int)c & 0xFF) <= 0x2F)
			{
				state = AiPromptEscape.ESC_INTERMEDIATE;
			}
			else
			{
				state = AiPromptEscape.NONE;
			}
			continue;
		}
		if (state == AiPromptEscape.ESC_INTERMEDIATE)
		{
			int b = (int)c & 0xFF;
			i++;
			if (b >= 0x20 && b <= 0x2F)
			{
				continue;
			}
			if (b == 0x1B)
			{
				state = AiPromptEscape.ESC;
			}
			else
			{
				state = AiPromptEscape.NONE;
			}
			continue;
		}
		if (state == AiPromptEscape.CSI)
		{
			int b = (int)c & 0xFF;
			i++;
			if (b >= 0x40 && b <= 0x7E)
			{
				state = AiPromptEscape.NONE;
			}
			else if (b == 0x1B)
			{
				state = AiPromptEscape.ESC;
			}
			continue;
		}
		if (state == AiPromptEscape.OSC)
		{
			i++;
			if (c == 0x07)
			{
				state = AiPromptEscape.NONE;
			}
			else if (c == 0x1B)
			{
				state = AiPromptEscape.OSC_ESC;
			}
			continue;
		}
		if (state == AiPromptEscape.OSC_ESC)
		{
			i++;
			if (c == '\\')
			{
				state = AiPromptEscape.NONE;
			}
			else if (c == 0x1B)
			{
				state = AiPromptEscape.OSC_ESC;
			}
			else
			{
				state = AiPromptEscape.OSC;
			}
			continue;
		}
		if (state == AiPromptEscape.STRING)
		{
			i++;
			if (c == 0x07)
			{
				state = AiPromptEscape.NONE;
			}
			else if (c == 0x1B)
			{
				state = AiPromptEscape.STRING_ESC;
			}
			continue;
		}
		if (state == AiPromptEscape.STRING_ESC)
		{
			i++;
			if (c == '\\')
			{
				state = AiPromptEscape.NONE;
			}
			else if (c == 0x1B)
			{
				state = AiPromptEscape.STRING_ESC;
			}
			else
			{
				state = AiPromptEscape.STRING;
			}
			continue;
		}
		if (c == 0x1B)
		{
			state = AiPromptEscape.ESC;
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
			out.append_char('\t');
			i++;
			continue;
		}
		if (c == '\n')
		{
			out.append_char('\n');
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
	String clean = out.str_view().copy(self.allocator);
	out.free();
	self.prompt_replace_selection(clean);
	clean.free(self.allocator);
}

fn void AiPanel.prompt_insert_codepoint(&self, int cp)
{
	if (cp == '\n')
	{
		self.prompt_insert_text("\n");
		return;
	}
	if (cp < 32 || cp == 127 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return;
	if (ai_sanitize_is_bidi_or_hidden(cp)) return;
	char[4] encoded;
	int count = 0;
	if (cp < 0x80)
	{
		encoded[0] = (char)cp;
		count = 1;
	}
	else if (cp < 0x800)
	{
		encoded[0] = (char)(0xC0 | (cp >> 6));
		encoded[1] = (char)(0x80 | (cp & 0x3F));
		count = 2;
	}
	else if (cp < 0x10000)
	{
		encoded[0] = (char)(0xE0 | (cp >> 12));
		encoded[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
		encoded[2] = (char)(0x80 | (cp & 0x3F));
		count = 3;
	}
	else
	{
		encoded[0] = (char)(0xF0 | (cp >> 18));
		encoded[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
		encoded[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
		encoded[3] = (char)(0x80 | (cp & 0x3F));
		count = 4;
	}
	self.prompt_insert_text((String)encoded[0:count]);
}