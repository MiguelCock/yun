module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

const RLColor BLUEPRINT_BODY   = { 14, 48, 98, 255 };
const RLColor BLUEPRINT_TITLE  = { 22, 68, 130, 255 };
const RLColor BLUEPRINT_INK    = { 236, 246, 255, 255 };
const RLColor BLUEPRINT_LINE   = { 142, 206, 255, 235 };
const RLColor BLUEPRINT_ACCENT = { 168, 220, 255, 255 };

fn void blueprint_profile_theme(Theme* base, Theme* out)
{
	RLColor eff    = style_effective(base.panel_bg, base);
	RLColor accent = theme::ensure_contrast(theme::mix(base.card_focus, BLUEPRINT_ACCENT, 0.55f), eff, 3.0f);
	style_prepare_chrome(base, out, accent, (RLColor) { 28, 78, 148, 255 }, 0.12f, 0.14f, 0.34f, 255, 255);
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
		.chip_border = false,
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
	return {
		.body = BLUEPRINT_BODY,
		.title = BLUEPRINT_TITLE,
		.border = BLUEPRINT_LINE,
		.focus = BLUEPRINT_ACCENT,
		.text = BLUEPRINT_INK,
		.text_dim = { 166, 196, 230, 255 },
		.ui_text = BLUEPRINT_ACCENT,
		.ui_hover = { 36, 96, 170, 255 },
		.ui_pressed = { 50, 118, 196, 255 },
		.accent = BLUEPRINT_ACCENT,
		.dirty = { 255, 216, 150, 255 },
		.shadow = { 0, 0, 0, 65 },
		.role_secret = { 255, 214, 146, 255 },
		.role_image = { 164, 220, 255, 255 },
		.role_document = { 198, 232, 255, 255 },
		.role_config = { 255, 214, 146, 255 },
		.role_default = { 170, 205, 240, 255 },
		.ornament = BLUEPRINT_ACCENT,
		.ornament_soft = { 140, 202, 255, 120 },
		.cover_bg = BLUEPRINT_BODY,
		.cover_ink = BLUEPRINT_INK,
		.radius = 0.0f,
		.shadow_offset = 5.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void blueprint_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	if (!f.has_images && look.has_shadow)
	{
		float off = look.shadow_offset * f.px;
		s_rounded_rect(
			{ .x = f.rect.x + off * 0.55f, .y = f.rect.y + off, .width = f.rect.width, .height = f.rect.height },
			f.radius,
			look.shadow
		);
	}
	s_rounded_rect(f.rect, f.radius, f.body);
	rl::draw_rectangle_rec(f.title, f.title_fill);
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(6.0f * f.px),
			.y = f.title.y + f.title.height - 1.0f * f.px,
			.width = f.rect.width - (float)(12.0f * f.px),
			.height = 1.0f * f.px
		},
		look.ornament_soft
	);
	RLColor tick = look.ornament;
	for (int tx = 0; tx < 3; tx++)
	{
		float x = f.rect.x + (float)(12.0f * f.px) + (float)tx * (float)(8.0f * f.px);
		rl::draw_rectangle_rec(
			{
				.x = x,
				.y = f.rect.y + f.rect.height - (float)(8.0f * f.px),
				.width = 1.0f * f.px,
				.height = (float)(4.0f * f.px)
			},
			tick
		);
	}
	if (!f.has_images)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.5f) * f.px, f.border);
	}
}

fn void blueprint_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	if (f.open)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	float body_y  = f.rect.y + f.title.height;
	float body_h  = f.rect.height - f.title.height;
	float inset   = (float)(8.0f * f.px);
	float block_h = math::min((float)(24.0f * f.px), body_h * 0.4f);
	Rect block = {
		.x = f.rect.x + inset,
		.y = body_y + body_h - inset - block_h,
		.width = f.rect.width - inset * 2.0f,
		.height = block_h,
	};
	rl::draw_rectangle_lines_ex(block, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 170));
	rl::draw_line_ex(
		{ block.x + block.width * 0.55f, block.y },
		{ block.x + block.width * 0.55f, block.y + block.height },
		1.0f * f.px,
		theme::with_alpha(look.ornament_soft, 170)
	);
	float glyph_size = math::min((float)(28.0f * f.px), body_h - block_h - inset * 2.0f);
	*glyph = {
		.x = f.rect.x + inset + (float)(10.0f * f.px),
		.y = body_y + (float)(8.0f * f.px),
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook blueprint_folder_look(Theme* base, skin::FolderStyle shape)
{
	(void)base;
	FolderLook look = {
		.profile = StyleId.BLUEPRINT,
		.style = shape,
		.body = BLUEPRINT_BODY,
		.panel = BLUEPRINT_TITLE,
		.inset = { 10, 38, 80, 255 },
		.front = { 23, 74, 138, 255 },
		.border = BLUEPRINT_LINE,
		.text = BLUEPRINT_INK,
		.label = BLUEPRINT_TITLE,
		.label_text = BLUEPRINT_INK,
		.accent = BLUEPRINT_ACCENT,
		.shadow = { 0, 0, 0, 65 },
		.sheet = { 20, 68, 130, 255 },
		.highlight = { 180, 226, 255, 140 },
		.led = BLUEPRINT_ACCENT,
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
	if (m.collapsed) return;
	float len    = (float)(10.0f * m.px);
	float thick  = 2.0f * m.px;
	RLColor tick = m.look.accent;
	float x0     = m.bounds.x + (float)(8.0f * m.px);
	float y1     = m.bounds.y + m.bounds.height - (float)(8.0f * m.px);
	float x1     = m.bounds.x + m.bounds.width - (float)(8.0f * m.px);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x0, .y = y1 - len, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec({ .x = x1 - len, .y = y1 - thick, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = x1 - thick, .y = y1 - len, .width = thick, .height = len }, tick);
}

fn void blueprint_panel_ornament(Rect r, float radius, bool modal)
{
	(void)modal;
	Theme* t     = theme::current();
	RLColor tick = t.card_focus;
	float len    = 8.0f;
	float thick  = 2.0f;
	float off    = 5.0f;
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = len, .height = thick }, tick);
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = thick, .height = len }, tick);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - len, .y = r.y + r.height - off - thick, .width = len, .height = thick },
		tick
	);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - thick, .y = r.y + r.height - off - len, .width = thick, .height = len },
		tick
	);
	(void)radius;
}