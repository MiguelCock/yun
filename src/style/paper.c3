module yun::style;

import raylib6::rl;
import std::math::geometry;
import yun::render;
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

fn void paper_panel_ornament(Rect r, float radius, bool modal)
{
	Theme* t    = theme::current();
	float left  = r.x + radius + 10.0f;
	float right = r.x + r.width - radius - 10.0f;
	if (right <= left || r.height <= 8.0f) return;
	RLColor rule = theme::with_alpha(theme::mix(t.panel_border, t.card_focus, 0.35f), modal ? 100 : 80);
	rl::draw_rectangle_rec({ .x = left, .y = r.y + 5.0f, .width = right - left, .height = 1.0f }, rule);
}