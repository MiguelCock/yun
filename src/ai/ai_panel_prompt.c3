module yun::ai;

import std::collections::list;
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

fn usz ai_utf8_prev_safe(String text, usz index)
{
	if (index == 0 || text.len == 0) return 0;
	if (index > text.len) index = text.len;
	index--;
	while (index > 0 && (((int)text[index] & 0xC0) == 0x80)) index--;
	return index;
}

fn usz ai_utf8_next_safe(String text, usz index)
{
	if (index >= text.len) return text.len;
	index++;
	while (index < text.len && (((int)text[index] & 0xC0) == 0x80)) index++;
	return index;
}

fn usz ai_utf8_align(String text, usz index)
{
	if (index >= text.len) return text.len;
	while (index > 0 && index < text.len && (((int)text[index] & 0xC0) == 0x80)) index--;
	return index;
}

fn void AiPanel.prompt_clear(&self)
{
	ai_str_clear(&self.prompt, self.allocator);
	self.caret = 0;
	self.anchor = 0;
	self.prompt_scroll = 0.0f;
	self.history_cursor = -1;
	self.slash_selected = 0;
	self.slash_dismissed = false;
	self.slash_dismissed_start = 0;
	ai_str_clear(&self.history_draft, self.allocator);
}

fn void AiPanel.prompt_set(&self, String text)
{
	ai_str_clear(&self.prompt, self.allocator);
	self.prompt = text.copy(self.allocator);
	self.caret = self.prompt.len;
	self.anchor = self.caret;
	self.prompt_scroll = 0.0f;
	self.history_cursor = -1;
	self.slash_selected = 0;
	self.slash_dismissed = false;
	self.slash_dismissed_start = 0;
}

fn void ai_panel_prompt_set_raw(AiPanel* panel, String text, usz caret, usz anchor)
{
	ai_str_clear(&panel.prompt, panel.allocator);
	panel.prompt = text;
	panel.caret = ai_utf8_align(panel.prompt, caret);
	panel.anchor = ai_utf8_align(panel.prompt, anchor);
	panel.history_cursor = -1;
}

fn void AiPanel.prompt_selection(&self, usz* out_start, usz* out_end)
{
	usz start = self.anchor <= self.caret ? self.anchor : self.caret;
	usz end   = self.anchor <= self.caret ? self.caret : self.anchor;
	*out_start = ai_utf8_align(self.prompt, start);
	*out_end = ai_utf8_align(self.prompt, end);
}

fn bool AiPanel.prompt_has_selection(&self)
{
	usz start = 0;
	usz end   = 0;
	self.prompt_selection(&start, &end);
	return start < end;
}

fn void AiPanel.prompt_select_all(&self)
{
	self.anchor = 0;
	self.caret = self.prompt.len;
}

fn String AiPanel.prompt_selected_text(&self, Allocator allocator)
{
	usz start = 0;
	usz end   = 0;
	self.prompt_selection(&start, &end);
	if (start >= end) return "";
	return self.prompt[start:end - start].copy(allocator);
}

fn void AiPanel.prompt_replace_range(&self, usz start, usz end, String insertion)
{
	if (end > self.prompt.len) end = self.prompt.len;
	if (start > self.prompt.len) start = self.prompt.len;
	start = ai_utf8_align(self.prompt, start);
	end = ai_utf8_align(self.prompt, end);
	if (end < start)
	{
		usz swap = start;
		start = end;
		end = swap;
	}
	usz removed  = end - start;
	usz base_len = self.prompt.len - removed;
	if (base_len >= AI_PANEL_MAX_PROMPT_BYTES) return;
	usz room       = AI_PANEL_MAX_PROMPT_BYTES - base_len;
	usz insert_len = insertion.len <= room ? insertion.len : ai_utf8_prefix_len_safe(insertion, room);
	DString out;
	out.init(self.allocator, (sz)(base_len + insert_len));
	out.append_bytes(self.prompt[0:start]);
	if (insert_len > 0) out.append_bytes(insertion[0:insert_len]);
	if (end < self.prompt.len) out.append_bytes(self.prompt[end:self.prompt.len - end]);
	String next = out.len() > 0 ? out.str_view().copy(self.allocator) : "";
	out.free();
	ai_str_clear(&self.prompt, self.allocator);
	self.prompt = next;
	self.caret = start + insert_len;
	self.anchor = self.caret;
	self.history_cursor = -1;
}

fn void AiPanel.prompt_replace_selection(&self, String insertion)
{
	usz start = 0;
	usz end   = 0;
	self.prompt_selection(&start, &end);
	self.prompt_replace_range(start, end, insertion);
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

fn void AiPanel.prompt_backspace(&self)
{
	if (self.prompt_has_selection())
	{
		self.prompt_replace_selection("");
		return;
	}
	if (self.caret == 0) return;
	usz prev    = ai_utf8_prev_safe(self.prompt, self.caret);
	String head = self.prompt[0:prev];
	String tail = self.prompt[self.caret..];
	DString out;
	out.init(self.allocator, (sz)(head.len + tail.len));
	out.append_bytes(head);
	out.append_bytes(tail);
	String next = out.str_view().copy(self.allocator);
	out.free();
	ai_str_clear(&self.prompt, self.allocator);
	self.prompt = next;
	self.caret = prev;
	self.anchor = prev;
	self.history_cursor = -1;
}

fn void AiPanel.prompt_delete(&self)
{
	if (self.prompt_has_selection())
	{
		self.prompt_replace_selection("");
		return;
	}
	if (self.caret >= self.prompt.len) return;
	usz next    = ai_utf8_next_safe(self.prompt, self.caret);
	String head = self.prompt[0:self.caret];
	String tail = self.prompt[next..];
	DString out;
	out.init(self.allocator, (sz)(head.len + tail.len));
	out.append_bytes(head);
	out.append_bytes(tail);
	String result = out.str_view().copy(self.allocator);
	out.free();
	ai_str_clear(&self.prompt, self.allocator);
	self.prompt = result;
	self.anchor = self.caret;
	self.history_cursor = -1;
}

fn void AiPanel.prompt_move_left(&self, bool select)
{
	usz target = ai_utf8_prev_safe(self.prompt, self.caret);
	if (self.prompt_has_selection() && !select)
	{
		usz start = 0;
		usz end   = 0;
		self.prompt_selection(&start, &end);
		target = start;
	}
	self.caret = target;
	if (!select)
	{
		self.anchor = target;
		self.history_cursor = -1;
	}
}

fn void AiPanel.prompt_move_right(&self, bool select)
{
	usz target = ai_utf8_next_safe(self.prompt, self.caret);
	if (self.prompt_has_selection() && !select)
	{
		usz start = 0;
		usz end   = 0;
		self.prompt_selection(&start, &end);
		target = end;
	}
	self.caret = target;
	if (!select)
	{
		self.anchor = target;
		self.history_cursor = -1;
	}
}

fn void AiPanel.prompt_move_home(&self, bool select)
{
	usz line_start = self.caret;
	while (line_start > 0 && self.prompt[line_start - 1] != '\n') line_start--;
	self.caret = line_start;
	if (!select) self.anchor = line_start;
}

fn void AiPanel.prompt_move_end(&self, bool select)
{
	usz line_end = self.caret;
	while (line_end < self.prompt.len && self.prompt[line_end] != '\n') line_end++;
	self.caret = line_end;
	if (!select) self.anchor = line_end;
}

fn void AiPanel.prompt_caret_to(&self, usz offset, bool select)
{
	offset = ai_utf8_align(self.prompt, offset);
	self.caret = offset;
	if (!select) self.anchor = offset;
	self.history_cursor = -1;
}

fn bool AiPanel.prompt_history_previous(&self)
{
	AiPanelSession* session = self.active_session();
	if (!session || session.history.len() == 0) return false;
	if (self.history_cursor < 0)
	{
		ai_str_clear(&self.history_draft, self.allocator);
		self.history_draft = self.prompt.copy(self.allocator);
		self.history_cursor = (int)session.history.len() - 1;
	}
	else if (self.history_cursor > 0)
	{
		self.history_cursor--;
	}
	else
	{
		return false;
	}
	String entry = session.history.get((sz)self.history_cursor);
	ai_str_clear(&self.prompt, self.allocator);
	self.prompt = entry.copy(self.allocator);
	self.caret = self.prompt.len;
	self.anchor = self.caret;
	self.prompt_scroll = 0.0f;
	return true;
}

fn bool AiPanel.prompt_history_next(&self)
{
	AiPanelSession* session = self.active_session();
	if (!session || self.history_cursor < 0) return false;
	if (self.history_cursor + 1 < (int)session.history.len())
	{
		self.history_cursor++;
		String entry = session.history.get((sz)self.history_cursor);
		ai_str_clear(&self.prompt, self.allocator);
		self.prompt = entry.copy(self.allocator);
	}
	else
	{
		self.history_cursor = -1;
		ai_str_clear(&self.prompt, self.allocator);
		self.prompt = self.history_draft.len > 0 ? self.history_draft.copy(self.allocator) : "";
		ai_str_clear(&self.history_draft, self.allocator);
	}
	self.caret = self.prompt.len;
	self.anchor = self.caret;
	self.prompt_scroll = 0.0f;
	return true;
}