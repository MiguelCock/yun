module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

int g_chrome_theme_index            = -1;
skin::StyleProfile g_chrome_profile =  skin::StyleProfile.MINIMAL;
bool g_chrome_valid;
Theme g_chrome;

int g_card_theme_index             = -1;
skin::CardStyle g_card_theme_style =  skin::CardStyle.FLAT;
bool g_card_theme_valid;
Theme g_card_theme;

int g_card_look_theme_index       = -1;
skin::CardStyle g_card_look_style =  skin::CardStyle.FLAT;
bool g_card_look_valid;
CardLook g_card_look;

int g_folder_look_theme_index       = -1;
skin::StyleProfile g_folder_profile =  skin::StyleProfile.MINIMAL;
skin::FolderStyle g_folder_shape    =  skin::FolderStyle.CLASSIC;
bool g_folder_look_valid;
FolderLook g_folder_look;

int g_geometry_profile = -1;
bool g_geometry_valid;
StyleGeometry g_geometry;

fn float s_roundness(Rect r, float radius)
{
	float max = math::min(r.width, r.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

fn void s_rounded_rect(Rect r, float radius, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rounded(r, s_roundness(r, radius), 16, color);
}

fn void s_rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(r, s_roundness(r, radius), 16, thickness, color);
}

fn void soft_shadow(
	Rect r,
	float radius,
	float screen_radius,
	float offset_x,
	float offset_y,
	float spread,
	RLColor color
)
{
	int base_alpha = (int)color[3] & 0xFF;
	if (base_alpha <= 0) return;
	if (radius <= 0.0f || screen_radius <= 2.5f)
	{
		(void)spread;
		if (offset_x > 0.0f && offset_y > 0.0f)
		{
			rl::draw_rectangle_rec(
				{ .x = r.x + r.width, .y = r.y + offset_y, .width = offset_x, .height = r.height },
				color
			);
			rl::draw_rectangle_rec(
				{ .x = r.x + offset_x, .y = r.y + r.height, .width = r.width, .height = offset_y },
				color
			);
			return;
		}
		rl::draw_rectangle_rec(
			{ .x = r.x + offset_x, .y = r.y + offset_y, .width = r.width, .height = r.height },
			color
		);
		return;
	}
	for (int layer = 3; layer >= 1; layer--)
	{
		float expand  = spread * (float)(layer - 1) * 0.5f;
		float scale   = layer == 1 ? 0.50f : (layer == 2 ? 0.32f : 0.20f);
		RLColor shade = color;
		int alpha     = (int)((float)base_alpha * scale);
		if (alpha > 255) alpha = 255;
		shade[3] = (char)alpha;
		s_rounded_rect(
			{
				.x = r.x + offset_x - expand,
				.y = r.y + offset_y - expand,
				.width = r.width + expand * 2.0f,
				.height = r.height + expand * 2.0f,
			},
			radius + expand,
			shade
		);
	}
}

fn void s_rounded_top(Rect r, float radius, RLColor color)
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

fn CardFold card_fold_for(CardFrame* f, float preferred_px)
{
	CardFold fold = { };
	if (!f || f.open) return fold;
	Rect r = f.rect;
	if (r.width <= 0.0f || r.height <= 0.0f) return fold;
	float px           = f.px > 0.0f ? f.px : 1.0f;
	float title_bottom = f.title.y + f.title.height;
	float body_h       = r.y + r.height - title_bottom;
	if (body_h <= 0.0f) return fold;
	float radius = f.radius > 0.0f ? f.radius : 0.0f;
	float inset  = radius * 0.30f;
	float size   = math::max(preferred_px * px, radius * 1.35f + 2.0f * px);
	if (size > r.width * 0.26f) size = r.width * 0.26f;
	if (size > body_h * 0.60f) size = body_h * 0.60f;
	if (size < 1.5f * px) return fold;
	fold.active = true;
	fold.size = size;
	fold.bounds = r;
	fold.ear = {
		.x = r.x + r.width - inset - size,
		.y = r.y + r.height - inset - size,
		.width = size,
		.height = size,
	};
	return fold;
}

fn CardFold card_fold(CardFrame* f)
{
	return card_fold_for(f, 16.0f);
}

fn float card_fold_size_hint(StyleId id)
{
	switch (id)
	{
		case StyleId.CLASSIC:
			return 15.0f;
		case StyleId.PAPER:
			return 18.0f;
		case StyleId.GLASS:
			return 16.0f;
		case StyleId.BLUEPRINT:
			return 18.0f;
		case StyleId.CLAY:
			return 14.0f;
		case StyleId.TERMINAL:
			return 17.0f;
	}
}

fn CardFold card_fold_style(CardFrame* f)
{
	return card_fold_for(f, card_fold_size_hint(style_card_id(skin::card_style())));
}

fn RLColor card_fold_fill(CardFrame* f, RLColor color, int solid_alpha, int image_alpha)
{
	int alpha = f.has_body_image ? image_alpha : solid_alpha;
	if (alpha < 0) alpha = 0;
	if (alpha > 255) alpha = 255;
	return theme::with_alpha(color, (char)alpha);
}

fn void card_fold_triangle(Rect ear, RLColor color)
{
	if (ear.width <= 0.0f || ear.height <= 0.0f) return;
	rl::draw_triangle(
		{ ear.x, ear.y + ear.height },
		{ ear.x + ear.width, ear.y },
		{ ear.x + ear.width, ear.y + ear.height },
		color
	);
}

fn void card_fold_crease_offset(Rect ear, float offset, float thickness, RLColor color)
{
	if (ear.width <= 0.0f || ear.height <= 0.0f || thickness <= 0.0f) return;
	float x0 = ear.x - offset;
	float y0 = ear.y + ear.height - offset;
	float x1 = ear.x + ear.width - offset;
	float y1 = ear.y - offset;
	rl::draw_line_ex({ x0, y0 }, { x1, y1 }, thickness, color);
}

fn void card_fold_crease(Rect ear, float thickness, RLColor color)
{
	card_fold_crease_offset(ear, 0.0f, thickness, color);
}

fn void card_fold_round_line(RLVector2 a, RLVector2 b, float thickness, RLColor color)
{
	if (thickness <= 0.0f) return;
	rl::draw_line_ex(a, b, thickness, color);
	rl::draw_circle_v(a, thickness * 0.5f, color);
	rl::draw_circle_v(b, thickness * 0.5f, color);
}

fn void card_closed_back(CardFrame* f)
{
	if (!f || f.open) return;
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	StyleId id    = style_card_id(skin::card_style());
	float px      = f.px > 0.0f ? f.px : 1.0f;
	if (id == StyleId.PAPER)
	{
		Rect edge = {
			.x = f.rect.x + 1.0f * px,
			.y = f.rect.y + 1.5f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(edge, f.radius, theme::with_alpha(theme::mix(look.title, look.border, 0.25f), 215));
		Rect back = {
			.x = f.rect.x + 2.0f * px,
			.y = f.rect.y + 2.8f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		RLColor sheet = theme::mix(look.body, look.title, 0.34f);
		s_rounded_rect(back, f.radius, card_fold_fill(f, sheet, 232, 160));
	}
	else if (id == StyleId.CLASSIC)
	{
		Rect edge = {
			.x = f.rect.x + 1.5f * px,
			.y = f.rect.y + 1.5f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(edge, f.radius, theme::with_alpha(theme::mix(look.body, look.border, 0.35f), 150));
	}
	else if (id == StyleId.GLASS)
	{
		Rect back = {
			.x = f.rect.x + 1.5f * px,
			.y = f.rect.y + 2.5f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(back, f.radius, theme::with_alpha(theme::mix(look.body, look.ornament, 0.20f), 55));
	}
	else if (id == StyleId.BLUEPRINT)
	{
		Rect back = {
			.x = f.rect.x + 1.5f * px,
			.y = f.rect.y + 2.0f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(back, f.radius, theme::with_alpha(theme::mix(look.cover_bg, look.border, 0.35f), 190));
	}
	else if (id == StyleId.CLAY)
	{
		Rect under = {
			.x = f.rect.x + 1.0f * px,
			.y = f.rect.y + look.shadow_offset * f.px * 1.15f,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(under, f.radius, theme::with_alpha(look.shadow, 48));
	}
	else if (id == StyleId.TERMINAL)
	{
		Rect back = {
			.x = f.rect.x + 1.0f * px,
			.y = f.rect.y + 2.0f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(back, f.radius, theme::with_alpha(theme::mix(look.cover_bg, look.border, 0.4f), 200));
	}
}

fn void card_shadow(CardFrame* f)
{
	CardLook look = card_look();
	if (look.has_shadow && look.shadow.a != 0)
	{
		StyleId id  = style_card_id(skin::card_style());
		float off   = look.shadow_offset * f.px;
		float x_mul = id == StyleId.PAPER ? 0.45f : 0.55f;
		soft_shadow(f.rect, f.radius, f.radius * f.zoom, off * x_mul, off, off * 0.55f, look.shadow);
		if (id == StyleId.CLAY)
		{
			float glint_off = off * 0.45f;
			s_rounded_rect(
				{
					.x = f.rect.x - glint_off * 0.55f,
					.y = f.rect.y - glint_off,
					.width = f.rect.width,
					.height = f.rect.height,
				},
				f.radius,
				theme::with_alpha(look.ornament, 104)
			);
		}
	}
	card_closed_back(f);
}

fn bool style_is_dark(Theme* base)
{
	return !base.light;
}

fn RLColor style_effective(RLColor fill, Theme* base)
{
	return theme::blend(fill, base.window_bg);
}

fn bool style_polarity_ok(Theme* base, RLColor fill)
{
	float eff = theme::luminance(style_effective(fill, base));
	float bg  = theme::luminance(base.window_bg);
	float fg  = theme::luminance(base.fg_subtle);
	float mid = (bg + fg) * 0.5f;
	return base.light ? eff >= mid : eff <= mid;
}

fn RLColor style_polar_surface(Theme* base, RLColor anchor, RLColor tint, float mix_amount)
{
	mix_amount = math::clamp(mix_amount, 0.0f, 1.0f);
	RLColor out = theme::mix(anchor, tint, mix_amount);
	if (style_polarity_ok(base, out)) return out;
	for (int i = 1; i <= 8; i++)
	{
		RLColor mixed = theme::mix(out, anchor, (float)i / 8.0f);
		mixed.a = 255;
		if (style_polarity_ok(base, mixed)) return mixed;
	}
	out = anchor;
	out.a = 255;
	return out;
}

fn RLColor style_contrast_colors(RLColor fg, RLColor[] bgs, float min_ratio)
{
	if (bgs.len == 0) return fg;
	Theme* base     = theme::base();
	RLColor anchor  = theme::best_ink(base.window_bg);
	bool light_base = theme::luminance(anchor) > 0.45f;
	RLColor light   = light_base ? anchor : theme::best_ink(anchor);
	RLColor dark    = light_base ? theme::best_ink(anchor) : anchor;
	float dark_min  = 1000.0f;
	float light_min = 1000.0f;
	foreach (RLColor bg : bgs)
	{
		float dc = theme::contrast(dark, bg);
		if (dc < dark_min) dark_min = dc;
		float lc = theme::contrast(light, bg);
		if (lc < light_min) light_min = lc;
	}
	RLColor target = dark_min >= light_min ? dark : light;
	for (int i = 0; i <= 32; i++)
	{
		RLColor candidate = i == 0 ? fg : theme::mix(fg, target, (float)i / 32.0f);
		candidate[3] = 255;
		bool ok = true;
		foreach (RLColor bg : bgs)
		{
			if (theme::contrast(candidate, bg) < min_ratio)
			{
				ok = false;
				break;
			}
		}
		if (ok) return candidate;
	}
	return target;
}

fn RLColor style_contrast2(RLColor fg, RLColor a, RLColor b, float min_ratio)
{
	RLColor[2] bgs = { a, b };
	return style_contrast_colors(fg, bgs[0:2], min_ratio);
}

fn RLColor style_contrast3(RLColor fg, RLColor a, RLColor b, RLColor c, float min_ratio)
{
	RLColor[3] bgs = { a, b, c };
	return style_contrast_colors(fg, bgs[0:3], min_ratio);
}

fn RLColor style_contrast4(RLColor fg, RLColor a, RLColor b, RLColor c, RLColor d, float min_ratio)
{
	RLColor[4] bgs = { a, b, c, d };
	return style_contrast_colors(fg, bgs[0:4], min_ratio);
}

fn RLColor style_polar_ink(Theme* base)
{
	return theme::best_ink(base.window_bg);
}

fn bool style_polar_over_ok(RLColor ink, RLColor fill, RLColor[] backdrops, float min_ratio)
{
	if (theme::contrast(ink, fill) < min_ratio) return false;
	foreach (RLColor bg : backdrops)
	{
		if (theme::contrast(ink, theme::blend(fill, bg)) < min_ratio) return false;
	}
	return true;
}

fn RLColor style_polarize_fill(Theme* base, RLColor fill, float min_ratio)
{
	RLColor ink = style_polar_ink(base);
	fill[3] = 255;
	if (theme::contrast(ink, fill) >= min_ratio) return fill;
	RLColor target = base.window_bg;
	target[3] = 255;
	for (int i = 1; i <= 32; i++)
	{
		RLColor mixed = theme::mix(fill, target, (float)i / 32.0f);
		mixed[3] = 255;
		if (theme::contrast(ink, mixed) >= min_ratio) return mixed;
	}
	return target;
}

fn RLColor style_polarize_over(Theme* base, RLColor fill, RLColor[] backdrops, float min_ratio)
{
	RLColor ink = style_polar_ink(base);
	if (style_polar_over_ok(ink, fill, backdrops, min_ratio)) return fill;
	char alpha     = fill[3];
	RLColor target = base.window_bg;
	for (int i = 1; i <= 32; i++)
	{
		RLColor mixed = theme::mix(fill, target, (float)i / 32.0f);
		mixed[3] = alpha;
		if (style_polar_over_ok(ink, mixed, backdrops, min_ratio)) return mixed;
	}
	for (int ai = 1; ai <= 8; ai++)
	{
		RLColor mixed = theme::mix(fill, target, 1.0f);
		mixed[3] = (char)((int)alpha + ((int)(255 - (int)alpha) * ai) / 8);
		if (style_polar_over_ok(ink, mixed, backdrops, min_ratio)) return mixed;
	}
	target[3] = 255;
	return target;
}

fn RLColor style_selection_visible(RLColor selection, RLColor bg, float min_ratio)
{
	if (theme::contrast(theme::blend(selection, bg), bg) >= min_ratio) return selection;
	char alpha     = selection[3];
	RLColor target = theme::best_ink(bg);
	for (int i = 1; i <= 32; i++)
	{
		RLColor candidate = theme::mix(selection, target, (float)i / 32.0f);
		candidate[3] = alpha;
		if (theme::contrast(theme::blend(candidate, bg), bg) >= min_ratio) return candidate;
	}
	target[3] = alpha;
	return target;
}

fn RLColor style_card_body_bg(Theme* base, RLColor body)
{
	return style_effective(body, base);
}

fn RLColor style_card_title_bg(Theme* base, RLColor body, RLColor title)
{
	return theme::blend(title, style_card_body_bg(base, body));
}

fn RLColor style_card_cover_bg(Theme* base, RLColor body, RLColor cover)
{
	return theme::blend(cover, style_card_body_bg(base, body));
}

fn RLColor style_card_accent_safe(RLColor seed, RLColor body_bg, RLColor title_bg, RLColor editor_bg, RLColor alt_bg)
{
	return style_contrast4(seed, body_bg, title_bg, editor_bg, alt_bg, 3.0f);
}

fn void style_prepare_chrome(
	Theme* base,
	Theme* out,
	RLColor accent,
	RLColor tint,
	float surface_mix,
	float header_mix,
	float border_mix,
	int panel_alpha,
	int header_alpha
)
{
	*out = *base;
	out.card_focus = theme::ensure_contrast(accent, style_effective(base.panel_bg, base), 3.0f);
	RLColor panel_fill = theme::mix(base.panel_bg, tint, surface_mix);
	out.panel_bg = theme::with_alpha(panel_fill, (char)panel_alpha);
	RLColor alt_fill = theme::mix(base.panel_bg_alt, tint, surface_mix * 0.55f);
	out.panel_bg_alt = alt_fill;
	RLColor header_fill = theme::mix(base.header_bg, tint, header_mix);
	out.header_bg = theme::with_alpha(header_fill, (char)header_alpha);
	RLColor topbar_fill = theme::mix(base.topbar_bg, tint, header_mix);
	out.topbar_bg = theme::with_alpha(topbar_fill, (char)header_alpha);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	RLColor eff_alt    = style_effective(out.panel_bg_alt, base);
	out.panel_border = theme::mix(base.panel_border, accent, border_mix);
	out.header_border = theme::mix(base.header_border, accent, border_mix);
	out.separator = theme::mix(base.separator, accent, border_mix * 0.5f);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_text = theme::ensure_contrast(base.panel_text, eff_panel, 4.5f);
	out.panel_dim = theme::ensure_contrast(base.panel_dim, eff_panel, 3.2f);
	out.panel_disabled = theme::ensure_contrast(base.panel_disabled, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(out.panel_text, accent, 0.30f), eff_panel, 4.5f);
	out.panel_caret = out.panel_text;
	out.panel_match = theme::ensure_contrast(base.panel_match, eff_panel, 3.0f);
	RLColor field = theme::mix(base.panel_field, tint, surface_mix * 0.35f);
	out.panel_field = theme::blend(field, eff_panel);
	out.control_bg = out.panel_field;
	out.control_hover = theme::mix(out.control_bg, accent, 0.12f);
	out.control_pressed = theme::mix(out.control_bg, accent, 0.30f);
	out.control_selected = theme::mix(out.control_bg, accent, 0.24f);
	out.control_toggled = theme::mix(out.control_bg, accent, 0.18f);
	out.control_disabled = theme::blend(out.panel_bg_alt, eff_panel);
	out.control_text = theme::ensure_contrast(out.panel_text, out.control_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, out.control_bg, 2.5f);
	out.control_border = theme::mix(base.control_border, accent, border_mix * 0.6f);
	out.chip_bg = theme::mix(out.panel_bg_alt, tint, 0.12f);
	out.findbar_chip = out.chip_bg;
	out.panel_selected = theme::mix(out.control_bg, accent, 0.24f);
	out.list_selected = out.panel_selected;
	out.list_hover = theme::mix(eff_panel, out.panel_text, 0.08f);
	out.list_text = out.panel_text;
	out.list_text_disabled = out.panel_disabled;
	out.selection_text = theme::ensure_contrast(out.panel_text, out.panel_selected, 4.5f);
	out.header_text = theme::ensure_contrast(theme::mix(out.panel_text, accent, 0.25f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(base.topbar_text, eff_topbar, 4.5f);
	out.topbar_disabled = theme::ensure_contrast(base.topbar_disabled, eff_topbar, 3.0f);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, accent, 0.35f), eff_topbar, 4.5f);
	out.topbar_error = theme::ensure_contrast(base.topbar_error, eff_topbar, 3.5f);
	out.topbar_warning = theme::ensure_contrast(base.topbar_warning, eff_topbar, 3.5f);
	out.topbar_button = theme::mix(eff_topbar, out.topbar_text, 0.08f);
	out.topbar_hover = theme::mix(out.topbar_button, accent, 0.22f);
	out.topbar_border = theme::mix(base.topbar_border, accent, border_mix);
	out.tooltip_bg = theme::blend(theme::mix(base.tooltip_bg, tint, surface_mix * 0.5f), eff_panel);
	out.tooltip_border = out.panel_border;
	out.tooltip_text = theme::ensure_contrast(base.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = out.selection_text;
	out.notice_bg = theme::with_alpha(eff_panel, 235);
	out.notice_text = out.panel_text;
	out.loading_panel = out.panel_bg;
	out.loading_border = out.panel_border;
	out.loading_title = out.header_text;
	out.loading_status = out.panel_dim;
	out.loading_hint = out.panel_dim;
	out.minimap_bg = theme::with_alpha(eff_panel, 230);
	out.minimap_border = out.panel_border;
	out.minimap_cluster = theme::with_alpha(out.focus_ring, 160);
	out.minimap_card = theme::mix(out.panel_text, out.focus_ring, 0.4f);
	out.minimap_viewport = out.panel_text;
	out.hover_code = theme::ensure_contrast(base.hover_code, eff_alt, 3.5f);
	out.hover_code_bg = theme::mix(out.panel_bg_alt, tint, 0.15f);
	out.hover_heading = theme::ensure_contrast(base.hover_heading, eff_alt, 3.5f);
	out.icon_tint = out.panel_text;
	out.link = style_contrast3(base.link, eff_panel, eff_header, eff_topbar, 4.5f);
	out.git_added = theme::ensure_contrast(base.git_added, eff_panel, 3.2f);
	out.git_modified = theme::ensure_contrast(base.git_modified, eff_panel, 3.2f);
	out.git_deleted = theme::ensure_contrast(base.git_deleted, eff_panel, 3.2f);
	out.git_renamed = theme::ensure_contrast(base.git_renamed, eff_panel, 3.2f);
	out.git_conflict = theme::ensure_contrast(base.git_conflict, eff_panel, 3.2f);
	out.git_untracked = theme::ensure_contrast(base.git_untracked, eff_panel, 3.2f);
	out.diag_error = theme::ensure_contrast(base.diag_error, eff_panel, 4.0f);
	out.diag_warning = theme::ensure_contrast(base.diag_warning, eff_panel, 4.0f);
	out.diag_info = theme::ensure_contrast(base.diag_info, eff_panel, 4.0f);
	out.diag_hint = theme::ensure_contrast(base.diag_hint, eff_panel, 4.0f);
	out.syn_keyword = theme::ensure_contrast(base.syn_keyword, eff_panel, 4.0f);
	out.syn_string = theme::ensure_contrast(base.syn_string, eff_panel, 4.0f);
	out.syn_comment = theme::ensure_contrast(base.syn_comment, eff_panel, 4.0f);
	out.syn_number = theme::ensure_contrast(base.syn_number, eff_panel, 4.0f);
	out.syn_type = theme::ensure_contrast(base.syn_type, eff_panel, 4.0f);
	out.syn_function = theme::ensure_contrast(base.syn_function, eff_panel, 4.0f);
	out.syn_constant = theme::ensure_contrast(base.syn_constant, eff_panel, 4.0f);
	out.syn_operator = theme::ensure_contrast(base.syn_operator, eff_panel, 4.0f);
	out.syn_punctuation = theme::ensure_contrast(base.syn_punctuation, eff_panel, 4.0f);
	out.syn_attribute = theme::ensure_contrast(base.syn_attribute, eff_panel, 4.0f);
	out.syn_module = theme::ensure_contrast(base.syn_module, eff_panel, 4.0f);
	out.syn_label = theme::ensure_contrast(base.syn_label, eff_panel, 4.0f);
	out.syn_boolean = theme::ensure_contrast(base.syn_boolean, eff_panel, 4.0f);
	out.syn_character = theme::ensure_contrast(base.syn_character, eff_panel, 4.0f);
	out.syn_escape = theme::ensure_contrast(base.syn_escape, eff_panel, 4.0f);
	out.syn_parameter = theme::ensure_contrast(base.syn_parameter, eff_panel, 4.0f);
	out.syn_property = theme::ensure_contrast(base.syn_property, eff_panel, 4.0f);
	out.syn_builtin = theme::ensure_contrast(base.syn_builtin, eff_panel, 4.0f);
	out.syn_macro = theme::ensure_contrast(base.syn_macro, eff_panel, 4.0f);
	out.syn_import = theme::ensure_contrast(base.syn_import, eff_panel, 4.0f);
	out.syn_keyword_type = theme::ensure_contrast(base.syn_keyword_type, eff_panel, 4.0f);
	out.syn_doc_comment = theme::ensure_contrast(base.syn_doc_comment, eff_panel, 4.0f);
	out.import_solid = theme::with_alpha(out.focus_ring, 220);
	out.import_external = theme::with_alpha(out.panel_dim, 200);
	out.import_label = out.panel_dim;
	out.import_solid_dim = theme::with_alpha(out.focus_ring, 45);
	out.import_external_dim = theme::with_alpha(out.panel_dim, 40);
	out.import_label_dim = theme::with_alpha(out.panel_dim, 80);
	out.import_solid_hover = theme::ensure_contrast(theme::mix(out.focus_ring, out.panel_text, 0.4f), eff_panel, 3.0f);
	out.import_external_hover = theme::ensure_contrast(
		theme::mix(out.panel_dim, out.panel_text, 0.4f),
		eff_panel,
		3.0f
	);
	out.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 78 : 150));
	out.scrim = base.scrim;
	out.overlay_scrim = base.overlay_scrim;
}

fn void style_prepare_content_theme(
	Theme* base,
	Theme* out,
	RLColor body,
	RLColor title,
	RLColor border,
	RLColor text,
	RLColor accent,
	RLColor cover_fill,
	bool editor_on_cover
)
{
	*out = *base;
	out.card_body = body;
	out.card_title = title;
	out.card_border = border;

	RLColor body_bg   = style_card_body_bg(base, body);
	RLColor title_bg  = style_card_title_bg(base, body, title);
	RLColor cover_bg  = style_card_cover_bg(base, body, cover_fill);
	RLColor editor_bg = editor_on_cover ? cover_bg : body_bg;
	RLColor alt_bg    = theme::mix(editor_bg, title_bg, 0.5f);

	RLColor accent_safe = style_card_accent_safe(accent, body_bg, title_bg, editor_bg, alt_bg);
	out.card_focus = accent_safe;
	out.focus_ring = accent_safe;
	out.accent_text = theme::best_ink(accent_safe);
	out.link = style_contrast4(base.link, body_bg, editor_bg, alt_bg, title_bg, 4.5f);

	RLColor[1] caret_bgs = { editor_bg };
	out.editor_caret = style_contrast_colors(base.editor_caret, caret_bgs[0:1], 3.0f);
	out.editor_selection = style_selection_visible(base.editor_selection, editor_bg, 1.2f);
	RLColor selection_bg = theme::blend(out.editor_selection, editor_bg);

	RLColor[4] content_bgs = { body_bg, editor_bg, alt_bg, selection_bg };
	RLColor ink            = style_contrast_colors(text, content_bgs[0:4], 4.5f);
	RLColor dim            = style_contrast_colors(theme::mix(ink, editor_bg, 0.42f), content_bgs[0:4], 3.2f);
	out.card_text = ink;
	out.card_dirty = style_contrast2(base.card_dirty, title_bg, body_bg, 3.0f);
	out.editor_text = ink;
	out.editor_placeholder = dim;

	out.editor_gutter_bg = theme::mix(editor_bg, title_bg, 0.45f);
	RLColor gutter_bg     = out.editor_gutter_bg;
	RLColor[3] gutter_bgs = { gutter_bg, editor_bg, alt_bg };
	out.editor_gutter_text = style_contrast_colors(theme::mix(ink, editor_bg, 0.42f), gutter_bgs[0:3], 3.2f);
	out.editor_current_line = theme::with_alpha(ink, 20);
	RLColor[2] scroll_bgs = { editor_bg, alt_bg };
	out.editor_scrollbar = theme::with_alpha(
		style_contrast_colors(theme::mix(ink, editor_bg, 0.40f), scroll_bgs[0:2], 3.0f),
		190
	);
	out.editor_handle = theme::with_alpha(accent_safe, 220);
	RLColor[3] match_bgs = { editor_bg, alt_bg, body_bg };
	RLColor match        = style_contrast_colors(base.panel_match, match_bgs[0:3], 3.0f);
	out.editor_match = theme::with_alpha(match, 120);
	out.editor_match_current = theme::with_alpha(match, 180);

	out.diag_error = style_contrast_colors(base.diag_error, content_bgs[0:4], 4.0f);
	out.diag_warning = style_contrast_colors(base.diag_warning, content_bgs[0:4], 4.0f);
	out.diag_info = style_contrast_colors(base.diag_info, content_bgs[0:4], 4.0f);
	out.diag_hint = style_contrast_colors(base.diag_hint, content_bgs[0:4], 4.0f);

	RLColor[4] git_bgs = { body_bg, editor_bg, alt_bg, title_bg };
	out.git_added = style_contrast_colors(base.git_added, git_bgs[0:4], 3.2f);
	out.git_modified = style_contrast_colors(base.git_modified, git_bgs[0:4], 3.2f);
	out.git_deleted = style_contrast_colors(base.git_deleted, git_bgs[0:4], 3.2f);
	out.git_renamed = style_contrast_colors(base.git_renamed, git_bgs[0:4], 3.2f);
	out.git_conflict = style_contrast_colors(base.git_conflict, git_bgs[0:4], 3.2f);
	out.git_untracked = style_contrast_colors(base.git_untracked, git_bgs[0:4], 3.2f);

	out.syn_keyword = style_contrast_colors(base.syn_keyword, content_bgs[0:4], 4.0f);
	out.syn_string = style_contrast_colors(base.syn_string, content_bgs[0:4], 4.0f);
	out.syn_comment = style_contrast_colors(base.syn_comment, content_bgs[0:4], 4.0f);
	out.syn_number = style_contrast_colors(base.syn_number, content_bgs[0:4], 4.0f);
	out.syn_type = style_contrast_colors(base.syn_type, content_bgs[0:4], 4.0f);
	out.syn_function = style_contrast_colors(base.syn_function, content_bgs[0:4], 4.0f);
	out.syn_constant = style_contrast_colors(base.syn_constant, content_bgs[0:4], 4.0f);
	out.syn_operator = style_contrast_colors(base.syn_operator, content_bgs[0:4], 4.0f);
	out.syn_punctuation = style_contrast_colors(base.syn_punctuation, content_bgs[0:4], 4.0f);
	out.syn_attribute = style_contrast_colors(base.syn_attribute, content_bgs[0:4], 4.0f);
	out.syn_module = style_contrast_colors(base.syn_module, content_bgs[0:4], 4.0f);
	out.syn_label = style_contrast_colors(base.syn_label, content_bgs[0:4], 4.0f);
	out.syn_boolean = style_contrast_colors(base.syn_boolean, content_bgs[0:4], 4.0f);
	out.syn_character = style_contrast_colors(base.syn_character, content_bgs[0:4], 4.0f);
	out.syn_escape = style_contrast_colors(base.syn_escape, content_bgs[0:4], 4.0f);
	out.syn_parameter = style_contrast_colors(base.syn_parameter, content_bgs[0:4], 4.0f);
	out.syn_property = style_contrast_colors(base.syn_property, content_bgs[0:4], 4.0f);
	out.syn_builtin = style_contrast_colors(base.syn_builtin, content_bgs[0:4], 4.0f);
	out.syn_macro = style_contrast_colors(base.syn_macro, content_bgs[0:4], 4.0f);
	out.syn_import = style_contrast_colors(base.syn_import, content_bgs[0:4], 4.0f);
	out.syn_keyword_type = style_contrast_colors(base.syn_keyword_type, content_bgs[0:4], 4.0f);
	out.syn_doc_comment = style_contrast_colors(base.syn_doc_comment, content_bgs[0:4], 4.0f);

	out.panel_bg = body_bg;
	out.panel_bg_alt = alt_bg;
	out.header_bg = title_bg;

	out.panel_field = style_polarize_fill(base, theme::mix(body_bg, alt_bg, 0.55f), 4.5f);
	out.control_bg = out.panel_field;
	out.control_hover = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.12f), 4.5f);
	out.control_pressed = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.30f), 4.5f);
	out.control_selected = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.24f), 4.5f);
	out.control_toggled = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.18f), 4.5f);
	out.control_disabled = style_polarize_fill(base, theme::mix(alt_bg, body_bg, 0.50f), 3.0f);
	out.chip_bg = style_polarize_fill(base, theme::mix(alt_bg, title_bg, 0.20f), 4.5f);
	out.findbar_chip = out.chip_bg;
	out.panel_selected = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.25f), 4.5f);
	out.list_selected = out.panel_selected;
	out.list_hover = style_polarize_fill(base, theme::mix(body_bg, ink, 0.08f), 4.5f);

	RLColor[4] panel_text_bgs = { body_bg, alt_bg, title_bg, out.panel_field };
	out.panel_text = style_contrast_colors(ink, panel_text_bgs[0:4], 4.5f);
	RLColor[10] dim_bgs = {
		body_bg,
		alt_bg,
		title_bg,
		editor_bg,
		selection_bg,
		out.panel_field,
		out.control_disabled,
		out.chip_bg,
		out.list_hover,
		out.list_selected,
	};
	out.panel_dim = style_contrast_colors(dim, dim_bgs[0:10], 3.2f);
	RLColor[4] disabled_bgs = { body_bg, alt_bg, title_bg, out.control_disabled };
	out.panel_disabled = style_contrast_colors(theme::mix(out.panel_dim, body_bg, 0.25f), disabled_bgs[0:4], 3.0f);

	out.panel_border = style_contrast_colors(border, panel_text_bgs[0:4], 1.5f);
	RLColor[3] header_border_bgs = { title_bg, body_bg, alt_bg };
	out.header_border = style_contrast_colors(border, header_border_bgs[0:3], 1.5f);
	RLColor[3] separator_bgs = { title_bg, body_bg, alt_bg };
	out.separator = style_contrast_colors(theme::mix(border, title_bg, 0.25f), separator_bgs[0:3], 1.35f);

	RLColor[3] header_text_bgs = { title_bg, body_bg, alt_bg };
	out.header_text = style_contrast_colors(theme::mix(out.panel_text, accent_safe, 0.25f), header_text_bgs[0:3], 4.5f);
	RLColor[3] panel_header_bgs = { title_bg, body_bg, alt_bg };
	out.panel_header = style_contrast_colors(
		theme::mix(out.panel_text, accent_safe, 0.30f),
		panel_header_bgs[0:3],
		4.5f
	);

	RLColor[8] control_text_bgs = {
		out.control_bg,
		out.control_hover,
		out.control_pressed,
		out.control_selected,
		out.control_toggled,
		out.chip_bg,
		body_bg,
		alt_bg,
	};
	out.control_text = style_contrast_colors(ink, control_text_bgs[0:8], 4.5f);
	RLColor[4] control_disabled_bgs = { out.control_disabled, out.control_bg, body_bg, alt_bg };
	out.control_text_disabled = style_contrast_colors(
		theme::mix(out.panel_disabled, out.control_bg, 0.30f),
		control_disabled_bgs[0:4],
		3.0f
	);
	RLColor[6] control_border_bgs = {
		out.control_bg,
		out.control_hover,
		out.control_pressed,
		out.control_selected,
		out.control_toggled,
		out.control_disabled,
	};
	out.control_border = style_contrast_colors(border, control_border_bgs[0:6], 1.6f);

	RLColor[6] selection_bgs = {
		out.control_selected,
		out.control_toggled,
		out.panel_selected,
		out.list_selected,
		out.chip_bg,
		out.control_hover,
	};
	out.selection_text = style_contrast_colors(base.selection_text, selection_bgs[0:6], 4.5f);
	RLColor[4] list_text_bgs = { body_bg, alt_bg, out.list_hover, out.list_selected };
	out.list_text = style_contrast_colors(out.panel_text, list_text_bgs[0:4], 4.5f);
	RLColor[5] list_disabled_bgs = {
		out.control_disabled,
		body_bg,
		alt_bg,
		out.list_hover,
		out.list_selected,
	};
	out.list_text_disabled = style_contrast_colors(out.panel_disabled, list_disabled_bgs[0:5], 3.0f);

	RLColor[3] panel_caret_bgs = { out.control_bg, body_bg, alt_bg };
	out.panel_caret = style_contrast_colors(accent_safe, panel_caret_bgs[0:3], 4.5f);
	out.panel_match = style_contrast_colors(base.panel_match, content_bgs[0:4], 3.0f);
	out.hover_code = out.syn_string;
	out.hover_code_bg = alt_bg;
	out.hover_heading = out.syn_type;

	out.tooltip_bg = theme::mix(body_bg, alt_bg, 0.50f);
	out.tooltip_border = out.panel_border;
	RLColor[3] tooltip_bgs = { out.tooltip_bg, body_bg, alt_bg };
	out.tooltip_text = style_contrast_colors(ink, tooltip_bgs[0:3], 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = style_contrast_colors(out.selection_text, selection_bgs[0:6], 4.5f);

	out.icon_tint = style_contrast2(ink, body_bg, title_bg, 4.5f);
	out.notice_bg = theme::with_alpha(body_bg, 235);
	out.notice_text = out.panel_text;
	out.loading_panel = out.panel_bg;
	out.loading_border = out.panel_border;
	out.loading_title = out.header_text;
	out.loading_status = out.panel_dim;
	out.loading_hint = out.panel_dim;
	out.minimap_bg = theme::with_alpha(editor_bg, 230);
	out.minimap_border = out.panel_border;
	out.minimap_cluster = theme::with_alpha(accent_safe, 160);
	out.minimap_card = theme::mix(out.panel_text, accent_safe, 0.4f);
	out.minimap_viewport = out.panel_text;
}

fn void style_finalize_card_look(CardLook* look, Theme* base, StyleId id)
{
	RLColor body_bg   = style_card_body_bg(base, look.body);
	RLColor title_bg  = style_card_title_bg(base, look.body, look.title);
	RLColor cover_bg  = style_card_cover_bg(base, look.body, look.cover_bg);
	RLColor editor_bg = (id == StyleId.CLAY || id == StyleId.TERMINAL) ? cover_bg : body_bg;
	RLColor alt_bg    = theme::mix(editor_bg, title_bg, 0.5f);
	RLColor focus     = style_card_accent_safe(look.focus, body_bg, title_bg, editor_bg, alt_bg);
	look.focus = focus;
	look.accent = focus;
	RLColor[1] title_bgs = { title_bg };
	look.ui_hover = style_polarize_over(base, look.ui_hover, title_bgs[0:1], 4.5f);
	look.ui_pressed = style_polarize_over(base, look.ui_pressed, title_bgs[0:1], 4.5f);
	RLColor hover_bg = theme::blend(look.ui_hover, title_bg);
	RLColor press_bg = theme::blend(look.ui_pressed, title_bg);
	RLColor[6] text_bgs = {
		body_bg,
		title_bg,
		hover_bg,
		press_bg,
		look.ui_hover,
		look.ui_pressed,
	};
	look.text = style_contrast_colors(look.text, text_bgs[0:6], 4.5f);
	RLColor[5] ui_bgs = { title_bg, hover_bg, press_bg, look.ui_hover, look.ui_pressed };
	look.ui_text = style_contrast_colors(look.ui_text, ui_bgs[0:5], 4.5f);
	look.text_dim = style_contrast3(look.text_dim, body_bg, title_bg, alt_bg, 3.2f);
	look.dirty = style_contrast2(look.dirty, title_bg, body_bg, 3.0f);
	look.cover_ink = style_contrast2(look.cover_ink, cover_bg, body_bg, 4.5f);
	look.role_secret = style_contrast3(look.role_secret, body_bg, title_bg, cover_bg, 3.0f);
	look.role_image = style_contrast3(look.role_image, body_bg, title_bg, cover_bg, 3.0f);
	look.role_document = style_contrast3(look.role_document, body_bg, title_bg, cover_bg, 3.0f);
	look.role_config = style_contrast3(look.role_config, body_bg, title_bg, cover_bg, 3.0f);
	look.role_default = style_contrast3(look.role_default, body_bg, title_bg, cover_bg, 3.0f);
}

fn void style_finalize_folder_look(FolderLook* look, Theme* base)
{
	RLColor body_bg            = style_card_body_bg(base, look.body);
	RLColor[2] panel_backdrops = { base.window_bg, body_bg };
	look.panel = style_polarize_over(base, look.panel, panel_backdrops[0:2], 4.5f);
	RLColor panel_window = style_effective(look.panel, base);
	RLColor panel_body   = theme::blend(look.panel, body_bg);
	RLColor front_body   = theme::blend(look.front, body_bg);
	RLColor[4] text_bgs  = { panel_window, panel_body, body_bg, look.panel };
	look.text = style_contrast_colors(look.text, text_bgs[0:4], 4.5f);

	RLColor[3] label_backdrops = { base.window_bg, body_bg, front_body };
	look.label = style_polarize_over(base, look.label, label_backdrops[0:3], 4.5f);
	RLColor label_window = style_effective(look.label, base);
	RLColor label_body   = theme::blend(look.label, body_bg);
	RLColor label_front  = theme::blend(look.label, front_body);
	RLColor[4] label_bgs = { label_window, label_body, label_front, look.label };
	look.label_text = style_contrast_colors(look.label_text, label_bgs[0:4], 4.5f);

	RLColor[3] accent_bgs = { body_bg, panel_body, front_body };
	look.accent = style_contrast_colors(look.accent, accent_bgs[0:3], 3.0f);
}

fn void apply_folder_shape(FolderLook* look, skin::FolderStyle shape)
{
	look.style = shape;
	look.tab = shape != skin::FolderStyle.TRAY && shape != skin::FolderStyle.BOX;
	look.rails = shape == skin::FolderStyle.TRAY;
	look.lid = shape == skin::FolderStyle.BOX;
	look.lip = shape != skin::FolderStyle.CLASSIC;
}

fn StyleGeometry geometry_for_profile(StyleId id)
{
	switch (id)
	{
		case StyleId.CLASSIC:
			return classic_geometry();
		case StyleId.PAPER:
			return paper_geometry();
		case StyleId.GLASS:
			return glass_geometry();
		case StyleId.BLUEPRINT:
			return blueprint_geometry();
		case StyleId.CLAY:
			return clay_geometry();
		case StyleId.TERMINAL:
			return terminal_geometry();
	}
}

fn void sync_chrome()
{
	skin::StyleProfile profile = skin::style_profile();
	int theme_index            = theme::index();
	if (!g_chrome_valid || g_chrome_theme_index != theme_index || g_chrome_profile != profile)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				classic_profile_theme(base, &out);
			case StyleId.PAPER:
				paper_profile_theme(base, &out);
			case StyleId.GLASS:
				glass_profile_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_profile_theme(base, &out);
			case StyleId.CLAY:
				clay_profile_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_profile_theme(base, &out);
		}
		out.link = style_contrast3(
			base.link,
			style_effective(out.panel_bg, base),
			style_effective(out.header_bg, base),
			style_effective(out.topbar_bg, base),
			4.5f
		);
		g_chrome = out;
		g_chrome_theme_index = theme_index;
		g_chrome_profile = profile;
		g_chrome_valid = true;
	}
	theme::set_active(g_chrome);
}

fn StyleGeometry geometry()
{
	StyleId id = style_profile_id(skin::style_profile());
	int key    = (int)id;
	if (!g_geometry_valid || g_geometry_profile != key)
	{
		g_geometry = geometry_for_profile(id);
		g_geometry_profile = key;
		g_geometry_valid = true;
	}
	return g_geometry;
}

fn CardLook card_look()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_look_valid || g_card_look_theme_index != theme_index || g_card_look_style != style)
	{
		Theme* base = theme::base();
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				g_card_look = classic_card_look(base);
			case StyleId.PAPER:
				g_card_look = paper_card_look(base);
			case StyleId.GLASS:
				g_card_look = glass_card_look(base);
			case StyleId.BLUEPRINT:
				g_card_look = blueprint_card_look(base);
			case StyleId.CLAY:
				g_card_look = clay_card_look(base);
			case StyleId.TERMINAL:
				g_card_look = terminal_card_look(base);
		}
		style_finalize_card_look(&g_card_look, base, style_card_id(style));
		g_card_look_theme_index = theme_index;
		g_card_look_style = style;
		g_card_look_valid = true;
	}
	return g_card_look;
}

fn FolderLook folder_look()
{
	int theme_index            = theme::index();
	skin::StyleProfile profile = skin::style_profile();
	skin::FolderStyle shape    = skin::folder_style();
	if (!g_folder_look_valid || g_folder_look_theme_index != theme_index || g_folder_profile != profile
		|| g_folder_shape != shape)
	{
		Theme* base = theme::base();
		FolderLook look;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				look = classic_folder_look(base, shape);
			case StyleId.PAPER:
				look = paper_folder_look(base, shape);
			case StyleId.GLASS:
				look = glass_folder_look(base, shape);
			case StyleId.BLUEPRINT:
				look = blueprint_folder_look(base, shape);
			case StyleId.CLAY:
				look = clay_folder_look(base, shape);
			case StyleId.TERMINAL:
				look = terminal_folder_look(base, shape);
		}
		style_finalize_folder_look(&look, base);
		g_folder_look = look;
		g_folder_look_theme_index = theme_index;
		g_folder_profile = profile;
		g_folder_shape = shape;
		g_folder_look_valid = true;
	}
	return g_folder_look;
}

fn void begin_card_theme()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_theme_valid || g_card_theme_index != theme_index || g_card_theme_style != style)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				classic_card_theme(base, &out);
			case StyleId.PAPER:
				paper_card_theme(base, &out);
			case StyleId.GLASS:
				glass_card_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_card_theme(base, &out);
			case StyleId.CLAY:
				clay_card_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_card_theme(base, &out);
		}
		g_card_theme = out;
		g_card_theme_index = theme_index;
		g_card_theme_style = style;
		g_card_theme_valid = true;
	}
	theme::set_active(g_card_theme);
}

fn void end_card_theme()
{
	sync_chrome();
}

fn void card_frame(CardFrame* frame)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_frame(frame);
		case StyleId.PAPER:
			paper_card_frame(frame);
		case StyleId.GLASS:
			glass_card_frame(frame);
		case StyleId.BLUEPRINT:
			blueprint_card_frame(frame);
		case StyleId.CLAY:
			clay_card_frame(frame);
		case StyleId.TERMINAL:
			terminal_card_frame(frame);
	}
}

fn bool card_cover_body_fill_allowed(CardFrame* frame)
{
	return !frame.has_body_image;
}

fn void card_cover(CardFrame* frame, Rect* glyph, bool* draw_glyph)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_cover(frame, glyph, draw_glyph);
		case StyleId.PAPER:
			paper_card_cover(frame, glyph, draw_glyph);
		case StyleId.GLASS:
			glass_card_cover(frame, glyph, draw_glyph);
		case StyleId.BLUEPRINT:
			blueprint_card_cover(frame, glyph, draw_glyph);
		case StyleId.CLAY:
			clay_card_cover(frame, glyph, draw_glyph);
		case StyleId.TERMINAL:
			terminal_card_cover(frame, glyph, draw_glyph);
	}
}

fn void card_fold_overlay(CardFrame* frame)
{
	if (!frame || frame.open) return;
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_fold(frame);
		case StyleId.PAPER:
			paper_card_fold(frame);
		case StyleId.GLASS:
			glass_card_fold(frame);
		case StyleId.BLUEPRINT:
			blueprint_card_fold(frame);
		case StyleId.CLAY:
			clay_card_fold(frame);
		case StyleId.TERMINAL:
			terminal_card_fold(frame);
	}
}

fn void panel_ornament(Rect r, float radius, bool modal)
{
	sync_chrome();
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_panel_ornament(r, radius, modal);
		case StyleId.PAPER:
			paper_panel_ornament(r, radius, modal);
		case StyleId.GLASS:
			glass_panel_ornament(r, radius, modal);
		case StyleId.BLUEPRINT:
			blueprint_panel_ornament(r, radius, modal);
		case StyleId.CLAY:
			clay_panel_ornament(r, radius, modal);
		case StyleId.TERMINAL:
			terminal_panel_ornament(r, radius, modal);
	}
}

fn void folder_motif(FolderMotif* motif)
{
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_folder_motif(motif);
		case StyleId.PAPER:
			paper_folder_motif(motif);
		case StyleId.GLASS:
			glass_folder_motif(motif);
		case StyleId.BLUEPRINT:
			blueprint_folder_motif(motif);
		case StyleId.CLAY:
			clay_folder_motif(motif);
		case StyleId.TERMINAL:
			terminal_folder_motif(motif);
	}
}