module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn RLColor terminal_green(Theme* base)
{
	return theme::mix(base.palette_green, base.success, 0.5f);
}

fn RLColor terminal_accent(Theme* base, RLColor surface)
{
	RLColor green = terminal_green(base);
	RLColor seed  = theme::mix(green, base.card_focus, 0.20f);
	return theme::ensure_contrast(seed, surface, 3.0f);
}

fn RLColor terminal_card_cover_fill(Theme* base)
{
	RLColor green = terminal_green(base);
	return style_polar_surface(base, base.surface_deep, green, style_is_dark(base) ? 0.16f : 0.12f);
}

fn void terminal_profile_theme(Theme* base, Theme* out)
{
	bool dark          = style_is_dark(base);
	RLColor green      = terminal_green(base);
	RLColor eff_anchor = style_effective(base.panel_bg, base);
	RLColor accent     = terminal_accent(base, eff_anchor);
	float surface_mix  = dark ? 0.14f : 0.08f;
	float header_mix   = dark ? 0.11f : 0.07f;
	float border_mix   = 0.40f;
	style_prepare_chrome(base, out, accent, green, surface_mix, header_mix, border_mix, 255, 255);

	out.panel_bg = theme::with_alpha(style_polar_surface(base, base.panel_bg, green, surface_mix), 255);
	out.panel_bg_alt = theme::with_alpha(style_polar_surface(base, base.panel_bg_alt, green, surface_mix * 0.55f), 255);
	out.header_bg = theme::with_alpha(style_polar_surface(base, base.header_bg, green, header_mix), 255);
	out.topbar_bg = theme::with_alpha(style_polar_surface(base, base.topbar_bg, green, header_mix), 255);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_alt    = style_effective(out.panel_bg_alt, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);

	RLColor ink_seed = theme::mix(base.panel_text, green, 0.10f);
	RLColor ink      = theme::ensure_contrast(ink_seed, eff_alt, 4.5f);
	ink = theme::ensure_contrast(ink, eff_panel, 4.5f);
	RLColor dim_seed = theme::mix(base.panel_dim, green, 0.18f);
	RLColor dim      = theme::ensure_contrast(dim_seed, eff_alt, 3.2f);
	dim = theme::ensure_contrast(dim, eff_panel, 3.2f);
	RLColor line = theme::ensure_contrast(theme::mix(out.panel_border, accent, 0.42f), eff_panel, 1.8f);
	out.panel_field = theme::blend(style_polar_surface(base, base.panel_field, green, surface_mix * 0.35f), eff_panel);
	out.control_bg = out.panel_field;
	RLColor eff_control = style_effective(out.control_bg, base);
	out.control_hover = theme::mix(out.control_bg, accent, dark ? 0.14f : 0.10f);
	out.control_pressed = theme::mix(out.control_bg, accent, dark ? 0.30f : 0.22f);
	out.control_selected = theme::mix(out.control_bg, accent, dark ? 0.28f : 0.20f);
	out.control_toggled = theme::mix(out.control_bg, accent, dark ? 0.20f : 0.14f);
	out.control_disabled = theme::mix(out.panel_bg_alt, eff_panel, 0.50f);
	RLColor field_line = theme::ensure_contrast(theme::mix(line, accent, 0.20f), eff_control, 1.8f);
	out.panel_selected = out.control_selected;
	out.list_selected = out.panel_selected;
	out.list_hover = theme::mix(eff_panel, ink, 0.08f);
	out.chip_bg = theme::mix(out.panel_bg_alt, accent, dark ? 0.12f : 0.08f);
	out.findbar_chip = out.chip_bg;
	out.panel_text = ink;
	out.panel_dim = dim;
	out.panel_disabled = theme::ensure_contrast(dim, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(ink, accent, 0.28f), eff_panel, 4.5f);
	out.panel_caret = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.panel_match = theme::ensure_contrast(theme::mix(base.panel_match, base.palette_yellow, 0.35f), eff_panel, 3.0f);
	out.icon_tint = ink;
	out.control_text = theme::ensure_contrast(ink, out.control_hover, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, out.control_pressed, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, out.chip_bg, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, eff_control, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, eff_control, 2.5f);
	out.selection_text = theme::ensure_contrast(ink, out.panel_selected, 4.5f);
	out.list_text = ink;
	out.list_text_disabled = out.panel_disabled;
	out.header_text = theme::ensure_contrast(theme::mix(ink, accent, 0.22f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(theme::mix(base.topbar_text, ink, 0.55f), eff_topbar, 4.5f);
	out.topbar_button = theme::mix(eff_topbar, accent, dark ? 0.10f : 0.06f);
	out.topbar_hover = theme::mix(out.topbar_button, accent, dark ? 0.26f : 0.18f);
	out.topbar_text = theme::ensure_contrast(out.topbar_text, out.topbar_hover, 4.5f);
	out.topbar_text = theme::ensure_contrast(out.topbar_text, eff_topbar, 4.5f);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, accent, 0.35f), eff_topbar, 4.5f);
	out.topbar_disabled = theme::ensure_contrast(theme::mix(base.topbar_disabled, dim, 0.50f), eff_topbar, 3.0f);
	out.topbar_error = theme::ensure_contrast(base.topbar_error, eff_topbar, 3.5f);
	out.topbar_warning = theme::ensure_contrast(base.topbar_warning, eff_topbar, 3.5f);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_border = line;
	out.header_border = line;
	out.topbar_border = line;
	out.tooltip_border = line;
	out.control_border = field_line;
	out.separator = theme::mix(line, accent, 0.25f);
	out.notice_bg = theme::with_alpha(eff_panel, 235);
	out.notice_text = ink;
	out.loading_panel = out.panel_bg;
	out.loading_border = out.panel_border;
	out.loading_title = out.header_text;
	out.loading_status = dim;
	out.loading_hint = dim;
	out.minimap_bg = theme::with_alpha(eff_panel, 230);
	out.minimap_border = out.panel_border;
	out.minimap_cluster = theme::with_alpha(out.focus_ring, 160);
	out.minimap_card = theme::mix(ink, out.focus_ring, 0.4f);
	out.minimap_viewport = ink;
	out.hover_code = theme::ensure_contrast(base.hover_code, eff_alt, 3.5f);
	out.hover_code_bg = theme::mix(out.panel_bg_alt, green, 0.15f);
	out.hover_heading = theme::ensure_contrast(base.hover_heading, eff_alt, 3.5f);
	out.tooltip_text = theme::ensure_contrast(out.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = out.selection_text;
}

fn StyleGeometry terminal_geometry()
{
	return {
		.panel_radius = 0.0f,
		.row_radius = 0.0f,
		.card_radius = 0.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = true,
		.field_border = true,
		.chip_border = true,
	};
}

fn void terminal_card_theme(Theme* base, Theme* out)
{
	bool dark        = style_is_dark(base);
	RLColor green    = terminal_green(base);
	float body_mix   = dark ? 0.12f : 0.08f;
	float title_mix  = dark ? 0.10f : 0.06f;
	RLColor body     = style_polar_surface(base, base.card_body, green, body_mix);
	RLColor title    = style_polar_surface(base, base.card_title, green, title_mix);
	RLColor eff_body = style_effective(body, base);
	RLColor accent   = terminal_accent(base, eff_body);
	RLColor border   = theme::ensure_contrast(theme::mix(base.card_border, accent, 0.45f), eff_body, 1.8f);
	style_prepare_content_theme(
		base,
		out,
		body,
		title,
		border,
		base.card_text,
		accent,
		terminal_card_cover_fill(base),
		true
	);
	RLColor body_bg  = style_card_body_bg(base, body);
	RLColor title_bg = style_card_title_bg(base, body, title);
	out.card_dirty = style_contrast2(theme::mix(base.card_dirty, base.palette_yellow, 0.25f), title_bg, body_bg, 4.5f);
}

fn CardLook terminal_card_look(Theme* base)
{
	bool dark          = style_is_dark(base);
	RLColor green      = terminal_green(base);
	RLColor body       = style_polar_surface(base, base.card_body, green, dark ? 0.12f : 0.08f);
	RLColor title      = style_polar_surface(base, base.card_title, green, dark ? 0.10f : 0.06f);
	RLColor body_eff   = style_effective(body, base);
	RLColor title_eff  = style_effective(title, base);
	RLColor accent     = terminal_accent(base, body_eff);
	RLColor border     = theme::ensure_contrast(theme::mix(base.card_border, accent, 0.50f), body_eff, 1.8f);
	RLColor ink        = theme::ensure_contrast(base.card_text, body_eff, 4.5f);
	RLColor ui_hover   = theme::mix(title, accent, 0.16f);
	RLColor ui_pressed = theme::mix(title, accent, 0.28f);
	RLColor ui_text    = theme::ensure_contrast(theme::mix(ink, accent, 0.25f), title_eff, 4.5f);
	ui_text = theme::ensure_contrast(ui_text, ui_hover, 4.5f);
	ui_text = theme::ensure_contrast(ui_text, ui_pressed, 4.5f);
	ui_text = theme::ensure_contrast(ui_text, title_eff, 4.5f);
	RLColor cover     = terminal_card_cover_fill(base);
	RLColor cover_eff = style_effective(cover, base);
	return {
		.body = body,
		.title = title,
		.border = theme::with_alpha(border, 225),
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast(theme::mix(base.panel_dim, green, 0.15f), body_eff, 3.2f),
		.ui_text = ui_text,
		.ui_hover = ui_hover,
		.ui_pressed = ui_pressed,
		.accent = accent,
		.dirty = theme::ensure_contrast(theme::mix(base.card_dirty, base.palette_yellow, 0.30f), title_eff, 4.5f),
		.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 120 : 195)),
		.role_secret = theme::ensure_contrast(
			theme::mix(base.palette_rose, base.palette_orange, 0.35f),
			body_eff,
			3.0f
		),
		.role_image = theme::ensure_contrast(theme::mix(base.palette_cyan, base.palette_sky, 0.35f), body_eff, 3.0f),
		.role_document = theme::ensure_contrast(
			theme::mix(base.palette_teal, base.palette_green, 0.40f),
			body_eff,
			3.0f
		),
		.role_config = theme::ensure_contrast(
			theme::mix(base.palette_yellow, base.palette_orange, 0.35f),
			body_eff,
			3.0f
		),
		.role_default = theme::ensure_contrast(theme::mix(base.palette_green, base.success, 0.50f), body_eff, 3.0f),
		.ornament = theme::with_alpha(accent, 200),
		.ornament_soft = theme::with_alpha(accent, 110),
		.cover_bg = cover,
		.cover_ink = theme::ensure_contrast(base.card_text, cover_eff, 4.5f),
		.radius = 0.0f,
		.shadow_offset = 5.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void terminal_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	float body_y = f.title.y + f.title.height;
	float body_h = f.rect.y + f.rect.height - body_y;
	if (body_h > 0.0f && f.rect.width > 0.0f)
	{
		float rule_h = title_rule_thickness(f, 1.0f);
		rl::draw_rectangle_rec(
			{
				.x = f.rect.x,
				.y = body_y - rule_h,
				.width = f.rect.width,
				.height = rule_h,
			},
			theme::with_alpha(look.border, 170)
		);
	}
	float inset = 3.0f * f.px;
	Rect bezel = {
		.x = f.rect.x + inset,
		.y = body_y + inset,
		.width = f.rect.width - inset * 2.0f,
		.height = body_h - inset * 2.0f,
	};
	if (bezel.width > 2.0f * f.px && bezel.height > 2.0f * f.px)
	{
		s_rounded_rect_lines(bezel, 0.0f, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 110));
	}
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float bottom = f.rect.y + f.rect.height - 2.0f * px;
		float left   = f.rect.x + 6.0f * px;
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
				theme::with_alpha(look.ornament_soft, 110)
			);
		}
		float top    = body_y + 6.0f * px;
		float lower  = bottom - fold.size;
		float edge_x = f.rect.x + f.rect.width - 2.0f * px;
		if (lower > top + 8.0f * px)
		{
			rl::draw_rectangle_rec(
				{
					.x = edge_x,
					.y = top,
					.width = 1.0f * px,
					.height = lower - top,
				},
				theme::with_alpha(look.ornament_soft, 95)
			);
		}
	}
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.0f), f.border);
	}
}

fn void terminal_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	RLColor panel = theme::mix(look.cover_bg, look.title, 0.35f);
	card_fold_triangle(fold.ear, card_fold_fill(f, panel, 250, 150));
	float bezel_inset = math::max(1.5f * px, fold.size * 0.16f);
	card_fold_crease_offset(
		fold.ear,
		bezel_inset,
		math::max(1.0f * px, 1.2f * px),
		theme::with_alpha(look.border, 200)
	);
	RLColor scan = theme::with_alpha(look.accent, 34);
	for (int i = 0; i < 3; i++)
	{
		float v  = fold.size * (0.55f + 0.14f * (float)i);
		float y  = fold.ear.y + v;
		float x0 = fold.ear.x + fold.size - v;
		float x1 = fold.ear.x + fold.size;
		if (x1 > x0 + 2.0f * px && y > fold.ear.y && y < fold.ear.y + fold.ear.height)
		{
			rl::draw_rectangle_rec(
				{
					.x = x0 + 1.0f * px,
					.y = y,
					.width = x1 - x0 - 2.0f * px,
					.height = 1.0f * px,
				},
				scan
			);
		}
	}
	card_fold_crease(fold.ear, math::max(1.0f * px, 1.3f * px), look.ornament);
}

fn void terminal_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { };
	*draw_glyph = false;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 0.0f) return;
	float inset_x = (float)(6.0f * f.px);
	float inset_y = (float)(5.0f * f.px);
	Rect screen = {
		.x = f.rect.x + inset_x,
		.y = body_y + inset_y,
		.width = math::max(0.0f, f.rect.width - inset_x * 2.0f),
		.height = math::max(0.0f, body_h - inset_y * 2.0f),
	};
	if (screen.width <= 2.0f || screen.height <= 2.0f) return;
	bool fill_allowed = card_cover_body_fill_allowed(f);
	if (f.open)
	{
		if (fill_allowed) s_rounded_rect(screen, 0.0f, look.cover_bg);
		return;
	}
	if (fill_allowed) s_rounded_rect(screen, 0.0f, look.cover_bg);
	s_rounded_rect_lines(screen, 0.0f, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 150));
	int scan = 0;
	for (float sy = screen.y + 5.0f * f.px; sy < screen.y + screen.height - 1.0f * f.px && scan < 24; sy += 6.0f * f.px)
	{
		rl::draw_rectangle_rec(
			{
				.x = screen.x + 2.0f * f.px,
				.y = sy,
				.width = math::max(0.0f, screen.width - 4.0f * f.px),
				.height = 1.0f * f.px,
			},
			theme::with_alpha(look.accent, 12)
		);
		scan++;
	}
	float glyph_size = math::min((float)(30.0f * f.px), screen.height - (float)(12.0f * f.px));
	if (glyph_size <= 0.0f) return;
	*glyph = {
		.x = screen.x + (float)(10.0f * f.px),
		.y = screen.y + (screen.height - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook terminal_folder_look(Theme* base, skin::FolderStyle shape)
{
	bool dark       = style_is_dark(base);
	RLColor green   = terminal_green(base);
	float body_mix  = dark ? 0.14f : 0.09f;
	float panel_mix = dark ? 0.12f : 0.08f;
	float inset_mix = dark ? 0.12f : 0.08f;
	float front_mix = dark ? 0.10f : 0.07f;
	float label_mix = dark ? 0.18f : 0.12f;
	RLColor body    = style_polar_surface(base, base.card_body, green, body_mix);
	RLColor panel   = style_polar_surface(base, base.card_title, green, panel_mix);
	RLColor inset   = style_polar_surface(base, base.surface_deep, green, inset_mix);
	RLColor front   = style_polar_surface(base, base.card_title, green, front_mix);
	RLColor label   = style_polar_surface(base, base.card_title, green, label_mix);
	if (shape == skin::FolderStyle.TRAY)
	{
		body = style_polar_surface(base, body, base.surface_deep, 0.16f);
		panel = style_polar_surface(base, panel, base.surface_deep, 0.14f);
		inset = style_polar_surface(base, inset, base.surface_deep, 0.12f);
		front = style_polar_surface(base, front, base.surface_deep, 0.14f);
		label = style_polar_surface(base, label, base.surface_deep, 0.12f);
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		body = style_polar_surface(base, body, base.card_title, 0.24f);
		panel = style_polar_surface(base, panel, base.card_title, 0.22f);
		inset = style_polar_surface(base, inset, base.surface_deep, 0.18f);
		front = style_polar_surface(base, front, base.card_title, 0.20f);
		label = style_polar_surface(base, label, base.card_title, 0.16f);
	}
	RLColor eff_body   = style_effective(body, base);
	RLColor eff_panel  = style_effective(panel, base);
	RLColor eff_label  = style_effective(label, base);
	RLColor border     = theme::ensure_contrast(theme::mix(base.cluster_border, green, 0.55f), eff_body, 1.8f);
	RLColor text       = theme::ensure_contrast(theme::mix(base.cluster_text, green, 0.20f), eff_panel, 4.5f);
	RLColor label_text = theme::ensure_contrast(theme::mix(base.cluster_text, green, 0.25f), eff_label, 4.5f);
	RLColor accent     = terminal_accent(base, eff_body);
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
		.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 120 : 195)),
		.sheet = inset,
		.highlight = theme::with_alpha(accent, 60),
		.led = theme::ensure_contrast(accent, eff_body, 3.0f),
		.radius = 0.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.blueprint = false,
		.terminal = true,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void terminal_folder_motif(FolderMotif* m)
{
	if (m.front || m.with_images) return;
	FolderLook* look = &m.look;
	float px         = m.px;
	Rect area        = m.well;
	if (area.width <= 4.0f || area.height <= 4.0f)
	{
		area = m.body;
	}
	if (area.width <= 4.0f || area.height <= 4.0f) return;
	if (!m.collapsed && area.width > (float)(32.0f * px) && area.height > (float)(20.0f * px))
	{
		float step    = (float)(14.0f * px);
		float inset_x = (float)(6.0f * px);
		float y_end   = area.y + area.height - (float)(8.0f * px);
		int lines     = 0;
		for (float y = area.y + (float)(10.0f * px); y < y_end && lines < 5; y += step)
		{
			rl::draw_rectangle_rec(
				{
					.x = area.x + inset_x,
					.y = y,
					.width = math::max(0.0f, area.width - inset_x * 2.0f),
					.height = 1.0f * px,
				},
				theme::with_alpha(look.accent, 14)
			);
			lines++;
		}
	}
	float led = (float)(3.0f * px);
	if (led < 1.0f) led = 1.0f;
	float led_x = m.bounds.x + (float)(8.0f * px);
	float led_y = m.bounds.y + m.bounds.height - (float)(8.0f * px) - led;
	if (led_x + led <= m.bounds.x + m.bounds.width && led_y >= m.bounds.y)
	{
		rl::draw_rectangle_rec({ .x = led_x, .y = led_y, .width = led, .height = led }, look.led);
	}
}

fn void terminal_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t     = theme::current();
	RLColor mark = theme::with_alpha(t.card_focus, 220);
	float len    = 10.0f;
	float thick  = 2.0f;
	float off    = 7.0f;
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = len, .height = thick }, mark);
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = thick, .height = len }, mark);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - len, .y = r.y + r.height - off - thick, .width = len, .height = thick },
		mark
	);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - thick, .y = r.y + r.height - off - len, .width = thick, .height = len },
		mark
	);
}