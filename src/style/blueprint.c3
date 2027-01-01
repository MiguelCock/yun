module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;
import yun::skin;
import yun::theme;

fn RLColor blueprint_surface_role(Theme* base)
{
	return theme::mix(base.palette_blue, base.palette_cyan, 0.35f);
}

fn RLColor blueprint_draft_accent(Theme* base)
{
	RLColor cool = theme::mix(base.palette_sky, base.palette_cyan, 0.35f);
	return theme::mix(cool, base.card_focus, 0.30f);
}

fn RLColor blueprint_line_role(Theme* base)
{
	return theme::mix(base.palette_blue, base.palette_sky, 0.40f);
}

fn RLColor blueprint_sheet_tint(Theme* base)
{
	RLColor role = blueprint_surface_role(base);
	if (style_is_dark(base)) return theme::mix(role, base.surface_deep, 0.65f);
	return role;
}

fn RLColor blueprint_sheet_title_tint(Theme* base)
{
	RLColor role = theme::mix(blueprint_surface_role(base), base.palette_sky, 0.25f);
	if (style_is_dark(base)) return theme::mix(role, base.surface_deep, 0.65f);
	return role;
}

fn RLColor blueprint_card_cover_fill(Theme* base)
{
	RLColor role = blueprint_surface_role(base);
	return style_polar_surface(base, base.surface_deep, role, style_is_dark(base) ? 0.28f : 0.10f);
}

fn void blueprint_profile_theme(Theme* base, Theme* out)
{
	bool dark = style_is_dark(base);
	RLColor tint_role = theme::mix(blueprint_surface_role(base), base.diag_info, 0.25f);
	RLColor tint = style_polar_surface(base, base.panel_bg, tint_role, dark ? 0.34f : 0.20f);
	float surface_mix = dark ? 0.24f : 0.20f;
	float header_mix = dark ? 0.28f : 0.24f;
	RLColor accent = theme::ensure_contrast(blueprint_draft_accent(base), style_effective(base.panel_bg, base), 3.0f);
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, 0.42f, 255, 255);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	out.panel_border = theme::ensure_contrast(theme::mix(out.panel_border, accent, 0.18f), eff_panel, 1.5f);
	out.header_border = theme::ensure_contrast(out.header_border, eff_header, 1.4f);
	out.topbar_border = theme::ensure_contrast(out.topbar_border, eff_topbar, 1.4f);
	out.separator = theme::ensure_contrast(out.separator, eff_panel, 1.35f);
	out.control_border = theme::ensure_contrast(theme::mix(out.control_border, accent, 0.18f), out.control_bg, 1.6f);
	out.panel_caret = theme::ensure_contrast(accent, out.panel_field, 3.0f);
}

fn StyleGeometry blueprint_geometry()
{
	return {
		.panel_radius = 0.0f,
		.row_radius = 0.0f,
		.card_radius = 0.0f,
		.panel_border_width = 1.5f,
		.panel_border = true,
		.control_border = true,
		.field_border = true,
		.chip_border = true,
	};
}

fn void blueprint_card_theme(Theme* base, Theme* out)
{
	bool dark = style_is_dark(base);
	RLColor body = style_polar_surface(base, base.card_body, blueprint_sheet_tint(base), dark ? 0.24f : 0.14f);
	RLColor title = style_polar_surface(base, base.card_title, blueprint_sheet_title_tint(base), dark ? 0.30f : 0.18f);
	RLColor body_eff = style_effective(body, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, blueprint_line_role(base), 0.45f),
		body_eff,
		1.6f
	);
	RLColor accent = theme::ensure_contrast(blueprint_draft_accent(base), body_eff, 3.0f);
	style_prepare_content_theme(
		base,
		out,
		body,
		title,
		border,
		base.card_text,
		accent,
		blueprint_card_cover_fill(base),
		false
	);
}

fn CardLook blueprint_card_look(Theme* base)
{
	bool dark = style_is_dark(base);
	RLColor role = blueprint_surface_role(base);
	RLColor accent_role = blueprint_draft_accent(base);
	RLColor body = style_polar_surface(base, base.card_body, blueprint_sheet_tint(base), dark ? 0.24f : 0.14f);
	RLColor title = style_polar_surface(base, base.card_title, blueprint_sheet_title_tint(base), dark ? 0.30f : 0.18f);
	RLColor cover = blueprint_card_cover_fill(base);
	RLColor body_eff = style_effective(body, base);
	RLColor title_eff = style_effective(title, base);
	RLColor cover_eff = style_effective(cover, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, blueprint_line_role(base), 0.45f),
		body_eff,
		1.8f
	);
	RLColor accent = theme::ensure_contrast(accent_role, body_eff, 3.0f);
	RLColor ink    = theme::ensure_contrast(base.card_text, body_eff, 4.5f);
	RLColor ui_accent = theme::ensure_contrast(
		theme::mix(blueprint_line_role(base), accent_role, 0.35f),
		title_eff,
		3.5f
	);
	RLColor ornament_soft = theme::with_alpha(
		theme::ensure_contrast(theme::mix(accent_role, base.palette_sky, 0.35f), body_eff, 1.8f),
		120
	);
	return {
		.body = body,
		.title = title,
		.border = border,
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast(theme::mix(base.card_text, base.palette_blue, 0.35f), body_eff, 3.2f),
		.ui_text = ui_accent,
		.ui_hover = theme::mix(title, accent, 0.16f),
		.ui_pressed = theme::mix(title, accent, 0.30f),
		.accent = accent,
		.dirty = theme::ensure_contrast(base.card_dirty, title_eff, 3.0f),
		.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 120 : 200)),
		.role_secret = theme::ensure_contrast(base.palette_peach, body_eff, 3.0f),
		.role_image = theme::ensure_contrast(base.palette_cyan, body_eff, 3.0f),
		.role_document = theme::ensure_contrast(base.palette_sky, body_eff, 3.0f),
		.role_config = theme::ensure_contrast(base.palette_yellow, body_eff, 3.0f),
		.role_default = theme::ensure_contrast(theme::mix(base.palette_blue, base.fg_subtle, 0.45f), body_eff, 3.0f),
		.ornament = accent,
		.ornament_soft = ornament_soft,
		.cover_bg = cover,
		.cover_ink = theme::ensure_contrast(base.card_text, cover_eff, 4.5f),
		.radius = 0.0f,
		.shadow_offset = 6.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void blueprint_corner_ticks(Rect r, float inset, float length, float thickness, RLColor color)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	float len = math::min(length, math::min(r.width, r.height) * 0.22f);
	if (thickness <= 0.0f || len <= thickness) return;
	if (r.width <= inset * 2.0f + thickness || r.height <= inset * 2.0f + thickness) return;
	float x0 = r.x + inset;
	float y0 = r.y + inset;
	float x1 = r.x + r.width - inset;
	float y1 = r.y + r.height - inset;
	render::render_workspace_rect({ .x = x0, .y = y0, .width = len, .height = thickness }, color);
	render::render_workspace_rect({ .x = x0, .y = y0, .width = thickness, .height = len }, color);
	render::render_workspace_rect({ .x = x1 - len, .y = y0, .width = len, .height = thickness }, color);
	render::render_workspace_rect({ .x = x1 - thickness, .y = y0, .width = thickness, .height = len }, color);
	render::render_workspace_rect({ .x = x0, .y = y1 - thickness, .width = len, .height = thickness }, color);
	render::render_workspace_rect({ .x = x0, .y = y1 - len, .width = thickness, .height = len }, color);
	render::render_workspace_rect({ .x = x1 - len, .y = y1 - thickness, .width = len, .height = thickness }, color);
	render::render_workspace_rect({ .x = x1 - thickness, .y = y1 - len, .width = thickness, .height = len }, color);
}

fn void blueprint_draft_grid(Rect area, float px, float step, RLColor color)
{
	if (area.width <= 0.0f || area.height <= 0.0f) return;
	float spacing = step * px;
	if (spacing <= 0.0f) return;
	float inset = 6.0f * px;
	float x0    = area.x + inset;
	float y0    = area.y + inset;
	float x1    = area.x + area.width - inset;
	float y1    = area.y + area.height - inset;
	if (x1 <= x0 || y1 <= y0) return;
	for (float x = x0 + spacing; x < x1 - 0.5f * px; x += spacing)
	{
		render::render_workspace_rect({ .x = x, .y = y0, .width = 1.0f * px, .height = y1 - y0 }, color);
	}
	for (float y = y0 + spacing; y < y1 - 0.5f * px; y += spacing)
	{
		render::render_workspace_rect({ .x = x0, .y = y, .width = x1 - x0, .height = 1.0f * px }, color);
	}
}

fn void blueprint_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	float px      = f.px;
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		render::render_workspace_rect(f.title, f.title_fill);
	}
	float rule_inset = 6.0f * px;
	float rule_h     = title_rule_thickness(f, 1.0f);
	render::render_workspace_rect(
		{
			.x = f.rect.x + rule_inset,
			.y = f.title.y + f.title.height - rule_h,
			.width = math::max(0.0f, f.rect.width - rule_inset * 2.0f),
			.height = rule_h,
		},
		look.ornament_soft
	);
	blueprint_corner_ticks(f.rect, 6.0f * px, 7.0f * px, 1.5f * px, theme::with_alpha(look.ornament, 170));
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.5f), f.border);
	}
}

fn void blueprint_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	Rect body = {
		.x = f.rect.x,
		.y = f.title.y + f.title.height,
		.width = f.rect.width,
		.height = math::max(0.0f, f.rect.height - f.title.height),
	};
	if (body.height > 18.0f * px)
	{
		float mid_y       = body.y + body.height * 0.5f;
		float guide_left  = body.x + 6.0f * px;
		float guide_right = body.x + body.width - fold.size;
		if (guide_right > guide_left + 8.0f * px)
		{
			render::render_workspace_line(
				{ guide_left, mid_y },
				{ guide_right, mid_y },
				1.0f * px,
				theme::with_alpha(look.ornament_soft, 120)
			);
		}
	}
	RLColor flap = theme::mix(look.title, look.cover_bg, 0.42f);
	card_fold_triangle(fold.ear, card_fold_fill(f, flap, 245, 140));
	float hatch = fold.size * 0.35f;
	if (hatch > 1.5f * px)
	{
		RLColor grid = theme::with_alpha(look.ornament, 80);
		render::render_workspace_line(
			{ fold.ear.x + hatch, fold.ear.y + fold.ear.height },
			{ fold.ear.x + fold.ear.width, fold.ear.y + hatch },
			1.0f * px,
			grid
		);
		float hatch2 = fold.size * 0.68f;
		render::render_workspace_line(
			{ fold.ear.x + hatch2, fold.ear.y + fold.ear.height },
			{ fold.ear.x + fold.ear.width, fold.ear.y + hatch2 },
			1.0f * px,
			grid
		);
	}
	card_fold_crease_offset(fold.ear, 1.2f * px, 1.0f * px, theme::with_alpha(look.border, 180));
	card_fold_crease(fold.ear, math::max(1.0f * px, 1.4f * px), look.ornament);
}

fn void blueprint_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	*glyph = { };
	*draw_glyph = false;
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 0.0f || f.rect.width <= 0.0f) return;
	if (f.open)
	{
		blueprint_draft_grid(
			{ .x = f.rect.x, .y = body_y, .width = f.rect.width, .height = body_h },
			px,
			26.0f,
			theme::with_alpha(look.ornament, 14)
		);
		return;
	}
	Rect cover = { .x = f.rect.x, .y = body_y, .width = f.rect.width, .height = body_h };
	if (card_cover_body_fill_allowed(f)) render::render_workspace_rect(cover, look.cover_bg);
	blueprint_draft_grid(cover, px, 22.0f, theme::with_alpha(look.ornament, 22));
	blueprint_corner_ticks(cover, 6.0f * px, 7.0f * px, 1.5f * px, theme::with_alpha(look.ornament, 150));
	float inset = 7.0f * px;
	if (cover.width <= inset * 2.0f || cover.height <= inset * 2.0f) return;
	float fold_reserve = fold.active ? fold.size : 0.0f;
	float block_h      = math::min(22.0f * px, cover.height * 0.34f);
	Rect block = {
		.x = cover.x + inset,
		.y = cover.y + cover.height - inset - block_h,
		.width = math::max(0.0f, cover.width - inset * 2.0f - fold_reserve),
		.height = math::max(0.0f, block_h),
	};
	RLColor rule = theme::with_alpha(look.ornament_soft, 190);
	if (block.width > 0.0f && block.height > 0.0f)
	{
		render::render_workspace_rect(block, theme::with_alpha(look.title, 140));
		render::render_workspace_rect_lines(block, 1.0f * px, rule);
		float split_x = block.x + block.width * 0.56f;
		render::render_workspace_line({ split_x, block.y }, { split_x, block.y + block.height }, 1.0f * px, rule);
		if (block.height > 10.0f * px)
		{
			RLColor soft = theme::with_alpha(look.ornament_soft, 140);
			float mid_y  = block.y + block.height * 0.5f;
			render::render_workspace_line({ block.x, mid_y }, { split_x, mid_y }, 1.0f * px, soft);
			render::render_workspace_line({ split_x, mid_y }, { block.x + block.width, mid_y }, 1.0f * px, soft);
		}
	}
	float top        = cover.y + inset;
	float avail_h    = math::max(0.0f, block.y - top - 4.0f * px);
	float glyph_size = math::min(30.0f * px, avail_h);
	if (glyph_size <= 2.0f * px) return;
	*glyph = {
		.x = cover.x + inset + 4.0f * px,
		.y = top + (avail_h - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook blueprint_folder_look(Theme* base, skin::FolderStyle shape)
{
	bool dark           = style_is_dark(base);
	RLColor role        = blueprint_surface_role(base);
	RLColor accent_role = blueprint_draft_accent(base);
	float body_mix      = dark ? 0.24f : 0.12f;
	float panel_mix     = dark ? 0.30f : 0.16f;
	float inset_mix     = dark ? 0.18f : 0.08f;
	float front_mix     = dark ? 0.36f : 0.20f;
	float label_mix     = dark ? 0.16f : 0.12f;
	if (shape == skin::FolderStyle.EXPLORER)
	{
		body_mix += 0.04f;
		panel_mix += 0.03f;
		inset_mix += 0.03f;
		front_mix += 0.04f;
	}
	else if (shape == skin::FolderStyle.TRAY)
	{
		body_mix -= 0.03f;
		panel_mix += 0.04f;
		inset_mix -= 0.02f;
		front_mix += 0.06f;
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		body_mix += 0.02f;
		panel_mix -= 0.03f;
		inset_mix += 0.02f;
		front_mix -= 0.04f;
		label_mix += 0.10f;
	}
	RLColor body  = style_polar_surface(base, base.card_body, role, body_mix);
	RLColor panel = style_polar_surface(base, base.card_title, theme::mix(role, base.palette_sky, 0.25f), panel_mix);
	RLColor inset = style_polar_surface(base, base.surface_deep, role, inset_mix);
	RLColor front = style_polar_surface(base, base.card_title, accent_role, front_mix);
	RLColor label = style_polar_surface(
		base,
		shape == skin::FolderStyle.BOX ? base.card_body : base.card_title,
		shape == skin::FolderStyle.BOX ? base.palette_blue : base.palette_sky,
		label_mix
	);
	RLColor body_eff  = style_effective(body, base);
	RLColor panel_eff = style_effective(panel, base);
	RLColor label_eff = style_effective(label, base);
	RLColor accent    = theme::ensure_contrast(accent_role, body_eff, 3.0f);
	RLColor border = theme::with_alpha(
		theme::ensure_contrast(theme::mix(base.cluster_border, blueprint_line_role(base), 0.45f), body_eff, 1.8f),
		235
	);
	RLColor text      = theme::ensure_contrast(base.cluster_text, panel_eff, 4.5f);
	RLColor label_ink = theme::ensure_contrast(base.card_text, label_eff, 4.5f);
	FolderLook look = {
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = border,
		.text = text,
		.label = label,
		.label_text = label_ink,
		.accent = accent,
		.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 120 : 200)),
		.sheet = theme::with_alpha(panel, 235),
		.highlight = theme::with_alpha(
			theme::ensure_contrast(theme::mix(base.palette_sky, base.palette_cyan, 0.40f), body_eff, 2.0f),
			120
		),
		.led = accent,
		.radius = 0.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.blueprint = true,
		.terminal = false,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void blueprint_folder_motif(FolderMotif* m)
{
	Rect b = m.bounds;
	if (b.width <= 0.0f || b.height <= 0.0f) return;
	float px      = m.px;
	float min_dim = math::min(b.width, b.height);
	float inset   = math::min(8.0f * px, min_dim * 0.14f);
	float len     = math::min(9.0f * px, min_dim * 0.18f);
	if (m.collapsed) len = math::min(len, 6.0f * px);
	float thick = math::min(1.5f * px, len * 0.4f);
	if (thick <= 0.0f || len <= thick || inset <= 0.0f) return;
	if (b.width <= inset * 2.0f + len || b.height <= inset * 2.0f + len) return;
	float x0    = b.x + inset;
	float x1    = b.x + b.width - inset;
	float y1    = b.y + b.height - inset;
	Theme* base = theme::base();
	RLColor tick = theme::with_alpha(
		theme::ensure_contrast(m.look.accent, style_effective(m.look.body, base), 3.0f),
		210
	);
	render::render_workspace_rect({ .x = x0, .y = y1 - thick, .width = len, .height = thick }, tick);
	render::render_workspace_rect({ .x = x0, .y = y1 - len, .width = thick, .height = len }, tick);
	render::render_workspace_rect({ .x = x1 - len, .y = y1 - thick, .width = len, .height = thick }, tick);
	render::render_workspace_rect({ .x = x1 - thick, .y = y1 - len, .width = thick, .height = len }, tick);
}

fn void blueprint_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t    = theme::current();
	Theme* base = theme::base();
	RLColor tick = theme::with_alpha(
		theme::ensure_contrast(t.card_focus, style_effective(t.panel_bg, base), 3.0f),
		210
	);
	float len   = 7.0f;
	float thick = 1.5f;
	float off   = 4.0f;
	if (r.width <= off * 2.0f + len || r.height <= off * 2.0f + len) return;
	float x0 = r.x + off;
	float y0 = r.y + off;
	float x1 = r.x + r.width - off;
	float y1 = r.y + r.height - off;
	rl::draw_rectangle_rec({ .x = x0, .y = y0, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x0, .y = y0, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y0, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x1 - thick, .y = y0, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - len, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x1 - thick, .y = y1 - len, .width = thick, .height = len }, tick);
}