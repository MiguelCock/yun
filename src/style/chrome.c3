module yun::style;

import raylib6::rl;
import yun::theme;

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
	out.link = style_contrast3(base.link, eff_panel, eff_header, eff_topbar, 4.5f);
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
	out.shadow = theme::with_alpha(base.shadow, (char)(base.light ? 105 : 185));
	out.scrim = base.scrim;
	out.overlay_scrim = base.overlay_scrim;
}

fn RLColor style_editor_placeholder_color(Theme* base, RLColor editor_bg, RLColor ink)
{
	float mix_amount    = base.light ? 0.24f : 0.22f;
	RLColor placeholder = theme::mix(editor_bg, ink, mix_amount);
	placeholder[3] = 255;
	return theme::ensure_contrast(placeholder, editor_bg, 1.45f);
}

fn void style_prepare_content_theme(
	Theme* base,
	Theme* out,
	RLColor body,
	RLColor title,
	RLColor border,
	RLColor text,
	RLColor accent,
	RLColor cover_fill,
	bool editor_on_cover
)
{
	*out = *base;
	out.card_body = body;
	out.card_title = title;
	out.card_border = border;

	RLColor body_bg   = style_card_body_bg(base, body);
	RLColor title_bg  = style_card_title_bg(base, body, title);
	RLColor cover_bg  = style_card_cover_bg(base, body, cover_fill);
	RLColor editor_bg = editor_on_cover ? cover_bg : body_bg;
	RLColor alt_bg    = theme::mix(editor_bg, title_bg, 0.5f);

	RLColor accent_safe = style_card_accent_safe(accent, body_bg, title_bg, editor_bg, alt_bg);
	out.card_focus = accent_safe;
	out.focus_ring = accent_safe;
	out.accent_text = theme::best_ink(accent_safe);
	out.link = style_contrast4(base.link, body_bg, editor_bg, alt_bg, title_bg, 4.5f);

	RLColor[1] caret_bgs = { editor_bg };
	out.editor_caret = style_contrast_colors(base.editor_caret, caret_bgs[0:1], 3.0f);
	out.editor_selection = style_selection_visible(base.editor_selection, editor_bg, 1.2f);
	RLColor selection_bg = theme::blend(out.editor_selection, editor_bg);

	RLColor[4] content_bgs = { body_bg, editor_bg, alt_bg, selection_bg };
	RLColor ink            = style_contrast_colors(text, content_bgs[0:4], 4.5f);
	RLColor dim            = style_contrast_colors(theme::mix(ink, editor_bg, 0.42f), content_bgs[0:4], 3.2f);
	out.card_text = ink;
	out.card_dirty = style_contrast2(base.card_dirty, title_bg, body_bg, 3.0f);
	out.editor_text = ink;
	out.editor_placeholder = style_editor_placeholder_color(base, editor_bg, ink);
	out.editor_ghost = style_contrast_colors(theme::mix(ink, editor_bg, 0.45f), content_bgs[0:4], 2.2f);

	out.editor_gutter_bg = theme::mix(editor_bg, title_bg, 0.45f);
	RLColor gutter_bg     = out.editor_gutter_bg;
	RLColor[3] gutter_bgs = { gutter_bg, editor_bg, alt_bg };
	out.editor_gutter_text = style_contrast_colors(theme::mix(ink, editor_bg, 0.42f), gutter_bgs[0:3], 3.2f);
	out.editor_current_line = theme::with_alpha(ink, 20);
	RLColor[2] scroll_bgs = { editor_bg, alt_bg };
	out.editor_scrollbar = theme::with_alpha(
		style_contrast_colors(theme::mix(ink, editor_bg, 0.40f), scroll_bgs[0:2], 3.0f),
		190
	);
	out.editor_handle = theme::with_alpha(accent_safe, 220);
	RLColor[3] match_bgs = { editor_bg, alt_bg, body_bg };
	RLColor match        = style_contrast_colors(base.panel_match, match_bgs[0:3], 3.0f);
	out.editor_match = theme::with_alpha(match, 120);
	out.editor_match_current = theme::with_alpha(match, 180);

	out.diag_error = style_contrast_colors(base.diag_error, content_bgs[0:4], 4.0f);
	out.diag_warning = style_contrast_colors(base.diag_warning, content_bgs[0:4], 4.0f);
	out.diag_info = style_contrast_colors(base.diag_info, content_bgs[0:4], 4.0f);
	out.diag_hint = style_contrast_colors(base.diag_hint, content_bgs[0:4], 4.0f);

	RLColor[4] git_bgs = { body_bg, editor_bg, alt_bg, title_bg };
	out.git_added = style_contrast_colors(base.git_added, git_bgs[0:4], 3.2f);
	out.git_modified = style_contrast_colors(base.git_modified, git_bgs[0:4], 3.2f);
	out.git_deleted = style_contrast_colors(base.git_deleted, git_bgs[0:4], 3.2f);
	out.git_renamed = style_contrast_colors(base.git_renamed, git_bgs[0:4], 3.2f);
	out.git_conflict = style_contrast_colors(base.git_conflict, git_bgs[0:4], 3.2f);
	out.git_untracked = style_contrast_colors(base.git_untracked, git_bgs[0:4], 3.2f);

	out.syn_keyword = style_contrast_colors(base.syn_keyword, content_bgs[0:4], 4.0f);
	out.syn_string = style_contrast_colors(base.syn_string, content_bgs[0:4], 4.0f);
	out.syn_comment = style_contrast_colors(base.syn_comment, content_bgs[0:4], 4.0f);
	out.syn_number = style_contrast_colors(base.syn_number, content_bgs[0:4], 4.0f);
	out.syn_type = style_contrast_colors(base.syn_type, content_bgs[0:4], 4.0f);
	out.syn_function = style_contrast_colors(base.syn_function, content_bgs[0:4], 4.0f);
	out.syn_constant = style_contrast_colors(base.syn_constant, content_bgs[0:4], 4.0f);
	out.syn_operator = style_contrast_colors(base.syn_operator, content_bgs[0:4], 4.0f);
	out.syn_punctuation = style_contrast_colors(base.syn_punctuation, content_bgs[0:4], 4.0f);
	out.syn_attribute = style_contrast_colors(base.syn_attribute, content_bgs[0:4], 4.0f);
	out.syn_module = style_contrast_colors(base.syn_module, content_bgs[0:4], 4.0f);
	out.syn_label = style_contrast_colors(base.syn_label, content_bgs[0:4], 4.0f);
	out.syn_boolean = style_contrast_colors(base.syn_boolean, content_bgs[0:4], 4.0f);
	out.syn_character = style_contrast_colors(base.syn_character, content_bgs[0:4], 4.0f);
	out.syn_escape = style_contrast_colors(base.syn_escape, content_bgs[0:4], 4.0f);
	out.syn_parameter = style_contrast_colors(base.syn_parameter, content_bgs[0:4], 4.0f);
	out.syn_property = style_contrast_colors(base.syn_property, content_bgs[0:4], 4.0f);
	out.syn_builtin = style_contrast_colors(base.syn_builtin, content_bgs[0:4], 4.0f);
	out.syn_macro = style_contrast_colors(base.syn_macro, content_bgs[0:4], 4.0f);
	out.syn_import = style_contrast_colors(base.syn_import, content_bgs[0:4], 4.0f);
	out.syn_keyword_type = style_contrast_colors(base.syn_keyword_type, content_bgs[0:4], 4.0f);
	out.syn_doc_comment = style_contrast_colors(base.syn_doc_comment, content_bgs[0:4], 4.0f);

	out.panel_bg = body_bg;
	out.panel_bg_alt = alt_bg;
	out.header_bg = title_bg;

	out.panel_field = style_polarize_fill(base, theme::mix(body_bg, alt_bg, 0.55f), 4.5f);
	out.control_bg = out.panel_field;
	out.control_hover = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.12f), 4.5f);
	out.control_pressed = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.30f), 4.5f);
	out.control_selected = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.24f), 4.5f);
	out.control_toggled = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.18f), 4.5f);
	out.control_disabled = style_polarize_fill(base, theme::mix(alt_bg, body_bg, 0.50f), 3.0f);
	out.chip_bg = style_polarize_fill(base, theme::mix(alt_bg, title_bg, 0.20f), 4.5f);
	out.findbar_chip = out.chip_bg;
	out.panel_selected = style_polarize_fill(base, theme::mix(out.control_bg, accent_safe, 0.25f), 4.5f);
	out.list_selected = out.panel_selected;
	out.list_hover = style_polarize_fill(base, theme::mix(body_bg, ink, 0.08f), 4.5f);

	RLColor[4] panel_text_bgs = { body_bg, alt_bg, title_bg, out.panel_field };
	out.panel_text = style_contrast_colors(ink, panel_text_bgs[0:4], 4.5f);
	RLColor[10] dim_bgs = {
		body_bg,
		alt_bg,
		title_bg,
		editor_bg,
		selection_bg,
		out.panel_field,
		out.control_disabled,
		out.chip_bg,
		out.list_hover,
		out.list_selected,
	};
	out.panel_dim = style_contrast_colors(dim, dim_bgs[0:10], 3.2f);
	RLColor[4] disabled_bgs = { body_bg, alt_bg, title_bg, out.control_disabled };
	out.panel_disabled = style_contrast_colors(theme::mix(out.panel_dim, body_bg, 0.25f), disabled_bgs[0:4], 3.0f);

	out.panel_border = style_contrast_colors(border, panel_text_bgs[0:4], 1.5f);
	RLColor[3] header_border_bgs = { title_bg, body_bg, alt_bg };
	out.header_border = style_contrast_colors(border, header_border_bgs[0:3], 1.5f);
	RLColor[3] separator_bgs = { title_bg, body_bg, alt_bg };
	out.separator = style_contrast_colors(theme::mix(border, title_bg, 0.25f), separator_bgs[0:3], 1.35f);

	RLColor[3] header_text_bgs = { title_bg, body_bg, alt_bg };
	out.header_text = style_contrast_colors(theme::mix(out.panel_text, accent_safe, 0.25f), header_text_bgs[0:3], 4.5f);
	RLColor[3] panel_header_bgs = { title_bg, body_bg, alt_bg };
	out.panel_header = style_contrast_colors(
		theme::mix(out.panel_text, accent_safe, 0.30f),
		panel_header_bgs[0:3],
		4.5f
	);

	RLColor[8] control_text_bgs = {
		out.control_bg,
		out.control_hover,
		out.control_pressed,
		out.control_selected,
		out.control_toggled,
		out.chip_bg,
		body_bg,
		alt_bg,
	};
	out.control_text = style_contrast_colors(ink, control_text_bgs[0:8], 4.5f);
	RLColor[4] control_disabled_bgs = { out.control_disabled, out.control_bg, body_bg, alt_bg };
	out.control_text_disabled = style_contrast_colors(
		theme::mix(out.panel_disabled, out.control_bg, 0.30f),
		control_disabled_bgs[0:4],
		3.0f
	);
	RLColor[6] control_border_bgs = {
		out.control_bg,
		out.control_hover,
		out.control_pressed,
		out.control_selected,
		out.control_toggled,
		out.control_disabled,
	};
	out.control_border = style_contrast_colors(border, control_border_bgs[0:6], 1.6f);

	RLColor[6] selection_bgs = {
		out.control_selected,
		out.control_toggled,
		out.panel_selected,
		out.list_selected,
		out.chip_bg,
		out.control_hover,
	};
	out.selection_text = style_contrast_colors(base.selection_text, selection_bgs[0:6], 4.5f);
	RLColor[4] list_text_bgs = { body_bg, alt_bg, out.list_hover, out.list_selected };
	out.list_text = style_contrast_colors(out.panel_text, list_text_bgs[0:4], 4.5f);
	RLColor[5] list_disabled_bgs = {
		out.control_disabled,
		body_bg,
		alt_bg,
		out.list_hover,
		out.list_selected,
	};
	out.list_text_disabled = style_contrast_colors(out.panel_disabled, list_disabled_bgs[0:5], 3.0f);

	RLColor[3] panel_caret_bgs = { out.control_bg, body_bg, alt_bg };
	out.panel_caret = style_contrast_colors(accent_safe, panel_caret_bgs[0:3], 4.5f);
	out.panel_match = style_contrast_colors(base.panel_match, content_bgs[0:4], 3.0f);
	out.hover_code = out.syn_string;
	out.hover_code_bg = alt_bg;
	out.hover_heading = out.syn_type;

	out.tooltip_bg = theme::mix(body_bg, alt_bg, 0.50f);
	out.tooltip_border = out.panel_border;
	RLColor[3] tooltip_bgs = { out.tooltip_bg, body_bg, alt_bg };
	out.tooltip_text = style_contrast_colors(ink, tooltip_bgs[0:3], 4.5f);
	out.tooltip_shortcut_bg = out.panel_selected;
	out.tooltip_shortcut_text = style_contrast_colors(out.selection_text, selection_bgs[0:6], 4.5f);

	out.icon_tint = style_contrast2(ink, body_bg, title_bg, 4.5f);
	out.notice_bg = theme::with_alpha(body_bg, 235);
	out.notice_text = out.panel_text;
	out.loading_panel = out.panel_bg;
	out.loading_border = out.panel_border;
	out.loading_title = out.header_text;
	out.loading_status = out.panel_dim;
	out.loading_hint = out.panel_dim;
	out.minimap_bg = theme::with_alpha(editor_bg, 230);
	out.minimap_border = out.panel_border;
	out.minimap_cluster = theme::with_alpha(accent_safe, 160);
	out.minimap_card = theme::mix(out.panel_text, accent_safe, 0.4f);
	out.minimap_viewport = out.panel_text;
}