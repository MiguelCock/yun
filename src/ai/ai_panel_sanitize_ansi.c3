module yun::ai;

const usz AI_SANITIZE_MAX_LINE_BYTES = 2048;
const usz AI_SANITIZE_MAX_TAG_BYTES  = 128;
const usz AI_SANITIZE_MAX_SGR_BYTES  = 48;

struct AiAnsiColor
{
	bool set;
	bool rgb;
	int value;
	int r;
	int g;
	int b;
}

struct AiAnsiStyle
{
	bool bold;
	bool dim;
	bool underline;
	bool inverse;
	AiAnsiColor fg;
	AiAnsiColor bg;
}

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
	char[AI_SANITIZE_MAX_SGR_BYTES] csi;
	usz csi_len;
	bool csi_overflow;
}

fn void AiSanitizer.init(&self)
{
	*self = (AiSanitizer) { };
}

fn void ai_ansi_style_reset(AiAnsiStyle* style)
{
	*style = (AiAnsiStyle) { };
}

fn void ai_ansi_color_clear(AiAnsiColor* color)
{
	*color = (AiAnsiColor) { };
}

fn bool ai_sgr_parse_number(String params, usz* index, int* out_value, bool* has_more)
{
	if (*index >= params.len) return false;
	int value  = 0;
	int digits = 0;
	usz i      = *index;
	while (i < params.len && params[i] >= '0' && params[i] <= '9')
	{
		value = value * 10 + (int)(params[i] - '0');
		digits++;
		i++;
		if (digits > 3 || value > 255) return false;
	}
	if (digits == 0) return false;
	*out_value = value;
	if (i < params.len)
	{
		if (params[i] != ';') return false;
		*has_more = true;
		i++;
	}
	else
	{
		*has_more = false;
	}
	*index = i;
	return true;
}

fn bool ai_sgr_next_param(String params, usz* index, int* out_value)
{
	if (*index >= params.len) return false;
	bool has_more = false;
	if (!ai_sgr_parse_number(params, index, out_value, &has_more)) return false;
	if (has_more && *index >= params.len) return false;
	return true;
}

fn bool ai_sanitize_sgr_params_valid(String params)
{
	if (params.len == 0) return true;
	usz i = 0;
	while (i < params.len)
	{
		int code;
		if (!ai_sgr_next_param(params, &i, &code)) return false;
		if (code == 38 || code == 48)
		{
			int mode;
			if (!ai_sgr_next_param(params, &i, &mode)) return false;
			if (mode == 5)
			{
				int index;
				if (!ai_sgr_next_param(params, &i, &index)) return false;
			}
			else if (mode == 2)
			{
				int r;
				int g;
				int b;
				if (!ai_sgr_next_param(params, &i, &r)) return false;
				if (!ai_sgr_next_param(params, &i, &g)) return false;
				if (!ai_sgr_next_param(params, &i, &b)) return false;
			}
			else
			{
				return false;
			}
			continue;
		}
		if (code == 0 || code == 1 || code == 2 || code == 4 || code == 7 || code == 22 || code == 24 || code == 27
			|| code == 39
			|| code == 49
			|| (code >= 30 && code <= 37)
			|| (code >= 40 && code <= 47)
			|| (code >= 90 && code <= 97)
			|| (code >= 100 && code <= 107)) continue;
		return false;
	}
	return true;
}

fn void ai_ansi_apply_codes(AiAnsiStyle* style, String params)
{
	if (params.len == 0)
	{
		ai_ansi_style_reset(style);
		return;
	}
	usz i = 0;
	while (i < params.len)
	{
		int code;
		if (!ai_sgr_next_param(params, &i, &code)) return;
		if (code == 0)
		{
			ai_ansi_style_reset(style);
		}
		else if (code == 1)
		{
			style.bold = true;
		}
		else if (code == 2)
		{
			style.dim = true;
		}
		else if (code == 4)
		{
			style.underline = true;
		}
		else if (code == 7)
		{
			style.inverse = true;
		}
		else if (code == 22)
		{
			style.bold = false;
			style.dim = false;
		}
		else if (code == 24)
		{
			style.underline = false;
		}
		else if (code == 27)
		{
			style.inverse = false;
		}
		else if (code == 39)
		{
			ai_ansi_color_clear(&style.fg);
		}
		else if (code == 49)
		{
			ai_ansi_color_clear(&style.bg);
		}
		else if ((code >= 30 && code <= 37) || (code >= 90 && code <= 97))
		{
			style.fg = {
				.set = true,
				.rgb = false,
				.value = code >= 90 ? code - 90 + 8 : code - 30,
			};
		}
		else if ((code >= 40 && code <= 47) || (code >= 100 && code <= 107))
		{
			style.bg = {
				.set = true,
				.rgb = false,
				.value = code >= 100 ? code - 100 + 8 : code - 40,
			};
		}
		else if (code == 38 || code == 48)
		{
			int mode;
			if (!ai_sgr_next_param(params, &i, &mode)) return;
			AiAnsiColor color = { .set = true };
			if (mode == 5)
			{
				int index;
				if (!ai_sgr_next_param(params, &i, &index)) return;
				color.rgb = false;
				color.value = index;
			}
			else if (mode == 2)
			{
				int r;
				int g;
				int b;
				if (!ai_sgr_next_param(params, &i, &r)) return;
				if (!ai_sgr_next_param(params, &i, &g)) return;
				if (!ai_sgr_next_param(params, &i, &b)) return;
				color.rgb = true;
				color.r = r;
				color.g = g;
				color.b = b;
			}
			else
			{
				return;
			}
			if (code == 38)
			{
				style.fg = color;
			}
			else
			{
				style.bg = color;
			}
		}
	}
}

fn usz ai_sanitize_sgr_len(String text, usz index, bool* valid)
{
	*valid = false;
	if (index + 2 >= text.len) return 0;
	if (text[index] != 0x1B || text[index + 1] != '[') return 0;
	usz i = index + 2;
	while (i < text.len && i - index <= AI_SANITIZE_MAX_SGR_BYTES)
	{
		int b = (int)text[i] & 0xFF;
		if (b >= 0x40 && b <= 0x7E)
		{
			if (b == 'm')
			{
				usz len = i - index + 1;
				if (len <= AI_SANITIZE_MAX_SGR_BYTES && ai_sanitize_sgr_params_valid(text[index + 2:i - (index + 2)]))
				{
					*valid = true;
					return len;
				}
			}
			return 0;
		}
		if (b < 0x20 || b > 0x3F) return 0;
		i++;
	}
	return 0;
}