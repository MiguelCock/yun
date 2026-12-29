module yun::ui @test;

import raylib6::rl;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

fn void test_grid_tokens_shift_polarity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	theme::set_by_name("yun_dark");
	Theme* dark            = theme::current();
	RLColor dark_old_minor = theme::mix(dark.window_bg, dark.panel_text, 0.08f);
	RLColor dark_new_minor = theme::mix(dark.window_bg, dark.panel_text, 0.095f);
	RLColor dark_new_major = theme::mix(dark.window_bg, dark.panel_text, 0.19f);
	assert(dark.grid_minor[0] == dark_new_minor[0] && dark.grid_minor[1] == dark_new_minor[1]);
	assert(dark.grid_major[0] == dark_new_major[0] && dark.grid_major[1] == dark_new_major[1]);
	assert((int)dark.grid_minor[0] + (int)dark.grid_minor[1]
		+ (int)dark.grid_minor[2] > (int)dark_old_minor[0] + (int)dark_old_minor[1] + (int)dark_old_minor[2]);
	theme::set_by_name("yun_light");
	Theme* light            = theme::current();
	RLColor light_old_minor = theme::mix(light.window_bg, light.panel_text, 0.08f);
	RLColor light_new_minor = theme::mix(light.window_bg, light.panel_text, 0.095f);
	assert(light.grid_minor[0] == light_new_minor[0] && light.grid_minor[1] == light_new_minor[1]);
	assert((int)light.grid_minor[0] + (int)light.grid_minor[1]
		+ (int)light.grid_minor[2] < (int)light_old_minor[0] + (int)light_old_minor[1] + (int)light_old_minor[2]);
}

fn void test_theme_semantic_tokens_default_to_existing()
{
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_skin(tmem);
	defer skin::shutdown();
	skin::set_preset("classic", settings::SettingLayer.PROJECT);
	for (int i = 0; i < theme::count(); i++)
	{
		theme::set_index(i);
		Theme* t = theme::current();
		assert(test_support::color_same_rgba(t.control_bg, t.panel_field));
		assert(test_support::color_same_rgba(t.control_hover, t.topbar_hover));
		assert(test_support::color_same_rgba(t.control_pressed, theme::mix(t.panel_bg, t.card_focus, 0.38f)));
		assert(test_support::color_same_rgba(t.control_selected, t.panel_selected));
		assert(test_support::color_same_rgba(t.control_toggled, theme::mix(t.panel_bg, t.card_focus, 0.22f)));
		assert(test_support::color_same_rgba(t.control_disabled, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.control_text, t.panel_text));
		assert(test_support::color_same_rgba(t.control_text_disabled, t.panel_disabled));
		assert(test_support::color_same_rgba(t.control_border, t.panel_border));
		assert(test_support::color_same_rgba(
			t.focus_ring,
			t.card_focus
		) || theme::contrast(t.focus_ring, t.panel_bg) >= 3.0f);
		assert(test_support::color_same_rgba(t.scrim, t.loading_scrim));
		assert(test_support::color_same_rgba(t.separator, t.panel_border));
		assert(test_support::color_same_rgba(t.tooltip_bg, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.tooltip_border, t.panel_border));
		assert(test_support::color_same_rgba(t.tooltip_text, t.panel_text));
		assert(test_support::color_same_rgba(t.tooltip_shortcut_bg, t.panel_selected));
		assert(test_support::color_same_rgba(t.tooltip_shortcut_text, t.selection_text));
		assert(test_support::color_same_rgba(t.header_bg, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.header_text, t.panel_header));
		assert(test_support::color_same_rgba(t.header_border, t.panel_border));
		assert(test_support::color_same_rgba(t.list_hover, t.panel_bg_alt));
		assert(test_support::color_same_rgba(t.list_selected, t.panel_selected));
		assert(test_support::color_same_rgba(t.list_text, t.panel_text));
		assert(test_support::color_same_rgba(t.list_text_disabled, t.panel_disabled));
		assert(test_support::color_same_rgba(t.chip_bg, t.findbar_chip));
		assert(t.shadow[3] != (char)0);
		skin::set_card_style(skin::CardStyle.PAPER, settings::SettingLayer.PROJECT);
		style::CardLook paper  = style::card_look();
		RLColor paper_body_bg  = theme::blend(paper.body, t.window_bg);
		RLColor paper_title_bg = theme::blend(paper.title, paper_body_bg);
		assert(theme::contrast(paper.text, paper_body_bg) >= 4.5f);
		assert(theme::contrast(paper.text, paper_title_bg) >= 4.5f);
		assert(paper.has_shadow);
		assert(test_support::color_same_rgba(t.icon_tint, t.panel_text));
		assert(test_support::color_same_rgba(t.loading_scrim, theme::with_alpha(t.overlay, t.light ? 140 : 160)));
		assert(test_support::color_same_rgba(t.overlay_scrim, theme::with_alpha(t.overlay, t.light ? 180 : 200)));
		assert(theme::contrast(t.panel_text, t.panel_bg) >= 4.5f);
		assert(theme::contrast(t.selection_text, t.panel_selected) >= 4.5f);
		assert(theme::contrast(t.icon_tint, t.panel_bg) >= 4.5f);
	}
}

fn void test_primitive_styles_use_semantic_tokens()
{
	test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_ui();
	defer test_support::reset_theme();

	Theme* t                 = theme::current();
	ButtonStyle button_theme = button_style();
	assert(test_support::color_same_rgba(button_theme.normal, t.control_bg));
	assert(test_support::color_same_rgba(button_theme.hover, t.control_hover));
	assert(test_support::color_same_rgba(button_theme.pressed, t.control_pressed));
	assert(test_support::color_same_rgba(button_theme.selected, t.control_selected));
	assert(test_support::color_same_rgba(button_theme.toggled, t.control_toggled));
	assert(test_support::color_same_rgba(button_theme.disabled, t.control_disabled));
	assert(test_support::color_same_rgba(button_theme.text, t.control_text));
	assert(test_support::color_same_rgba(button_theme.text_disabled, t.control_text_disabled));
	assert(test_support::color_same_rgba(button_theme.border, t.control_border));
	assert(test_support::color_same_rgba(button_fill(ControlState.HOVER, button_theme), t.control_hover));
	assert(test_support::color_same_rgba(
		button_text_color(ControlState.DISABLED, button_theme),
		t.control_text_disabled
	));

	TextFieldStyle field_theme = text_field_style();
	assert(test_support::color_same_rgba(field_theme.bg, t.control_bg));
	assert(test_support::color_same_rgba(field_theme.border, t.control_border));
	assert(test_support::color_same_rgba(field_theme.focus_border, t.focus_ring));
	assert(test_support::color_same_rgba(field_theme.text, t.control_text));
	assert(test_support::color_same_rgba(field_theme.placeholder, t.panel_dim));
	assert(test_support::color_same_rgba(field_theme.caret, t.panel_caret));

	ListRowStyle row_theme = list_row_style();
	assert(test_support::color_same_rgba(row_theme.hover, t.list_hover));
	assert(test_support::color_same_rgba(row_theme.selected, t.list_selected));
	assert(test_support::color_same_rgba(row_theme.disabled, t.control_disabled));
	assert(test_support::color_same_rgba(row_theme.text, t.list_text));
	assert(test_support::color_same_rgba(row_theme.text_disabled, t.list_text_disabled));
	assert(test_support::color_same_rgba(list_row_fill(ControlState.SELECTED, row_theme), t.list_selected));
	assert(test_support::color_same_rgba(list_row_text_color(ControlState.DISABLED, row_theme), t.list_text_disabled));

	ChipStyle chip_theme = chip_style();
	assert(test_support::color_same_rgba(chip_theme.bg, t.chip_bg));
	assert(test_support::color_same_rgba(chip_theme.selected, t.control_selected));
	assert(test_support::color_same_rgba(chip_theme.text, t.control_text));
	assert(test_support::color_same_rgba(chip_fill(ControlState.TOGGLED, chip_theme), t.control_selected));
	assert(chip_width((RLFont) { }, "", 12.0f, chip_theme) == chip_theme.padding_x * 2.0f);

	PanelStyle panel_theme = panel_style();
	assert(test_support::color_same_rgba(panel_theme.fill, t.panel_bg));
	assert(test_support::color_same_rgba(panel_theme.border, t.panel_border));
	assert(test_support::color_same_rgba(panel_theme.header_bg, t.header_bg));
	assert(test_support::color_same_rgba(panel_theme.header_text, t.header_text));
	assert(test_support::color_same_rgba(panel_theme.separator, t.separator));
	assert(test_support::color_same_rgba(panel_theme.shadow, t.shadow));
	assert(panel_theme.surface == skin::SurfaceId.PANEL);
	assert(!panel_theme.shadow_enabled);
	assert(!panel_theme.docked_bottom);
	PanelStyle modal_theme = modal_style();
	assert(modal_theme.shadow_enabled);
	PanelStyle menu_theme = panel_style_for(skin::SurfaceId.MENU);
	assert(menu_theme.surface == skin::SurfaceId.MENU);
	assert(test_support::color_same_rgba(menu_theme.fill, t.panel_bg));

	assert(test_support::color_same_rgba(control_fill_themed(ControlState.HOVER), t.control_hover));
	assert(test_support::color_same_rgba(control_fill_themed(ControlState.SELECTED), t.control_selected));
	assert(test_support::color_same_rgba(control_text_themed(ControlState.DISABLED), t.control_text_disabled));
}

fn void test_surface_base_color()
{
	RLColor fill  = { 10, 20, 30, 90 };
	RLColor clear = surface_base_color(fill, false);
	assert(test_support::color_same_rgba(clear, fill));
	RLColor with_image = surface_base_color(fill, true);
	assert(test_support::color_same_rgba(with_image, fill));
	assert(surface_with_alpha(fill, -4)[3] == 0);
	assert(surface_with_alpha(fill, 999)[3] == (char)255);
	RLColor alpha = surface_with_alpha(fill, 172);
	assert(alpha[0] == 10 && alpha[1] == 20 && alpha[2] == 30 && alpha[3] == (char)172);
}

fn void test_language_color_fallback_uses_theme_token()
{
	test_support::reset_theme();
	defer test_support::reset_theme();
	assert(test_support::color_same_rgba(skin::language_color("a.unknown"), theme::current().panel_dim));
}

fn void test_style_profiles_editor_ink_and_radius()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		assert(style_card_radius() == 2.0f);
		assert(row_radius() == 2.0f);
		style::sync_chrome();
		assert(theme::contrast(theme::current().panel_text, theme::current().panel_bg) >= 4.5f);

		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();
		(void)theme::set_by_name("yun_light");
		style::begin_card_theme();
		assert(theme::luminance(theme::current().card_body) > 0.5f);
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();
		(void)theme::set_by_name("yun_dark");

		skin::set_preset("terminal", settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();

		skin::set_preset("blueprint", settings::SettingLayer.PROJECT);
		assert(style_card_radius() == 0.0f);
		assert(row_radius() == 0.0f);
		style::begin_card_theme();
		assert(theme::contrast(style_editor_text(), theme::current().card_body) >= 4.5f);
		style::end_card_theme();

		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		style::sync_chrome();
		RLColor flat_body = theme::current().card_body;
		skin::set_card_style(skin::CardStyle.PAPER, settings::SettingLayer.PROJECT);
		style::begin_card_theme();
		RLColor paper_body = theme::current().card_body;
		assert(flat_body[0] != paper_body[0] || flat_body[1] != paper_body[1] || flat_body[2] != paper_body[2]);
		assert(theme::contrast(style_editor_text(), paper_body) >= 4.5f);
		style::end_card_theme();
	};
}