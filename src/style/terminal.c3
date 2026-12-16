module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

const RLColor TERM_BODY   = { 8, 22, 13, 255 };
const RLColor TERM_TITLE  = { 18, 42, 26, 255 };
const RLColor TERM_INK    = { 146, 250, 176, 255 };
const RLColor TERM_LINE   = { 74, 214, 118, 255 };
const RLColor TERM_ACCENT = { 96, 244, 136, 255 };

fn void terminal_profile_theme(Theme* base, Theme* out)
{
	bool dark    = style_is_dark(base);
	RLColor tint = dark ? (RLColor) { 10, 24, 15, 255 } : (RLColor) { 214, 232, 220, 255 };
	float mix    = dark ? 0.55f : 0.30f;
	RLColor eff  = style_effective(theme::mix(base.panel_bg, tint, mix), base);
	RLColor accent = theme::ensure_contrast(
		dark ? (RLColor) { 74, 226, 122, 255 } : (RLColor) { 18, 112, 58, 255 },
		eff,
		3.0f
	);
	style_prepare_chrome(base, out, accent, tint, mix, mix, 0.35f, 255, 255);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor ink = theme::ensure_contrast(
		theme::mix(base.panel_text, dark ? (RLColor) { 132, 248, 164, 255 } : (RLColor) { 22, 64, 38, 255 }, 0.40f),
		eff_panel,
		4.5f
	);
	out.panel_text = ink;
	out.control_text = theme::ensure_contrast(ink, out.control_bg, 4.5f);
	out.list_text = ink;
	out.selection_text = theme::ensure_contrast(ink, out.panel_selected, 4.5f);
	out.header_text = theme::ensure_contrast(ink, eff_header, 4.5f);
	out.panel_header = theme::ensure_contrast(theme::mix(ink, accent, 0.25f), eff_panel, 4.5f);
	out.panel_border = theme::mix(out.panel_border, accent, 0.35f);
	out.control_border = theme::ensure_contrast(theme::mix(out.control_border, accent, 0.5f), out.control_bg, 1.8f);
}

fn StyleGeometry terminal_geometry()
{
	return {
		.panel_radius = 0.0f,
		.row_radius = 0.0f,
		.card_radius = 3.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = true,
		.field_border = true,
		.chip_border = true,
	};
}

fn void terminal_card_theme(Theme* base, Theme* out)
{
	style_prepare_content_theme(base, out, TERM_BODY, TERM_TITLE, TERM_LINE, TERM_INK, TERM_ACCENT);
	RLColor bg = TERM_BODY;
	out.syn_keyword = theme::ensure_contrast({ 196, 255, 214, 255 }, bg, 4.0f);
	out.syn_string = theme::ensure_contrast({ 132, 248, 168, 255 }, bg, 4.0f);
	out.syn_comment = theme::ensure_contrast({ 86, 160, 108, 255 }, bg, 4.0f);
	out.syn_number = theme::ensure_contrast({ 216, 255, 150, 255 }, bg, 4.0f);
	out.syn_type = theme::ensure_contrast({ 170, 255, 200, 255 }, bg, 4.0f);
	out.syn_function = theme::ensure_contrast({ 140, 245, 175, 255 }, bg, 4.0f);
	out.syn_constant = theme::ensure_contrast({ 205, 255, 160, 255 }, bg, 4.0f);
	out.syn_operator = theme::ensure_contrast({ 110, 220, 160, 255 }, bg, 4.0f);
	out.syn_punctuation = theme::ensure_contrast({ 98, 198, 126, 255 }, bg, 4.0f);
	out.syn_attribute = theme::ensure_contrast({ 190, 240, 170, 255 }, bg, 4.0f);
	out.syn_module = theme::ensure_contrast({ 150, 250, 190, 255 }, bg, 4.0f);
	out.syn_label = theme::ensure_contrast({ 160, 240, 200, 255 }, bg, 4.0f);
	out.syn_boolean = theme::ensure_contrast({ 205, 255, 160, 255 }, bg, 4.0f);
	out.syn_character = theme::ensure_contrast({ 132, 248, 168, 255 }, bg, 4.0f);
	out.syn_escape = theme::ensure_contrast({ 205, 255, 150, 255 }, bg, 4.0f);
	out.syn_parameter = theme::ensure_contrast({ 180, 244, 190, 255 }, bg, 4.0f);
	out.syn_property = theme::ensure_contrast({ 170, 255, 200, 255 }, bg, 4.0f);
	out.syn_builtin = theme::ensure_contrast({ 170, 255, 210, 255 }, bg, 4.0f);
	out.syn_macro = theme::ensure_contrast({ 210, 255, 175, 255 }, bg, 4.0f);
	out.syn_import = theme::ensure_contrast({ 150, 250, 170, 255 }, bg, 4.0f);
	out.syn_keyword_type = theme::ensure_contrast({ 186, 255, 190, 255 }, bg, 4.0f);
	out.syn_doc_comment = theme::ensure_contrast({ 102, 178, 122, 255 }, bg, 4.0f);
	out.diag_error = theme::ensure_contrast({ 255, 140, 130, 255 }, bg, 4.0f);
	out.diag_warning = theme::ensure_contrast({ 245, 210, 120, 255 }, bg, 4.0f);
	out.diag_info = theme::ensure_contrast({ 120, 230, 220, 255 }, bg, 4.0f);
	out.diag_hint = theme::ensure_contrast({ 100, 180, 130, 255 }, bg, 4.0f);
}

fn CardLook terminal_card_look(Theme* base)
{
	(void)base;
	return {
		.body = TERM_BODY,
		.title = TERM_TITLE,
		.border = theme::with_alpha(TERM_LINE, 215),
		.focus = TERM_ACCENT,
		.text = TERM_INK,
		.text_dim = { 86, 170, 110, 255 },
		.ui_text = { 196, 255, 212, 255 },
		.ui_hover = { 24, 58, 36, 255 },
		.ui_pressed = { 34, 86, 50, 255 },
		.accent = TERM_ACCENT,
		.dirty = { 236, 206, 112, 255 },
		.shadow = { 0, 0, 0, 70 },
		.role_secret = { 255, 196, 120, 255 },
		.role_image = { 120, 226, 246, 255 },
		.role_document = { 150, 230, 170, 255 },
		.role_config = { 205, 255, 132, 255 },
		.role_default = { 124, 242, 160, 255 },
		.ornament = { 86, 224, 124, 200 },
		.ornament_soft = { 60, 154, 90, 180 },
		.cover_bg = { 4, 14, 8, 255 },
		.cover_ink = TERM_INK,
		.radius = 3.0f,
		.shadow_offset = 5.0f,
		.has_shadow = true,
		.has_border = true,
		.has_spine = true,
	};
}

fn void terminal_card_frame(CardFrame* f)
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
		look.ornament
	);
	if (!f.has_images)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
	}
}

fn void terminal_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	if (f.open)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	Rect screen = {
		.x = f.rect.x + (float)(8.0f * f.px),
		.y = body_y + (float)(6.0f * f.px),
		.width = math::max(0.0f, f.rect.width - (float)(16.0f * f.px)),
		.height = math::max(0.0f, body_h - (float)(12.0f * f.px)),
	};
	s_rounded_rect(screen, 1.0f * f.px, look.cover_bg);
	for (float sy = screen.y + 4.0f * f.px; sy < screen.y + screen.height; sy += 4.0f * f.px)
	{
		rl::draw_rectangle_rec(
			{
				.x = screen.x + 2.0f * f.px,
				.y = sy,
				.width = math::max(0.0f, screen.width - 4.0f * f.px),
				.height = 1.0f * f.px
			},
			theme::with_alpha(look.accent, 14)
		);
	}
	float glyph_size = math::min((float)(30.0f * f.px), screen.height - (float)(12.0f * f.px));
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
	bool dark     = style_is_dark(base);
	RLColor body  = dark ? (RLColor) { 10, 24, 15, 255 } : (RLColor) { 218, 232, 222, 255 };
	RLColor panel = dark ? (RLColor) { 16, 38, 24, 255 } : (RLColor) { 200, 222, 206, 255 };
	RLColor inset = dark ? (RLColor) { 6, 16, 10, 255 } : (RLColor) { 186, 210, 192, 255 };
	RLColor front = dark ? (RLColor) { 18, 44, 28, 255 } : (RLColor) { 194, 218, 200, 255 };
	RLColor eff   = style_effective(body, base);
	FolderLook look = {
		.profile = StyleId.TERMINAL,
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = theme::ensure_contrast(
			dark ? (RLColor) { 74, 214, 118, 255 } : (RLColor) { 40, 112, 66, 255 },
			eff,
			1.8f
		),
		.text = theme::ensure_contrast(
			dark ? (RLColor) { 132, 248, 164, 255 } : (RLColor) { 18, 58, 32, 255 },
			eff,
			4.5f
		),
		.label = dark ? (RLColor) { 12, 30, 19, 255 } : (RLColor) { 228, 242, 232, 255 },
		.label_text = dark ? (RLColor) { 132, 248, 164, 255 } : (RLColor) { 18, 58, 32, 255 },
		.accent = theme::ensure_contrast(dark ? TERM_ACCENT : (RLColor) { 20, 124, 68, 255 }, eff, 3.0f),
		.shadow = { 0, 0, 0, 70 },
		.sheet = inset,
		.highlight = dark ? (RLColor) { 86, 224, 124, 60 } : (RLColor) { 40, 112, 66, 60 },
		.led = dark ? TERM_ACCENT : (RLColor) { 20, 124, 68, 255 },
		.radius = 0.0f,
		.wall = 12.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = false,
		.blueprint = false,
		.terminal = true,
		.minimal = false,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void terminal_folder_motif(FolderMotif* m)
{
	if (m.front) return;
	for (int scan = 0; scan < 4; scan++)
	{
		float y = m.body.y + (float)(18.0f * m.px + (float)scan * 18.0f * m.px);
		if (y > m.bounds.y + m.bounds.height - (float)(26.0f * m.px)) break;
		rl::draw_rectangle_rec(
			{
				.x = m.body.x + (float)(8.0f * m.px),
				.y = y,
				.width = math::max(0.0f, m.body.width - (float)(16.0f * m.px)),
				.height = 1.0f * m.px,
			},
			theme::with_alpha(m.look.accent, 22)
		);
	}
}

fn void terminal_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t     = theme::current();
	RLColor mark = t.card_focus;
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