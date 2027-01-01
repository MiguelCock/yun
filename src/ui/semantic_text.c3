module yun::ui;

fn int semantic_copy_clean(char* dst, int capacity, String text)
{
	if (capacity <= 1 || text.len == 0) return 0;
	int limit = capacity - 1;
	int out   = 0;
	usz i     = 0;
	while (i < text.len && out < limit)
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
			if (out > 0 && dst[out - 1] != ' ' && dst[out - 1] != '\n') dst[out++] = ' ';
			i++;
			continue;
		}
		if (b < 0x80)
		{
			dst[out++] = c;
			i++;
			continue;
		}
		usz next = i + 1;
		while (next < text.len && (((int)text[next] & 0xC0) == 0x80)) next++;
		usz seq = next - i;
		if (seq < 2 || seq > 4 || out + (int)seq > limit)
		{
			i = next;
			continue;
		}
		int cp = 0;
		if (seq == 2)
		{
			cp = ((b & 0x1F) << 6) | ((int)text[i + 1] & 0x3F);
		}
		else if (seq == 3)
		{
			cp = ((b & 0x0F) << 12) | (((int)text[i + 1] & 0x3F) << 6) | ((int)text[i + 2] & 0x3F);
		}
		else
		{
			cp = ((b & 0x07) << 18) | (((int)text[i + 1] & 0x3F) << 12) | (((int)text[i + 2] & 0x3F) << 6)
				| ((int)text[i + 3] & 0x3F);
		}
		if (cp < 0x20 || (cp >= 0x7F && cp < 0xA0) || cp == 0xFFFD) i = next;
		if (cp >= 0x20 && (cp < 0x7F || cp >= 0xA0))
		{
			for (usz j = 0; j < seq; j++) dst[out + (int)j] = text[i + j];
			out += (int)seq;
		}
		i = next;
	}
	while (out > 0 && dst[out - 1] == ' ') out--;
	return out;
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