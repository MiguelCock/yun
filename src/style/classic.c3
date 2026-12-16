module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn void classic_profile_theme(Theme* base, Theme* out)
{
	RLColor eff_panel_base = style_effective(base.panel_bg, base);
	RLColor accent         = theme::ensure_contrast(base.card_focus, eff_panel_base, 3.0f);
	style_prepare_chrome(base, out, accent, base.panel_bg, 0.0f, 0.0f, 0.12f, 255, 255);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	out.panel_border = theme::ensure_contrast(out.panel_border, eff_panel, 1.5f);
	out.header_border = theme::ensure_contrast(out.header_border, eff_header, 1.4f);
	out.topbar_border = theme::ensure_contrast(out.topbar_border, eff_topbar, 1.4f);
	out.separator = theme::ensure_contrast(out.separator, eff_panel, 1.35f);
	out.control_border = theme::ensure_contrast(out.control_border, out.control_bg, 1.6f);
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
	RLColor body   = base.card_body;
	RLColor border = theme::ensure_contrast(base.card_border, body, 1.6f);
	RLColor accent = theme::ensure_contrast(base.card_focus, body, 3.0f);
	style_prepare_content_theme(base, out, body, base.card_title, border, base.card_text, accent);
}

fn CardLook classic_card_look(Theme* base)
{
	RLColor body     = base.card_body;
	RLColor title    = base.card_title;
	RLColor border   = theme::ensure_contrast(base.card_border, body, 1.6f);
	RLColor accent   = theme::ensure_contrast(base.card_focus, body, 3.0f);
	RLColor ink      = theme::ensure_contrast(base.card_text, body, 4.5f);
	RLColor ui_text  = theme::ensure_contrast(base.card_focus, title, 3.0f);
	RLColor document = theme::ensure_contrast(theme::mix(base.syn_constant, base.syn_function, 0.5f), body, 3.0f);
	return {
		.body = body,
		.title = title,
		.border = border,
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast(base.panel_dim, body, 3.2f),
		.ui_text = ui_text,
		.ui_hover = theme::mix(title, accent, 0.16f),
		.ui_pressed = theme::mix(title, accent, 0.30f),
		.accent = accent,
		.dirty = theme::ensure_contrast(base.card_dirty, title, 3.0f),
		.shadow = { 0, 0, 0, 0 },
		.role_secret = theme::ensure_contrast(base.diag_error, body, 3.0f),
		.role_image = theme::ensure_contrast(base.diag_info, body, 3.0f),
		.role_document = document,
		.role_config = theme::ensure_contrast(base.diag_warning, body, 3.0f),
		.role_default = theme::ensure_contrast(base.panel_dim, body, 3.0f),
		.ornament = ui_text,
		.ornament_soft = theme::with_alpha(border, 120),
		.cover_bg = body,
		.cover_ink = ink,
		.radius = 2.0f,
		.shadow_offset = 0.0f,
		.has_shadow = false,
		.has_border = true,
		.has_spine = true,
	};
}

fn void classic_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	s_rounded_rect(f.rect, f.radius, f.body);
	if (f.has_images) return;
	s_rounded_top(f.title, f.radius, f.title_fill);
	float body_h = f.rect.height - f.title.height;
	if (body_h > 12.0f * f.px && f.rect.width * f.zoom >= 160.0f)
	{
		RLColor grid = theme::with_alpha(look.ornament_soft, 34);
		float top    = f.title.y + f.title.height;
		for (int i = 1; i < 4; i++)
		{
			float x = f.rect.x + f.rect.width * (float)i * 0.25f;
			rl::draw_rectangle_rec({ .x = x, .y = top, .width = 1.0f * f.px, .height = body_h }, grid);
		}
	}
	float rule_w = math::max(0.0f, f.rect.width - 20.0f * f.px);
	if (rule_w > 0.0f)
	{
		rl::draw_rectangle_rec(
			{
				.x = f.rect.x + 10.0f * f.px,
				.y = f.title.y + f.title.height - 1.0f * f.px,
				.width = rule_w,
				.height = 1.0f * f.px,
			},
			look.ornament
		);
	}
	s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
}

fn void classic_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { 0, 0, 0, 0 };
	*draw_glyph = false;
	if (f.open) return;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h < 18.0f * f.px) return;
	float inset  = 12.0f * f.px;
	float rule_w = math::max(0.0f, f.rect.width - inset * 2.0f);
	if (rule_w <= 0.0f) return;
	float rule_y = body_y + math::min(14.0f * f.px, body_h * 0.24f);
	rl::draw_rectangle_rec(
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
			rl::draw_rectangle_rec(
				{ .x = left_x, .y = ly, .width = w, .height = line_h },
				theme::with_alpha(look.ornament_soft, (char)(150 - i * 40))
			);
		}
		ly += gap;
	}
}

fn FolderLook classic_folder_look(Theme* base, skin::FolderStyle shape)
{
	RLColor window    = base.window_bg;
	RLColor body      = theme::blend(base.cluster_body, window);
	RLColor panel     = theme::mix(base.cluster_title, window, 0.25f);
	RLColor inset     = theme::mix(body, window, 0.45f);
	RLColor front     = theme::mix(base.cluster_title, body, 0.30f);
	RLColor eff_body  = style_effective(body, base);
	RLColor eff_panel = style_effective(panel, base);
	RLColor accent    = theme::ensure_contrast(base.card_focus, eff_body, 3.0f);
	RLColor text      = theme::ensure_contrast(base.cluster_text, eff_panel, 4.5f);
	FolderLook look = {
		.profile = StyleId.CLASSIC,
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = theme::ensure_contrast(base.cluster_border, eff_body, 1.6f),
		.text = text,
		.label = accent,
		.label_text = theme::best_ink(accent),
		.accent = accent,
		.shadow = { 0, 0, 0, 0 },
		.sheet = base.panel_bg_alt,
		.highlight = theme::with_alpha(text, 70),
		.led = accent,
		.radius = 3.0f,
		.wall = 10.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = false,
		.blueprint = false,
		.terminal = false,
		.minimal = true,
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
	rl::draw_rectangle_rec({ .x = x, .y = y, .width = w, .height = h }, m.look.accent);
}

fn void classic_panel_ornament(Rect r, float radius, bool modal)
{
	(void)r;
	(void)radius;
	(void)modal;
}