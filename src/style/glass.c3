module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn RLColor glass_tint(Theme* base)
{
	RLColor tint = theme::mix(base.palette_sky, base.palette_cyan, 0.35f);
	return theme::mix(tint, base.card_focus, 0.25f);
}

fn RLColor glass_accent(Theme* base, RLColor bg)
{
	RLColor seed = theme::mix(base.card_focus, base.palette_sky, 0.20f);
	seed = theme::mix(seed, base.palette_cyan, 0.12f);
	return theme::ensure_contrast(seed, bg, 3.0f);
}

fn RLColor glass_specular(Theme* base)
{
	if (style_is_dark(base))
	{
		return theme::mix(base.card_text, base.palette_sky, 0.22f);
	}
	return theme::mix(base.card_body, base.palette_cyan, 0.06f);
}

fn RLColor glass_worst_bg(RLColor fg, RLColor a, RLColor b)
{
	return theme::contrast(fg, a) <= theme::contrast(fg, b) ? a : b;
}

fn RLColor glass_readable(RLColor fg, RLColor a, RLColor b, float min_ratio)
{
	return theme::ensure_contrast(fg, glass_worst_bg(fg, a, b), min_ratio);
}

fn RLColor glass_card_body(Theme* base)
{
	RLColor fill = style_polar_surface(base, base.card_body, glass_tint(base), 0.10f);
	return theme::with_alpha(fill, 198);
}

fn RLColor glass_card_title(Theme* base)
{
	RLColor fill = style_polar_surface(base, base.card_title, glass_tint(base), 0.14f);
	return theme::with_alpha(fill, 140);
}

fn RLColor glass_card_accent_seed(Theme* base)
{
	RLColor seed = theme::mix(base.card_focus, base.palette_sky, 0.18f);
	return theme::mix(seed, base.palette_cyan, 0.08f);
}

fn RLColor glass_card_accent(Theme* base)
{
	RLColor body     = glass_card_body(base);
	RLColor title    = glass_card_title(base);
	RLColor body_bg  = theme::blend(body, base.window_bg);
	RLColor title_bg = theme::blend(title, body_bg);
	RLColor alt_bg   = theme::mix(body_bg, title_bg, 0.5f);
	return style_card_accent_safe(glass_card_accent_seed(base), body_bg, title_bg, body_bg, alt_bg);
}

fn RLColor glass_card_cover_fill(Theme* base)
{
	RLColor accent = glass_card_accent(base);
	RLColor fill   = style_polar_surface(base, base.card_body, accent, 0.06f);
	return theme::with_alpha(fill, 150);
}

fn RLColor glass_card_rim(Theme* base, RLColor accent, RLColor eff)
{
	RLColor rim = theme::mix(base.card_border, accent, 0.48f);
	rim = theme::mix(rim, glass_specular(base), 0.12f);
	return theme::with_alpha(theme::ensure_contrast(rim, eff, 1.7f), 220);
}

fn void glass_profile_theme(Theme* base, Theme* out)
{
	RLColor eff_panel = style_effective(base.panel_bg, base);
	RLColor accent    = glass_accent(base, eff_panel);
	RLColor tint      = style_polar_surface(base, base.panel_bg, glass_tint(base), 0.30f);
	for (int i = 0; i < 4; i++)
	{
		style_prepare_chrome(base, out, accent, tint, 0.12f, 0.24f, 0.42f, 200, 170);
		if (style_polarity_ok(
			base,
			out.panel_bg
		) && style_polarity_ok(base, out.header_bg) && style_polarity_ok(base, out.topbar_bg)) break;
		tint = style_polar_surface(base, base.panel_bg, tint, 0.5f);
	}
	out.shadow = theme::with_alpha(base.shadow, (char)(style_is_dark(base) ? 130 : 66));
	RLColor eff_out_panel = style_effective(out.panel_bg, base);
	out.panel_dim = theme::ensure_contrast(theme::mix(out.panel_dim, out.panel_text, 0.12f), eff_out_panel, 3.2f);
}

fn StyleGeometry glass_geometry()
{
	return {
		.panel_radius = 14.0f,
		.row_radius = 10.0f,
		.card_radius = 16.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = false,
		.field_border = false,
		.chip_border = false,
	};
}

fn void glass_card_theme(Theme* base, Theme* out)
{
	RLColor body     = glass_card_body(base);
	RLColor title    = glass_card_title(base);
	RLColor eff_body = theme::blend(body, base.window_bg);
	RLColor accent   = glass_card_accent(base);
	RLColor border   = glass_card_rim(base, accent, eff_body);
	style_prepare_content_theme(
		base,
		out,
		body,
		title,
		border,
		base.card_text,
		accent,
		glass_card_cover_fill(base),
		false
	);
}

fn CardLook glass_card_look(Theme* base)
{
	RLColor body        = glass_card_body(base);
	RLColor title       = glass_card_title(base);
	RLColor eff_body    = theme::blend(body, base.window_bg);
	RLColor eff_title   = theme::blend(title, eff_body);
	RLColor accent      = glass_card_accent(base);
	RLColor rim         = glass_card_rim(base, accent, eff_body);
	RLColor text        = glass_readable(base.card_text, eff_body, eff_title, 4.5f);
	RLColor text_dim    = glass_readable(theme::mix(base.panel_dim, base.fg_subtle, 0.3f), eff_body, eff_title, 3.2f);
	RLColor ui_hover    = theme::with_alpha(theme::mix(title, accent, 0.18f), 160);
	RLColor ui_pressed  = theme::with_alpha(theme::mix(title, accent, 0.30f), 200);
	RLColor eff_hover   = theme::blend(ui_hover, eff_title);
	RLColor eff_pressed = theme::blend(ui_pressed, eff_title);
	RLColor ui_bg       = glass_worst_bg(accent, eff_title, eff_hover);
	ui_bg = glass_worst_bg(accent, ui_bg, eff_pressed);
	RLColor ui_text = theme::ensure_contrast(accent, ui_bg, 3.5f);
	RLColor dirty = glass_readable(theme::mix(base.card_dirty, base.palette_yellow, 0.2f), eff_title, eff_body, 3.0f);
	RLColor role_secret = glass_readable(base.palette_red, eff_body, eff_title, 3.0f);
	RLColor role_image = glass_readable(base.palette_sky, eff_body, eff_title, 3.0f);
	RLColor role_document = glass_readable(
		theme::mix(base.palette_yellow, base.palette_orange, 0.3f),
		eff_body,
		eff_title,
		3.0f
	);
	RLColor role_config = glass_readable(base.palette_orange, eff_body, eff_title, 3.0f);
	RLColor role_default = glass_readable(
		theme::mix(base.fg_subtle, base.palette_sky, 0.08f),
		eff_body,
		eff_title,
		3.0f
	);
	RLColor cover_bg  = glass_card_cover_fill(base);
	RLColor cover_eff = theme::blend(cover_bg, eff_body);
	RLColor cover_ink = theme::ensure_contrast(base.card_text, cover_eff, 4.5f);
	return {
		.body = body,
		.title = title,
		.border = rim,
		.focus = accent,
		.text = text,
		.text_dim = text_dim,
		.ui_text = ui_text,
		.ui_hover = ui_hover,
		.ui_pressed = ui_pressed,
		.accent = accent,
		.dirty = dirty,
		.shadow = theme::with_alpha(base.shadow, (char)(style_is_dark(base) ? 135 : 70)),
		.role_secret = role_secret,
		.role_image = role_image,
		.role_document = role_document,
		.role_config = role_config,
		.role_default = role_default,
		.ornament = glass_specular(base),
		.ornament_soft = theme::with_alpha(theme::mix(base.card_border, accent, 0.30f), 80),
		.cover_bg = cover_bg,
		.cover_ink = cover_ink,
		.radius = 16.0f,
		.shadow_offset = 7.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void glass_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + f.radius + 2.0f * f.px,
			.y = f.rect.y + 1.0f * f.px,
			.width = math::max(0.0f, f.rect.width - f.radius * 2.0f - 4.0f * f.px),
			.height = 1.0f * f.px
		},
		theme::with_alpha(look.ornament, 130)
	);
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(10.0f * f.px),
			.y = f.title.y + f.title.height - 1.0f * f.px,
			.width = math::max(0.0f, f.rect.width - (float)(20.0f * f.px)),
			.height = 1.0f * f.px,
		},
		look.ornament_soft
	);
	float sheen = math::min(f.rect.width * 0.22f, (float)(70.0f * f.px));
	rl::draw_triangle(
		{ f.rect.x + f.rect.width * 0.18f, f.title.y + f.title.height },
		{ f.rect.x + f.rect.width * 0.18f + sheen, f.title.y + f.title.height },
		{ f.rect.x + f.rect.width * 0.18f, f.rect.y + f.rect.height * 0.55f },
		theme::with_alpha(look.ornament, 20)
	);
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float inset  = 3.0f * px;
		float bottom = f.rect.y + f.rect.height - inset;
		float left   = f.rect.x + f.radius * 0.4f + inset;
		float right  = f.rect.x + f.rect.width - fold.size;
		if (right > left + 8.0f * px)
		{
			rl::draw_rectangle_rec(
				{
					.x = left,
					.y = bottom,
					.width = right - left,
					.height = 1.0f * px,
				},
				theme::with_alpha(look.ornament, 70)
			);
		}
		float top    = f.title.y + f.title.height + inset;
		float lower  = bottom - fold.size;
		float edge_x = f.rect.x + f.rect.width - inset;
		if (lower > top + 8.0f * px && edge_x > f.rect.x + inset)
		{
			rl::draw_rectangle_rec(
				{
					.x = edge_x,
					.y = top,
					.width = 1.0f * px,
					.height = lower - top,
				},
				theme::with_alpha(look.ornament, 60)
			);
		}
	}
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
	}
}

fn void glass_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	RLColor pane  = theme::mix(look.title, look.ornament, 0.25f);
	card_fold_triangle(fold.ear, theme::with_alpha(pane, 95));
	float thick = math::max(1.0f * px, 1.2f * px);
	card_fold_crease_offset(fold.ear, 1.6f * px, thick, theme::with_alpha(look.border, 170));
	card_fold_crease_offset(
		fold.ear,
		0.8f * px,
		math::max(1.0f * px, thick * 0.6f),
		theme::with_alpha(theme::mix(look.ornament, look.focus, 0.25f), 135)
	);
	card_fold_crease(fold.ear, thick, theme::with_alpha(look.ornament, 205));
	Rect glint = {
		.x = fold.ear.x + fold.ear.width * 0.35f,
		.y = fold.ear.y + fold.ear.height * 0.35f,
		.width = fold.ear.width * 0.65f,
		.height = fold.ear.height * 0.65f,
	};
	card_fold_triangle(glint, theme::with_alpha(look.ornament, 26));
}

fn void glass_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { };
	*draw_glyph = false;
	if (f.open) return;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(18.0f * f.px),
			.y = body_y + (float)(8.0f * f.px),
			.width = math::max(0.0f, f.rect.width - (float)(36.0f * f.px)),
			.height = 1.0f * f.px
		},
		theme::with_alpha(look.ornament_soft, 110)
	);
	float glyph_size = math::min((float)(34.0f * f.px), body_h - (float)(16.0f * f.px));
	if (glyph_size <= 0.0f) return;
	*glyph = {
		.x = f.rect.x + (float)(18.0f * f.px),
		.y = body_y + (body_h - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook glass_folder_look(Theme* base, skin::FolderStyle shape)
{
	RLColor accent    = glass_accent(base, base.window_bg);
	RLColor body      = theme::with_alpha(style_polar_surface(base, base.panel_bg, accent, 0.12f), 118);
	RLColor panel     = theme::with_alpha(style_polar_surface(base, base.panel_bg_alt, accent, 0.20f), 150);
	RLColor inset     = theme::with_alpha(style_polar_surface(base, base.window_bg, accent, 0.08f), 100);
	RLColor front     = theme::with_alpha(style_polar_surface(base, base.panel_bg, accent, 0.18f), 170);
	RLColor eff_body  = style_effective(body, base);
	RLColor eff_panel = style_effective(panel, base);
	RLColor rim       = theme::mix(base.panel_border, accent, 0.42f);
	rim = theme::mix(rim, glass_specular(base), 0.10f);
	RLColor border = theme::with_alpha(
		theme::ensure_contrast(rim, glass_worst_bg(rim, eff_body, eff_panel), 1.6f),
		178
	);
	RLColor text        = theme::ensure_contrast(theme::mix(base.card_text, accent, 0.10f), eff_panel, 4.5f);
	RLColor label       = theme::with_alpha(style_polar_surface(base, base.panel_bg, accent, 0.20f), 190);
	RLColor label_text  = theme::ensure_contrast(base.card_text, style_effective(label, base), 4.5f);
	RLColor accent_safe = glass_readable(accent, eff_body, eff_panel, 3.0f);
	FolderLook look = {
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = border,
		.text = text,
		.label = label,
		.label_text = label_text,
		.accent = accent_safe,
		.shadow = theme::with_alpha(base.shadow, (char)(style_is_dark(base) ? 130 : 66)),
		.sheet = theme::with_alpha(style_polar_surface(base, base.panel_bg_alt, accent, 0.22f), 100),
		.highlight = theme::with_alpha(glass_specular(base), (char)(style_is_dark(base) ? 105 : 140)),
		.led = accent_safe,
		.radius = 16.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.blueprint = false,
		.terminal = false,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void glass_folder_motif(FolderMotif* m)
{
	if (m.front) return;
	Rect top     = m.header.width > 0.0f && m.header.height > 0.0f ? m.header : m.bounds;
	float spx    = m.zoom > 0.0f ? m.px / m.zoom : m.px;
	float corner = math::min(m.radius, math::min(top.width * 0.5f, top.height));
	float inset  = corner + 2.0f * spx;
	float width  = top.width - inset * 2.0f;
	if (width <= 0.0f) return;
	rl::draw_rectangle_rec(
		{
			.x = top.x + inset,
			.y = top.y + 1.0f * spx,
			.width = width,
			.height = 1.0f * spx,
		},
		m.look.highlight
	);
}

fn void glass_panel_ornament(Rect r, float radius, bool modal)
{
	(void)modal;
	Theme* t = theme::current();
	rl::draw_rectangle_rec(
		{
			.x = r.x + radius + 4.0f,
			.y = r.y + 1.0f,
			.width = math::max(0.0f, r.width - radius * 2.0f - 8.0f),
			.height = 1.0f,
		},
		theme::with_alpha(glass_specular(t), (char)(style_is_dark(t) ? 105 : 140))
	);
}