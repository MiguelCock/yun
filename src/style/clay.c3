module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

const RLColor CLAY_BODY   = { 218, 220, 230, 255 };
const RLColor CLAY_TITLE  = { 228, 230, 240, 255 };
const RLColor CLAY_INK    = { 48, 52, 66, 255 };
const RLColor CLAY_WELL   = { 202, 205, 218, 255 };
const RLColor CLAY_ACCENT = { 72, 104, 224, 255 };

fn void clay_profile_theme(Theme* base, Theme* out)
{
	RLColor eff    = style_effective(base.panel_bg, base);
	RLColor accent = theme::ensure_contrast(theme::mix(base.card_focus, CLAY_ACCENT, 0.35f), eff, 3.0f);
	style_prepare_chrome(base, out, accent, base.panel_bg, 0.0f, 0.0f, 0.15f, 255, 255);
}

fn StyleGeometry clay_geometry()
{
	return {
		.panel_radius = 18.0f,
		.row_radius = 12.0f,
		.card_radius = 22.0f,
		.panel_border_width = 1.0f,
		.panel_border = false,
		.control_border = false,
		.field_border = false,
		.chip_border = false,
	};
}

fn void clay_card_theme(Theme* base, Theme* out)
{
	RLColor accent = theme::ensure_contrast(CLAY_ACCENT, CLAY_BODY, 3.0f);
	style_prepare_content_theme(base, out, CLAY_BODY, CLAY_TITLE, CLAY_WELL, CLAY_INK, accent);
}

fn CardLook clay_card_look(Theme* base)
{
	(void)base;
	RLColor accent = theme::ensure_contrast(CLAY_ACCENT, CLAY_BODY, 3.0f);
	return {
		.body = CLAY_BODY,
		.title = CLAY_TITLE,
		.border = CLAY_WELL,
		.focus = accent,
		.text = CLAY_INK,
		.text_dim = { 112, 116, 136, 255 },
		.ui_text = accent,
		.ui_hover = { 205, 209, 224, 255 },
		.ui_pressed = { 184, 190, 210, 255 },
		.accent = accent,
		.dirty = { 170, 62, 70, 255 },
		.shadow = { 8, 10, 18, 105 },
		.role_secret = { 154, 58, 80, 255 },
		.role_image = { 32, 104, 122, 255 },
		.role_document = { 96, 78, 32, 255 },
		.role_config = { 148, 96, 24, 255 },
		.role_default = { 88, 84, 92, 255 },
		.ornament = { 255, 255, 255, 120 },
		.ornament_soft = { 84, 90, 112, 60 },
		.cover_bg = CLAY_WELL,
		.cover_ink = CLAY_INK,
		.radius = 22.0f,
		.shadow_offset = 8.0f,
		.has_shadow = true,
		.has_border = false,
		.has_spine = true,
	};
}

fn void clay_card_frame(CardFrame* f)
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
		RLColor glint = { 255, 255, 255, 45 };
		s_rounded_rect(
			{
				.x = f.rect.x - off * 0.40f,
				.y = f.rect.y - off * 0.40f,
				.width = f.rect.width,
				.height = f.rect.height
			},
			f.radius,
			glint
		);
	}
	s_rounded_rect(f.rect, f.radius, f.body);
	Rect pill = {
		.x = f.rect.x + (float)(8.0f * f.px),
		.y = f.rect.y + (float)(6.0f * f.px),
		.width = math::max(0.0f, f.rect.width - (float)(16.0f * f.px)),
		.height = math::max(0.0f, f.title.height - (float)(10.0f * f.px)),
	};
	float pill_radius = math::min(f.radius * 0.75f, (float)(14.0f * f.px));
	s_rounded_rect(pill, pill_radius, f.title_fill);
	s_rounded_rect_lines(
		{ .x = pill.x + 1.0f, .y = pill.y + 1.0f, .width = pill.width - 2.0f, .height = pill.height - 2.0f },
		math::max(0.0f, pill_radius - 1.0f),
		1.0f * f.px,
		theme::with_alpha(look.ornament, 90)
	);
}

fn void clay_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	float inset_x = (float)(9.0f * f.px);
	float top_y   = f.rect.y + f.title.height + (float)(4.0f * f.px);
	float inset_h = f.rect.height - f.title.height - (float)(11.0f * f.px);
	if (inset_h <= 0.0f)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	Rect well = {
		.x = f.rect.x + inset_x,
		.y = top_y,
		.width = math::max(0.0f, f.rect.width - inset_x * 2.0f),
		.height = inset_h,
	};
	float well_radius = math::max(0.0f, f.radius - (float)(8.0f * f.px));
	s_rounded_rect(well, well_radius, look.cover_bg);
	rl::draw_rectangle_rec(
		{
			.x = well.x + well_radius * 0.4f,
			.y = well.y + 1.0f * f.px,
			.width = math::max(0.0f, well.width - well_radius * 0.8f),
			.height = 2.0f * f.px,
		},
		look.ornament_soft
	);
	if (f.open)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	float glyph_size = math::min((float)(34.0f * f.px), well.height * 0.7f);
	*glyph = {
		.x = well.x + (float)(14.0f * f.px),
		.y = well.y + (well.height - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn FolderLook clay_folder_look(Theme* base, skin::FolderStyle shape)
{
	(void)base;
	FolderLook look = {
		.profile = StyleId.CLAY,
		.style = shape,
		.body = CLAY_BODY,
		.panel = CLAY_TITLE,
		.inset = CLAY_WELL,
		.front = { 224, 226, 237, 255 },
		.border = { 255, 255, 255, 80 },
		.text = CLAY_INK,
		.label = { 238, 240, 248, 255 },
		.label_text = CLAY_INK,
		.accent = CLAY_ACCENT,
		.shadow = { 8, 10, 18, 105 },
		.sheet = CLAY_WELL,
		.highlight = { 255, 255, 255, 120 },
		.led = CLAY_ACCENT,
		.radius = 22.0f,
		.wall = 14.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = true,
		.blueprint = false,
		.terminal = false,
		.minimal = false,
		.border_enabled = false,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void clay_folder_motif(FolderMotif* m)
{
	if (m.collapsed && m.body.height < m.radius) return;
	float inset = 4.0f * m.px;
	rl::draw_rectangle_rec(
		{
			.x = m.bounds.x + m.radius + inset,
			.y = m.bounds.y + 3.0f * m.px,
			.width = math::max(0.0f, m.bounds.width - m.radius * 2.0f - inset * 2.0f),
			.height = 2.0f * m.px,
		},
		theme::with_alpha(m.look.highlight, 105)
	);
}

fn void clay_panel_ornament(Rect r, float radius, bool modal)
{
	(void)modal;
	Theme* t = theme::current();
	rl::draw_rectangle_rec(
		{
			.x = r.x + radius + 4.0f,
			.y = r.y + 3.0f,
			.width = math::max(0.0f, r.width - radius * 2.0f - 8.0f),
			.height = 2.0f,
		},
		theme::with_alpha(t.panel_text, 32)
	);
}