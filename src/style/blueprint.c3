module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

const RLColor BLUEPRINT_BODY   = { 14, 48, 98, 255 };
const RLColor BLUEPRINT_TITLE  = { 22, 68, 130, 255 };
const RLColor BLUEPRINT_DEEP   = { 10, 38, 80, 255 };
const RLColor BLUEPRINT_INSET  = { 12, 44, 92, 255 };
const RLColor BLUEPRINT_FRONT  = { 26, 80, 150, 255 };
const RLColor BLUEPRINT_INK    = { 238, 246, 255, 255 };
const RLColor BLUEPRINT_DIM    = { 172, 202, 234, 255 };
const RLColor BLUEPRINT_LINE   = { 142, 206, 255, 235 };
const RLColor BLUEPRINT_ACCENT = { 168, 220, 255, 255 };

const RLColor BLUEPRINT_CHROME_DARK  = { 20, 62, 124, 255 };
const RLColor BLUEPRINT_CHROME_LIGHT = { 200, 224, 250, 255 };
const RLColor BLUEPRINT_ACCENT_DARK  = { 118, 202, 255, 255 };
const RLColor BLUEPRINT_ACCENT_LIGHT = { 16, 102, 174, 255 };

fn void blueprint_profile_theme(Theme* base, Theme* out)
{
	bool dark         = style_is_dark(base);
	RLColor tint      = dark ? BLUEPRINT_CHROME_DARK : BLUEPRINT_CHROME_LIGHT;
	RLColor accent    = dark ? BLUEPRINT_ACCENT_DARK : BLUEPRINT_ACCENT_LIGHT;
	float surface_mix = dark ? 0.22f : 0.30f;
	float header_mix  = dark ? 0.26f : 0.34f;
	RLColor eff       = style_effective(theme::mix(base.panel_bg, tint, surface_mix), base);
	accent = theme::ensure_contrast(accent, eff, 3.0f);
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, 0.42f, 255, 255);
	RLColor eff_panel = style_effective(out.panel_bg, base);
	out.panel_border = theme::ensure_contrast(theme::mix(out.panel_border, accent, 0.18f), eff_panel, 1.5f);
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
	style_prepare_content_theme(
		base,
		out,
		BLUEPRINT_BODY,
		BLUEPRINT_TITLE,
		BLUEPRINT_LINE,
		BLUEPRINT_INK,
		BLUEPRINT_ACCENT
	);
}

fn CardLook blueprint_card_look(Theme* base)
{
	(void)base;
	RLColor accent = theme::ensure_contrast(BLUEPRINT_ACCENT, BLUEPRINT_BODY, 3.0f);
	return {
		.body = BLUEPRINT_BODY,
		.title = BLUEPRINT_TITLE,
		.border = BLUEPRINT_LINE,
		.focus = accent,
		.text = theme::ensure_contrast(BLUEPRINT_INK, BLUEPRINT_BODY, 4.5f),
		.text_dim = theme::ensure_contrast(BLUEPRINT_DIM, BLUEPRINT_BODY, 3.2f),
		.ui_text = theme::ensure_contrast(BLUEPRINT_ACCENT, BLUEPRINT_TITLE, 3.5f),
		.ui_hover = { 36, 96, 170, 255 },
		.ui_pressed = { 50, 118, 196, 255 },
		.accent = accent,
		.dirty = { 255, 216, 150, 255 },
		.shadow = { 0, 0, 0, 70 },
		.role_secret = theme::ensure_contrast({ 255, 206, 150, 255 }, BLUEPRINT_BODY, 3.0f),
		.role_image = theme::ensure_contrast({ 150, 216, 255, 255 }, BLUEPRINT_BODY, 3.0f),
		.role_document = theme::ensure_contrast({ 196, 232, 255, 255 }, BLUEPRINT_BODY, 3.0f),
		.role_config = theme::ensure_contrast({ 255, 224, 168, 255 }, BLUEPRINT_BODY, 3.0f),
		.role_default = theme::ensure_contrast({ 170, 205, 240, 255 }, BLUEPRINT_BODY, 3.0f),
		.ornament = BLUEPRINT_ACCENT,
		.ornament_soft = { 140, 202, 255, 120 },
		.cover_bg = BLUEPRINT_DEEP,
		.cover_ink = BLUEPRINT_INK,
		.radius = 0.0f,
		.shadow_offset = 5.0f,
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
	rl::draw_rectangle_rec({ .x = x0, .y = y0, .width = len, .height = thickness }, color);
	rl::draw_rectangle_rec({ .x = x0, .y = y0, .width = thickness, .height = len }, color);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y0, .width = len, .height = thickness }, color);
	rl::draw_rectangle_rec({ .x = x1 - thickness, .y = y0, .width = thickness, .height = len }, color);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - thickness, .width = len, .height = thickness }, color);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - len, .width = thickness, .height = len }, color);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y1 - thickness, .width = len, .height = thickness }, color);
	rl::draw_rectangle_rec({ .x = x1 - thickness, .y = y1 - len, .width = thickness, .height = len }, color);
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
		rl::draw_rectangle_rec({ .x = x, .y = y0, .width = 1.0f * px, .height = y1 - y0 }, color);
	}
	for (float y = y0 + spacing; y < y1 - 0.5f * px; y += spacing)
	{
		rl::draw_rectangle_rec({ .x = x0, .y = y, .width = x1 - x0, .height = 1.0f * px }, color);
	}
}

fn void blueprint_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	float px      = f.px;
	if (!f.has_images && look.has_shadow)
	{
		float off = look.shadow_offset * px;
		s_rounded_rect(
			{ .x = f.rect.x + off * 0.55f, .y = f.rect.y + off, .width = f.rect.width, .height = f.rect.height },
			f.radius,
			look.shadow
		);
	}
	s_rounded_rect(f.rect, f.radius, f.body);
	rl::draw_rectangle_rec(f.title, f.title_fill);
	float rule_inset = 6.0f * px;
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + rule_inset,
			.y = f.title.y + f.title.height - 1.0f * px,
			.width = math::max(0.0f, f.rect.width - rule_inset * 2.0f),
			.height = 1.0f * px,
		},
		look.ornament_soft
	);
	blueprint_corner_ticks(f.rect, 6.0f * px, 7.0f * px, 1.5f * px, theme::with_alpha(look.ornament, 170));
	if (!f.has_images)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.5f) * px, f.border);
	}
}

fn void blueprint_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { 0, 0, 0, 0 };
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
	rl::draw_rectangle_rec(cover, look.cover_bg);
	float inset = 7.0f * px;
	if (cover.width <= inset * 2.0f || cover.height <= inset * 2.0f) return;
	float block_h = math::min(22.0f * px, cover.height * 0.34f);
	Rect block = {
		.x = cover.x + inset,
		.y = cover.y + cover.height - inset - block_h,
		.width = math::max(0.0f, cover.width - inset * 2.0f),
		.height = math::max(0.0f, block_h),
	};
	RLColor rule = theme::with_alpha(look.ornament_soft, 190);
	if (block.width > 0.0f && block.height > 0.0f)
	{
		rl::draw_rectangle_rec(block, theme::with_alpha(look.title, 140));
		rl::draw_rectangle_lines_ex(block, 1.0f * px, rule);
		float split_x = block.x + block.width * 0.56f;
		rl::draw_line_ex({ split_x, block.y }, { split_x, block.y + block.height }, 1.0f * px, rule);
		if (block.height > 10.0f * px)
		{
			RLColor soft = theme::with_alpha(look.ornament_soft, 140);
			float mid_y  = block.y + block.height * 0.5f;
			rl::draw_line_ex({ block.x, mid_y }, { split_x, mid_y }, 1.0f * px, soft);
			rl::draw_line_ex({ split_x, mid_y }, { block.x + block.width, mid_y }, 1.0f * px, soft);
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
	RLColor body      = BLUEPRINT_BODY;
	RLColor panel     = BLUEPRINT_TITLE;
	RLColor inset     = BLUEPRINT_INSET;
	RLColor front     = BLUEPRINT_FRONT;
	RLColor label     = panel;
	RLColor label_ink = BLUEPRINT_INK;
	if (shape == skin::FolderStyle.EXPLORER)
	{
		body = { 14, 49, 100, 255 };
		panel = { 24, 74, 140, 255 };
		inset = { 13, 45, 95, 255 };
		front = { 30, 88, 160, 255 };
	}
	else if (shape == skin::FolderStyle.TRAY)
	{
		body = { 11, 40, 86, 255 };
		panel = { 26, 78, 146, 255 };
		inset = { 11, 40, 86, 255 };
		front = { 32, 94, 168, 255 };
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		body = { 15, 50, 102, 255 };
		panel = { 23, 70, 134, 255 };
		inset = { 13, 45, 94, 255 };
		front = { 20, 62, 122, 255 };
		label = { 216, 234, 255, 255 };
		label_ink = { 12, 40, 84, 255 };
	}
	RLColor body_eff  = style_effective(body, base);
	RLColor panel_eff = style_effective(panel, base);
	RLColor label_eff = style_effective(label, base);
	RLColor accent    = theme::ensure_contrast(BLUEPRINT_ACCENT, body_eff, 3.0f);
	RLColor border    = theme::with_alpha(theme::ensure_contrast(BLUEPRINT_LINE, body_eff, 1.8f), 235);
	FolderLook look = {
		.profile = StyleId.BLUEPRINT,
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = border,
		.text = theme::ensure_contrast(BLUEPRINT_INK, panel_eff, 4.5f),
		.label = label,
		.label_text = theme::ensure_contrast(label_ink, label_eff, 4.5f),
		.accent = accent,
		.shadow = { 0, 0, 0, 70 },
		.sheet = theme::with_alpha(BLUEPRINT_TITLE, 235),
		.highlight = { 180, 226, 255, 140 },
		.led = accent,
		.radius = 0.0f,
		.wall = 12.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = false,
		.blueprint = true,
		.terminal = false,
		.minimal = false,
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
	float x0     = b.x + inset;
	float x1     = b.x + b.width - inset;
	float y1     = b.y + b.height - inset;
	RLColor tick = theme::with_alpha(m.look.accent, 210);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - len, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x1 - thick, .y = y1 - len, .width = thick, .height = len }, tick);
}

fn void blueprint_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t     = theme::current();
	RLColor tick = theme::with_alpha(t.card_focus, 210);
	float len    = 7.0f;
	float thick  = 1.5f;
	float off    = 4.0f;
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