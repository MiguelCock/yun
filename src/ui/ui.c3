module yun::ui;

import raylib6::rl;
import std::io::file;
import std::math;
import yun::fonts;
import yun::style;
import yun::theme;

const int BASE_SIZE          = 16;
const int ROUNDED_SEGMENTS   = 4;
const int MAX_UI_FONT_CACHE  = 64;
const String UI_BUNDLED_FONT = "assets/fonts/JetBrainsMono-Regular.ttf";

struct UiFontCacheEntry
{
	RLFont font;
	int px;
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

fn RLFont load_cached_font(int px)
{
	for (int i = 0; i < g_ui_font_cache_count; i++)
	{
		if (g_ui_font_cache[i].px == px) return g_ui_font_cache[i].font;
	}
	if (g_ui_font_cache_count >= MAX_UI_FONT_CACHE) clear_font_cache();
	RLFont font   = { };
	String family = (String)g_ui_font_family[0:g_ui_font_family_len];
	String path   = "";
	if (g_ui_font_source != null && family.len > 0 && family.compare_to("JetBrains Mono") != 0)
	{
		path = g_ui_font_source.path_for(family);
	}
	if (path.len > 0 && file::exists(path))
	{
		@pool()
		{
			ZString zpath = path.zstr_tcopy();
			font = rl::load_font_ex(zpath, px, null, 0);
		};
	}
	else
	{
		if (file::exists(UI_BUNDLED_FONT))
		{
			font = rl::load_font_ex(UI_BUNDLED_FONT, px, null, 0);
		}
		else
		{
			@pool()
			{
				String exe    = rl::get_application_directory().str_view();
				String joined = string::format(tmem, "%s%s", exe, UI_BUNDLED_FONT);
				font = file::exists(joined)
					? rl::load_font_ex(joined.zstr_tcopy(), px, null, 0)
					: rl::load_font_ex(UI_BUNDLED_FONT, px, null, 0);
			};
		}
	}
	if (font.texture.id > 0) font.texture.set_filter(RLTextureFilter.POINT);
	g_ui_font_cache[g_ui_font_cache_count] = { .font = font, .px = px };
	g_ui_font_cache_count++;
	return font;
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

fn void text_draw_ex(RLFont font, ZString text, RLVector2 position, float size, float rotation, RLColor color)
{
	if (!text) return;
	if (g_ui_font_cache_active && size > 0.0f && is_ui_font(font))
	{
		int px = physical_text_px(size);
		rl::draw_text_ex(load_cached_font(px), text, position, (float)px / g_render_scale, rotation, color);
		return;
	}
	rl::draw_text_ex(font, text, position, size, rotation, color);
}

fn RLVector2 measure_text_ex(RLFont font, ZString text, float size, float spacing)
{
	if (!text) return { 0.0f, 0.0f };
	if (g_ui_font_cache_active && size > 0.0f && is_ui_font(font))
	{
		int px = physical_text_px(size);
		return rl::measure_text_ex(load_cached_font(px), text, (float)px / g_render_scale, spacing);
	}
	return rl::measure_text_ex(font, text, size, spacing);
}

fn void reset()
{
	clear_font_cache();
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
	if (text.len == 0 || max_width <= 0.0f) return "";
	if (measure_text(font, text, size) <= max_width) return text;

	String ellipsis      = "...";
	float ellipsis_width = measure_text(font, ellipsis, size);
	if (max_width <= ellipsis_width) return "";

	usz end       = 0;
	usz last_good = 0;
	while (end < text.len)
	{
		end = next_utf8(text, end);
		if (measure_text(font, text[0:end], size) + ellipsis_width > max_width) break;
		last_good = end;
	}
	if (last_good == 0) return "";
	return string::format(tmem, "%s...", text[0:last_good]);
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

fn float roundness_for(Rect r, float radius)
{
	float max = math::min(r.width, r.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

fn void rounded_rect(Rect r, float radius, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rounded(r, roundness_for(r, radius), ROUNDED_SEGMENTS, color);
}

fn void rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(r, roundness_for(r, radius), ROUNDED_SEGMENTS, thickness, color);
}

fn float style_radius(float profile_radius)
{
	float user = math::clamp(g_corner_radius, 0.0f, 16.0f);
	if (user <= 0.0f) return 0.0f;
	float adjusted = profile_radius + (user - 6.0f);
	if (adjusted < 0.0f) adjusted = 0.0f;
	return pxf(adjusted);
}

fn float row_radius()
{
	return style_radius(style::geometry().row_radius);
}

fn float style_panel_radius()
{
	return style_radius(style::geometry().panel_radius);
}

fn float style_card_radius()
{
	return style_radius(style::geometry().card_radius);
}

fn RLColor style_editor_text()
{
	return theme::current().editor_text;
}

fn RLColor style_editor_placeholder()
{
	return theme::current().editor_placeholder;
}

fn RLColor style_editor_ghost()
{
	return theme::current().editor_ghost;
}

fn RLColor style_editor_caret()
{
	return theme::current().editor_caret;
}

fn RLColor style_editor_gutter_bg()
{
	return theme::current().editor_gutter_bg;
}

fn RLColor style_editor_gutter_text()
{
	return theme::current().editor_gutter_text;
}

fn RLColor style_editor_current_line()
{
	return theme::current().editor_current_line;
}

fn RLColor style_editor_selection()
{
	return theme::current().editor_selection;
}

fn RLColor style_editor_scrollbar()
{
	return theme::current().editor_scrollbar;
}

fn RLColor style_editor_diag_error()
{
	return theme::current().diag_error;
}

fn RLColor style_editor_diag_warning()
{
	return theme::current().diag_warning;
}

enum ControlState : int
{
	NORMAL,
	HOVER,
	PRESSED,
	FOCUSED,
	SELECTED,
	TOGGLED,
	DISABLED,
}

fn bool pointer_in(Rect r, RLVector2 point)
{
	return point[0] >= r.x && point[0] <= r.x + r.width && point[1] >= r.y && point[1] <= r.y + r.height;
}

fn ControlState control_state_at(Rect r, RLVector2 mouse, bool mouse_down, bool enabled, bool focused)
{
	return control_state_full(r, mouse, mouse_down, enabled, focused, false, false);
}

fn ControlState control_state(Rect r, bool enabled, bool focused)
{
	return control_state_at(
		r,
		rl::get_mouse_position(),
		rl::is_mouse_button_down(rl::RLMouseButton.LEFT),
		enabled,
		focused
	);
}

fn RLColor control_fill(ControlState state, RLColor normal, RLColor hover, RLColor pressed, RLColor disabled)
{
	return control_fill_full(state, normal, hover, pressed, pressed, pressed, disabled);
}

fn RLColor control_fill_full(
	ControlState state,
	RLColor normal,
	RLColor hover,
	RLColor pressed,
	RLColor selected,
	RLColor toggled,
	RLColor disabled
)
{
	switch (state)
	{
		case ControlState.HOVER:
			return hover;
		case ControlState.PRESSED:
			return pressed;
		case ControlState.SELECTED:
			return selected;
		case ControlState.TOGGLED:
			return toggled;
		case ControlState.DISABLED:
			return disabled;
		case ControlState.NORMAL:
		case ControlState.FOCUSED:
			return normal;
	}
}

fn RLColor control_text(ControlState state, RLColor normal, RLColor disabled)
{
	return state == ControlState.DISABLED ? disabled : normal;
}

fn void rounded_top(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rec({ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height }, color);
	rl::draw_rectangle_rec({ .x = r.x, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_rectangle_rec({ .x = r.x + r.width - rad, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_circle_sector({ r.x + rad, r.y + rad }, rad, 180.0f, 360.0f, ROUNDED_SEGMENTS, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + rad }, rad, 180.0f, 360.0f, ROUNDED_SEGMENTS, color);
}

fn void rounded_bottom(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rec({ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height }, color);
	rl::draw_rectangle_rec({ .x = r.x, .y = r.y, .width = rad, .height = r.height - rad }, color);
	rl::draw_rectangle_rec({ .x = r.x + r.width - rad, .y = r.y, .width = rad, .height = r.height - rad }, color);
	rl::draw_circle_sector({ r.x + rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, ROUNDED_SEGMENTS, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, ROUNDED_SEGMENTS, color);
}
const float SCROLLBAR_MIN_THUMB = 24.0f;

fn Rect scrollbar_thumb(Rect track, float content, float view, float scroll, bool horizontal)
{
	if (content <= view || content <= 0.0f || view <= 0.0f) return track;
	float track_len = horizontal ? track.width : track.height;
	if (track_len <= 0.0f) return track;
	float thumb_len = track_len * (view / content);
	float min_len   = pxf(SCROLLBAR_MIN_THUMB);
	if (thumb_len < min_len) thumb_len = min_len;
	if (thumb_len > track_len) thumb_len = track_len;
	float max_scroll = content - view;
	float t          = max_scroll > 0.0f ? scroll / max_scroll : 0.0f;
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
	if (horizontal)
	{
		return {
			.x = track.x + t * (track.width - thumb_len),
			.y = track.y,
			.width = thumb_len,
			.height = track.height,
		};
	}
	return {
		.x = track.x,
		.y = track.y + t * (track.height - thumb_len),
		.width = track.width,
		.height = thumb_len,
	};
}

fn void draw_scrollbar(
	Rect track,
	float content,
	float view,
	float scroll,
	bool horizontal,
	RLColor track_color,
	RLColor thumb_color,
	RLColor hover_color
)
{
	if (content <= view || content <= 0.0f || view <= 0.0f) return;
	float radius = math::min(row_radius(), math::min(track.width, track.height) * 0.5f);
	rounded_rect(track, radius, track_color);
	Rect thumb   = scrollbar_thumb(track, content, view, scroll, horizontal);
	bool hovered = pointer_in(track, rl::get_mouse_position());
	rounded_rect(thumb, radius, hovered ? hover_color : thumb_color);
}
fn void empty_state_styled(RLFont font, Rect area, String title, String hint, RLColor title_color, RLColor hint_color)
{
	float title_size = (float)tpx(16);
	float hint_size  = (float)tpx(13);
	float gap        = pxf(6.0f);
	float height     = title_size + (hint.len > 0 ? gap + hint_size : 0.0f);
	float y          = area.y + (area.height - height) * 0.5f;
	@pool()
	{
		ZString title_z = title.zstr_tcopy();
		float title_w   = ui::measure_text_ex(font, title_z, title_size, 0.0f)[0];
		ui::text_draw_ex(font, title_z, { area.x + (area.width - title_w) * 0.5f, y }, title_size, 0.0f, title_color);
		if (hint.len > 0)
		{
			ZString hint_z = hint.zstr_tcopy();
			float hint_w   = ui::measure_text_ex(font, hint_z, hint_size, 0.0f)[0];
			ui::text_draw_ex(
				font,
				hint_z,
				{ area.x + (area.width - hint_w) * 0.5f, y + title_size + gap },
				hint_size,
				0.0f,
				hint_color
			);
		}
	};
}

fn void empty_state(RLFont font, Rect area, String title, String hint)
{
	Theme* t = theme::current();
	empty_state_styled(font, area, title, hint, t.panel_dim, t.panel_disabled);
}

fn void loading_state(RLFont font, Rect area, String label)
{
	empty_state(font, area, label, "");
}

fn void separator_h(Rect r)
{
	rounded_rect(r, 0.0f, theme::current().separator);
}

fn void separator_v(Rect r)
{
	rounded_rect(r, 0.0f, theme::current().separator);
}