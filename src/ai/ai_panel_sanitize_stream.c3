module yun::ai;

import std::core::dstring;

fn bool ai_sanitizer_tag_matches(AiSanitizer* self, String lower, bool* closing)
{
	String tag = (String)self.tag[0:self.tag_len];
	return ai_sanitize_tag_is(tag, lower, closing);
}

fn void ai_sanitizer_flush_tag(AiSanitizer* self, DString* out)
{
	if (self.html_tag && self.tag_len > 0)
	{
		bool closing = false;
		if (ai_sanitizer_tag_matches(self, "script", &closing))
		{
			self.skip_script = !closing;
			self.skip_style = false;
		}
		else if (ai_sanitizer_tag_matches(self, "style", &closing))
		{
			self.skip_style = !closing;
			self.skip_script = false;
		}
		self.tag_len = 0;
		self.html_tag = false;
		return;
	}
	if (self.tag_len > 0)
	{
		if (!self.skip_script && !self.skip_style) out.append_bytes(self.tag[0:self.tag_len]);
		self.tag_len = 0;
	}
}

fn int ai_sanitizer_utf8_need(int lead)
{
	if (lead >= 0xC2 && lead <= 0xDF) return 2;
	if (lead >= 0xE0 && lead <= 0xEF) return 3;
	if (lead >= 0xF0 && lead <= 0xF7) return 4;
	return 0;
}

fn void ai_sanitizer_feed_utf8(AiSanitizer* self, DString* out, String chunk, usz* index)
{
	if (*index >= chunk.len) return;
	if (self.pending_utf8_len == 0)
	{
		int lead = (int)chunk[*index] & 0xFF;
		if (ai_sanitizer_utf8_need(lead) == 0)
		{
			(*index)++;
			return;
		}
		self.pending_utf8[0] = chunk[*index];
		self.pending_utf8_len = 1;
		(*index)++;
	}
	int first = (int)self.pending_utf8[0] & 0xFF;
	int need  = ai_sanitizer_utf8_need(first);
	if (need == 0)
	{
		self.pending_utf8_len = 0;
		return;
	}
	while (self.pending_utf8_len < (usz)need && *index < chunk.len)
	{
		int next = (int)chunk[*index] & 0xFF;
		if ((next & 0xC0) != 0x80)
		{
			self.pending_utf8_len = 0;
			return;
		}
		self.pending_utf8[self.pending_utf8_len] = chunk[*index];
		self.pending_utf8_len++;
		(*index)++;
	}
	if (self.pending_utf8_len < (usz)need) return;
	String sequence = (String)self.pending_utf8[0:self.pending_utf8_len];
	usz at          = 0;
	int cp          = 0;
	self.pending_utf8_len = 0;
	if (ai_sanitize_utf8_decode(sequence, &at, &cp) <= 0) return;
	if (ai_sanitize_is_control(cp) || ai_sanitize_is_bidi_or_hidden(cp)) return;
	ai_sanitize_append_cp(out, cp);
}

fn void ai_sanitizer_feed(AiSanitizer* self, Allocator allocator, String chunk, DString* out)
{
	(void)allocator;
	usz i = 0;
	while (i < chunk.len)
	{
		char c = chunk[i];
		if (self.state == AiSanitizeEscape.HTML)
		{
			if (c == '>' || self.tag_len >= AI_SANITIZE_MAX_TAG_BYTES)
			{
				ai_sanitizer_flush_tag(self, out);
				if (c == '>')
				{
					self.state = AiSanitizeEscape.NONE;
					i++;
					continue;
				}
				self.state = AiSanitizeEscape.NONE;
				continue;
			}
			self.tag[self.tag_len] = c;
			self.tag_len++;
			if (self.tag_len == 2 && !self.html_tag)
			{
				char second    = self.tag[1];
				bool tag_start = (second >= 'a' && second <= 'z') || (second >= 'A' && second <= 'Z') || second == '/'
					|| second == '!'
					|| second == '?';
				if (!tag_start)
				{
					bool was_skip = self.skip_script || self.skip_style;
					self.tag_len = 0;
					self.state = AiSanitizeEscape.NONE;
					if (!was_skip)
					{
						out.append_char('<');
						out.append_char(second);
					}
					i++;
					continue;
				}
				self.html_tag = true;
			}
			i++;
			continue;
		}
		if (self.state == AiSanitizeEscape.NONE && (self.skip_script || self.skip_style))
		{
			if (c == '<')
			{
				self.state = AiSanitizeEscape.HTML;
				self.html_tag = false;
				self.tag[0] = '<';
				self.tag_len = 1;
				i++;
				continue;
			}
			if (c == '>')
			{
				i++;
				continue;
			}
			i++;
			continue;
		}
		if (self.state == AiSanitizeEscape.NONE)
		{
			if (self.pending_utf8_len > 0)
			{
				int next = (int)c & 0xFF;
				if ((next & 0xC0) == 0x80)
				{
					ai_sanitizer_feed_utf8(self, out, chunk, &i);
					continue;
				}
				self.pending_utf8_len = 0;
			}
			if (c == 0x1B)
			{
				self.state = AiSanitizeEscape.ESC;
				i++;
				continue;
			}
			if (c == '<')
			{
				self.state = AiSanitizeEscape.HTML;
				self.html_tag = false;
				self.tag[0] = '<';
				self.tag_len = 1;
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
				if (i + 1 < chunk.len && chunk[i + 1] == '\n') i++;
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
			if (((int)c & 0x80) != 0)
			{
				ai_sanitizer_feed_utf8(self, out, chunk, &i);
				continue;
			}
			int cp       = 0;
			int consumed = ai_sanitize_utf8_decode(chunk, &i, &cp);
			if (consumed <= 0) continue;
			if (ai_sanitize_is_control(cp) || ai_sanitize_is_bidi_or_hidden(cp)) continue;
			ai_sanitize_append_cp(out, cp);
			continue;
		}
		if (self.state == AiSanitizeEscape.ESC)
		{
			if (c == '[')
			{
				self.state = AiSanitizeEscape.CSI;
				self.csi_len = 0;
				self.csi_overflow = false;
			}
			else if (c == ']')
			{
				self.state = AiSanitizeEscape.OSC;
			}
			else if (c == 'P' || c == '^' || c == '_' || c == 'X')
			{
				self.state = AiSanitizeEscape.STRING;
			}
			else
			{
				self.state = AiSanitizeEscape.NONE;
			}
			i++;
			continue;
		}
		if (self.state == AiSanitizeEscape.CSI)
		{
			int b = (int)c & 0xFF;
			i++;
			if (b >= 0x40 && b <= 0x7E)
			{
				if (b == 'm' && !self.csi_overflow)
				{
					String params = (String)self.csi[0:self.csi_len];
					if (ai_sanitize_sgr_params_valid(params))
					{
						out.append_char(0x1B);
						out.append_char('[');
						if (self.csi_len > 0) out.append_bytes(params);
						out.append_char('m');
					}
				}
				self.state = AiSanitizeEscape.NONE;
				self.csi_len = 0;
				self.csi_overflow = false;
			}
			else if (self.csi_len < AI_SANITIZE_MAX_SGR_BYTES)
			{
				self.csi[self.csi_len] = c;
				self.csi_len++;
			}
			else
			{
				self.csi_overflow = true;
			}
			continue;
		}
		if (self.state == AiSanitizeEscape.OSC)
		{
			if (c == 0x07)
			{
				self.state = AiSanitizeEscape.NONE;
				i++;
				continue;
			}
			if (c == 0x1B)
			{
				self.state = AiSanitizeEscape.OSC_ESC;
				i++;
				continue;
			}
			i++;
			continue;
		}
		if (self.state == AiSanitizeEscape.OSC_ESC || self.state == AiSanitizeEscape.STRING_ESC)
		{
			if (c == '\\')
			{
				self.state = AiSanitizeEscape.NONE;
				i++;
				continue;
			}
			if (self.state == AiSanitizeEscape.OSC_ESC)
			{
				self.state = AiSanitizeEscape.OSC;
			}
			else
			{
				self.state = AiSanitizeEscape.STRING;
			}
			i++;
			continue;
		}
		if (self.state == AiSanitizeEscape.STRING)
		{
			if (c == 0x07)
			{
				self.state = AiSanitizeEscape.NONE;
			}
			else if (c == 0x1B)
			{
				self.state = AiSanitizeEscape.STRING_ESC;
			}
			i++;
			continue;
		}
	}
}

<* Feeds a streaming chunk through the stateful sanitizer and returns owned sanitized text. *>
fn String AiSanitizer.feed_text(&self, Allocator allocator, String chunk)
{
	DString out;
	out.init(allocator, (sz)chunk.len + 8);
	ai_sanitizer_feed(self, allocator, chunk, &out);
	if (out.len() == 0)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}