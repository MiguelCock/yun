module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;
import yun::skin;
import yun::theme;

fn RLColor classic_card_body(Theme* base)
{
	return style_polar_surface(base, base.card_body, base.surface_deep, 0.08f);
}

fn RLColor classic_card_title(Theme* base)
{
	return style_polar_surface(base, base.card_title, base.card_body, 0.16f);
}

fn void classic_profile_theme(Theme* base, Theme* out)
{
	bool dark              = style_is_dark(base);
	RLColor eff_panel_base = style_effective(base.panel_bg, base);
	RLColor accent         = theme::ensure_contrast(base.card_focus, eff_panel_base, 3.0f);
	RLColor tint           = base.surface_deep;
	float surface_mix      = dark ? 0.16f : 0.10f;
	float header_mix       = dark ? 0.12f : 0.08f;
	float border_mix       = 0.10f;
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, border_mix, 255, 255);

	RLColor panel     = style_polar_surface(base, base.panel_bg, tint, surface_mix);
	RLColor panel_alt = style_polar_surface(base, base.panel_bg_alt, tint, surface_mix * 0.55f);
	RLColor header    = style_polar_surface(base, base.header_bg, tint, header_mix);
	RLColor topbar    = style_polar_surface(base, base.topbar_bg, tint, header_mix);
	out.panel_bg = theme::with_alpha(panel, 255);
	out.panel_bg_alt = panel_alt;
	out.header_bg = theme::with_alpha(header, 255);
	out.topbar_bg = theme::with_alpha(topbar, 255);

	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_alt    = style_effective(out.panel_bg_alt, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);

	out.panel_border = theme::ensure_contrast(out.panel_border, eff_panel, 1.5f);
	out.header_border = theme::ensure_contrast(out.header_border, eff_header, 1.4f);
	out.topbar_border = theme::ensure_contrast(out.topbar_border, eff_topbar, 1.4f);
	out.separator = theme::ensure_contrast(out.separator, eff_panel, 1.35f);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_text = theme::ensure_contrast(base.panel_text, eff_panel, 4.5f);
	out.panel_dim = theme::ensure_contrast(base.panel_dim, eff_panel, 3.2f);
	out.panel_disabled = theme::ensure_contrast(base.panel_disabled, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(out.panel_text, accent, 0.30f), eff_panel, 4.5f);
	out.panel_caret = out.panel_text;
	out.panel_match = theme::ensure_contrast(base.panel_match, eff_panel, 3.0f);

	RLColor field = style_polar_surface(base, base.panel_field, tint, surface_mix * 0.35f);
	out.panel_field = theme::blend(field, eff_panel);
	out.control_bg = out.panel_field;
	out.control_hover = theme::mix(out.control_bg, accent, 0.12f);
	out.control_pressed = theme::mix(out.control_bg, accent, 0.30f);
	out.control_selected = theme::mix(out.control_bg, accent, 0.24f);
	out.control_toggled = theme::mix(out.control_bg, accent, 0.18f);
	out.control_disabled = theme::blend(out.panel_bg_alt, eff_panel);
	out.control_text = theme::ensure_contrast(out.panel_text, out.control_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, out.control_bg, 2.5f);
	out.control_border = theme::ensure_contrast(out.control_border, out.control_bg, 1.6f);
	out.chip_bg = style_polar_surface(base, out.panel_bg_alt, tint, 0.12f);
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
	RLColor tooltip_fill = style_polar_surface(base, base.tooltip_bg, tint, surface_mix * 0.5f);
	out.tooltip_bg = theme::blend(tooltip_fill, eff_panel);
	out.tooltip_border = out.panel_border;
	out.tooltip_text = theme::ensure_contrast(base.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = theme::ensure_contrast(out.panel_text, out.tooltip_shortcut_bg, 4.5f);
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
	out.hover_code_bg = style_polar_surface(base, out.panel_bg_alt, tint, 0.15f);
	out.hover_heading = theme::ensure_contrast(base.hover_heading, eff_alt, 3.5f);
	out.icon_tint = out.panel_text;
	out.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 105 : 185));
}

fn StyleGeometry classic_geometry()
{
	return {
		.panel_radius = 3.0f,
		.row_radius = 2.0f,
		.card_radius = 2.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = false,
		.field_border = true,
		.chip_border = false,
	};
}

fn void classic_card_theme(Theme* base, Theme* out)
{
	RLColor body   = classic_card_body(base);
	RLColor title  = classic_card_title(base);
	RLColor border = theme::ensure_contrast(base.card_border, body, 1.6f);
	RLColor accent = theme::ensure_contrast(base.card_focus, body, 3.0f);
	style_prepare_content_theme(base, out, body, title, border, base.card_text, accent, body, false);
}

fn CardLook classic_card_look(Theme* base)
{
	RLColor body     = classic_card_body(base);
	RLColor title    = classic_card_title(base);
	RLColor title_bg = style_effective(title, base);
	RLColor border   = theme::ensure_contrast(base.card_border, body, 1.6f);
	RLColor accent   = theme::ensure_contrast(base.card_focus, body, 3.0f);
	RLColor ink      = theme::ensure_contrast(base.card_text, body, 4.5f);
	RLColor ui_text  = theme::ensure_contrast(theme::mix(base.card_text, accent, 0.35f), title_bg, 3.0f);
	RLColor dirty    = theme::ensure_contrast(theme::mix(base.card_dirty, base.palette_yellow, 0.35f), title_bg, 3.0f);
	RLColor shadow   = theme::with_alpha(base.shadow, (char)(base.light ? 105 : 185));
	return {
		.body = body,
		.title = title,
		.border = border,
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast(theme::mix(base.card_text, body, 0.42f), body, 3.2f),
		.ui_text = ui_text,
		.ui_hover = theme::mix(title, accent, 0.16f),
		.ui_pressed = theme::mix(title, accent, 0.30f),
		.accent = accent,
		.dirty = dirty,
		.shadow = shadow,
		.role_secret = theme::ensure_contrast(base.palette_red, body, 3.0f),
		.role_image = theme::ensure_contrast(base.palette_blue, body, 3.0f),
		.role_document = theme::ensure_contrast(base.palette_purple, body, 3.0f),
		.role_config = theme::ensure_contrast(base.palette_orange, body, 3.0f),
		.role_default = theme::ensure_contrast(base.palette_green, body, 3.0f),
		.ornament = ui_text,
		.ornament_soft = theme::with_alpha(border, 120),
		.cover_bg = body,
		.cover_ink = ink,
		.radius = 2.0f,
		.shadow_offset = 4.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void classic_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	float body_h = f.rect.height - f.title.height;
	if (body_h > 12.0f * f.px && f.rect.width * f.zoom >= 160.0f)
	{
		RLColor grid = theme::with_alpha(look.ornament_soft, 34);
		float top    = f.title.y + f.title.height;
		for (int i = 1; i < 4; i++)
		{
			float x = f.rect.x + f.rect.width * (float)i * 0.25f;
			render::render_workspace_rect({ .x = x, .y = top, .width = 1.0f * f.px, .height = body_h }, grid);
		}
	}
	float rule_w = math::max(0.0f, f.rect.width - 20.0f * f.px);
	if (rule_w > 0.0f)
	{
		float rule_h = title_rule_thickness(f, 1.0f);
		render::render_workspace_rect(
			{
				.x = f.rect.x + 10.0f * f.px,
				.y = f.title.y + f.title.height - rule_h,
				.width = rule_w,
				.height = rule_h,
			},
			look.ornament
		);
	}
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float bottom = f.rect.y + f.rect.height;
		float left   = f.rect.x + 10.0f * px;
		float right  = f.rect.x + f.rect.width - fold.size;
		if (right > left + 8.0f * px)
		{
			render::render_workspace_rect(
				{
					.x = left,
					.y = bottom - 3.0f * px,
					.width = right - left,
					.height = 1.0f * px,
				},
				theme::with_alpha(look.ornament_soft, 110)
			);
		}
	}
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.0f), f.border);
	}
}

fn void classic_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	RLColor flap  = theme::mix(look.title, look.body, 0.35f);
	card_fold_triangle(fold.ear, card_fold_fill(f, flap, 245, 135));
	float thick = math::max(1.0f * px, 1.2f * px);
	card_fold_crease_offset(
		fold.ear,
		1.1f * px,
		math::max(1.0f * px, thick * 0.6f),
		theme::with_alpha(look.ornament, 145)
	);
	card_fold_crease(fold.ear, thick, look.border);
}

fn void classic_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { };
	*draw_glyph = false;
	if (f.open) return;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h < 18.0f * f.px) return;
	float inset  = 12.0f * f.px;
	float rule_w = math::max(0.0f, f.rect.width - inset * 2.0f);
	if (rule_w <= 0.0f) return;
	float rule_y = body_y + math::min(14.0f * f.px, body_h * 0.24f);
	render::render_workspace_rect(
		{ .x = f.rect.x + inset, .y = rule_y, .width = rule_w, .height = 1.0f * f.px },
		look.ornament_soft
	);
	float lower_y       = rule_y + math::min(8.0f * f.px, body_h * 0.10f);
	float bottom_margin = 8.0f * f.px;
	float lower_h       = body_y + body_h - lower_y - bottom_margin;
	if (lower_h < 8.0f * f.px) return;
	float glyph_size = math::min(28.0f * f.px, lower_h);
	float gx         = f.rect.x + f.rect.width - glyph_size - 14.0f * f.px;
	float gy         = lower_y + (lower_h - glyph_size) * 0.5f;
	if (glyph_size > 0.0f && gx > f.rect.x + inset)
	{
		*glyph = { .x = gx, .y = gy, .width = glyph_size, .height = glyph_size };
		*draw_glyph = true;
	}
	float left_x = f.rect.x + 14.0f * f.px;
	float max_w  = gx - 12.0f * f.px - left_x;
	if (max_w <= 8.0f * f.px) return;
	float[3] widths = { 54.0f * f.px, 36.0f * f.px, 20.0f * f.px };
	float gap       = 9.0f * f.px;
	float line_h    = 1.0f * f.px;
	float total     = 2.0f * gap + line_h;
	float ly        = lower_y + math::max(0.0f, (lower_h - total) * 0.5f);
	for (int i = 0; i < 3; i++)
	{
		float w = math::min(widths[i], max_w);
		if (w > 0.0f)
		{
			render::render_workspace_rect(
				{ .x = left_x, .y = ly, .width = w, .height = line_h },
				theme::with_alpha(look.ornament_soft, (char)(150 - i * 40))
			);
		}
		ly += gap;
	}
}

fn FolderLook classic_folder_look(Theme* base, skin::FolderStyle shape)
{
	RLColor cluster_body = theme::blend(base.cluster_body, base.window_bg);
	RLColor body         = style_polar_surface(base, cluster_body, base.surface_deep, 0.12f);
	RLColor panel        = style_polar_surface(base, base.cluster_title, base.card_body, 0.20f);
	RLColor inset        = style_polar_surface(base, body, base.surface_deep, 0.32f);
	RLColor front        = style_polar_surface(base, base.cluster_title, base.palette_blue, 0.14f);
	RLColor sheet        = style_polar_surface(base, base.panel_bg_alt, base.surface_deep, 0.12f);
	RLColor eff_body     = style_effective(body, base);
	RLColor eff_panel    = style_effective(panel, base);
	RLColor accent       = theme::ensure_contrast(base.card_focus, eff_body, 3.0f);
	RLColor text         = theme::ensure_contrast(base.cluster_text, eff_panel, 4.5f);
	RLColor border       = theme::ensure_contrast(theme::mix(base.cluster_border, accent, 0.10f), eff_body, 1.6f);
	RLColor led          = theme::ensure_contrast(base.success, eff_body, 3.0f);
	FolderLook look = {
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = border,
		.text = text,
		.label = accent,
		.label_text = theme::best_ink(accent),
		.accent = accent,
		.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 105 : 185)),
		.sheet = sheet,
		.highlight = theme::with_alpha(text, 70),
		.led = led,
		.radius = 3.0f,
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

fn void classic_folder_motif(FolderMotif* m)
{
	if (!m.front || m.collapsed || m.with_images) return;
	skin::FolderStyle shape = m.look.style;
	if (shape != skin::FolderStyle.CLASSIC && shape != skin::FolderStyle.EXPLORER) return;
	if (m.bounds.width < 70.0f * m.px || m.bounds.height < 44.0f * m.px) return;
	float w = math::min(44.0f * m.px, m.bounds.width * 0.22f);
	float h = 2.0f * m.px;
	float x = m.bounds.x + (m.bounds.width - w) * 0.5f;
	float y = m.bounds.y + m.bounds.height - 15.0f * m.px;
	render::render_workspace_rect({ .x = x, .y = y, .width = w, .height = h }, m.look.accent);
}

fn void classic_panel_ornament(Rect r, float radius, bool modal)
{
	(void)r;
	(void)radius;
	(void)modal;
}