module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

const RLColor PAPER_BODY   = { 243, 234, 212, 255 };
const RLColor PAPER_TITLE  = { 231, 219, 191, 255 };
const RLColor PAPER_INK    = { 48, 39, 31, 255 };
const RLColor PAPER_RED    = { 164, 66, 46, 255 };
const RLColor PAPER_BORDER = { 148, 126, 96, 255 };

fn void paper_profile_theme(Theme* base, Theme* out)
{
	RLColor eff    = style_effective(base.panel_bg, base);
	RLColor accent = theme::ensure_contrast(theme::mix(base.card_focus, PAPER_RED, 0.55f), eff, 3.0f);
	style_prepare_chrome(base, out, accent, (RLColor) { 232, 220, 196, 255 }, 0.05f, 0.07f, 0.16f, 255, 255);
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
	style_prepare_content_theme(base, out, PAPER_BODY, PAPER_TITLE, PAPER_BORDER, PAPER_INK, PAPER_RED);
}

fn CardLook paper_card_look(Theme* base)
{
	RLColor accent = theme::ensure_contrast(PAPER_RED, PAPER_BODY, 3.0f);
	(void)base;
	return {
		.body = PAPER_BODY,
		.title = PAPER_TITLE,
		.border = PAPER_BORDER,
		.focus = accent,
		.text = PAPER_INK,
		.text_dim = { 112, 100, 82, 255 },
		.ui_text = accent,
		.ui_hover = { 214, 198, 166, 255 },
		.ui_pressed = { 196, 174, 136, 255 },
		.accent = accent,
		.dirty = { 174, 74, 48, 255 },
		.shadow = { 0, 0, 0, 90 },
		.role_secret = { 154, 48, 38, 255 },
		.role_image = { 36, 106, 120, 255 },
		.role_document = { 100, 76, 24, 255 },
		.role_config = { 148, 98, 20, 255 },
		.role_default = { 92, 84, 76, 255 },
		.ornament = accent,
		.ornament_soft = { 158, 176, 188, 170 },
		.cover_bg = PAPER_BODY,
		.cover_ink = PAPER_INK,
		.radius = 3.0f,
		.shadow_offset = 5.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void paper_card_frame(CardFrame* f)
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
	s_rounded_top(f.title, f.radius, f.title_fill);
	rl::draw_rectangle_rec(
		{ .x = f.rect.x, .y = f.title.y + f.title.height - 2.0f * f.px, .width = f.rect.width, .height = 2.0f * f.px },
		theme::with_alpha(look.ornament, 210)
	);
	Rect tape = {
		.x = f.rect.x + f.rect.width * 0.5f - (float)(29.0f * f.px),
		.y = f.rect.y - (float)(5.0f * f.px),
		.width = (float)(58.0f * f.px),
		.height = (float)(14.0f * f.px),
	};
	s_rounded_rect(tape, 1.0f * f.px, { 214, 194, 150, 170 });
	s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
}

fn void paper_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { 0, 0, 0, 0 };
	*draw_glyph = false;
	if (f.open) return;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	float top    = body_y + (float)(12.0f * f.px);
	float bottom = f.rect.y + f.rect.height - (float)(10.0f * f.px);
	float gap    = math::max((float)(10.0f * f.px), (float)(16.0f * f.px));
	for (float y = top; y < bottom; y += gap)
	{
		rl::draw_line_ex(
			{ f.rect.x + (float)(14.0f * f.px), y },
			{ f.rect.x + f.rect.width - (float)(14.0f * f.px), y },
			1.0f * f.px,
			theme::with_alpha(look.ornament_soft, 170)
		);
	}
	rl::draw_line_ex(
		{ f.rect.x + (float)(26.0f * f.px), top },
		{ f.rect.x + (float)(26.0f * f.px), bottom },
		1.0f * f.px,
		theme::with_alpha(look.ornament, 170)
	);
	float ear = (float)(20.0f * f.px);
	rl::draw_triangle(
		{ f.rect.x + f.rect.width - ear, f.rect.y + f.rect.height },
		{ f.rect.x + f.rect.width, f.rect.y + f.rect.height - ear },
		{ f.rect.x + f.rect.width, f.rect.y + f.rect.height },
		{ 222, 208, 178, 255 }
	);
	if (f.role == 4)
	{
		RLColor seal = look.role_secret;
		float cx     = f.rect.x + f.rect.width * 0.5f;
		float cy     = body_y + body_h * 0.58f;
		rl::draw_circle_v({ cx, cy }, (float)(15.0f * f.px), seal);
		rl::draw_circle_lines_v({ cx, cy }, (float)(11.0f * f.px), { 236, 206, 172, 255 });
		rl::draw_line_ex(
			{ f.rect.x + (float)(12.0f * f.px), body_y + body_h * 0.24f },
			{ cx, cy - (float)(8.0f * f.px) },
			1.0f * f.px,
			{ 138, 78, 62, 170 }
		);
		rl::draw_line_ex(
			{ f.rect.x + f.rect.width - (float)(12.0f * f.px), body_y + body_h * 0.24f },
			{ cx, cy - (float)(8.0f * f.px) },
			1.0f * f.px,
			{ 138, 78, 62, 170 }
		);
		return;
	}
	if (f.role == 2)
	{
		Rect frame = {
			.x = f.rect.x + (float)(12.0f * f.px),
			.y = body_y + (float)(8.0f * f.px),
			.width = f.rect.width - (float)(24.0f * f.px),
			.height = body_h - (float)(18.0f * f.px),
		};
		rl::draw_rectangle_lines_ex(frame, 2.0f * f.px, { 232, 224, 206, 255 });
		rl::draw_triangle(
			{ frame.x + frame.width * 0.14f, frame.y + frame.height * 0.78f },
			{ frame.x + frame.width * 0.42f, frame.y + frame.height * 0.34f },
			{ frame.x + frame.width * 0.70f, frame.y + frame.height * 0.78f },
			{ 118, 144, 156, 180 }
		);
		return;
	}
	if (f.role == 3)
	{
		float size = (float)(16.0f * f.px);
		rl::draw_triangle(
			{ f.rect.x + f.rect.width - size * 2.0f, body_y },
			{ f.rect.x + f.rect.width, body_y },
			{ f.rect.x + f.rect.width, body_y + size * 2.0f },
			{ 164, 112, 42, 220 }
		);
		return;
	}
	float glyph_size = math::min((float)(28.0f * f.px), body_h - (float)(14.0f * f.px));
	*glyph = {
		.x = f.rect.x + f.rect.width - glyph_size - (float)(14.0f * f.px),
		.y = body_y + (body_h - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook paper_folder_look(Theme* base, skin::FolderStyle shape)
{
	FolderLook look = {
		.profile = StyleId.PAPER,
		.style = shape,
		.body = { 203, 174, 122, 255 },
		.panel = { 186, 153, 100, 255 },
		.inset = { 164, 132, 86, 255 },
		.front = { 218, 190, 140, 255 },
		.border = { 112, 83, 44, 255 },
		.text = { 48, 36, 24, 255 },
		.label = { 245, 238, 219, 255 },
		.label_text = { 48, 36, 24, 255 },
		.accent = PAPER_RED,
		.shadow = { 0, 0, 0, 90 },
		.sheet = { 236, 226, 204, 220 },
		.highlight = { 238, 222, 190, 80 },
		.led = PAPER_RED,
		.radius = 3.0f,
		.wall = 10.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = true,
		.glass = false,
		.clay = false,
		.blueprint = false,
		.terminal = false,
		.minimal = false,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	if (shape == skin::FolderStyle.TRAY)
	{
		look.body = { 92, 68, 46, 255 };
		look.panel = { 118, 88, 56, 255 };
		look.inset = { 67, 49, 33, 255 };
		look.front = { 138, 103, 64, 255 };
		look.border = { 48, 34, 22, 255 };
		look.text = { 238, 222, 190, 255 };
		look.label = { 224, 204, 164, 255 };
		look.label_text = { 44, 30, 18, 255 };
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		look.body = { 172, 132, 86, 255 };
		look.panel = { 154, 115, 71, 255 };
		look.inset = { 112, 83, 52, 255 };
		look.front = { 184, 143, 94, 255 };
		look.border = { 86, 61, 36, 255 };
		look.text = { 48, 35, 23, 255 };
		look.label = { 241, 231, 208, 255 };
		look.label_text = { 48, 35, 23, 255 };
	}
	look.accent = theme::ensure_contrast(PAPER_RED, style_effective(look.body, base), 3.0f);
	return look;
}

fn void paper_folder_motif(FolderMotif* m)
{
	FolderLook* look = &m.look;
	RLColor line     = theme::with_alpha(look.border, 80);
	if (m.front)
	{
		rl::draw_line_ex(
			{ m.bounds.x + (float)(16.0f * m.px), m.bounds.y + m.bounds.height - (float)(19.0f * m.px) },
			{
				m.bounds.x + m.bounds.width - (float)(16.0f * m.px),
				m.bounds.y + m.bounds.height - (float)(19.0f * m.px),
			},
			1.0f * m.px,
			line
		);
		return;
	}
	float sheet_w = (float)(34.0f * m.px);
	int count     = m.collapsed ? 2 : 3;
	for (int s = 0; s < count; s++)
	{
		Rect page = {
			.x = m.bounds.x + m.bounds.width - (float)(22.0f * m.px) - (float)(s + 1) * sheet_w,
			.y = m.bounds.y + m.bounds.height - (float)(44.0f * m.px) - (float)s * (float)(5.0f * m.px),
			.width = sheet_w,
			.height = (float)(28.0f * m.px),
		};
		if (m.collapsed && s == 0) page.y -= (float)(18.0f * m.px);
		s_rounded_rect(page, math::min(m.radius, (float)(2.0f * m.px)), look.sheet);
	}
}

fn void paper_panel_ornament(Rect r, float radius, bool modal)
{
	(void)modal;
	Theme* t = theme::current();
	rl::draw_rectangle_rec(
		{
			.x = r.x + radius + 4.0f,
			.y = r.y + 3.0f,
			.width = math::max(0.0f, r.width - radius * 2.0f - 8.0f),
			.height = 1.0f,
		},
		theme::with_alpha(t.panel_border, 70)
	);
}