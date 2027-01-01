module yun::ui;

import raylib6::rl;
import std::io::file;
import std::math;
import yun::fonts;
import yun::render;

const int BASE_SIZE               = 16;
const int ROUNDED_SEGMENTS        = 4;
const int MAX_UI_FONT_CACHE       = 64;
const String UI_BUNDLED_FONT      = "assets/fonts/JetBrainsMono-Regular.ttf";
const String UI_BUNDLED_BOLD_FONT = "assets/fonts/JetBrainsMono-Bold.ttf";

fn RLFont load_font_with_supported_glyphs(ZString path, int px)
{
	RLFont font = { };
	@pool()
	{
		int[] points = fonts::font_glyph_codepoints(tmem);
		rl::set_trace_log_level(rl::RLTraceLogLevel.ERROR);
		font = rl::load_font_ex(path, px, points.ptr, (int)points.len);
		rl::set_trace_log_level(rl::RLTraceLogLevel.INFO);
	};
	return font;
}

struct UiFontCacheEntry
{
	RLFont font;
	int px;
	bool bold;
}

RLFont g_font;
int g_size                  = BASE_SIZE;
float g_layout_scale        = 1.0f;
float g_font_scale          = 1.0f;
float g_ui_scale            = 1.0f;
float g_render_scale        = 1.0f;
float g_corner_radius       = 6.0f;
UiFontCacheEntry[MAX_UI_FONT_CACHE] g_ui_font_cache;
int g_ui_font_cache_count   = 0;
bool g_ui_font_cache_active = false;
fonts::Fonts* g_ui_font_source;
char[128] g_ui_font_family;
int g_ui_font_family_len    = 0;

fn void set_font(RLFont font, int size)
{
	g_font = font;
	g_size = size > 0 ? size : BASE_SIZE;
}

fn void clear_font_cache()
{
	for (int i = 0; i < g_ui_font_cache_count; i++)
	{
		if (g_ui_font_cache[i].font.texture.id > 0) rl::unload_font(g_ui_font_cache[i].font);
		g_ui_font_cache[i] = { };
	}
	g_ui_font_cache_count = 0;
}

fn void configure_fonts(fonts::Fonts* source, String family)
{
	clear_font_cache();
	g_ui_font_source = source;
	g_ui_font_family_len = 0;
	int limit = family.len < 127 ? (int)family.len : 127;
	for (int i = 0; i < limit; i++) g_ui_font_family[i] = family[i];
	g_ui_font_family_len = limit;
	g_ui_font_cache_active = true;
}

fn RLFont load_bundled_font_asset(bool bold, int px)
{
	if (bold)
	{
		if (file::exists(UI_BUNDLED_BOLD_FONT)) return load_font_with_supported_glyphs(UI_BUNDLED_BOLD_FONT, px);
		@pool()
		{
			String exe    = rl::get_application_directory().str_view();
			String joined = string::format(tmem, "%s%s", exe, UI_BUNDLED_BOLD_FONT);
			if (file::exists(joined)) return load_font_with_supported_glyphs(joined.zstr_tcopy(), px);
		};
		return load_font_with_supported_glyphs(UI_BUNDLED_BOLD_FONT, px);
	}
	if (file::exists(UI_BUNDLED_FONT)) return load_font_with_supported_glyphs(UI_BUNDLED_FONT, px);
	@pool()
	{
		String exe    = rl::get_application_directory().str_view();
		String joined = string::format(tmem, "%s%s", exe, UI_BUNDLED_FONT);
		if (file::exists(joined)) return load_font_with_supported_glyphs(joined.zstr_tcopy(), px);
	};
	return load_font_with_supported_glyphs(UI_BUNDLED_FONT, px);
}

fn RLFont load_cached_font_weight(int px, bool bold)
{
	for (int i = 0; i < g_ui_font_cache_count; i++)
	{
		if (g_ui_font_cache[i].px == px && g_ui_font_cache[i].bold == bold) return g_ui_font_cache[i].font;
	}
	if (g_ui_font_cache_count >= MAX_UI_FONT_CACHE) clear_font_cache();
	RLFont font   = { };
	String family = (String)g_ui_font_family[0:g_ui_font_family_len];
	String path   = "";
	bool bundled  = family.len == 0 || family.compare_to("JetBrains Mono") == 0;
	if (g_ui_font_source != null && !bundled)
	{
		path = g_ui_font_source.path_for(family);
	}
	if (bold && bundled)
	{
		font = load_bundled_font_asset(true, px);
		if (font.texture.id == 0) bold = false;
	}
	if (font.texture.id == 0)
	{
		if (path.len > 0 && file::exists(path))
		{
			@pool()
			{
				ZString zpath = path.zstr_tcopy();
				font = load_font_with_supported_glyphs(zpath, px);
			};
		}
		else
		{
			font = load_bundled_font_asset(false, px);
		}
	}
	if (font.texture.id > 0) font.texture.set_filter(RLTextureFilter.POINT);
	g_ui_font_cache[g_ui_font_cache_count] = { .font = font, .px = px, .bold = bold };
	g_ui_font_cache_count++;
	return font;
}

fn RLFont load_cached_font(int px)
{
	return load_cached_font_weight(px, false);
}

fn int physical_text_px(float size)
{
	if (size <= 0.0f) return 0;
	int px = (int)math::round(size * g_render_scale);
	return px < 1 ? 1 : px;
}


fn float render_scale()
{
	return g_render_scale;
}

fn bool is_ui_font(RLFont font)
{
	return g_font.texture.id > 0 && font.texture.id == g_font.texture.id;
}

fn void text_draw_ex_weight(
	RLFont font,
	ZString text,
	RLVector2 position,
	float size,
	float rotation,
	RLColor color,
	bool bold
)
{
	if (!text) return;
	bool ui_cached = g_ui_font_cache_active && size > 0.0f && is_ui_font(font);
	if (render::render_workspace_recording())
	{
		RLFont draw_font = font;
		float draw_size  = size;
		String path      = "";
		if (ui_cached)
		{
			int px = physical_text_px(size);
			draw_font = load_cached_font_weight(px, bold);
			draw_size = (float)px / g_render_scale;
			path = ui_font_face_path(bold);
		}
		else
		{
			path = workspace_text_font_path(font);
		}
		int pixel_size   = draw_font.base_size > 0 ? draw_font.base_size : (int)math::round(draw_size);
		float text_scale = pixel_size > 0 ? draw_size / (float)pixel_size : 0.0f;
		String content   = text.str_view();
		bool ascii_only  = true;
		for (usz i = 0; i < content.len; i++)
		{
			if (((int)content[i] & 0xFF) > 126) ascii_only = false;
		}
		if (path.len > 0 && pixel_size > 0 && pixel_size <= render::RENDER_TEXT_MAX_PIXEL_SIZE && text_scale > 0.0f
			&& !math::is_nan(
			text_scale
		) && !math::is_inf(text_scale))
		{
			render::RenderFont render_font = render::render_workspace_font_lookup(path, pixel_size);
			bool scaled_transform          = render::render_workspace_scaled_transform();
			bool default_padding           = draw_font.glyph_padding == render::RENDER_TEXT_TTF_PADDING;
			bool layout_ok                 = render_font != 0 && default_padding
				&& render::render_workspace_font_raylib_layout(
				render_font
			);
			bool compatible                = layout_ok && (!scaled_transform || ascii_only);
			if (render_font == 0)
			{
				render::render_workspace_font_request(
					path,
					pixel_size,
					draw_font.texture.width,
					draw_font.texture.height,
					draw_font.glyph_padding
				);
			}
			if (compatible)
			{
				render::RenderTextDraw draw = {
					.font = render_font,
					.pixel_size = pixel_size,
					.text = content,
					.position = { position[0], position[1] },
					.scale = text_scale,
					.rotation_radians = math::deg_to_rad(rotation),
					.color = color,
				};
				if (render::render_workspace_text(draw)) return;
				render::render_workspace_text_queue_warm(render_font, pixel_size, content);
			}
		}
		render::render_workspace_legacy_begin();
		if (ui_cached)
		{
			rl::draw_text_ex(draw_font, text, position, draw_size, rotation, color);
		}
		else
		{
			rl::draw_text_ex(font, text, position, size, rotation, color);
		}
		render::render_workspace_legacy_end();
		return;
	}
	if (ui_cached)
	{
		int px           = physical_text_px(size);
		RLFont draw_font = load_cached_font_weight(px, bold);
		rl::draw_text_ex(draw_font, text, position, (float)px / g_render_scale, rotation, color);
		return;
	}
	rl::draw_text_ex(font, text, position, size, rotation, color);
}

fn void text_draw_ex(RLFont font, ZString text, RLVector2 position, float size, float rotation, RLColor color)
{
	text_draw_ex_weight(font, text, position, size, rotation, color, false);
}

fn void text_draw_bold(RLFont font, String text, float x, float y, float size, RLColor color)
{
	if (text.len == 0) return;
	@pool()
	{
		text_draw_ex_weight(font, text.zstr_tcopy(), { x, y }, size, 0.0f, color, true);
	};
}

fn RLVector2 measure_text_ex_weight(RLFont font, ZString text, float size, float spacing, bool bold)
{
	if (!text) return { 0.0f, 0.0f };
	if (g_ui_font_cache_active && size > 0.0f && is_ui_font(font))
	{
		int px           = physical_text_px(size);
		RLFont draw_font = load_cached_font_weight(px, bold);
		return rl::measure_text_ex(draw_font, text, (float)px / g_render_scale, spacing);
	}
	return rl::measure_text_ex(font, text, size, spacing);
}

fn RLVector2 measure_text_ex(RLFont font, ZString text, float size, float spacing)
{
	return measure_text_ex_weight(font, text, size, spacing, false);
}

fn float measure_text_bold(RLFont font, String text, float size)
{
	if (text.len == 0) return 0.0f;
	float width = 0.0f;
	@pool()
	{
		width = measure_text_ex_weight(font, text.zstr_tcopy(), size, 0.0f, true)[0];
	};
	return width;
}

fn void reset()
{
	clear_font_cache();
	clear_workspace_text_fonts();
	g_ui_font_cache_active = false;
	g_ui_font_source = null;
	g_ui_font_family_len = 0;
	g_render_scale = 1.0f;
	g_font = (RLFont) { };
	g_size = BASE_SIZE;
	g_layout_scale = 1.0f;
	g_font_scale = 1.0f;
	g_ui_scale = 1.0f;
	g_corner_radius = 6.0f;
	g_tooltip = "";
	g_tooltip_shortcut = "";
	g_tooltip_anchor = { 0.0f, 0.0f };
	g_tooltip_active = false;
	g_tooltip_last_frame = -10;
	g_frame_count = 0;
	g_tooltip_since = 0.0;
	g_cursor = RLMouseCursor.DEFAULT;
	g_cursor_priority = -1;
	g_animations = true;
	clipboard_reset();
	clip_draw_reset();
	glass_reset();
	semantic_reset();
	interaction_reset();
}

fn float measure_text(RLFont font, String text, float size)
{
	if (text.len == 0) return 0.0f;
	float width = 0.0f;
	@pool()
	{
		width = measure_text_ex(font, text.zstr_tcopy(), size, 0.0f)[0];
	};
	return width;
}

fn usz next_utf8(String text, usz i)
{
	i++;
	while (i < text.len && ((int)text[i] & 0xC0) == 0x80) i++;
	return i;
}

fn String elide_text(RLFont font, String text, float size, float max_width)
{
	return elide_text_mode(font, text, size, max_width, TextElideMode.END);
}

fn RLFont font()
{
	return g_font;
}

fn int size()
{
	return g_size;
}

fn void set_dpi(float font_scale, float layout_scale)
{
	g_font_scale = font_scale >= 1.0f ? font_scale : 1.0f;
	g_layout_scale = layout_scale >= 1.0f ? layout_scale : 1.0f;
	g_render_scale = g_layout_scale > 0.0f ? g_font_scale / g_layout_scale : 1.0f;
	if (g_render_scale < 1.0f) g_render_scale = 1.0f;
}

fn float font_scale()
{
	return g_font_scale;
}

fn float layout_scale()
{
	return g_layout_scale;
}

fn void set_ui_scale(float scale)
{
	g_ui_scale = scale > 0.1f ? scale : 1.0f;
}

fn float ui_scale()
{
	return g_ui_scale;
}

fn float scale()
{
	return g_ui_scale * g_layout_scale;
}

fn float text_scale()
{
	return ((float)g_size / (float)BASE_SIZE) * scale();
}

fn int px(int base)
{
	return (int)math::round((float)base * scale());
}

fn float pxf(float base)
{
	return base * scale();
}

fn int tpx(int base)
{
	return (int)math::round((float)base * text_scale());
}

fn float tpxf(float base)
{
	return base * text_scale();
}

fn int atlas_px(int logical)
{
	int s = (int)math::round((float)logical * g_ui_scale * g_font_scale);
	return s < 1 ? 1 : s;
}

fn int draw_px(int logical)
{
	int s = (int)math::round((float)logical * g_ui_scale * g_layout_scale);
	return s < 1 ? 1 : s;
}

fn void set_corner_radius(float radius)
{
	g_corner_radius = math::clamp(radius, 0.0f, 16.0f);
}

fn float corner_radius()
{
	return pxf(g_corner_radius);
}