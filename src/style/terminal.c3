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
const RLColor TERM_AMBER  = { 244, 208, 104, 255 };

fn void terminal_profile_theme(Theme* base, Theme* out)
{
	bool dark              = style_is_dark(base);
	RLColor ink_tint       = dark ? (RLColor) { 146, 248, 178, 255 } : (RLColor) { 20, 64, 38, 255 };
	RLColor tint           = dark ? (RLColor) { 8, 24, 14, 255 } : (RLColor) { 212, 232, 218, 255 };
	float surface_mix      = dark ? 0.58f : 0.34f;
	float header_mix       = dark ? 0.52f : 0.30f;
	RLColor eff_base_panel = style_effective(base.panel_bg, base);
	RLColor accent = theme::ensure_contrast(
		dark ? (RLColor) { 84, 230, 128, 255 } : (RLColor) { 22, 118, 62, 255 },
		eff_base_panel,
		3.0f
	);
	style_prepare_chrome(base, out, accent, tint, surface_mix, header_mix, 0.48f, 255, 255);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_alt    = style_effective(out.panel_bg_alt, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	RLColor ink        = theme::ensure_contrast(theme::mix(base.panel_text, ink_tint, 0.42f), eff_panel, 4.5f);
	ink = theme::ensure_contrast(ink, eff_alt, 4.5f);
	RLColor dim_seed = theme::mix(
		base.panel_dim,
		dark ? (RLColor) { 100, 186, 122, 255 } : (RLColor) { 46, 92, 62, 255 },
		0.35f
	);
	RLColor dim = theme::ensure_contrast(dim_seed, eff_panel, 3.2f);
	dim = theme::ensure_contrast(dim, eff_alt, 3.2f);
	RLColor line = theme::ensure_contrast(theme::mix(out.panel_border, accent, 0.42f), eff_panel, 1.8f);
	out.panel_field = theme::blend(theme::mix(base.panel_field, tint, surface_mix * 0.35f), eff_panel);
	out.panel_bg_alt = theme::with_alpha(theme::mix(base.panel_bg_alt, tint, surface_mix * 0.55f), 255);
	out.control_bg = out.panel_field;
	RLColor eff_control = style_effective(out.control_bg, base);
	out.control_hover = theme::mix(out.control_bg, accent, dark ? 0.14f : 0.10f);
	out.control_pressed = theme::mix(out.control_bg, accent, dark ? 0.30f : 0.22f);
	out.control_selected = theme::mix(out.control_bg, accent, dark ? 0.28f : 0.20f);
	out.control_toggled = theme::mix(out.control_bg, accent, dark ? 0.20f : 0.14f);
	out.control_disabled = theme::mix(out.panel_bg_alt, eff_panel, 0.50f);
	RLColor field_line = theme::ensure_contrast(theme::mix(line, accent, 0.20f), eff_control, 1.8f);
	out.panel_selected = out.control_selected;
	out.list_selected = out.panel_selected;
	out.list_hover = theme::mix(eff_panel, ink, 0.08f);
	out.chip_bg = theme::mix(out.panel_bg_alt, accent, dark ? 0.12f : 0.08f);
	out.findbar_chip = out.chip_bg;
	out.panel_text = ink;
	out.panel_dim = dim;
	out.panel_disabled = theme::ensure_contrast(dim, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(ink, accent, 0.28f), eff_panel, 4.5f);
	out.panel_caret = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.panel_match = theme::ensure_contrast(
		theme::mix(base.panel_match, dark ? TERM_AMBER : (RLColor) { 146, 112, 20, 255 }, 0.35f),
		eff_panel,
		3.0f
	);
	out.icon_tint = ink;
	out.control_text = theme::ensure_contrast(ink, eff_control, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, out.control_hover, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, out.control_pressed, 4.5f);
	out.control_text = theme::ensure_contrast(out.control_text, out.chip_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, eff_control, 2.5f);
	out.selection_text = theme::ensure_contrast(ink, out.panel_selected, 4.5f);
	out.list_text = ink;
	out.list_text_disabled = out.panel_disabled;
	out.header_text = theme::ensure_contrast(theme::mix(ink, accent, 0.22f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(theme::mix(base.topbar_text, ink, 0.55f), eff_topbar, 4.5f);
	out.topbar_button = theme::mix(eff_topbar, accent, dark ? 0.10f : 0.06f);
	out.topbar_hover = theme::mix(out.topbar_button, accent, dark ? 0.26f : 0.18f);
	out.topbar_text = theme::ensure_contrast(out.topbar_text, out.topbar_hover, 4.5f);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, accent, 0.35f), eff_topbar, 4.5f);
	out.topbar_disabled = theme::ensure_contrast(theme::mix(base.topbar_disabled, dim, 0.50f), eff_topbar, 3.0f);
	out.topbar_error = theme::ensure_contrast(base.topbar_error, eff_topbar, 3.5f);
	out.topbar_warning = theme::ensure_contrast(base.topbar_warning, eff_topbar, 3.5f);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_border = line;
	out.header_border = line;
	out.topbar_border = line;
	out.tooltip_border = line;
	out.control_border = field_line;
	out.separator = theme::mix(line, accent, 0.25f);
	out.tooltip_text = theme::ensure_contrast(out.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = out.selection_text;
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
	out.card_body = TERM_BODY;
	out.card_title = TERM_TITLE;
	out.card_border = theme::ensure_contrast(TERM_LINE, bg, 3.0f);
	out.card_dirty = theme::ensure_contrast(TERM_AMBER, TERM_TITLE, 4.5f);
	out.syn_keyword = theme::ensure_contrast({ 210, 255, 224, 255 }, bg, 4.0f);
	out.syn_string = theme::ensure_contrast({ 142, 244, 172, 255 }, bg, 4.0f);
	out.syn_comment = theme::ensure_contrast({ 96, 168, 116, 255 }, bg, 4.0f);
	out.syn_number = theme::ensure_contrast({ 228, 250, 156, 255 }, bg, 4.0f);
	out.syn_type = theme::ensure_contrast({ 186, 255, 204, 255 }, bg, 4.0f);
	out.syn_function = theme::ensure_contrast({ 154, 246, 184, 255 }, bg, 4.0f);
	out.syn_constant = theme::ensure_contrast({ 218, 255, 166, 255 }, bg, 4.0f);
	out.syn_operator = theme::ensure_contrast({ 124, 226, 168, 255 }, bg, 4.0f);
	out.syn_punctuation = theme::ensure_contrast({ 104, 190, 132, 255 }, bg, 4.0f);
	out.syn_attribute = theme::ensure_contrast({ 196, 246, 178, 255 }, bg, 4.0f);
	out.syn_module = theme::ensure_contrast({ 160, 250, 196, 255 }, bg, 4.0f);
	out.syn_label = theme::ensure_contrast({ 174, 244, 206, 255 }, bg, 4.0f);
	out.syn_boolean = theme::ensure_contrast({ 224, 255, 164, 255 }, bg, 4.0f);
	out.syn_character = theme::ensure_contrast({ 142, 244, 172, 255 }, bg, 4.0f);
	out.syn_escape = theme::ensure_contrast({ 224, 250, 150, 255 }, bg, 4.0f);
	out.syn_parameter = theme::ensure_contrast({ 190, 246, 202, 255 }, bg, 4.0f);
	out.syn_property = theme::ensure_contrast({ 186, 255, 204, 255 }, bg, 4.0f);
	out.syn_builtin = theme::ensure_contrast({ 180, 255, 214, 255 }, bg, 4.0f);
	out.syn_macro = theme::ensure_contrast({ 220, 255, 184, 255 }, bg, 4.0f);
	out.syn_import = theme::ensure_contrast({ 160, 250, 180, 255 }, bg, 4.0f);
	out.syn_keyword_type = theme::ensure_contrast({ 196, 255, 196, 255 }, bg, 4.0f);
	out.syn_doc_comment = theme::ensure_contrast({ 108, 182, 126, 255 }, bg, 4.0f);
	out.diag_error = theme::ensure_contrast({ 255, 150, 138, 255 }, bg, 4.0f);
	out.diag_warning = theme::ensure_contrast({ 250, 214, 124, 255 }, bg, 4.0f);
	out.diag_info = theme::ensure_contrast({ 132, 234, 222, 255 }, bg, 4.0f);
	out.diag_hint = theme::ensure_contrast({ 108, 190, 136, 255 }, bg, 4.0f);
}

fn CardLook terminal_card_look(Theme* base)
{
	(void)base;
	RLColor bg         = TERM_BODY;
	RLColor title      = TERM_TITLE;
	RLColor ink        = theme::ensure_contrast(TERM_INK, bg, 4.5f);
	RLColor accent     = theme::ensure_contrast(TERM_ACCENT, bg, 3.0f);
	RLColor border     = theme::ensure_contrast(TERM_LINE, bg, 3.0f);
	RLColor ui_hover   = theme::mix(title, accent, 0.16f);
	RLColor ui_pressed = theme::mix(title, accent, 0.28f);
	RLColor ui_text    = theme::ensure_contrast({ 198, 255, 214, 255 }, title, 4.5f);
	ui_text = theme::ensure_contrast(ui_text, ui_hover, 4.5f);
	ui_text = theme::ensure_contrast(ui_text, ui_pressed, 4.5f);
	return {
		.body = bg,
		.title = title,
		.border = theme::with_alpha(border, 225),
		.focus = accent,
		.text = ink,
		.text_dim = theme::ensure_contrast({ 96, 178, 118, 255 }, bg, 3.2f),
		.ui_text = ui_text,
		.ui_hover = ui_hover,
		.ui_pressed = ui_pressed,
		.accent = accent,
		.dirty = theme::ensure_contrast(TERM_AMBER, title, 4.5f),
		.shadow = { 0, 0, 0, 75 },
		.role_secret = theme::ensure_contrast({ 255, 198, 122, 255 }, bg, 4.0f),
		.role_image = theme::ensure_contrast({ 124, 228, 248, 255 }, bg, 4.0f),
		.role_document = theme::ensure_contrast({ 154, 234, 176, 255 }, bg, 4.0f),
		.role_config = theme::ensure_contrast({ 212, 255, 140, 255 }, bg, 4.0f),
		.role_default = theme::ensure_contrast({ 132, 244, 168, 255 }, bg, 4.0f),
		.ornament = theme::with_alpha(accent, 200),
		.ornament_soft = theme::with_alpha(accent, 110),
		.cover_bg = { 3, 12, 7, 255 },
		.cover_ink = ink,
		.radius = 3.0f,
		.shadow_offset = 4.0f,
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
	s_rounded_top(f.title, f.radius, f.title_fill);
	if (!f.has_images)
	{
		s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
	}
}

fn void terminal_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { 0, 0, 0, 0 };
	*draw_glyph = false;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 0.0f) return;
	float inset_x = (float)(6.0f * f.px);
	float inset_y = (float)(5.0f * f.px);
	Rect screen = {
		.x = f.rect.x + inset_x,
		.y = body_y + inset_y,
		.width = math::max(0.0f, f.rect.width - inset_x * 2.0f),
		.height = math::max(0.0f, body_h - inset_y * 2.0f),
	};
	if (screen.width <= 2.0f || screen.height <= 2.0f) return;
	if (f.open)
	{
		s_rounded_rect(screen, 1.0f * f.px, look.cover_bg);
		return;
	}
	s_rounded_rect(screen, 2.0f * f.px, look.cover_bg);
	s_rounded_rect_lines(screen, 2.0f * f.px, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 150));
	int scan = 0;
	for (float sy = screen.y + 5.0f * f.px; sy < screen.y + screen.height - 1.0f * f.px && scan < 24; sy += 6.0f * f.px)
	{
		rl::draw_rectangle_rec(
			{
				.x = screen.x + 2.0f * f.px,
				.y = sy,
				.width = math::max(0.0f, screen.width - 4.0f * f.px),
				.height = 1.0f * f.px,
			},
			theme::with_alpha(look.accent, 10)
		);
		scan++;
	}
	float glyph_size = math::min((float)(30.0f * f.px), screen.height - (float)(12.0f * f.px));
	if (glyph_size <= 0.0f) return;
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
	RLColor body  = dark ? (RLColor) { 10, 24, 15, 255 } : (RLColor) { 216, 234, 222, 255 };
	RLColor panel = dark ? (RLColor) { 16, 38, 24, 255 } : (RLColor) { 198, 222, 204, 255 };
	RLColor inset = dark ? (RLColor) { 5, 15, 9, 255 } : (RLColor) { 186, 210, 192, 255 };
	RLColor front = dark ? (RLColor) { 14, 34, 21, 255 } : (RLColor) { 190, 216, 196, 255 };
	RLColor label = dark ? (RLColor) { 10, 28, 17, 255 } : (RLColor) { 230, 244, 232, 255 };
	if (shape == skin::FolderStyle.TRAY)
	{
		if (dark)
		{
			body = theme::mix(body, (RLColor) { 2, 10, 5, 255 }, 0.14f);
			panel = theme::mix(panel, (RLColor) { 4, 14, 8, 255 }, 0.12f);
			inset = theme::mix(inset, (RLColor) { 1, 6, 3, 255 }, 0.12f);
			front = theme::mix(front, (RLColor) { 4, 14, 8, 255 }, 0.12f);
		}
		else
		{
			body = theme::mix(body, (RLColor) { 176, 202, 182, 255 }, 0.24f);
			panel = theme::mix(panel, (RLColor) { 164, 192, 172, 255 }, 0.22f);
			inset = theme::mix(inset, (RLColor) { 158, 186, 166, 255 }, 0.22f);
			front = theme::mix(front, (RLColor) { 170, 196, 178, 255 }, 0.22f);
		}
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		if (dark)
		{
			body = theme::mix(body, (RLColor) { 18, 42, 27, 255 }, 0.22f);
			panel = theme::mix(panel, (RLColor) { 28, 58, 38, 255 }, 0.22f);
			inset = theme::mix(inset, (RLColor) { 12, 30, 20, 255 }, 0.18f);
			front = theme::mix(front, (RLColor) { 24, 52, 34, 255 }, 0.20f);
		}
		else
		{
			body = theme::mix(body, (RLColor) { 230, 244, 234, 255 }, 0.34f);
			panel = theme::mix(panel, (RLColor) { 214, 234, 220, 255 }, 0.30f);
			inset = theme::mix(inset, (RLColor) { 204, 226, 210, 255 }, 0.26f);
			front = theme::mix(front, (RLColor) { 210, 232, 216, 255 }, 0.30f);
		}
	}
	RLColor eff_body    = style_effective(body, base);
	RLColor eff_panel   = style_effective(panel, base);
	RLColor eff_label   = style_effective(label, base);
	RLColor line_seed   = dark ? (RLColor) { 72, 204, 112, 255 } : (RLColor) { 44, 116, 70, 255 };
	RLColor text_seed   = dark ? (RLColor) { 136, 248, 168, 255 } : (RLColor) { 18, 58, 32, 255 };
	RLColor label_seed  = dark ? (RLColor) { 150, 250, 180, 255 } : (RLColor) { 18, 58, 32, 255 };
	RLColor accent_seed = dark ? TERM_ACCENT : (RLColor) { 20, 124, 68, 255 };
	FolderLook look = {
		.profile = StyleId.TERMINAL,
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = theme::ensure_contrast(line_seed, eff_body, 1.8f),
		.text = theme::ensure_contrast(text_seed, eff_panel, 4.5f),
		.label = label,
		.label_text = theme::ensure_contrast(label_seed, eff_label, 4.5f),
		.accent = theme::ensure_contrast(accent_seed, eff_body, 3.0f),
		.shadow = dark ? (RLColor) { 0, 0, 0, 70 } : (RLColor) { 0, 0, 0, 55 },
		.sheet = inset,
		.highlight = dark ? theme::with_alpha(accent_seed, 60) : theme::with_alpha((RLColor) { 40, 112, 66, 255 }, 60),
		.led = theme::ensure_contrast(accent_seed, eff_body, 3.0f),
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
	if (m.front || m.with_images) return;
	FolderLook* look = &m.look;
	float px         = m.px;
	Rect area        = m.well;
	if (area.width <= 4.0f || area.height <= 4.0f)
	{
		area = m.body;
	}
	if (area.width <= 4.0f || area.height <= 4.0f) return;
	if (!m.collapsed && area.width > (float)(32.0f * px) && area.height > (float)(20.0f * px))
	{
		float step    = (float)(14.0f * px);
		float inset_x = (float)(6.0f * px);
		float y_end   = area.y + area.height - (float)(8.0f * px);
		int lines     = 0;
		for (float y = area.y + (float)(10.0f * px); y < y_end && lines < 5; y += step)
		{
			rl::draw_rectangle_rec(
				{
					.x = area.x + inset_x,
					.y = y,
					.width = math::max(0.0f, area.width - inset_x * 2.0f),
					.height = 1.0f * px,
				},
				theme::with_alpha(look.accent, 14)
			);
			lines++;
		}
	}
	float led = (float)(3.0f * px);
	if (led < 1.0f) led = 1.0f;
	float led_x = m.bounds.x + (float)(8.0f * px);
	float led_y = m.bounds.y + m.bounds.height - (float)(8.0f * px) - led;
	if (led_x + led <= m.bounds.x + m.bounds.width && led_y >= m.bounds.y)
	{
		rl::draw_rectangle_rec({ .x = led_x, .y = led_y, .width = led, .height = led }, look.led);
	}
}

fn void terminal_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t     = theme::current();
	RLColor mark = theme::with_alpha(t.card_focus, 220);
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