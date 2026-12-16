module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;

int g_chrome_theme_index            = -1;
skin::StyleProfile g_chrome_profile =  skin::StyleProfile.MINIMAL;
bool g_chrome_valid;
Theme g_chrome;

int g_card_theme_index             = -1;
skin::CardStyle g_card_theme_style =  skin::CardStyle.FLAT;
bool g_card_theme_valid;
Theme g_card_theme;

int g_card_look_theme_index       = -1;
skin::CardStyle g_card_look_style =  skin::CardStyle.FLAT;
bool g_card_look_valid;
CardLook g_card_look;

int g_folder_look_theme_index       = -1;
skin::StyleProfile g_folder_profile =  skin::StyleProfile.MINIMAL;
skin::FolderStyle g_folder_shape    =  skin::FolderStyle.CLASSIC;
bool g_folder_look_valid;
FolderLook g_folder_look;

int g_geometry_profile = -1;
bool g_geometry_valid;
StyleGeometry g_geometry;

fn float s_roundness(Rect r, float radius)
{
	float max = math::min(r.width, r.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

fn void s_rounded_rect(Rect r, float radius, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rounded(r, s_roundness(r, radius), 16, color);
}

fn void s_rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(r, s_roundness(r, radius), 16, thickness, color);
}

fn void s_rounded_top(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rec({ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height }, color);
	rl::draw_rectangle_rec({ .x = r.x, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_rectangle_rec({ .x = r.x + r.width - rad, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_circle_sector({ r.x + rad, r.y + rad }, rad, 180.0f, 360.0f, 16, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + rad }, rad, 180.0f, 360.0f, 16, color);
}

fn void card_shadow(CardFrame* f)
{
	CardLook look = card_look();
	if (!look.has_shadow || look.shadow.a == 0) return;
	StyleId id  = style_card_id(skin::card_style());
	float off   = look.shadow_offset * f.px;
	float x_mul = id == StyleId.PAPER ? 0.45f : 0.55f;
	s_rounded_rect(
		{ .x = f.rect.x + off * x_mul, .y = f.rect.y + off, .width = f.rect.width, .height = f.rect.height },
		f.radius,
		look.shadow
	);
	if (id == StyleId.CLAY)
	{
		float glint_off = off * 0.45f;
		s_rounded_rect(
			{
				.x = f.rect.x - glint_off * 0.55f,
				.y = f.rect.y - glint_off,
				.width = f.rect.width,
				.height = f.rect.height,
			},
			f.radius,
			theme::with_alpha(look.ornament, 104)
		);
	}
}

fn bool style_is_dark(Theme* base)
{
	return !base.light;
}

fn RLColor style_effective(RLColor fill, Theme* base)
{
	return theme::blend(fill, base.window_bg);
}

fn bool style_polarity_ok(Theme* base, RLColor fill)
{
	float eff = theme::luminance(style_effective(fill, base));
	float bg  = theme::luminance(base.window_bg);
	float fg  = theme::luminance(base.fg_subtle);
	float mid = (bg + fg) * 0.5f;
	return base.light ? eff >= mid : eff <= mid;
}

fn RLColor style_polar_surface(Theme* base, RLColor anchor, RLColor tint, float mix_amount)
{
	mix_amount = math::clamp(mix_amount, 0.0f, 1.0f);
	RLColor out = theme::mix(anchor, tint, mix_amount);
	if (style_polarity_ok(base, out)) return out;
	for (int i = 1; i <= 8; i++)
	{
		RLColor mixed = theme::mix(out, anchor, (float)i / 8.0f);
		mixed.a = 255;
		if (style_polarity_ok(base, mixed)) return mixed;
	}
	out = anchor;
	out.a = 255;
	return out;
}

fn void style_prepare_chrome(
	Theme* base,
	Theme* out,
	RLColor accent,
	RLColor tint,
	float surface_mix,
	float header_mix,
	float border_mix,
	int panel_alpha,
	int header_alpha
)
{
	*out = *base;
	out.card_focus = theme::ensure_contrast(accent, style_effective(base.panel_bg, base), 3.0f);
	RLColor panel_fill = theme::mix(base.panel_bg, tint, surface_mix);
	out.panel_bg = theme::with_alpha(panel_fill, (char)panel_alpha);
	RLColor alt_fill = theme::mix(base.panel_bg_alt, tint, surface_mix * 0.55f);
	out.panel_bg_alt = alt_fill;
	RLColor header_fill = theme::mix(base.header_bg, tint, header_mix);
	out.header_bg = theme::with_alpha(header_fill, (char)header_alpha);
	RLColor topbar_fill = theme::mix(base.topbar_bg, tint, header_mix);
	out.topbar_bg = theme::with_alpha(topbar_fill, (char)header_alpha);
	RLColor eff_panel  = style_effective(out.panel_bg, base);
	RLColor eff_header = style_effective(out.header_bg, base);
	RLColor eff_topbar = style_effective(out.topbar_bg, base);
	RLColor eff_alt    = style_effective(out.panel_bg_alt, base);
	out.panel_border = theme::mix(base.panel_border, accent, border_mix);
	out.header_border = theme::mix(base.header_border, accent, border_mix);
	out.separator = theme::mix(base.separator, accent, border_mix * 0.5f);
	out.focus_ring = theme::ensure_contrast(accent, eff_panel, 3.0f);
	out.card_focus = out.focus_ring;
	out.accent_text = theme::best_ink(out.focus_ring);
	out.panel_text = theme::ensure_contrast(base.panel_text, eff_panel, 4.5f);
	out.panel_dim = theme::ensure_contrast(base.panel_dim, eff_panel, 3.2f);
	out.panel_disabled = theme::ensure_contrast(base.panel_disabled, eff_panel, 2.2f);
	out.panel_header = theme::ensure_contrast(theme::mix(out.panel_text, accent, 0.30f), eff_panel, 4.5f);
	out.panel_caret = out.panel_text;
	out.panel_match = theme::ensure_contrast(base.panel_match, eff_panel, 3.0f);
	RLColor field = theme::mix(base.panel_field, tint, surface_mix * 0.35f);
	out.panel_field = theme::blend(field, eff_panel);
	out.control_bg = out.panel_field;
	out.control_hover = theme::mix(out.control_bg, accent, 0.12f);
	out.control_pressed = theme::mix(out.control_bg, accent, 0.30f);
	out.control_selected = theme::mix(out.control_bg, accent, 0.24f);
	out.control_toggled = theme::mix(out.control_bg, accent, 0.18f);
	out.control_disabled = theme::blend(out.panel_bg_alt, eff_panel);
	out.control_text = theme::ensure_contrast(out.panel_text, out.control_bg, 4.5f);
	out.control_text_disabled = theme::ensure_contrast(out.panel_disabled, out.control_bg, 2.5f);
	out.control_border = theme::mix(base.control_border, accent, border_mix * 0.6f);
	out.chip_bg = theme::mix(out.panel_bg_alt, tint, 0.12f);
	out.findbar_chip = out.chip_bg;
	out.panel_selected = theme::mix(out.control_bg, accent, 0.24f);
	out.list_selected = out.panel_selected;
	out.list_hover = theme::mix(eff_panel, out.panel_text, 0.08f);
	out.list_text = out.panel_text;
	out.list_text_disabled = out.panel_disabled;
	out.selection_text = theme::ensure_contrast(out.panel_text, out.panel_selected, 4.5f);
	out.header_text = theme::ensure_contrast(theme::mix(out.panel_text, accent, 0.25f), eff_header, 4.5f);
	out.topbar_text = theme::ensure_contrast(base.topbar_text, eff_topbar, 4.5f);
	out.topbar_disabled = theme::ensure_contrast(base.topbar_disabled, eff_topbar, 3.0f);
	out.topbar_name = theme::ensure_contrast(theme::mix(out.topbar_text, accent, 0.35f), eff_topbar, 4.5f);
	out.topbar_error = theme::ensure_contrast(base.topbar_error, eff_topbar, 3.5f);
	out.topbar_warning = theme::ensure_contrast(base.topbar_warning, eff_topbar, 3.5f);
	out.topbar_button = theme::mix(eff_topbar, out.topbar_text, 0.08f);
	out.topbar_hover = theme::mix(out.topbar_button, accent, 0.22f);
	out.topbar_border = theme::mix(base.topbar_border, accent, border_mix);
	out.tooltip_bg = theme::blend(theme::mix(base.tooltip_bg, tint, surface_mix * 0.5f), eff_panel);
	out.tooltip_border = out.panel_border;
	out.tooltip_text = theme::ensure_contrast(base.tooltip_text, out.tooltip_bg, 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = out.selection_text;
	out.notice_bg = theme::with_alpha(eff_panel, 235);
	out.notice_text = out.panel_text;
	out.loading_panel = out.panel_bg;
	out.loading_border = out.panel_border;
	out.loading_title = out.header_text;
	out.loading_status = out.panel_dim;
	out.loading_hint = out.panel_dim;
	out.minimap_bg = theme::with_alpha(eff_panel, 230);
	out.minimap_border = out.panel_border;
	out.minimap_cluster = theme::with_alpha(out.focus_ring, 160);
	out.minimap_card = theme::mix(out.panel_text, out.focus_ring, 0.4f);
	out.minimap_viewport = out.panel_text;
	out.hover_code = theme::ensure_contrast(base.hover_code, eff_alt, 3.5f);
	out.hover_code_bg = theme::mix(out.panel_bg_alt, tint, 0.15f);
	out.hover_heading = theme::ensure_contrast(base.hover_heading, eff_alt, 3.5f);
	out.icon_tint = out.panel_text;
	out.git_added = theme::ensure_contrast(base.git_added, eff_panel, 3.2f);
	out.git_modified = theme::ensure_contrast(base.git_modified, eff_panel, 3.2f);
	out.git_deleted = theme::ensure_contrast(base.git_deleted, eff_panel, 3.2f);
	out.git_renamed = theme::ensure_contrast(base.git_renamed, eff_panel, 3.2f);
	out.git_conflict = theme::ensure_contrast(base.git_conflict, eff_panel, 3.2f);
	out.git_untracked = theme::ensure_contrast(base.git_untracked, eff_panel, 3.2f);
	out.diag_error = theme::ensure_contrast(base.diag_error, eff_panel, 4.0f);
	out.diag_warning = theme::ensure_contrast(base.diag_warning, eff_panel, 4.0f);
	out.diag_info = theme::ensure_contrast(base.diag_info, eff_panel, 4.0f);
	out.diag_hint = theme::ensure_contrast(base.diag_hint, eff_panel, 4.0f);
	out.syn_keyword = theme::ensure_contrast(base.syn_keyword, eff_panel, 4.0f);
	out.syn_string = theme::ensure_contrast(base.syn_string, eff_panel, 4.0f);
	out.syn_comment = theme::ensure_contrast(base.syn_comment, eff_panel, 4.0f);
	out.syn_number = theme::ensure_contrast(base.syn_number, eff_panel, 4.0f);
	out.syn_type = theme::ensure_contrast(base.syn_type, eff_panel, 4.0f);
	out.syn_function = theme::ensure_contrast(base.syn_function, eff_panel, 4.0f);
	out.syn_constant = theme::ensure_contrast(base.syn_constant, eff_panel, 4.0f);
	out.syn_operator = theme::ensure_contrast(base.syn_operator, eff_panel, 4.0f);
	out.syn_punctuation = theme::ensure_contrast(base.syn_punctuation, eff_panel, 4.0f);
	out.syn_attribute = theme::ensure_contrast(base.syn_attribute, eff_panel, 4.0f);
	out.syn_module = theme::ensure_contrast(base.syn_module, eff_panel, 4.0f);
	out.syn_label = theme::ensure_contrast(base.syn_label, eff_panel, 4.0f);
	out.syn_boolean = theme::ensure_contrast(base.syn_boolean, eff_panel, 4.0f);
	out.syn_character = theme::ensure_contrast(base.syn_character, eff_panel, 4.0f);
	out.syn_escape = theme::ensure_contrast(base.syn_escape, eff_panel, 4.0f);
	out.syn_parameter = theme::ensure_contrast(base.syn_parameter, eff_panel, 4.0f);
	out.syn_property = theme::ensure_contrast(base.syn_property, eff_panel, 4.0f);
	out.syn_builtin = theme::ensure_contrast(base.syn_builtin, eff_panel, 4.0f);
	out.syn_macro = theme::ensure_contrast(base.syn_macro, eff_panel, 4.0f);
	out.syn_import = theme::ensure_contrast(base.syn_import, eff_panel, 4.0f);
	out.syn_keyword_type = theme::ensure_contrast(base.syn_keyword_type, eff_panel, 4.0f);
	out.syn_doc_comment = theme::ensure_contrast(base.syn_doc_comment, eff_panel, 4.0f);
	out.import_solid = theme::with_alpha(out.focus_ring, 220);
	out.import_external = theme::with_alpha(out.panel_dim, 200);
	out.import_label = out.panel_dim;
	out.import_solid_dim = theme::with_alpha(out.focus_ring, 45);
	out.import_external_dim = theme::with_alpha(out.panel_dim, 40);
	out.import_label_dim = theme::with_alpha(out.panel_dim, 80);
	out.import_solid_hover = theme::ensure_contrast(theme::mix(out.focus_ring, out.panel_text, 0.4f), eff_panel, 3.0f);
	out.import_external_hover = theme::ensure_contrast(
		theme::mix(out.panel_dim, out.panel_text, 0.4f),
		eff_panel,
		3.0f
	);
	out.shadow = base.shadow;
	out.scrim = base.scrim;
	out.overlay_scrim = base.overlay_scrim;
}

fn void style_prepare_content_theme(
	Theme* base,
	Theme* out,
	RLColor body,
	RLColor title,
	RLColor border,
	RLColor text,
	RLColor accent
)
{
	*out = *base;
	out.card_body = body;
	out.card_title = title;
	out.card_border = border;
	RLColor bg          = style_effective(body, base);
	RLColor title_bg    = style_effective(title, base);
	RLColor accent_safe = theme::ensure_contrast(accent, bg, 3.0f);
	RLColor ink         = theme::ensure_contrast(text, bg, 4.5f);
	RLColor dim         = theme::ensure_contrast(theme::mix(ink, bg, 0.42f), bg, 3.2f);
	out.card_focus = accent_safe;
	out.focus_ring = accent_safe;
	out.card_text = ink;
	out.card_dirty = theme::ensure_contrast(base.card_dirty, title_bg, 3.0f);
	out.editor_text = ink;
	out.editor_placeholder = dim;
	out.editor_caret = accent_safe;
	out.editor_gutter_bg = theme::mix(bg, title_bg, 0.45f);
	out.editor_gutter_text = theme::ensure_contrast(theme::mix(ink, bg, 0.42f), out.editor_gutter_bg, 3.2f);
	out.editor_current_line = theme::with_alpha(ink, 20);
	out.editor_scrollbar = theme::with_alpha(theme::ensure_contrast(theme::mix(ink, bg, 0.4f), bg, 3.0f), 190);
	out.editor_handle = theme::with_alpha(accent_safe, 220);
	out.editor_match = theme::with_alpha(theme::ensure_contrast(base.panel_match, bg, 3.0f), 120);
	out.editor_match_current = theme::with_alpha(theme::ensure_contrast(base.panel_match, bg, 3.0f), 180);
	out.editor_selection = theme::with_alpha(accent_safe, 86);
	out.diag_error = theme::ensure_contrast(base.diag_error, bg, 4.0f);
	out.diag_warning = theme::ensure_contrast(base.diag_warning, bg, 4.0f);
	out.diag_info = theme::ensure_contrast(base.diag_info, bg, 4.0f);
	out.diag_hint = theme::ensure_contrast(base.diag_hint, bg, 4.0f);
	out.git_added = theme::ensure_contrast(base.git_added, bg, 3.2f);
	out.git_modified = theme::ensure_contrast(base.git_modified, bg, 3.2f);
	out.git_deleted = theme::ensure_contrast(base.git_deleted, bg, 3.2f);
	out.git_renamed = theme::ensure_contrast(base.git_renamed, bg, 3.2f);
	out.git_conflict = theme::ensure_contrast(base.git_conflict, bg, 3.2f);
	out.git_untracked = theme::ensure_contrast(base.git_untracked, bg, 3.2f);
	out.syn_keyword = theme::ensure_contrast(base.syn_keyword, bg, 4.0f);
	out.syn_string = theme::ensure_contrast(base.syn_string, bg, 4.0f);
	out.syn_comment = theme::ensure_contrast(base.syn_comment, bg, 4.0f);
	out.syn_number = theme::ensure_contrast(base.syn_number, bg, 4.0f);
	out.syn_type = theme::ensure_contrast(base.syn_type, bg, 4.0f);
	out.syn_function = theme::ensure_contrast(base.syn_function, bg, 4.0f);
	out.syn_constant = theme::ensure_contrast(base.syn_constant, bg, 4.0f);
	out.syn_operator = theme::ensure_contrast(base.syn_operator, bg, 4.0f);
	out.syn_punctuation = theme::ensure_contrast(base.syn_punctuation, bg, 4.0f);
	out.syn_attribute = theme::ensure_contrast(base.syn_attribute, bg, 4.0f);
	out.syn_module = theme::ensure_contrast(base.syn_module, bg, 4.0f);
	out.syn_label = theme::ensure_contrast(base.syn_label, bg, 4.0f);
	out.syn_boolean = theme::ensure_contrast(base.syn_boolean, bg, 4.0f);
	out.syn_character = theme::ensure_contrast(base.syn_character, bg, 4.0f);
	out.syn_escape = theme::ensure_contrast(base.syn_escape, bg, 4.0f);
	out.syn_parameter = theme::ensure_contrast(base.syn_parameter, bg, 4.0f);
	out.syn_property = theme::ensure_contrast(base.syn_property, bg, 4.0f);
	out.syn_builtin = theme::ensure_contrast(base.syn_builtin, bg, 4.0f);
	out.syn_macro = theme::ensure_contrast(base.syn_macro, bg, 4.0f);
	out.syn_import = theme::ensure_contrast(base.syn_import, bg, 4.0f);
	out.syn_keyword_type = theme::ensure_contrast(base.syn_keyword_type, bg, 4.0f);
	out.syn_doc_comment = theme::ensure_contrast(base.syn_doc_comment, bg, 4.0f);
	out.hover_code = out.syn_string;
	out.hover_code_bg = theme::mix(bg, title_bg, 0.5f);
	out.hover_heading = out.syn_type;
	out.panel_bg_alt = theme::mix(bg, title_bg, 0.5f);
	out.panel_border = theme::ensure_contrast(border, bg, 1.5f);
	RLColor alt_bg = theme::blend(out.panel_bg_alt, base.window_bg);
	out.panel_text = theme::ensure_contrast(ink, alt_bg, 4.5f);
	out.list_text = out.panel_text;
	out.panel_dim = dim;
	out.panel_disabled = dim;
	out.panel_header = theme::ensure_contrast(accent_safe, bg, 3.5f);
	out.panel_field = out.panel_bg_alt;
	out.panel_caret = accent_safe;
	out.panel_match = theme::ensure_contrast(base.panel_match, bg, 3.0f);
	out.panel_selected = theme::mix(bg, accent_safe, 0.25f);
	out.list_selected = out.panel_selected;
	out.selection_text = theme::ensure_contrast(out.panel_text, out.panel_selected, 4.5f);
}

fn CardLook fallback_card_look(Theme* base)
{
	return {
		.body = base.card_body,
		.title = base.card_title,
		.border = base.card_border,
		.focus = base.card_focus,
		.text = base.card_text,
		.text_dim = base.panel_dim,
		.ui_text = base.card_focus,
		.ui_hover = base.panel_bg_alt,
		.ui_pressed = base.panel_selected,
		.accent = base.card_focus,
		.dirty = base.card_dirty,
		.shadow = { 0, 0, 0, 0 },
		.role_secret = base.diag_warning,
		.role_image = base.diag_info,
		.role_document = base.syn_type,
		.role_config = base.diag_warning,
		.role_default = base.panel_dim,
		.ornament = base.card_focus,
		.ornament_soft = base.card_border,
		.cover_bg = base.card_body,
		.cover_ink = base.card_text,
		.radius = 2.0f,
		.shadow_offset = 0.0f,
		.has_shadow = false,
		.has_border = true,
		.has_spine = true,
	};
}

fn FolderLook fallback_folder_look(Theme* base, skin::FolderStyle shape)
{
	return {
		.profile = StyleId.CLASSIC,
		.style = shape,
		.body = base.cluster_body,
		.panel = base.cluster_title,
		.inset = theme::mix(base.cluster_body, base.window_bg, 0.35f),
		.front = base.cluster_title,
		.border = base.cluster_border,
		.text = base.cluster_text,
		.label = base.cluster_title,
		.label_text = base.cluster_text,
		.accent = base.card_focus,
		.shadow = base.shadow,
		.sheet = base.panel_bg_alt,
		.highlight = theme::with_alpha(base.card_text, 90),
		.led = base.card_focus,
		.radius = 4.0f,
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
}

fn void apply_folder_shape(FolderLook* look, skin::FolderStyle shape)
{
	look.style = shape;
	look.tab = shape != skin::FolderStyle.TRAY && shape != skin::FolderStyle.BOX;
	look.rails = shape == skin::FolderStyle.TRAY;
	look.lid = shape == skin::FolderStyle.BOX;
	look.lip = shape != skin::FolderStyle.CLASSIC;
}

fn StyleGeometry geometry_for_profile(StyleId id)
{
	switch (id)
	{
		case StyleId.CLASSIC:
			return classic_geometry();
		case StyleId.PAPER:
			return paper_geometry();
		case StyleId.GLASS:
			return glass_geometry();
		case StyleId.BLUEPRINT:
			return blueprint_geometry();
		case StyleId.CLAY:
			return clay_geometry();
		case StyleId.TERMINAL:
			return terminal_geometry();
	}
}

fn void sync_chrome()
{
	skin::StyleProfile profile = skin::style_profile();
	int theme_index            = theme::index();
	if (!g_chrome_valid || g_chrome_theme_index != theme_index || g_chrome_profile != profile)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				classic_profile_theme(base, &out);
			case StyleId.PAPER:
				paper_profile_theme(base, &out);
			case StyleId.GLASS:
				glass_profile_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_profile_theme(base, &out);
			case StyleId.CLAY:
				clay_profile_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_profile_theme(base, &out);
		}
		g_chrome = out;
		g_chrome_theme_index = theme_index;
		g_chrome_profile = profile;
		g_chrome_valid = true;
	}
	theme::set_active(g_chrome);
}

fn StyleGeometry geometry()
{
	StyleId id = style_profile_id(skin::style_profile());
	int key    = (int)id;
	if (!g_geometry_valid || g_geometry_profile != key)
	{
		g_geometry = geometry_for_profile(id);
		g_geometry_profile = key;
		g_geometry_valid = true;
	}
	return g_geometry;
}

fn CardLook card_look()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_look_valid || g_card_look_theme_index != theme_index || g_card_look_style != style)
	{
		Theme* base = theme::base();
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				g_card_look = classic_card_look(base);
			case StyleId.PAPER:
				g_card_look = paper_card_look(base);
			case StyleId.GLASS:
				g_card_look = glass_card_look(base);
			case StyleId.BLUEPRINT:
				g_card_look = blueprint_card_look(base);
			case StyleId.CLAY:
				g_card_look = clay_card_look(base);
			case StyleId.TERMINAL:
				g_card_look = terminal_card_look(base);
		}
		g_card_look_theme_index = theme_index;
		g_card_look_style = style;
		g_card_look_valid = true;
	}
	return g_card_look;
}

fn FolderLook folder_look()
{
	int theme_index            = theme::index();
	skin::StyleProfile profile = skin::style_profile();
	skin::FolderStyle shape    = skin::folder_style();
	if (!g_folder_look_valid || g_folder_look_theme_index != theme_index || g_folder_profile != profile
		|| g_folder_shape != shape)
	{
		Theme* base = theme::base();
		FolderLook look;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				look = classic_folder_look(base, shape);
			case StyleId.PAPER:
				look = paper_folder_look(base, shape);
			case StyleId.GLASS:
				look = glass_folder_look(base, shape);
			case StyleId.BLUEPRINT:
				look = blueprint_folder_look(base, shape);
			case StyleId.CLAY:
				look = clay_folder_look(base, shape);
			case StyleId.TERMINAL:
				look = terminal_folder_look(base, shape);
		}
		look.text = theme::ensure_contrast(look.text, style_effective(look.panel, base), 4.5f);
		look.label_text = theme::ensure_contrast(look.label_text, style_effective(look.label, base), 4.5f);
		look.accent = theme::ensure_contrast(look.accent, style_effective(look.body, base), 3.0f);
		g_folder_look = look;
		g_folder_look_theme_index = theme_index;
		g_folder_profile = profile;
		g_folder_shape = shape;
		g_folder_look_valid = true;
	}
	return g_folder_look;
}

fn void begin_card_theme()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_theme_valid || g_card_theme_index != theme_index || g_card_theme_style != style)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				classic_card_theme(base, &out);
			case StyleId.PAPER:
				paper_card_theme(base, &out);
			case StyleId.GLASS:
				glass_card_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_card_theme(base, &out);
			case StyleId.CLAY:
				clay_card_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_card_theme(base, &out);
		}
		g_card_theme = out;
		g_card_theme_index = theme_index;
		g_card_theme_style = style;
		g_card_theme_valid = true;
	}
	theme::set_active(g_card_theme);
}

fn void end_card_theme()
{
	sync_chrome();
}

fn void card_frame(CardFrame* frame)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_frame(frame);
		case StyleId.PAPER:
			paper_card_frame(frame);
		case StyleId.GLASS:
			glass_card_frame(frame);
		case StyleId.BLUEPRINT:
			blueprint_card_frame(frame);
		case StyleId.CLAY:
			clay_card_frame(frame);
		case StyleId.TERMINAL:
			terminal_card_frame(frame);
	}
}

fn bool card_cover_body_fill_allowed(CardFrame* frame)
{
	return !frame.has_body_image;
}

fn void card_cover(CardFrame* frame, Rect* glyph, bool* draw_glyph)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_cover(frame, glyph, draw_glyph);
		case StyleId.PAPER:
			paper_card_cover(frame, glyph, draw_glyph);
		case StyleId.GLASS:
			glass_card_cover(frame, glyph, draw_glyph);
		case StyleId.BLUEPRINT:
			blueprint_card_cover(frame, glyph, draw_glyph);
		case StyleId.CLAY:
			clay_card_cover(frame, glyph, draw_glyph);
		case StyleId.TERMINAL:
			terminal_card_cover(frame, glyph, draw_glyph);
	}
}

fn void panel_ornament(Rect r, float radius, bool modal)
{
	sync_chrome();
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_panel_ornament(r, radius, modal);
		case StyleId.PAPER:
			paper_panel_ornament(r, radius, modal);
		case StyleId.GLASS:
			glass_panel_ornament(r, radius, modal);
		case StyleId.BLUEPRINT:
			blueprint_panel_ornament(r, radius, modal);
		case StyleId.CLAY:
			clay_panel_ornament(r, radius, modal);
		case StyleId.TERMINAL:
			terminal_panel_ornament(r, radius, modal);
	}
}

fn void folder_motif(FolderMotif* motif)
{
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_folder_motif(motif);
		case StyleId.PAPER:
			paper_folder_motif(motif);
		case StyleId.GLASS:
			glass_folder_motif(motif);
		case StyleId.BLUEPRINT:
			blueprint_folder_motif(motif);
		case StyleId.CLAY:
			clay_folder_motif(motif);
		case StyleId.TERMINAL:
			terminal_folder_motif(motif);
	}
}

fn bool profile_is_classic()
{
	return style_profile_id(skin::style_profile()) == StyleId.CLASSIC;
}