module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn RLColor clay_glint(Theme* base)
{
	bool dark = style_is_dark(base);
	if (dark) return theme::mix(base.card_text, base.fg_subtle, 0.30f);
	return theme::mix(base.card_body, base.fg_subtle, 0.08f);
}

fn RLColor clay_accent(Theme* base, RLColor bg)
{
	bool dark    = style_is_dark(base);
	RLColor seed = theme::mix(base.card_focus, base.palette_purple, dark ? 0.24f : 0.20f);
	return theme::ensure_contrast(seed, bg, 3.0f);
}

fn RLColor clay_chrome_tint(Theme* base)
{
	bool dark       = style_is_dark(base);
	RLColor surface = theme::mix(base.card_body, base.card_title, 0.45f);
	RLColor neutral = theme::mix(surface, base.surface_deep, dark ? 0.35f : 0.40f);
	RLColor role    = theme::mix(base.card_focus, base.palette_purple, dark ? 0.40f : 0.32f);
	return style_polar_surface(base, neutral, role, dark ? 0.24f : 0.18f);
}

fn RLColor clay_card_body(Theme* base)
{
	bool dark       = style_is_dark(base);
	RLColor neutral = theme::mix(base.card_title, base.surface_deep, dark ? 0.30f : 0.45f);
	RLColor role    = theme::mix(neutral, base.palette_sky, 0.22f);
	return style_polar_surface(base, base.card_body, role, dark ? 0.22f : 0.28f);
}

fn RLColor clay_card_title(Theme* base)
{
	bool dark       = style_is_dark(base);
	RLColor neutral = theme::mix(base.card_body, base.surface_deep, dark ? 0.28f : 0.35f);
	RLColor role    = theme::mix(neutral, base.palette_purple, 0.18f);
	return style_polar_surface(base, base.card_title, role, dark ? 0.24f : 0.22f);
}

fn RLColor clay_card_well(Theme* base)
{
	bool dark     = style_is_dark(base);
	RLColor body  = clay_card_body(base);
	RLColor title = clay_card_title(base);
	RLColor seed  = theme::mix(body, title, dark ? 0.30f : 0.25f);
	seed = theme::mix(seed, base.surface_deep, dark ? 0.30f : 0.22f);
	RLColor tint = theme::mix(base.surface_deep, base.palette_purple, dark ? 0.14f : 0.12f);
	return style_polar_surface(base, seed, tint, dark ? 0.18f : 0.20f);
}

fn void clay_profile_theme(Theme* base, Theme* out)
{
	bool dark          = style_is_dark(base);
	RLColor tint       = clay_chrome_tint(base);
	float surface_mix  = dark ? 0.34f : 0.32f;
	float header_mix   = dark ? 0.40f : 0.26f;
	RLColor panel_seed = theme::mix(base.panel_bg, tint, surface_mix);
	RLColor accent     = clay_accent(base, style_effective(panel_seed, base));
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, 0.12f, 255, 255);

	RLColor panel = out.panel_bg;
	RLColor shade = dark
		? theme::mix(base.window_bg, base.shadow, 0.40f)
		: theme::mix(base.fg_subtle, base.card_title, 0.55f);
	RLColor light = dark
		? theme::mix(base.card_text, base.fg_subtle, 0.30f)
		: theme::mix(base.card_body, base.card_title, 0.30f);

	RLColor alt      = theme::mix(panel, shade, dark ? 0.35f : 0.22f);
	RLColor field    = theme::mix(panel, alt, dark ? 0.65f : 0.55f);
	RLColor hover    = theme::mix(field, light, dark ? 0.12f : 0.38f);
	RLColor pressed  = theme::mix(field, out.focus_ring, dark ? 0.26f : 0.24f);
	RLColor selected = theme::mix(field, out.focus_ring, dark ? 0.24f : 0.22f);
	RLColor toggled  = theme::mix(field, out.focus_ring, dark ? 0.18f : 0.16f);
	RLColor chip     = theme::mix(panel, alt, dark ? 0.70f : 0.62f);

	out.panel_bg_alt = alt;
	out.panel_field = field;
	out.control_bg = field;
	out.control_hover = hover;
	out.control_pressed = pressed;
	out.control_selected = selected;
	out.control_toggled = toggled;
	out.control_disabled = theme::mix(alt, panel, 0.40f);
	out.chip_bg = chip;
	out.findbar_chip = chip;
	out.panel_selected = selected;
	out.list_selected = selected;
	out.panel_border = dark ? theme::mix(panel, light, 0.16f) : theme::mix(panel, shade, 0.28f);
	out.header_border = out.panel_border;
	out.control_border = dark ? theme::mix(field, light, 0.18f) : theme::mix(field, shade, 0.25f);
	out.separator = theme::mix(panel, shade, dark ? 0.30f : 0.16f);
	out.topbar_border = dark
		? theme::mix(out.topbar_bg, base.window_bg, 0.55f)
		: theme::mix(out.topbar_bg, shade, 0.24f);
	out.tooltip_border = out.panel_border;
	out.tooltip_bg = theme::mix(out.panel_bg, alt, 0.45f);
	out.tooltip_shortcut_bg = selected;
	out.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 90 : 160));
	out.notice_bg = theme::with_alpha(panel, 238);
	out.loading_panel = panel;
	out.loading_border = out.panel_border;
	out.minimap_bg = theme::with_alpha(panel, 232);
	out.minimap_border = out.panel_border;

	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_text = theme::ensure_contrast(base.panel_text, eff_panel, 4.5f);
	out.panel_dim = theme::ensure_contrast(base.panel_dim, eff_panel, 3.2f);
	out.panel_disabled = theme::ensure_contrast(base.panel_disabled, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(out.panel_text, out.focus_ring, 0.30f), eff_panel, 4.5f);
	out.panel_caret = out.panel_text;
	out.icon_tint = out.panel_text;
	out.list_text = out.panel_text;
	out.list_text_disabled = out.panel_disabled;
	out.list_hover = theme::mix(eff_panel, out.panel_text, dark ? 0.07f : 0.05f);
	out.control_text = theme::ensure_contrast(out.panel_text, out.control_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, out.control_bg, 2.5f);
	out.selection_text = theme::ensure_contrast(out.panel_text, out.panel_selected, 4.5f);
	out.header_text = theme::ensure_contrast(theme::mix(out.panel_text, out.focus_ring, 0.25f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(base.topbar_text, eff_topbar, 4.5f);
	out.topbar_disabled = theme::ensure_contrast(base.topbar_disabled, eff_topbar, 3.0f);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, out.focus_ring, 0.35f), eff_topbar, 4.5f);
	out.topbar_error = theme::ensure_contrast(base.topbar_error, eff_topbar, 3.5f);
	out.topbar_warning = theme::ensure_contrast(base.topbar_warning, eff_topbar, 3.5f);
	out.topbar_button = theme::mix(eff_topbar, out.topbar_text, 0.08f);
	out.topbar_hover = theme::mix(out.topbar_button, out.focus_ring, 0.22f);
	out.tooltip_text = theme::ensure_contrast(base.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_text = theme::ensure_contrast(out.panel_text, out.tooltip_shortcut_bg, 4.5f);
	out.notice_text = out.panel_text;
}

fn StyleGeometry clay_geometry()
{
	return {
		.panel_radius = 18.0f,
		.row_radius = 12.0f,
		.card_radius = 22.0f,
		.panel_border_width = 1.0f,
		.panel_border = false,
		.control_border = false,
		.field_border = false,
		.chip_border = false,
	};
}

fn void clay_card_theme(Theme* base, Theme* out)
{
	RLColor body   = clay_card_body(base);
	RLColor title  = clay_card_title(base);
	RLColor well   = clay_card_well(base);
	RLColor border = theme::mix(well, base.card_border, 0.35f);
	RLColor accent = clay_accent(base, style_effective(body, base));
	style_prepare_content_theme(base, out, body, title, border, base.card_text, accent, well, true);
}

fn CardLook clay_card_look(Theme* base)
{
	bool dark        = style_is_dark(base);
	RLColor body     = clay_card_body(base);
	RLColor title    = clay_card_title(base);
	RLColor well     = clay_card_well(base);
	RLColor body_bg  = style_effective(body, base);
	RLColor title_bg = style_effective(title, base);
	RLColor well_bg  = style_effective(well, base);
	RLColor ink      = base.card_text;
	RLColor accent   = clay_accent(base, body_bg);
	RLColor hover    = theme::mix(title, well, 0.50f);
	RLColor press    = theme::mix(title, well, 0.85f);
	RLColor glint    = clay_glint(base);
	RLColor groove   = dark ? base.shadow : base.fg_subtle;
	return {
		.body = body,
		.title = title,
		.border = theme::mix(well, base.card_border, 0.35f),
		.focus = accent,
		.text = theme::ensure_contrast(ink, body_bg, 4.5f),
		.text_dim = theme::ensure_contrast(theme::mix(ink, body, 0.40f), body_bg, 3.2f),
		.ui_text = theme::ensure_contrast(accent, title_bg, 3.0f),
		.ui_hover = hover,
		.ui_pressed = press,
		.accent = accent,
		.dirty = theme::ensure_contrast(base.card_dirty, title_bg, 3.0f),
		.shadow = theme::with_alpha(base.shadow, (char)(dark ? 170 : 92)),
		.role_secret = theme::ensure_contrast(base.palette_rose, body_bg, 3.0f),
		.role_image = theme::ensure_contrast(base.palette_teal, body_bg, 3.0f),
		.role_document = theme::ensure_contrast(base.palette_yellow, body_bg, 3.0f),
		.role_config = theme::ensure_contrast(base.palette_orange, body_bg, 3.0f),
		.role_default = theme::ensure_contrast(theme::mix(base.panel_dim, base.fg_subtle, 0.30f), body_bg, 3.0f),
		.ornament = theme::with_alpha(glint, (char)(dark ? 140 : 170)),
		.ornament_soft = theme::with_alpha(groove, (char)(dark ? 105 : 58)),
		.cover_bg = well,
		.cover_ink = theme::ensure_contrast(ink, well_bg, 4.5f),
		.radius = 22.0f,
		.shadow_offset = 7.0f,
		.has_shadow = true,
		.has_border = false,
		.has_spine = true,
	};
}

fn void clay_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images) s_rounded_rect(f.rect, f.radius, f.body);
	if (fold.active && f.rect.width * f.zoom >= 120.0f)
	{
		float spx    = f.zoom > 0.0f ? f.px / f.zoom : f.px;
		float corner = math::min(f.radius, math::min(f.rect.width, f.rect.height) * 0.5f);
		float bottom = f.rect.y + f.rect.height;
		float left   = f.rect.x + corner + 3.0f * spx;
		float right  = f.rect.x + f.rect.width - corner - 3.0f * spx;
		if (right > left + 12.0f * spx)
		{
			float groove_h = math::max(1.0f * spx, 1.5f * spx);
			s_rounded_rect(
				{
					.x = left,
					.y = bottom - 5.0f * spx,
					.width = right - left,
					.height = groove_h,
				},
				groove_h * 0.5f,
				theme::with_alpha(look.ornament_soft, 60)
			);
			s_rounded_rect(
				{
					.x = left + 4.0f * spx,
					.y = bottom - 3.5f * spx,
					.width = math::max(0.0f, right - left - 4.0f * spx),
					.height = groove_h,
				},
				groove_h * 0.5f,
				theme::with_alpha(look.ornament, 70)
			);
		}
	}
	float pad_x = 8.0f * f.px;
	float pad_y = 5.0f * f.px;
	Rect pill = {
		.x = f.title.x + pad_x,
		.y = f.title.y + pad_y,
		.width = math::max(0.0f, f.title.width - pad_x * 2.0f),
		.height = math::max(0.0f, f.title.height - pad_y * 2.0f),
	};
	if (pill.width <= 0.0f || pill.height <= 0.0f) return;
	float pill_radius = math::min(pill.height * 0.5f, f.radius * 0.8f);
	float under       = 1.5f * f.px;
	s_rounded_rect(
		{ .x = pill.x, .y = pill.y + under, .width = pill.width, .height = pill.height },
		pill_radius,
		theme::with_alpha(look.ornament_soft, 52)
	);
	if (!f.has_title_image)
	{
		RLColor pill_fill = f.title_fill;
		if (f.focused) pill_fill = theme::mix(pill_fill, look.focus, 0.07f);
		s_rounded_rect(pill, pill_radius, pill_fill);
	}
	float glint_h = math::max(1.0f, 1.5f * f.px);
	RLColor glint = f.focused
		? theme::with_alpha(theme::mix(look.ornament, look.focus, 0.40f), 115)
		: theme::with_alpha(look.ornament, 82);
	s_rounded_rect(
		{
			.x = pill.x + pill_radius * 0.55f,
			.y = pill.y + glint_h,
			.width = math::max(0.0f, pill.width - pill_radius * 1.10f),
			.height = glint_h
		},
		glint_h * 0.5f,
		glint
	);
}

fn void clay_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	RLColor flap  = theme::mix(look.cover_bg, look.title, 0.30f);
	card_fold_triangle(fold.ear, card_fold_fill(f, flap, 245, 140));
	RLVector2 a      = { fold.ear.x, fold.ear.y + fold.ear.height };
	RLVector2 b      = { fold.ear.x + fold.ear.width, fold.ear.y };
	float shadow_off = 1.5f * px;
	RLVector2 sa     = { a[0] - shadow_off, a[1] - shadow_off };
	RLVector2 sb     = { b[0] - shadow_off, b[1] - shadow_off };
	RLColor shadow   = theme::with_alpha(look.shadow, f.has_body_image ? 60 : 110);
	card_fold_round_line(sa, sb, math::max(2.0f * px, 3.0f * px), shadow);
	RLColor crease = theme::with_alpha(theme::mix(look.border, look.ornament, 0.35f), 180);
	card_fold_round_line(a, b, math::max(1.5f * px, 2.2f * px), crease);
	RLVector2 ha = { a[0] - 1.0f * px, a[1] - 1.0f * px };
	RLVector2 hb = { b[0] - 1.0f * px, b[1] - 1.0f * px };
	card_fold_round_line(ha, hb, math::max(1.0f * px, 1.2f * px), theme::with_alpha(look.ornament, 150));
}

fn RLColor clay_role_color(CardLook look, int role, RLColor bg)
{
	RLColor c = look.role_default;
	if (role == 0)
	{
		c = look.accent;
	}
	else if (role == 1)
	{
		c = look.role_document;
	}
	else if (role == 2)
	{
		c = look.role_image;
	}
	else if (role == 3)
	{
		c = look.role_config;
	}
	else if (role == 4)
	{
		c = look.role_secret;
	}
	return theme::ensure_contrast(c, bg, 3.0f);
}

fn void clay_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	*glyph = { };
	*draw_glyph = false;
	float inset_x    = 9.0f * f.px;
	float top_y      = f.title.y + f.title.height + 4.0f * f.px;
	float inset_h    = f.rect.y + f.rect.height - top_y - 7.0f * f.px;
	float well_width = math::max(0.0f, f.title.width - inset_x * 2.0f);
	if (inset_h <= 0.0f || well_width <= 0.0f) return;
	Rect well = {
		.x = f.title.x + inset_x,
		.y = top_y,
		.width = well_width,
		.height = inset_h,
	};
	float well_radius = math::max(0.0f, f.radius - 8.0f * f.px);
	RLColor role_ink  = clay_role_color(look, f.role, look.cover_bg);
	RLColor fill      = f.open ? look.cover_bg : theme::mix(look.cover_bg, role_ink, 0.06f);
	if (card_cover_body_fill_allowed(f)) s_rounded_rect(well, well_radius, fill);
	float edge_inset = well_radius * 0.55f;
	float bar_h      = math::max(1.0f, 2.0f * f.px);
	s_rounded_rect(
		{
			.x = well.x + edge_inset,
			.y = well.y + 1.5f * f.px,
			.width = math::max(0.0f, well.width - edge_inset * 2.0f),
			.height = bar_h,
		},
		bar_h * 0.5f,
		theme::with_alpha(look.ornament_soft, 72)
	);
	float glint_h = math::max(1.0f, 1.5f * f.px);
	s_rounded_rect(
		{
			.x = well.x + edge_inset,
			.y = well.y + well.height - glint_h - 1.5f * f.px,
			.width = math::max(0.0f, well.width - edge_inset * 2.0f),
			.height = glint_h,
		},
		glint_h * 0.5f,
		theme::with_alpha(look.ornament, 78)
	);
	if (f.open) return;
	float glyph_size = math::min(34.0f * f.px, math::max(0.0f, well.height - 14.0f * f.px));
	if (glyph_size > 0.0f)
	{
		*glyph = {
			.x = well.x + 14.0f * f.px,
			.y = well.y + (well.height - glyph_size) * 0.5f,
			.width = glyph_size,
			.height = glyph_size,
		};
		*draw_glyph = true;
	}
	float fold_reserve = fold.active ? fold.size * 0.55f : 0.0f;
	float art_x        = well.x + 14.0f * f.px + glyph_size + 12.0f * f.px;
	float art_right    = well.x + well.width - 14.0f * f.px - fold_reserve;
	float art_w        = art_right - art_x;
	if (art_w < 18.0f * f.px || well.height < 18.0f * f.px) return;
	float row_h     = math::max(1.5f * f.px, math::min(4.0f * f.px, well.height * 0.12f));
	float row_gap   = row_h * 1.7f;
	float start_y   = well.y + (well.height - (row_h * 3.0f + row_gap * 2.0f)) * 0.5f;
	float[3] widths = { 0.92f, 0.60f, 0.76f };
	for (int i = 0; i < 3; i++)
	{
		Rect row = {
			.x = art_x,
			.y = start_y + (float)i * (row_h + row_gap),
			.width = art_w * widths[i],
			.height = row_h,
		};
		s_rounded_rect(row, row_h * 0.5f, theme::with_alpha(role_ink, 40));
		float ridge_h = math::max(1.0f, 1.0f * f.px);
		s_rounded_rect(
			{
				.x = row.x + row_h * 0.5f,
				.y = row.y + row_h + 0.5f * f.px,
				.width = math::max(0.0f, row.width - row_h),
				.height = ridge_h,
			},
			ridge_h * 0.5f,
			theme::with_alpha(look.ornament, 70)
		);
	}
}

fn RLColor clay_folder_body(Theme* base)
{
	bool dark       = style_is_dark(base);
	RLColor cluster = theme::blend(base.cluster_body, base.window_bg);
	RLColor card    = theme::mix(cluster, base.card_body, 0.40f);
	RLColor neutral = theme::mix(card, base.card_title, dark ? 0.18f : 0.12f);
	RLColor tint    = theme::mix(base.surface_deep, base.palette_sky, dark ? 0.18f : 0.16f);
	return style_polar_surface(base, neutral, tint, dark ? 0.20f : 0.22f);
}

fn RLColor clay_folder_panel(Theme* base)
{
	bool dark      = style_is_dark(base);
	RLColor body   = clay_folder_body(base);
	RLColor anchor = theme::mix(base.cluster_title, base.card_title, 0.40f);
	anchor = theme::mix(anchor, body, 0.20f);
	RLColor tint = theme::mix(base.surface_deep, base.palette_purple, dark ? 0.18f : 0.14f);
	return style_polar_surface(base, anchor, tint, dark ? 0.22f : 0.20f);
}

fn RLColor clay_folder_inset(Theme* base)
{
	bool dark     = style_is_dark(base);
	RLColor body  = clay_folder_body(base);
	RLColor panel = clay_folder_panel(base);
	RLColor seed  = theme::mix(body, panel, 0.35f);
	seed = theme::mix(seed, base.surface_deep, dark ? 0.30f : 0.25f);
	RLColor tint = theme::mix(base.surface_deep, base.palette_purple, dark ? 0.14f : 0.12f);
	return style_polar_surface(base, seed, tint, dark ? 0.28f : 0.30f);
}

fn RLColor clay_folder_front(Theme* base)
{
	bool dark      = style_is_dark(base);
	RLColor body   = clay_folder_body(base);
	RLColor panel  = clay_folder_panel(base);
	RLColor anchor = theme::mix(panel, body, dark ? 0.35f : 0.45f);
	RLColor tint   = theme::mix(base.surface_deep, base.palette_sky, dark ? 0.20f : 0.16f);
	return style_polar_surface(base, anchor, tint, dark ? 0.22f : 0.20f);
}

fn RLColor clay_folder_label(Theme* base)
{
	bool dark      = style_is_dark(base);
	RLColor panel  = clay_folder_panel(base);
	RLColor anchor = theme::mix(base.card_body, base.card_title, 0.45f);
	anchor = theme::mix(anchor, panel, 0.20f);
	RLColor tint = theme::mix(base.surface_deep, base.palette_sky, dark ? 0.16f : 0.12f);
	return style_polar_surface(base, anchor, tint, dark ? 0.20f : 0.16f);
}

fn FolderLook clay_folder_look(Theme* base, skin::FolderStyle shape)
{
	bool dark        = style_is_dark(base);
	RLColor body     = clay_folder_body(base);
	RLColor panel    = clay_folder_panel(base);
	RLColor inset    = clay_folder_inset(base);
	RLColor front    = clay_folder_front(base);
	RLColor label    = clay_folder_label(base);
	RLColor body_bg  = style_effective(body, base);
	RLColor panel_bg = style_effective(panel, base);
	RLColor label_bg = style_effective(label, base);
	RLColor accent   = clay_accent(base, body_bg);
	RLColor glint    = clay_glint(base);
	RLColor border   = theme::mix(base.cluster_border, base.card_border, 0.40f);
	FolderLook look = {
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = theme::with_alpha(border, (char)(dark ? 90 : 75)),
		.text = theme::ensure_contrast(base.cluster_text, panel_bg, 4.5f),
		.label = label,
		.label_text = theme::ensure_contrast(base.card_text, label_bg, 4.5f),
		.accent = accent,
		.shadow = theme::with_alpha(base.shadow, (char)(dark ? 170 : 92)),
		.sheet = inset,
		.highlight = theme::with_alpha(glint, (char)(dark ? 140 : 170)),
		.led = accent,
		.radius = 22.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.blueprint = false,
		.terminal = false,
		.border_enabled = false,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void clay_folder_motif(FolderMotif* m)
{
	if (m.front) return;
	Rect body = m.body;
	if (body.width <= 0.0f || body.height <= 0.0f) return;
	if (m.bounds.width * m.zoom < 120.0f || m.bounds.height * m.zoom < 60.0f) return;
	if (m.collapsed && body.height < m.radius) return;
	float spx    = m.zoom > 0.0f ? m.px / m.zoom : m.px;
	float corner = math::min(m.radius, math::min(body.width, body.height) * 0.5f);
	float pad_x  = corner + 4.0f * spx;
	float width  = body.width - pad_x * 2.0f;
	if (width <= 0.0f) return;
	float h = math::max(1.0f * spx, 2.0f * spx);
	float y = body.y + 3.0f * spx;
	if (y + h > body.y + body.height) return;
	s_rounded_rect(
		{ .x = body.x + pad_x, .y = y, .width = width, .height = h },
		h * 0.5f,
		theme::with_alpha(m.look.highlight, 95)
	);
	float shadow_h = math::max(1.0f * spx, 1.5f * spx);
	float shadow_y = body.y + body.height - shadow_h - 3.0f * spx;
	if (shadow_y > y + h && m.look.shadow.a != 0)
	{
		s_rounded_rect(
			{ .x = body.x + pad_x, .y = shadow_y, .width = width, .height = shadow_h },
			shadow_h * 0.5f,
			theme::with_alpha(m.look.shadow, 54)
		);
	}
}

fn void clay_panel_ornament(Rect r, float radius, bool modal)
{
	(void)modal;
	Theme* t    = theme::base();
	bool dark   = style_is_dark(t);
	float inset = radius + 4.0f;
	float h     = math::max(1.0f, 2.0f);
	float width = r.width - inset * 2.0f;
	if (width <= 0.0f) return;
	RLColor seed = dark ? theme::mix(t.card_text, t.fg_subtle, 0.25f) : theme::mix(t.card_title, t.card_body, 0.65f);
	RLColor hi   = theme::with_alpha(seed, (char)(dark ? 34 : 150));
	s_rounded_rect({ .x = r.x + inset, .y = r.y + 2.5f, .width = width, .height = h }, h * 0.5f, hi);
}