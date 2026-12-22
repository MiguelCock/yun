module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn void paper_profile_theme(Theme* base, Theme* out)
{
	bool dark           = style_is_dark(base);
	RLColor tint_role   = dark ? base.palette_orange : base.palette_yellow;
	RLColor tint        = style_polar_surface(base, base.panel_bg, tint_role, dark ? 0.18f : 0.16f);
	RLColor warm_border = theme::mix(base.palette_orange, base.palette_brown, 0.45f);
	RLColor eff         = style_effective(base.panel_bg, base);
	RLColor accent = theme::ensure_contrast(
		theme::mix(theme::mix(base.palette_red, base.diag_error, 0.25f), base.card_focus, 0.20f),
		eff,
		3.0f
	);
	float surface_mix = dark ? 0.42f : 0.52f;
	float header_mix  = dark ? 0.28f : 0.62f;
	float border_mix  = 0.30f;
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, border_mix, 250, 240);

	out.panel_bg = theme::with_alpha(style_polar_surface(base, base.panel_bg, tint, surface_mix), 250);
	out.header_bg = theme::with_alpha(style_polar_surface(base, base.header_bg, tint, header_mix), 240);
	out.topbar_bg = theme::with_alpha(style_polar_surface(base, base.topbar_bg, tint, header_mix), 240);
	out.panel_bg_alt = style_polar_surface(base, base.panel_bg_alt, tint, surface_mix * 0.55f);

	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	RLColor border     = theme::ensure_contrast(theme::mix(base.panel_border, warm_border, 0.40f), eff_panel, 1.5f);
	out.panel_border = border;
	out.header_border = border;
	out.topbar_border = border;
	out.separator = theme::mix(border, eff_panel, 0.22f);
	out.tooltip_border = border;
	out.loading_border = border;
	out.minimap_border = border;
	out.control_border = theme::ensure_contrast(
		theme::mix(base.control_border, warm_border, 0.40f),
		out.control_bg,
		1.4f
	);
	out.chip_bg = theme::mix(base.chip_bg, tint, surface_mix * 0.18f);
	out.findbar_chip = out.chip_bg;

	RLColor ink_warm = dark ? base.palette_peach : base.palette_brown;
	RLColor panel_ink = theme::ensure_contrast(
		theme::mix(out.panel_text, ink_warm, dark ? 0.12f : 0.10f),
		eff_panel,
		4.5f
	);
	RLColor panel_dim = theme::ensure_contrast(
		theme::mix(out.panel_dim, ink_warm, dark ? 0.10f : 0.08f),
		eff_panel,
		3.2f
	);
	RLColor disabled = theme::ensure_contrast(
		theme::mix(out.panel_disabled, ink_warm, dark ? 0.08f : 0.06f),
		eff_panel,
		2.2f
	);
	out.panel_text = panel_ink;
	out.panel_dim = panel_dim;
	out.panel_disabled = disabled;
	out.panel_header = theme::ensure_contrast(theme::mix(panel_ink, accent, 0.28f), eff_panel, 4.5f);
	out.panel_caret = panel_ink;
	out.list_text = panel_ink;
	out.list_text_disabled = disabled;
	out.list_hover = theme::mix(eff_panel, panel_ink, 0.08f);
	out.control_text = theme::ensure_contrast(panel_ink, out.control_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(disabled, out.control_bg, 2.5f);
	out.selection_text = theme::ensure_contrast(panel_ink, out.panel_selected, 4.5f);
	out.header_text = theme::ensure_contrast(theme::mix(panel_ink, accent, 0.25f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(
		theme::mix(out.topbar_text, ink_warm, dark ? 0.12f : 0.10f),
		eff_topbar,
		4.5f
	);
	out.topbar_disabled = theme::ensure_contrast(
		theme::mix(out.topbar_disabled, ink_warm, dark ? 0.08f : 0.06f),
		eff_topbar,
		3.0f
	);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, accent, 0.34f), eff_topbar, 4.5f);
	out.icon_tint = panel_ink;
	out.notice_text = panel_ink;
	out.minimap_viewport = panel_ink;
	out.loading_title = out.header_text;
	out.loading_status = panel_dim;
	out.loading_hint = panel_dim;
	out.import_external = theme::with_alpha(panel_dim, 200);
	out.import_label = panel_dim;
	out.import_external_dim = theme::with_alpha(panel_dim, 40);
	out.import_label_dim = theme::with_alpha(panel_dim, 80);
	out.import_external_hover = theme::ensure_contrast(theme::mix(panel_dim, panel_ink, 0.4f), eff_panel, 3.0f);
	out.tooltip_text = theme::ensure_contrast(
		theme::mix(out.tooltip_text, ink_warm, dark ? 0.10f : 0.08f),
		out.tooltip_bg,
		4.5f
	);
	out.tooltip_shortcut_text = theme::ensure_contrast(panel_ink, out.tooltip_shortcut_bg, 4.5f);
	out.shadow = theme::with_alpha(base.shadow, dark ? 225 : 145);
}

fn StyleGeometry paper_geometry()
{
	return {
		.panel_radius = 4.0f,
		.row_radius = 3.0f,
		.card_radius = 3.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = true,
		.field_border = true,
		.chip_border = false,
	};
}

fn void paper_card_theme(Theme* base, Theme* out)
{
	bool dark        = style_is_dark(base);
	RLColor body     = style_polar_surface(base, base.card_body, base.palette_orange, dark ? 0.18f : 0.12f);
	RLColor title    = style_polar_surface(base, base.card_title, base.palette_orange, dark ? 0.24f : 0.16f);
	RLColor eff_body = style_effective(body, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, theme::mix(base.palette_orange, base.palette_brown, 0.4f), dark ? 0.32f : 0.28f),
		eff_body,
		1.6f
	);
	RLColor accent = theme::ensure_contrast(
		theme::mix(theme::mix(base.palette_red, base.diag_error, 0.25f), base.card_focus, dark ? 0.18f : 0.16f),
		eff_body,
		3.0f
	);
	style_prepare_content_theme(base, out, body, title, border, base.card_text, accent, body, false);
	RLColor body_bg  = style_card_body_bg(base, body);
	RLColor title_bg = style_card_title_bg(base, body, title);
	out.card_dirty = style_contrast2(theme::mix(base.card_dirty, base.palette_red, 0.25f), title_bg, body_bg, 3.0f);
}

fn CardLook paper_card_look(Theme* base)
{
	bool dark         = style_is_dark(base);
	RLColor body      = style_polar_surface(base, base.card_body, base.palette_orange, dark ? 0.18f : 0.12f);
	RLColor title     = style_polar_surface(base, base.card_title, base.palette_orange, dark ? 0.24f : 0.16f);
	RLColor eff_body  = style_effective(body, base);
	RLColor eff_title = style_effective(title, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, theme::mix(base.palette_orange, base.palette_brown, 0.4f), dark ? 0.32f : 0.28f),
		eff_body,
		1.6f
	);
	RLColor accent = theme::ensure_contrast(
		theme::mix(theme::mix(base.palette_red, base.diag_error, 0.25f), base.card_focus, dark ? 0.18f : 0.16f),
		eff_body,
		3.0f
	);
	RLColor ink = theme::ensure_contrast(base.card_text, eff_body, 4.5f);
	RLColor rule = theme::ensure_contrast(
		theme::mix(base.palette_teal, base.card_border, dark ? 0.35f : 0.45f),
		eff_body,
		1.5f
	);
	return {
		.body = body,
		.title = title,
		.border = border,
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast(theme::mix(ink, body, 0.42f), eff_body, 3.2f),
		.ui_text = theme::ensure_contrast(accent, eff_title, 3.2f),
		.ui_hover = theme::mix(title, base.palette_orange, dark ? 0.24f : 0.18f),
		.ui_pressed = theme::mix(title, base.palette_orange, dark ? 0.36f : 0.28f),
		.accent = accent,
		.dirty = theme::ensure_contrast(theme::mix(base.card_dirty, base.palette_red, 0.25f), eff_title, 3.0f),
		.shadow = theme::with_alpha(theme::mix(base.shadow, base.overlay, 0.25f), dark ? 230 : 150),
		.role_secret = theme::ensure_contrast(theme::mix(base.palette_red, base.palette_rose, 0.25f), eff_body, 3.0f),
		.role_image = theme::ensure_contrast(theme::mix(base.palette_teal, base.palette_blue, 0.35f), eff_body, 3.0f),
		.role_document = theme::ensure_contrast(
			theme::mix(base.palette_yellow, base.palette_orange, 0.35f),
			eff_body,
			3.0f
		),
		.role_config = theme::ensure_contrast(
			theme::mix(base.palette_orange, base.palette_red, 0.25f),
			eff_body,
			3.0f
		),
		.role_default = theme::ensure_contrast(
			theme::mix(base.card_text, base.palette_brown, dark ? 0.25f : 0.30f),
			eff_body,
			3.0f
		),
		.ornament = accent,
		.ornament_soft = theme::with_alpha(rule, 175),
		.cover_bg = body,
		.cover_ink = ink,
		.radius = 3.0f,
		.shadow_offset = 5.5f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void paper_card_frame(CardFrame* f)
{
	Theme* base   = theme::base();
	bool dark     = style_is_dark(base);
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float bottom = f.rect.y + f.rect.height;
		float left   = f.rect.x + 8.0f * px;
		float right  = f.rect.x + f.rect.width - fold.size;
		if (right > left + 12.0f * px)
		{
			rl::draw_rectangle_rec(
				{
					.x = left,
					.y = bottom - 4.0f * px,
					.width = right - left,
					.height = 1.0f * px,
				},
				theme::with_alpha(look.ornament_soft, 130)
			);
			rl::draw_rectangle_rec(
				{
					.x = left + 4.0f * px,
					.y = bottom - 2.0f * px,
					.width = math::max(0.0f, right - left - 4.0f * px),
					.height = 1.0f * px,
				},
				theme::with_alpha(look.shadow, 80)
			);
		}
		float edge_x = f.rect.x + f.rect.width - 4.0f * px;
		float top    = f.title.y + f.title.height + 4.0f * px;
		float lower  = bottom - fold.size;
		if (lower > top + 8.0f * px)
		{
			rl::draw_rectangle_rec(
				{
					.x = edge_x,
					.y = top,
					.width = 1.0f * px,
					.height = lower - top,
				},
				theme::with_alpha(look.ornament_soft, 120)
			);
		}
	}
	float rule_h = title_rule_thickness(f, 2.0f);
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x,
			.y = f.title.y + f.title.height - rule_h,
			.width = f.rect.width,
			.height = rule_h,
		},
		theme::with_alpha(look.ornament, 215)
	);
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.0f), f.border);
	}
	float tape_w = 56.0f * f.px;
	float tape_h = 12.0f * f.px;
	Rect tape = {
		.x = f.rect.x + f.rect.width * 0.5f - tape_w * 0.5f,
		.y = f.rect.y - 5.0f * f.px,
		.width = tape_w,
		.height = tape_h,
	};
	RLColor tape_fill = theme::with_alpha(theme::mix(look.title, base.palette_yellow, dark ? 0.30f : 0.35f), 190);
	s_rounded_rect(tape, 1.0f * f.px, tape_fill);
	rl::draw_rectangle_rec(
		{
			.x = tape.x + 2.0f * f.px,
			.y = tape.y + tape.height - 1.5f * f.px,
			.width = tape.width - 4.0f * f.px,
			.height = 1.0f * f.px,
		},
		theme::with_alpha(theme::mix(look.border, base.palette_orange, 0.40f), 105)
	);
}

fn void paper_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look    = card_look();
	float px         = f.px > 0.0f ? f.px : 1.0f;
	float shadow_off = 1.5f * px;
	Rect under = {
		.x = fold.ear.x - shadow_off,
		.y = fold.ear.y - shadow_off,
		.width = fold.ear.width,
		.height = fold.ear.height,
	};
	card_fold_triangle(under, theme::with_alpha(look.shadow, f.has_body_image ? 55 : 95));
	RLColor flap = theme::mix(look.title, look.body, 0.45f);
	card_fold_triangle(fold.ear, card_fold_fill(f, flap, 248, 140));
	card_fold_crease_offset(
		fold.ear,
		2.2f * px,
		1.0f * px,
		theme::with_alpha(look.shadow, f.has_body_image ? 70 : 125)
	);
	card_fold_crease_offset(fold.ear, 1.0f * px, 1.0f * px, theme::with_alpha(look.ornament, 150));
	card_fold_crease(fold.ear, math::max(1.0f * px, 1.25f * px), theme::with_alpha(look.border, 220));
}

fn void paper_cover_rules(CardFrame* f, CardLook look, float top, float bottom, float rule_right)
{
	float px   = f.px;
	float left = f.rect.x + 14.0f * px;
	if (rule_right <= left + 10.0f * px) return;
	float gap = 14.0f * px;
	for (float y = top; y < bottom; y += gap)
	{
		rl::draw_line_ex({ left, y }, { rule_right, y }, 1.0f * px, look.ornament_soft);
	}
	float margin_x = f.rect.x + 26.0f * px;
	if (margin_x < rule_right - 6.0f * px)
	{
		rl::draw_line_ex(
			{ margin_x, top - 4.0f * px },
			{ margin_x, bottom },
			1.0f * px,
			theme::with_alpha(look.ornament, 160)
		);
	}
}

fn void paper_cover_secret(CardFrame* f, CardLook look)
{
	Theme* base  = theme::base();
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	float cx     = f.rect.x + f.rect.width * 0.5f;
	float cy     = body_y + body_h * 0.56f;
	float radius = math::min(15.0f * px, body_h * 0.22f);
	if (radius < 2.0f * px) return;
	float tuck   = math::min(14.0f * px, f.rect.width * 0.06f);
	float left   = f.rect.x + tuck;
	float right  = f.rect.x + f.rect.width - tuck;
	float flap_y = body_y + body_h * 0.24f;
	RLColor fold = theme::with_alpha(theme::mix(look.role_secret, look.body, 0.35f), 130);
	rl::draw_line_ex({ left, flap_y }, { cx, cy - radius * 0.45f }, 1.25f * px, fold);
	rl::draw_line_ex({ right, flap_y }, { cx, cy - radius * 0.45f }, 1.25f * px, fold);
	rl::draw_circle_v(
		{ cx + 1.2f * px, cy + 1.6f * px },
		radius,
		theme::with_alpha(theme::mix(base.shadow, look.role_secret, 0.25f), 90)
	);
	rl::draw_circle_v({ cx, cy }, radius, look.role_secret);
	RLColor inner = theme::with_alpha(
		theme::ensure_contrast(theme::mix(base.palette_yellow, base.card_body, 0.35f), look.role_secret, 3.0f),
		230
	);
	rl::draw_circle_lines_v({ cx, cy }, radius * 0.68f, inner);
	rl::draw_circle_v({ cx, cy }, radius * 0.18f, inner);
}

fn void paper_cover_image(CardFrame* f)
{
	Theme* base  = theme::base();
	bool dark    = style_is_dark(base);
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	float inset  = 10.0f * px;
	float top    = 6.0f * px;
	if (f.rect.width <= inset * 2.0f + 8.0f * px || body_h <= top * 2.0f + 8.0f * px) return;
	Rect frame = {
		.x = f.rect.x + inset,
		.y = body_y + top,
		.width = f.rect.width - inset * 2.0f,
		.height = body_h - top * 2.0f,
	};
	RLColor photo_bg   = style_polar_surface(base, base.card_body, base.palette_sky, dark ? 0.35f : 0.45f);
	RLColor frame_fill = style_polar_surface(base, base.card_body, base.palette_peach, dark ? 0.24f : 0.08f);
	s_rounded_rect(
		{ .x = frame.x + 1.0f * px, .y = frame.y + 1.5f * px, .width = frame.width, .height = frame.height },
		1.5f * px,
		theme::with_alpha(theme::mix(base.shadow, base.overlay, 0.20f), dark ? 110 : 70)
	);
	s_rounded_rect(frame, 1.5f * px, frame_fill);
	float pad = math::min(5.0f * px, math::min(frame.width, frame.height) * 0.12f);
	Rect photo = {
		.x = frame.x + pad,
		.y = frame.y + pad,
		.width = frame.width - pad * 2.0f,
		.height = frame.height - pad * 2.0f,
	};
	if (photo.width <= 4.0f * px || photo.height <= 4.0f * px) return;
	rl::draw_rectangle_rec(photo, photo_bg);
	float base_y = photo.y + photo.height;
	rl::draw_triangle(
		{ photo.x, base_y },
		{ photo.x + photo.width * 0.36f, base_y - photo.height * 0.42f },
		{ photo.x + photo.width * 0.68f, base_y },
		style_polar_surface(base, photo_bg, base.palette_teal, dark ? 0.45f : 0.35f)
	);
	rl::draw_triangle(
		{ photo.x + photo.width * 0.42f, base_y },
		{ photo.x + photo.width * 0.76f, base_y - photo.height * 0.25f },
		{ photo.x + photo.width, base_y },
		style_polar_surface(base, photo_bg, base.palette_blue, dark ? 0.55f : 0.50f)
	);
	rl::draw_circle_v(
		{ photo.x + photo.width * 0.76f, photo.y + photo.height * 0.30f },
		math::min(photo.width, photo.height) * 0.10f,
		theme::mix(base.palette_yellow, base.palette_peach, 0.35f)
	);
}

fn void paper_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	*glyph = { };
	*draw_glyph = false;
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 6.0f * px || f.rect.width <= 12.0f * px) return;
	if (f.open) return;

	float fold_reserve = fold.active ? fold.size : 0.0f;
	float top          = body_y + 12.0f * px;
	float bottom       = f.rect.y + f.rect.height - 10.0f * px - fold_reserve * 0.35f;
	if (f.role == 4)
	{
		paper_cover_secret(f, look);
		return;
	}
	if (f.role == 2)
	{
		if (card_cover_body_fill_allowed(f))
		{
			paper_cover_image(f);
		}
		return;
	}
	bool glyph_role = f.role == 0 || f.role == 1 || f.role == 3 || f.role == 5;
	if (glyph_role)
	{
		float glyph_size = math::min(28.0f * px, math::max(0.0f, body_h - 12.0f * px - fold_reserve * 0.5f));
		glyph_size = math::min(glyph_size, math::max(0.0f, f.rect.width * 0.22f));
		if (glyph_size >= 6.0f * px)
		{
			*glyph = {
				.x = f.rect.x + f.rect.width - glyph_size - 14.0f * px - fold_reserve * 0.45f,
				.y = body_y + (body_h - glyph_size) * 0.5f - 1.0f * px,
				.width = glyph_size,
				.height = glyph_size,
			};
			*draw_glyph = true;
		}
	}
	float rule_right = *draw_glyph ? glyph.x - 10.0f * px : f.rect.x + f.rect.width - 14.0f * px - fold_reserve * 0.45f;
	paper_cover_rules(f, look, top, bottom, rule_right);
	if (f.role == 3)
	{
		float config_fold = math::min(14.0f * px, body_h * 0.22f);
		if (config_fold >= 2.0f * px)
		{
			rl::draw_triangle(
				{ f.rect.x + f.rect.width - config_fold, body_y },
				{ f.rect.x + f.rect.width, body_y },
				{ f.rect.x + f.rect.width, body_y + config_fold },
				theme::with_alpha(look.role_config, 215)
			);
		}
	}
}

fn FolderLook paper_folder_look(Theme* base, skin::FolderStyle shape)
{
	bool dark         = style_is_dark(base);
	RLColor warm      = theme::mix(base.palette_orange, base.palette_peach, 0.35f);
	RLColor warm_soft = theme::mix(base.palette_yellow, base.palette_peach, 0.45f);
	RLColor warm_deep = theme::mix(base.palette_orange, base.palette_brown, 0.40f);
	RLColor body      = style_polar_surface(base, base.card_body, warm, dark ? 0.22f : 0.26f);
	RLColor panel     = style_polar_surface(base, base.card_title, warm_deep, dark ? 0.26f : 0.28f);
	RLColor front     = style_polar_surface(base, base.card_title, warm_soft, dark ? 0.30f : 0.30f);
	float radius      = 3.0f;
	if (shape == skin::FolderStyle.TRAY)
	{
		body = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.32f : 0.48f);
		panel = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.42f : 0.58f);
		front = style_polar_surface(base, base.surface_deep, warm, dark ? 0.26f : 0.36f);
		radius = 2.0f;
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		body = style_polar_surface(base, base.card_title, warm_deep, dark ? 0.28f : 0.34f);
		panel = style_polar_surface(base, base.card_body, warm_deep, dark ? 0.36f : 0.42f);
		front = style_polar_surface(base, base.card_title, warm_soft, dark ? 0.22f : 0.28f);
		radius = 2.0f;
	}
	RLColor inset           = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.22f : 0.20f);
	RLColor label           = style_polar_surface(base, base.card_body, base.palette_yellow, dark ? 0.18f : 0.16f);
	RLColor sheet           = style_polar_surface(base, base.card_body, warm_soft, dark ? 0.12f : 0.14f);
	RLColor highlight_color = style_polar_surface(base, base.card_body, base.palette_yellow, dark ? 0.35f : 0.35f);
	RLColor eff_body        = style_effective(body, base);
	RLColor eff_panel       = style_effective(panel, base);
	RLColor eff_label       = style_effective(label, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, warm_deep, dark ? 0.38f : 0.42f),
		eff_body,
		1.5f
	);
	RLColor text       = theme::ensure_contrast(base.card_text, eff_panel, 4.5f);
	RLColor label_text = theme::ensure_contrast(base.card_text, eff_label, 4.5f);
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.palette_red, base.palette_rose, dark ? 0.20f : 0.25f),
		eff_body,
		3.0f
	);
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
		.accent = accent,
		.shadow = theme::with_alpha(theme::mix(base.shadow, base.overlay, 0.20f), dark ? 225 : 145),
		.sheet = sheet,
		.highlight = theme::with_alpha(highlight_color, dark ? 90 : 85),
		.led = accent,
		.radius = radius,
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

fn void paper_sheets_stack(FolderMotif* m)
{
	FolderLook* look = &m.look;
	float px         = m.px;
	float sheet_w    = 36.0f * px;
	float sheet_h    = 29.0f * px;
	int count        = m.collapsed ? 2 : 3;
	float bottom;
	if (m.collapsed)
	{
		bottom = m.bounds.y + m.bounds.height - 10.0f * px;
	}
	else if (look.rails)
	{
		bottom = m.bounds.y + m.bounds.height - 22.0f;
	}
	else if (look.lid)
	{
		bottom = m.bounds.y + m.bounds.height - 24.0f;
	}
	else
	{
		bottom = m.bounds.y + m.bounds.height - 26.0f;
	}
	float right = m.bounds.x + m.bounds.width - 24.0f * px;
	if (right - sheet_w - (float)(count - 1) * 8.0f * px < m.bounds.x + 8.0f * px) return;
	float step = 8.0f * px;
	float rise = 4.0f * px;
	for (int j = count - 1; j >= 0; j--)
	{
		float x      = right - sheet_w - (float)j * step;
		float y      = bottom - sheet_h - (float)j * rise;
		Rect page    = { .x = x, .y = y, .width = sheet_w, .height = sheet_h };
		RLColor fill = theme::mix(look.sheet, look.body, 0.06f + 0.06f * (float)j);
		fill.a = 255;
		s_rounded_rect(
			{ .x = x + 1.0f * px, .y = y + 1.5f * px, .width = sheet_w, .height = sheet_h },
			1.0f * px,
			theme::with_alpha(look.shadow, 42)
		);
		s_rounded_rect(page, 1.0f * px, fill);
		if (j == 0)
		{
			rl::draw_line_ex(
				{ x + 6.0f * px, y + 6.0f * px },
				{ x + sheet_w - 6.0f * px, y + 6.0f * px },
				1.0f * px,
				theme::with_alpha(look.border, 65)
			);
		}
	}
}

fn void paper_folder_front_motif(FolderMotif* m)
{
	FolderLook* look = &m.look;
	float px         = m.px;
	if (look.rails)
	{
		float top = m.bounds.y + m.bounds.height - 28.0f;
		rl::draw_line_ex(
			{ m.bounds.x + 10.0f, top + 3.0f },
			{ m.bounds.x + m.bounds.width - 10.0f, top + 3.0f },
			1.0f * px,
			theme::with_alpha(look.highlight, 110)
		);
		rl::draw_line_ex(
			{ m.bounds.x + 14.0f, top + 18.0f },
			{ m.bounds.x + m.bounds.width - 14.0f, top + 18.0f },
			1.0f * px,
			theme::with_alpha(look.border, 70)
		);
		return;
	}
	if (look.lid)
	{
		float top = m.bounds.y + m.bounds.height - 30.0f;
		rl::draw_line_ex(
			{ m.bounds.x + 10.0f, top + 2.0f },
			{ m.bounds.x + m.bounds.width - 10.0f, top + 2.0f },
			1.0f * px,
			theme::with_alpha(look.highlight, 110)
		);
		return;
	}
	float left  = m.bounds.x + 16.0f * px;
	float right = m.bounds.x + m.bounds.width - 16.0f * px;
	if (right <= left) return;
	float y = m.bounds.y + m.bounds.height - 19.0f;
	rl::draw_line_ex({ left, y }, { right, y }, 1.0f * px, theme::with_alpha(look.border, 90));
}

fn void paper_folder_motif(FolderMotif* m)
{
	FolderLook* look = &m.look;
	if (m.front)
	{
		paper_folder_front_motif(m);
		return;
	}
	float px = m.px;
	if (look.rails)
	{
		Rect area = m.well;
		if (area.width <= 0.0f || area.height <= 0.0f) area = m.body;
		if (area.width > 20.0f * px && area.height > 14.0f * px)
		{
			RLColor grain = theme::with_alpha(look.highlight, 55);
			float inset   = 10.0f * px;
			float y1      = area.y + area.height * 0.34f;
			float y2      = area.y + area.height * 0.66f;
			rl::draw_line_ex({ area.x + inset, y1 }, { area.x + area.width - inset, y1 }, 1.0f * px, grain);
			rl::draw_line_ex(
				{ area.x + inset * 1.6f, y2 },
				{ area.x + area.width - inset * 1.6f, y2 },
				1.0f * px,
				grain
			);
		}
	}
	else if (look.lid && !m.collapsed && m.well.width > 20.0f * px && m.well.height > 12.0f * px)
	{
		float y = m.well.y + m.well.height * 0.20f;
		rl::draw_line_ex(
			{ m.well.x + 8.0f * px, y },
			{ m.well.x + m.well.width - 8.0f * px, y },
			1.0f * px,
			theme::with_alpha(look.border, 45)
		);
	}
	paper_sheets_stack(m);
}

fn void paper_panel_ornament(Rect r, float radius, bool modal)
{
	Theme* t    = theme::current();
	float left  = r.x + radius + 10.0f;
	float right = r.x + r.width - radius - 10.0f;
	if (right <= left || r.height <= 8.0f) return;
	RLColor rule = theme::with_alpha(theme::mix(t.panel_border, t.card_focus, 0.35f), modal ? 100 : 80);
	rl::draw_rectangle_rec({ .x = left, .y = r.y + 5.0f, .width = right - left, .height = 1.0f }, rule);
}