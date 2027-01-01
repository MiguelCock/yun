module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;

fn usz prev_utf8(String text, usz i)
{
	return text_utf8_prev(text, i);
}

fn usz utf8_caret_index(String text, usz i)
{
	return text_utf8_align(text, i);
}

fn usz utf8_count(String text)
{
	return text_utf8_count(text);
}

fn RLVector2 measure_text_size(RLFont font, String text, float size)
{
	RLVector2 result = { 0.0f, 0.0f };
	if (text.len == 0) return result;
	@pool()
	{
		result = measure_text_ex(font, text.zstr_tcopy(), size, 0.0f);
	};
	return result;
}

fn float measure_text_prefix(RLFont font, String text, float size, usz end)
{
	usz at = utf8_caret_index(text, end);
	if (at == 0) return 0.0f;
	return measure_text(font, text[0:at], size);
}

fn float text_caret_x(RLFont font, String text, float size, usz caret)
{
	return measure_text_prefix(font, text, size, caret);
}

fn usz text_caret_index_at_x(RLFont font, String text, float size, float x)
{
	if (text.len == 0 || x <= 0.0f) return 0;
	float total = measure_text(font, text, size);
	if (x >= total) return text.len;
	usz index  = 0;
	float prev = 0.0f;
	while (index < text.len)
	{
		usz next     = text_utf8_next(text, index);
		float next_x = measure_text(font, text[0:next], size);
		if (x < next_x)
		{
			float mid = (prev + next_x) * 0.5f;
			return x < mid ? index : next;
		}
		prev = next_x;
		index = next;
	}
	return text.len;
}

fn float text_scroll_to_caret(float caret_x, float view_width, float scroll)
{
	if (view_width <= 0.0f) return 0.0f;
	if (caret_x < scroll) scroll = caret_x;
	if (caret_x > scroll + view_width) scroll = caret_x - view_width;
	if (scroll < 0.0f) scroll = 0.0f;
	return scroll;
}

fn void text_draw(RLFont font, String text, float x, float y, float size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		text_draw_ex(font, text.zstr_tcopy(), { x, y }, size, 0.0f, color);
	};
}

fn void text_draw_elided(RLFont font, String text, float x, float y, float size, float max_width, RLColor color)
{
	if (text.len == 0 || max_width <= 0.0f) return;
	@pool()
	{
		String shown = elide_text(font, text, size, max_width);
		if (shown.len > 0) text_draw(font, shown, x, y, size, color);
	};
}

fn void text_draw_in_rect(
	RLFont font,
	String text,
	Rect clip,
	float x,
	float y,
	float size,
	RLColor color,
	RLCamera2D* camera = null
)
{
	if (text.len == 0 || clip.width <= 0.0f || clip.height <= 0.0f) return;
	Rect scissor = clip_rect_for_camera(clip, camera);
	if (scissor.width <= 0.0f || scissor.height <= 0.0f) return;
	rl::begin_scissor_mode((int)scissor.x, (int)scissor.y, (int)scissor.width, (int)scissor.height);
	text_draw(font, text, x, y, size, color);
	rl::end_scissor_mode();
}

fn Rect clip_rect_for_camera(Rect clip, RLCamera2D* camera = null)
{
	if (camera == null) return clip;
	RLCamera2D cam = *camera;
	RLVector2 tl   = rl::get_world_to_screen2d({ clip.x, clip.y }, cam);
	RLVector2 br   = rl::get_world_to_screen2d({ clip.x + clip.width, clip.y + clip.height }, cam);
	return {
		.x = tl[0],
		.y = tl[1],
		.width = br[0] - tl[0],
		.height = br[1] - tl[1],
	};
}

fn bool utf8_codepoint_valid(int codepoint)
{
	return codepoint >= 0 && codepoint <= 0x10FFFF && !(codepoint >= 0xD800 && codepoint <= 0xDFFF);
}

fn int encode_utf8(int codepoint, char* out)
{
	if (!utf8_codepoint_valid(codepoint)) return 0;
	if (codepoint < 0x80)
	{
		out[0] = (char)codepoint;
		return 1;
	}
	if (codepoint < 0x800)
	{
		out[0] = (char)(0xC0 | (codepoint >> 6));
		out[1] = (char)(0x80 | (codepoint & 0x3F));
		return 2;
	}
	if (codepoint < 0x10000)
	{
		out[0] = (char)(0xE0 | (codepoint >> 12));
		out[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
		out[2] = (char)(0x80 | (codepoint & 0x3F));
		return 3;
	}
	out[0] = (char)(0xF0 | (codepoint >> 18));
	out[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
	out[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
	out[3] = (char)(0x80 | (codepoint & 0x3F));
	return 4;
}

fn bool decode_utf8_next(String text, usz* index, int* codepoint)
{
	if (*index >= text.len) return false;
	int b0 = (int)text[*index] & 0xFF;
	if (b0 == 0) return false;
	if (b0 < 0x80)
	{
		*codepoint = b0;
		*index = *index + 1;
		return true;
	}
	int need;
	int min_cp;
	int cp;
	if ((b0 & 0xE0) == 0xC0)
	{
		need = 1;
		min_cp = 0x80;
		cp = b0 & 0x1F;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		need = 2;
		min_cp = 0x800;
		cp = b0 & 0x0F;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		need = 3;
		min_cp = 0x10000;
		cp = b0 & 0x07;
	}
	else
	{
		return false;
	}
	if (*index + (usz)need >= text.len) return false;
	for (int i = 1; i <= need; i++)
	{
		int b = (int)text[*index + (usz)i] & 0xFF;
		if ((b & 0xC0) != 0x80) return false;
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || !utf8_codepoint_valid(cp)) return false;
	*index = *index + (usz)(need + 1);
	*codepoint = cp;
	return true;
}

<*
 Append one printable UTF-8 codepoint to a NUL-terminated field buffer.
 `capacity` is the maximum byte length excluding the trailing NUL; `buffer` must have at least `capacity + 1` bytes.
*>
fn bool field_text_append(char* buffer, int* len, int capacity, int codepoint)
{
	if (codepoint < 32 || codepoint == 127 || !utf8_codepoint_valid(codepoint)) return false;
	char[4] encoded;
	int count = encode_utf8(codepoint, &encoded[0]);
	if (count <= 0 || *len < 0 || *len + count > capacity) return false;
	for (int i = 0; i < count; i++) buffer[*len + i] = encoded[i];
	*len += count;
	buffer[*len] = 0;
	return true;
}

fn void field_text_backspace(char* buffer, int* len)
{
	if (*len <= 0) return;
	(*len)--;
	while (*len > 0 && (((int)buffer[*len] & 0xC0) == 0x80)) (*len)--;
	buffer[*len] = 0;
}

fn int field_text_paste(char* buffer, int* len, int capacity, String text)
{
	int appended = 0;
	usz index    = 0;
	while (index < text.len)
	{
		usz start = index;
		int codepoint;
		if (!decode_utf8_next(text, &index, &codepoint))
		{
			index = start + 1;
			continue;
		}
		if (codepoint < 32 || codepoint == 127) continue;
		if (!field_text_append(buffer, len, capacity, codepoint)) break;
		appended++;
	}
	return appended;
}

fn bool field_text_append_sz(char* buffer, usz* len, int capacity, int codepoint)
{
	int len32 = (int)*len;
	bool ok   = field_text_append(buffer, &len32, capacity, codepoint);
	*len = (usz)len32;
	return ok;
}

fn void field_text_backspace_sz(char* buffer, usz* len)
{
	int len32 = (int)*len;
	field_text_backspace(buffer, &len32);
	*len = (usz)len32;
}

fn int field_text_paste_sz(char* buffer, usz* len, int capacity, String text)
{
	int len32    = (int)*len;
	int appended = field_text_paste(buffer, &len32, capacity, text);
	*len = (usz)len32;
	return appended;
}

fn usz utf8_prefix_len(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return text.len;
	usz end = max_bytes;
	while (end > 0 && (((int)text[end] & 0xC0) == 0x80)) end--;
	return end;
}

const int MAX_WORKSPACE_TEXT_FONTS = 16;

struct UiWorkspaceTextFont
{
	uint texture_id;
	String path;
	bool bold;
	bool active;
}

UiWorkspaceTextFont[MAX_WORKSPACE_TEXT_FONTS] g_workspace_text_fonts;

fn String ui_font_face_path(bool bold)
{
	String family = (String)g_ui_font_family[0:g_ui_font_family_len];
	bool bundled  = family.len == 0 || family.compare_to("JetBrains Mono") == 0;
	if (!bundled && g_ui_font_source != null)
	{
		String path = g_ui_font_source.path_for(family);
		if (path.len > 0) return path;
	}
	if (bold && bundled) return UI_BUNDLED_BOLD_FONT;
	return UI_BUNDLED_FONT;
}

fn void register_workspace_text_font(RLFont font, String path, bool bold = false)
{
	if (font.texture.id == 0 || path.len == 0) return;
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (!g_workspace_text_fonts[i].active) continue;
		if (g_workspace_text_fonts[i].texture_id == font.texture.id)
		{
			if (g_workspace_text_fonts[i].path.len > 0) g_workspace_text_fonts[i].path.free(mem);
			g_workspace_text_fonts[i].path = path.copy(mem);
			g_workspace_text_fonts[i].bold = bold;
			return;
		}
	}
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (g_workspace_text_fonts[i].active) continue;
		g_workspace_text_fonts[i] = {
			.texture_id = font.texture.id,
			.path = path.copy(mem),
			.bold = bold,
			.active = true,
		};
		return;
	}
}

fn void unregister_workspace_text_font(RLFont font)
{
	if (font.texture.id == 0) return;
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (!g_workspace_text_fonts[i].active) continue;
		if (g_workspace_text_fonts[i].texture_id != font.texture.id) continue;
		if (g_workspace_text_fonts[i].path.len > 0) g_workspace_text_fonts[i].path.free(mem);
		g_workspace_text_fonts[i] = { };
		return;
	}
}

fn void clear_workspace_text_fonts()
{
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (!g_workspace_text_fonts[i].active) continue;
		if (g_workspace_text_fonts[i].path.len > 0) g_workspace_text_fonts[i].path.free(mem);
		g_workspace_text_fonts[i] = { };
	}
}

fn String workspace_text_font_path(RLFont font)
{
	if (font.texture.id == 0) return "";
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (!g_workspace_text_fonts[i].active) continue;
		if (g_workspace_text_fonts[i].texture_id == font.texture.id) return g_workspace_text_fonts[i].path;
	}
	return "";
}

fn void prepare_workspace_text()
{
	if (!render::render_initialized() || render::render_frame_active()) return;
	(void)render::render_workspace_font_preload(ui_font_face_path(false), false);
	String bold_path = ui_font_face_path(true);
	if (bold_path.compare_to(ui_font_face_path(false)) != 0)
	{
		(void)render::render_workspace_font_preload(bold_path, false);
	}
	for (int i = 0; i < MAX_WORKSPACE_TEXT_FONTS; i++)
	{
		if (!g_workspace_text_fonts[i].active) continue;
		(void)render::render_workspace_font_preload(g_workspace_text_fonts[i].path, false);
	}
	(void)render::render_workspace_text_prewarm();
}