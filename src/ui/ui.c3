module yun::ui;

import raylib6::rl;
import std::math;
import yun::skin;
import yun::style;
import yun::theme;

const int BASE_SIZE = 16;

RLFont g_font;
int g_size                 =  BASE_SIZE;
float g_layout_scale       =  1.0f;
float g_font_scale         =  1.0f;
float g_ui_scale           =  1.0f;
float g_corner_radius      =  6.0f;
String g_tooltip           =  "";
String g_tooltip_shortcut  =  "";
RLVector2 g_tooltip_anchor =  { 0.0f, 0.0f };
bool g_tooltip_active      =  false;
int g_tooltip_last_frame   = -10;
int g_frame_count          =  0;
double g_tooltip_since     =  0.0;
RLMouseCursor g_cursor     =  RLMouseCursor.DEFAULT;
int g_cursor_priority      = -1;
bool g_animations          =  true;

const double TOOLTIP_DELAY_SECONDS = 0.35;
const float DURATION_FAST          = 0.10f;
const float DURATION_BASE          = 0.14f;
const float DURATION_SLOW          = 0.24f;
const float MOTION_SECONDS         = DURATION_BASE;

fn void set_font(RLFont font, int size)
{
	g_font = font;
	g_size = size > 0 ? size : BASE_SIZE;
}

fn void set_animations(bool enabled)
{
	g_animations = enabled;
}

fn void reset()
{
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

fn bool animations()
{
	return g_animations;
}

fn bool reduced_motion()
{
	return !g_animations;
}

enum Easing : int
{
	LINEAR,
	OUT_CUBIC,
	SMOOTHSTEP,
}

fn float ease_out_cubic(float t)
{
	t = math::clamp(t, 0.0f, 1.0f);
	float u = 1.0f - t;
	return 1.0f - u * u * u;
}

fn float ease_smoothstep(float t)
{
	t = math::clamp(t, 0.0f, 1.0f);
	return t * t * (3.0f - 2.0f * t);
}

fn float ease_apply(Easing easing, float t)
{
	switch (easing)
	{
		case Easing.LINEAR:
			return math::clamp(t, 0.0f, 1.0f);
		case Easing.OUT_CUBIC:
			return ease_out_cubic(t);
		case Easing.SMOOTHSTEP:
			return ease_smoothstep(t);
	}
}

struct Motion
{
	float value;
	float start;
	float target;
	float progress;
	float duration;
	Easing easing;
}

fn void Motion.configure(&self, float duration, Easing easing = Easing.LINEAR)
{
	self.duration = duration > 0.0f ? duration : DURATION_BASE;
	self.easing = easing;
}

fn void Motion.update_target(&self, float target, float dt = -1.0f)
{
	target = math::clamp(target, 0.0f, 1.0f);
	if (target != self.target)
	{
		self.start = self.value;
		self.target = target;
		self.progress = 0.0f;
	}
	if (!g_animations)
	{
		self.value = self.target;
		self.start = self.target;
		self.progress = 1.0f;
		return;
	}
	float delta = dt;
	if (delta < 0.0f) delta = rl::get_frame_time();
	if (delta < 0.0f) delta = 0.0f;
	float span     = math::abs(self.target - self.start);
	float duration = self.duration > 0.0f ? self.duration : DURATION_BASE;
	if (span > 0.0f) duration *= span;
	self.progress += delta / duration;
	if (self.progress > 1.0f) self.progress = 1.0f;
	float eased = ease_apply(self.easing, self.progress);
	self.value = self.start + (self.target - self.start) * eased;
}

fn void Motion.update(&self, bool visible, float dt = -1.0f)
{
	self.update_target(visible ? 1.0f : 0.0f, dt);
}

fn float Motion.alpha(&self, float scale = 1.0f)
{
	return math::clamp(self.value, 0.0f, 1.0f) * scale;
}

fn float Motion.offset(&self, float distance)
{
	return (1.0f - self.value) * distance;
}

fn bool caret_blink_visible(double elapsed, int blink_ms)
{
	if (blink_ms <= 0) return true;
	float period = (float)blink_ms / 1000.0f;
	if (period <= 0.0f) return true;
	float time  = (float)elapsed;
	float phase = time - math::floor(time / period) * period;
	return phase < period * 0.5f;
}

fn bool caret_visible(double elapsed, int blink_ms)
{
	if (reduced_motion()) return true;
	return caret_blink_visible(elapsed, blink_ms);
}

fn float measure_text(RLFont font, String text, float size)
{
	if (text.len == 0) return 0.0f;
	float width = 0.0f;
	@pool()
	{
		width = rl::measure_text_ex(font, text.zstr_tcopy(), size, 0.0f)[0];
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
	rl::draw_rectangle_rounded(r, roundness_for(r, radius), 16, color);
}

fn void rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(r, roundness_for(r, radius), 16, thickness, color);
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

const int SURFACE_PANEL_ALPHA        = 220;
const int SURFACE_CONTROL_ALPHA      = 172;
const int SURFACE_ROW_ALPHA          = 188;
const int SURFACE_SELECTED_ALPHA     = 190;
const int SURFACE_TOOLTIP_CHIP_ALPHA = 204;

fn RLColor surface_with_alpha(RLColor fill, int alpha)
{
	if (alpha < 0) alpha = 0;
	if (alpha > 255) alpha = 255;
	fill[3] = (char)alpha;
	return fill;
}

fn RLColor surface_base_color(RLColor fill, bool has_image)
{
	(void)has_image;
	return fill;
}

fn RLColor surface_overlay_fill(RLColor fill, int alpha, skin::SurfaceId surface)
{
	if (!skin::surface_ready(surface)) return fill;
	return surface_with_alpha(fill, alpha);
}

fn skin::SurfaceBackdrop surface_app_backdrop()
{
	Theme* t                   = theme::current();
	skin::SurfaceBackdrop base = skin::surface_backdrop_solid(t.window_bg);
	return skin::surface_backdrop_apply(base, t.window_bg, skin::SurfaceId.APP);
}

fn RLColor surface_readable_color(RLColor fg, skin::SurfaceBackdrop backdrop, float min_ratio)
{
	RLColor[2] backgrounds = { backdrop.dark, backdrop.bright };
	return theme::ensure_contrast_many(fg, backgrounds[..], min_ratio);
}

fn RLColor surface_base(RLColor fill, skin::SurfaceId surface)
{
	(void)surface;
	return surface_base_color(fill, false);
}

fn void surface_draw(Rect r, RLColor fill, float radius, skin::SurfaceId surface)
{
	rounded_rect(r, radius, surface_base(fill, surface));
	skin::draw_screen(surface, r, radius);
}

fn void surface_draw_top(Rect r, RLColor fill, float radius, skin::SurfaceId surface)
{
	rounded_top(r, radius, surface_base(fill, surface));
	skin::draw_screen_top(surface, r, radius);
}

fn void panel_surface(Rect r, RLColor fill, RLColor border, skin::SurfaceId surface)
{
	float radius = style_panel_radius();
	surface_draw(r, fill, radius, surface);
	style::StyleGeometry geometry = style::geometry();
	if (geometry.panel_border)
	{
		rounded_rect_lines(r, radius, geometry.panel_border_width, border);
	}
}

fn void panel(Rect r, RLColor fill, RLColor border)
{
	panel_surface(r, fill, border, skin::SurfaceId.PANEL);
}

fn void row(Rect r, RLColor color)
{
	rounded_rect(r, row_radius(), color);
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

fn void focus_ring(Rect r)
{
	Theme* t = theme::current();
	rect_contrast_ring(r, row_radius(), 1.0f, 2.0f, t.focus_ring);
}

fn void rect_contrast_ring(Rect r, float radius, float inner, float outer, RLColor color)
{
	RLColor halo = theme::with_alpha(theme::best_ink(color), 220);
	if (outer > inner)
	{
		rounded_rect_lines(r, radius, outer, halo);
	}
	rounded_rect_lines(r, radius, inner, color);
}

fn void selection_ring(Rect r, float radius, float zoom)
{
	float scale = zoom > 0.0f ? zoom : 1.0f;
	float inv   = 1.0f / scale;
	Theme* t    = theme::current();
	rect_contrast_ring(r, radius, 2.5f * inv, 5.0f * inv, t.focus_ring);
}

fn void reset_cursor()
{
	g_cursor = RLMouseCursor.DEFAULT;
	g_cursor_priority = -1;
	g_tooltip_active = false;
	g_frame_count++;
}

fn void request_cursor(RLMouseCursor cursor, int priority)
{
	if (priority >= g_cursor_priority)
	{
		g_cursor = cursor;
		g_cursor_priority = priority;
	}
}

fn void apply_cursor()
{
	rl::set_mouse_cursor(g_cursor);
}

fn RLMouseCursor cursor_requested()
{
	return g_cursor;
}

fn void tooltip_shortcut(String text, String shortcut)
{
	if (text.len == 0) return;
	bool changed = !g_tooltip_active || g_tooltip.compare_to(text) != 0 || g_tooltip_shortcut.compare_to(shortcut) != 0;
	if (changed) g_tooltip_since = rl::get_time();
	g_tooltip = text;
	g_tooltip_shortcut = shortcut;
	g_tooltip_anchor = rl::get_mouse_position();
	g_tooltip_active = true;
}

fn void tooltip(String text)
{
	tooltip_shortcut(text, "");
}

fn bool tooltip_ready(double since, double now)
{
	if (reduced_motion()) return true;
	return now - since >= TOOLTIP_DELAY_SECONDS;
}

fn Rect clamp_tooltip(Rect tip, RLVector2 anchor, float screen_w, float screen_h)
{
	float margin = pxf(4.0f);
	if (tip.x + tip.width > screen_w - margin) tip.x = screen_w - tip.width - margin;
	if (tip.y + tip.height > screen_h - margin) tip.y = anchor[1] - tip.height - pxf(8.0f);
	if (tip.x < margin) tip.x = margin;
	if (tip.y < margin) tip.y = margin;
	return tip;
}

fn void draw_tooltip(RLFont font)
{
	if (!g_tooltip_active) return;
	if (!tooltip_ready(g_tooltip_since, rl::get_time())) return;
	float size       = (float)tpx(13);
	float pad        = pxf(8.0f);
	float gap        = pxf(8.0f);
	float chip_size  = (float)tpx(11);
	float chip_pad   = pxf(5.0f);
	float text_width = rl::measure_text_ex(font, (ZString)g_tooltip.ptr, size, 0.0f)[0];
	float chip_width = g_tooltip_shortcut.len > 0
		? rl::measure_text_ex(font, (ZString)g_tooltip_shortcut.ptr, chip_size, 0.0f)[0] + chip_pad * 2.0f
		: 0.0f;
	float width      = pad * 2.0f + text_width + (chip_width > 0.0f ? gap + chip_width : 0.0f);
	float height     = size + pxf(8.0f);
	Rect tip = {
		.x = g_tooltip_anchor[0] + pxf(14.0f),
		.y = g_tooltip_anchor[1] + pxf(20.0f),
		.width = width,
		.height = height,
	};
	tip = clamp_tooltip(tip, g_tooltip_anchor, (float)rl::get_screen_width(), (float)rl::get_screen_height());
	Theme* t         = theme::current();
	PanelStyle style = tooltip_style();
	panel_draw(tip, style);
	rl::draw_text_ex(font, (ZString)g_tooltip.ptr, { tip.x + pad, tip.y + pxf(4.0f) }, size, 0.0f, t.tooltip_text);
	if (chip_width > 0.0f)
	{
		Rect chip = {
			.x = tip.x + pad + text_width + gap,
			.y = tip.y + pxf(4.0f),
			.width = chip_width,
			.height = height - pxf(8.0f),
		};
		RLColor chip_fill = surface_overlay_fill(
			t.tooltip_shortcut_bg,
			SURFACE_TOOLTIP_CHIP_ALPHA,
			skin::SurfaceId.PANEL
		);
		rounded_rect(chip, row_radius(), chip_fill);
		RLColor chip_text = t.tooltip_shortcut_text;
		if (((int)chip_fill[3] & 0xFF) != 255)
		{
			RLColor preview = theme::blend(chip_fill, t.tooltip_bg);
			chip_text = theme::ensure_contrast(chip_text, preview, 4.5f);
		}
		rl::draw_text_ex(
			font,
			(ZString)g_tooltip_shortcut.ptr,
			{ chip.x + chip_pad, chip.y + (chip.height - chip_size) / 2.0f },
			chip_size,
			0.0f,
			chip_text
		);
	}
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
	rl::draw_circle_sector({ r.x + rad, r.y + rad }, rad, 180.0f, 360.0f, 16, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + rad }, rad, 180.0f, 360.0f, 16, color);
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
	rl::draw_circle_sector({ r.x + rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, 16, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, 16, color);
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
		float title_w   = rl::measure_text_ex(font, title_z, title_size, 0.0f)[0];
		rl::draw_text_ex(font, title_z, { area.x + (area.width - title_w) * 0.5f, y }, title_size, 0.0f, title_color);
		if (hint.len > 0)
		{
			ZString hint_z = hint.zstr_tcopy();
			float hint_w   = rl::measure_text_ex(font, hint_z, hint_size, 0.0f)[0];
			rl::draw_text_ex(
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

fn void panel_shadow(Rect r)
{
	panel_shadow_styled(r, style_panel_radius(), theme::current().shadow);
}

fn void floating_panel(Rect r, RLColor fill, RLColor border)
{
	PanelStyle style = modal_style();
	style.fill = fill;
	style.border = border;
	panel_draw(r, style);
}