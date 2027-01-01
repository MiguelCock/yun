module yun::ui;

fn bool semantic_utf8_decode(String text, usz index, int* codepoint, usz* next)
{
	if (index >= text.len) return false;
	int b0 = (int)text[index] & 0xFF;
	if (b0 < 0x80)
	{
		*codepoint = b0;
		*next = index + 1;
		return true;
	}
	int need   = 0;
	int cp     = 0;
	int min_cp = 0;
	if (b0 >= 0xC2 && b0 <= 0xDF)
	{
		need = 1;
		cp = b0 & 0x1F;
		min_cp = 0x80;
	}
	else if (b0 >= 0xE0 && b0 <= 0xEF)
	{
		need = 2;
		cp = b0 & 0x0F;
		min_cp = 0x800;
	}
	else if (b0 >= 0xF0 && b0 <= 0xF4)
	{
		need = 3;
		cp = b0 & 0x07;
		min_cp = 0x10000;
	}
	else
	{
		*next = index + 1;
		return false;
	}
	if (text.len - index < (usz)need + 1)
	{
		*next = index + 1;
		return false;
	}
	for (int k = 1; k <= need; k++)
	{
		int b = (int)text[index + (usz)k] & 0xFF;
		if ((b & 0xC0) != 0x80)
		{
			*next = index + 1;
			return false;
		}
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
	{
		*next = index + 1;
		return false;
	}
	*codepoint = cp;
	*next = index + (usz)need + 1;
	return true;
}

fn int semantic_copy_clean(char* dst, int capacity, String text)
{
	if (capacity <= 0) return 0;
	if (capacity <= 1 || text.len == 0)
	{
		dst[0] = 0;
		return 0;
	}
	int limit = capacity - 1;
	int out   = 0;
	usz i     = 0;
	while (i < text.len)
	{
		char c = text[i];
		if (c == 0x1B)
		{
			i = text_sanitize_escape_end(text, i);
			continue;
		}
		int b = (int)c & 0xFF;
		if (b < 0x20 || b == 0x7F)
		{
			if (out > 0 && out < limit && dst[out - 1] != ' ' && dst[out - 1] != '\n') dst[out++] = ' ';
			i++;
			continue;
		}
		if (b < 0x80)
		{
			if (out >= limit) break;
			dst[out++] = c;
			i++;
			continue;
		}
		int cp;
		usz next;
		if (!semantic_utf8_decode(text, i, &cp, &next))
		{
			i = next;
			continue;
		}
		usz start = i;
		i = next;
		if (cp >= 0x80 && cp < 0xA0) continue;
		int seq = cp < 0x800 ? 2 : (cp < 0x10000 ? 3 : 4);
		if (out + seq > limit) break;
		for (int j = 0; j < seq; j++) dst[out + j] = text[start + (usz)j];
		out += seq;
	}
	while (out > 0 && dst[out - 1] == ' ') out--;
	dst[out] = 0;
	return out;
}

fn usz semantic_utf8_excerpt_len(String text, usz max_bytes)
{
	if (max_bytes == 0 || text.len == 0) return 0;
	usz i       = 0;
	usz last_ok = 0;
	while (i < text.len)
	{
		usz next;
		if (text[i] == 0x1B)
		{
			next = text_sanitize_escape_end(text, i);
			if (next > max_bytes) break;
			i = next;
			last_ok = i;
			continue;
		}
		int b = (int)text[i] & 0xFF;
		if (b < 0x80)
		{
			next = i + 1;
		}
		else
		{
			int cp;
			if (!semantic_utf8_decode(text, i, &cp, &next))
			{
				next = i + 1;
			}
		}
		if (next > max_bytes) break;
		i = next;
		last_ok = i;
	}
	return last_ok;
}

fn void semantic_node_set_text(char* dst, int* len, int capacity, String text)
{
	*len = semantic_copy_clean(dst, capacity, text);
}

fn String semantic_node_text(char* buffer, int len)
{
	if (len <= 0) return "";
	return (String)buffer[0:(usz)len];
}

fn int semantic_append_uint(char* dst, int len, int capacity, uint value)
{
	char[12] digits = { };
	int count       = 0;
	if (value == 0)
	{
		digits[count] = '0';
		count++;
	}
	while (value > 0 && count < 10)
	{
		digits[count] = (char)('0' + (value % 10));
		count++;
		value /= 10;
	}
	for (int i = count; i > 0 && len < capacity - 1; i--)
	{
		dst[len] = digits[i - 1];
		len++;
	}
	return len;
}

fn String semantic_format_index_key(String prefix, int index, char* buffer, int capacity)
{
	if (buffer == null || capacity <= 1) return "";
	int len = 0;
	for (usz i = 0; i < prefix.len && len < capacity - 12; i++)
	{
		buffer[len] = prefix[i];
		len++;
	}
	if (index < 0 && len < capacity - 1)
	{
		buffer[len] = '-';
		len++;
		index = -index;
	}
	len = semantic_append_uint(buffer, len, capacity, (uint)index);
	return (String)buffer[0:(usz)len];
}

fn String semantic_default_key(WidgetId id, char* buffer, int capacity)
{
	int len = 0;
	if (len < capacity - 1)
	{
		buffer[len] = 'w';
		len++;
	}
	if (len < capacity - 1)
	{
		buffer[len] = ':';
		len++;
	}
	len = semantic_append_uint(buffer, len, capacity, interaction_widget_layer(id));
	if (len < capacity - 1)
	{
		buffer[len] = ':';
		len++;
	}
	len = semantic_append_uint(buffer, len, capacity, interaction_widget_local(id));
	return (String)buffer[0:(usz)len];
}