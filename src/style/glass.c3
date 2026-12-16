module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn void glass_profile_theme(Theme* base, Theme* out)
{
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.card_focus, (RLColor) { 150, 214, 255, 255 }, 0.35f),
		base.panel_bg,
		3.0f
	);
	RLColor tint = theme::mix(base.panel_bg, accent, 0.10f);
	style_prepare_chrome(base, out, accent, tint, 0.06f, 0.06f, 0.50f, 205, 190);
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
	RLColor body   = theme::with_alpha(theme::mix(base.card_body, base.card_focus, 0.08f), 205);
	RLColor title  = theme::with_alpha(theme::mix(base.card_title, base.card_focus, 0.12f), 220);
	RLColor border = theme::with_alpha(theme::mix(base.card_border, base.card_focus, 0.55f), 190);
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.card_focus, (RLColor) { 170, 225, 255, 255 }, 0.35f),
		theme::blend(body, base.window_bg),
		3.0f
	);
	style_prepare_content_theme(base, out, body, title, border, base.card_text, accent);
}

fn CardLook glass_card_look(Theme* base)
{
	RLColor body  = theme::with_alpha(theme::mix(base.card_body, base.card_focus, 0.08f), 200);
	RLColor title = theme::with_alpha(theme::mix(base.card_title, base.card_focus, 0.12f), 215);
	RLColor eff   = theme::blend(body, base.window_bg);
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.card_focus, (RLColor) { 170, 225, 255, 255 }, 0.35f),
		eff,
		3.0f
	);
	RLColor text = theme::ensure_contrast(base.card_text, eff, 4.5f);
	return {
		.body = body,
		.title = title,
		.border = theme::with_alpha(theme::mix(base.card_border, accent, 0.60f), 185),
		.focus = accent,
		.text = text,
		.text_dim = theme::ensure_contrast(base.panel_dim, eff, 3.2f),
		.ui_text = theme::ensure_contrast(accent, theme::blend(title, base.window_bg), 3.0f),
		.ui_hover = theme::with_alpha(theme::mix(base.panel_bg_alt, accent, 0.25f), 160),
		.ui_pressed = theme::with_alpha(theme::mix(base.panel_selected, accent, 0.25f), 190),
		.accent = accent,
		.dirty = theme::ensure_contrast(base.card_dirty, theme::blend(title, base.window_bg), 3.0f),
		.shadow = { 0, 0, 0, 55 },
		.role_secret = theme::ensure_contrast(base.diag_warning, eff, 3.0f),
		.role_image = theme::ensure_contrast(base.diag_info, eff, 3.0f),
		.role_document = theme::ensure_contrast(base.syn_type, eff, 3.0f),
		.role_config = theme::ensure_contrast(base.diag_warning, eff, 3.0f),
		.role_default = theme::ensure_contrast(base.panel_dim, eff, 3.0f),
		.ornament = theme::with_alpha(text, 140),
		.ornament_soft = theme::with_alpha(accent, 80),
		.cover_bg = body,
		.cover_ink = text,
		.radius = 16.0f,
		.shadow_offset = 6.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void glass_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	if (!f.has_images)
	{
		float off = look.shadow_offset * f.px;
		s_rounded_rect(
			{ .x = f.rect.x + off * 0.55f, .y = f.rect.y + off, .width = f.rect.width, .height = f.rect.height },
			f.radius,
			look.shadow
		);
	}
	s_rounded_rect(f.rect, f.radius, f.body);
	s_rounded_top(f.title, f.radius, f.title_fill);
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + f.radius + 2.0f,
			.y = f.rect.y + 1.0f,
			.width = math::max(0.0f, f.rect.width - f.radius * 2.0f - 4.0f),
			.height = 1.0f * f.px
		},
		theme::with_alpha(look.ornament, 150)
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
		{ f.rect.x + f.rect.width * 0.18f, f.rect.y + f.rect.height * 0.62f },
		theme::with_alpha(look.ornament, 18)
	);
	if (!f.has_images)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
	}
}

fn void glass_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	if (f.open)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	float body_y = f.rect.y + f.title.height;
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(18.0f * f.px),
			.y = body_y + (float)(8.0f * f.px),
			.width = math::max(0.0f, f.rect.width - (float)(36.0f * f.px)),
			.height = 1.0f * f.px
		},
		theme::with_alpha(look.ornament, 100)
	);
	float body_h     = f.rect.height - f.title.height;
	float glyph_size = math::min((float)(34.0f * f.px), body_h - (float)(16.0f * f.px));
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
	RLColor eff = base.window_bg;
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.card_focus, (RLColor) { 150, 214, 255, 255 }, 0.35f),
		eff,
		3.0f
	);
	FolderLook look = {
		.profile = StyleId.GLASS,
		.style = shape,
		.body = theme::with_alpha(theme::mix(base.panel_bg, accent, 0.15f), 90),
		.panel = theme::with_alpha(theme::mix(base.header_bg, accent, 0.18f), 115),
		.inset = theme::with_alpha(theme::mix(base.window_bg, accent, 0.10f), 70),
		.front = theme::with_alpha(theme::mix(base.header_bg, accent, 0.22f), 100),
		.border = theme::with_alpha(
			theme::ensure_contrast(theme::mix(base.panel_border, accent, 0.6f), eff, 1.6f),
			190
		),
		.text = theme::ensure_contrast(base.card_text, eff, 4.5f),
		.label = theme::with_alpha(theme::mix(base.card_title, accent, 0.2f), 170),
		.label_text = theme::ensure_contrast(
			base.card_text,
			theme::blend(theme::mix(base.card_title, accent, 0.2f), eff),
			4.5f
		),
		.accent = accent,
		.shadow = { 0, 0, 0, 55 },
		.sheet = theme::with_alpha(theme::mix(base.panel_bg, accent, 0.25f), 100),
		.highlight = theme::with_alpha(theme::ensure_contrast(base.card_text, eff, 4.5f), 110),
		.led = accent,
		.radius = 16.0f,
		.wall = 10.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = true,
		.clay = false,
		.blueprint = false,
		.terminal = false,
		.minimal = false,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void glass_folder_motif(FolderMotif* m)
{
	if (m.front) return;
	rl::draw_rectangle_rec(
		{
			.x = m.bounds.x + m.radius + 2.0f,
			.y = m.bounds.y + 2.0f,
			.width = math::max(0.0f, m.bounds.width - m.radius * 2.0f - 4.0f),
			.height = 1.0f * m.px,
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
			.x = r.x + radius + 1.0f,
			.y = r.y + 1.0f,
			.width = math::max(0.0f, r.width - radius * 2.0f - 2.0f),
			.height = 1.0f,
		},
		theme::with_alpha(t.editor_text, 70)
	);
}