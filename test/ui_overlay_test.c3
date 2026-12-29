module yun::ui @test;

import raylib6::rl;
import yun::console;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

const String[] OVERLAY_PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

fn void test_overlay_panel_tooltip_and_radius_tokens()
{
	test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_ui();
	defer test_support::reset_theme();

	Theme* t                 = theme::current();
	PanelStyle panel_theme   = panel_style();
	PanelStyle modal_theme   = modal_style();
	PanelStyle tooltip_theme = tooltip_style();
	PanelStyle menu_theme    = panel_style_for(skin::SurfaceId.MENU);

	assert(test_support::color_same_rgba(panel_theme.fill, t.panel_bg));
	assert(test_support::color_same_rgba(panel_theme.border, t.panel_border));
	assert(test_support::color_same_rgba(panel_theme.header_bg, t.header_bg));
	assert(test_support::color_same_rgba(panel_theme.header_text, t.header_text));
	assert(test_support::color_same_rgba(panel_theme.separator, t.separator));
	assert(panel_theme.radius == style_panel_radius());
	assert(panel_theme.surface == skin::SurfaceId.PANEL);
	assert(!panel_theme.shadow_enabled);
	assert(!panel_theme.docked_bottom);

	assert(modal_theme.shadow_enabled);
	assert(modal_theme.radius == panel_theme.radius);

	assert(test_support::color_same_rgba(tooltip_theme.fill, t.tooltip_bg));
	assert(test_support::color_same_rgba(tooltip_theme.border, t.tooltip_border));
	assert(test_support::color_same_rgba(tooltip_theme.header_text, t.tooltip_text));
	assert(tooltip_theme.radius == panel_theme.radius);
	assert(!tooltip_theme.shadow_enabled);
	assert(tooltip_theme.surface == skin::SurfaceId.PANEL);

	assert(menu_theme.surface == skin::SurfaceId.MENU);
	assert(panel_border_inset() == (style::geometry().panel_border ? style::geometry().panel_border_width : 0.0f));
}

fn void test_overlay_primitive_contrast_and_border_policy()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < OVERLAY_PRESETS.len; pi++)
			{
				skin::set_preset(OVERLAY_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				style::StyleGeometry geometry = style::geometry();
				PanelStyle panel              = panel_style();
				Theme* t                      = theme::current();

				assert(panel.radius == pxf(geometry.panel_radius));
				assert(panel_border_inset() == (geometry.panel_border ? geometry.panel_border_width : 0.0f));

				ButtonStyle button = button_style();
				assert(button.border_enabled == geometry.control_border);
				assert(button.radius == row_radius());
				assert(theme::contrast(button.text, button.normal) >= 4.5f);
				assert(theme::contrast(button.text, button.hover) >= 4.5f);
				assert(theme::contrast(button.text, button.pressed) >= 4.5f);
				assert(theme::contrast(button.selected_text, button.selected) >= 4.5f);
				assert(theme::contrast(button.selected_text, button.toggled) >= 4.5f);
				assert(test_support::color_same_rgba(
					button_text_color(ControlState.SELECTED, button),
					button.selected_text
				));
				assert(test_support::color_same_rgba(
					button_text_color(ControlState.TOGGLED, button),
					button.selected_text
				));
				assert(test_support::color_same_rgba(button_text_color(ControlState.HOVER, button), button.text));
				assert(test_support::color_same_rgba(
					button_text_color(ControlState.DISABLED, button),
					button.text_disabled
				));
				assert(test_support::color_same_rgba(button_fill(ControlState.SELECTED, button), button.selected));

				TextFieldStyle field = text_field_style();
				assert(field.border_enabled == geometry.field_border);
				assert(field.radius == row_radius());
				assert(theme::contrast(field.text, field.bg) >= 4.5f);
				assert(theme::contrast(field.caret, field.bg) >= 4.5f);
				assert(theme::contrast(field.placeholder, field.bg) >= 3.2f);
				assert(field.caret[3] == 255);

				ChipStyle chip = chip_style();
				assert(chip.border_enabled == geometry.chip_border);
				assert(chip.radius == row_radius());
				assert(theme::contrast(chip.text, chip.bg) >= 4.5f);
				assert(theme::contrast(chip.text, chip.hover) >= 4.5f);
				assert(theme::contrast(chip.text, chip.pressed) >= 4.5f);
				assert(theme::contrast(chip.selected_text, chip.selected) >= 4.5f);
				assert(test_support::color_same_rgba(chip_text_color(ControlState.SELECTED, chip), chip.selected_text));
				assert(test_support::color_same_rgba(chip_text_color(ControlState.TOGGLED, chip), chip.selected_text));
				assert(test_support::color_same_rgba(chip_text_color(ControlState.NORMAL, chip), chip.text));

				ListRowStyle row = list_row_style();
				assert(theme::contrast(row.text, row.hover) >= 4.5f);
				assert(theme::contrast(row.text_selected, row.selected) >= 4.5f);
				assert(test_support::color_same_rgba(
					list_row_text_color(ControlState.SELECTED, row),
					row.text_selected
				));
				assert(test_support::color_same_rgba(
					list_row_text_color(ControlState.TOGGLED, row),
					row.text_selected
				));
				assert(test_support::color_same_rgba(list_row_fill(ControlState.SELECTED, row), row.selected));
				assert(test_support::color_same_rgba(list_row_fill(ControlState.TOGGLED, row), row.selected));
				assert(test_support::color_same_rgba(
					list_row_text_color(ControlState.DISABLED, row),
					row.text_disabled
				));

				PanelStyle tooltip = tooltip_style();
				assert(test_support::color_same_rgba(tooltip.fill, t.tooltip_bg));
				assert(test_support::color_same_rgba(tooltip.border, t.tooltip_border));
				assert(!tooltip.shadow_enabled);
				assert(theme::contrast(t.tooltip_text, tooltip.fill) >= 4.5f);
			}
		}
	};
}

fn void test_ansi_colors_adapt_to_panel_background()
{
	RLColor dark_bg  = { 20, 22, 26, 255 };
	RLColor light_bg = { 238, 236, 228, 255 };

	for (int i = 0; i < 8; i++)
	{
		RLColor basic         = console::ansi_basic(i, false);
		RLColor bright        = console::ansi_basic(i, true);
		RLColor dark_fixed    = console::ansi_readable_color(basic, dark_bg);
		RLColor light_fixed   = console::ansi_readable_color(bright, light_bg);
		RLColor dark_bg_fixed = console::ansi_readable_color(basic, light_bg);
		assert(dark_fixed[3] == 255);
		assert(light_fixed[3] == 255);
		assert(dark_bg_fixed[3] == 255);
		assert(theme::contrast(dark_fixed, dark_bg) >= 4.5f);
		assert(theme::contrast(light_fixed, light_bg) >= 4.5f);
		assert(theme::contrast(dark_bg_fixed, light_bg) >= 4.5f);
	}

	int[] indexes = { 16, 21, 46, 88, 196, 226, 231, 232, 250, 255 };
	foreach (int index : indexes)
	{
		RLColor color    = console::ansi_256(index);
		RLColor on_dark  = console::ansi_readable_color(color, dark_bg);
		RLColor on_light = console::ansi_readable_color(color, light_bg);
		assert(theme::contrast(on_dark, dark_bg) >= 4.5f);
		assert(theme::contrast(on_light, light_bg) >= 4.5f);
	}

	RLColor transparent = { 200, 80, 40, 0 };
	assert(test_support::color_same_rgba(console::ansi_readable_color(transparent, dark_bg), transparent));
	assert(test_support::color_same_rgba(console::ansi_readable_color(transparent, light_bg), transparent));
	assert(test_support::color_same_rgba(
		console::ansi_readable_color({ 250, 250, 250, 255 }, dark_bg),
		(RLColor) { 250, 250, 250, 255 }
	));

	RLColor blended = console::ansi_readable_background(dark_bg, dark_bg);
	assert(blended[3] == 255);
	assert(theme::contrast(blended, dark_bg) >= 1.2f);
	RLColor distinct = console::ansi_readable_background({ 210, 60, 60, 255 }, dark_bg);
	assert(test_support::color_same_rgba(distinct, (RLColor) { 210, 60, 60, 255 }));
	assert(test_support::color_same_rgba(console::ansi_readable_background(transparent, dark_bg), transparent));

	RLColor fixed_bg = console::ansi_readable_color({ 30, 30, 30, 255 }, dark_bg);
	assert(theme::contrast(fixed_bg, dark_bg) >= 4.5f);
}
fn void test_corner_radius_composes_with_style_profiles()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();

		for (usz pi = 0; pi < OVERLAY_PRESETS.len; pi++)
		{
			skin::set_preset(OVERLAY_PRESETS[pi], settings::SettingLayer.PROJECT);
			style::sync_chrome();
			style::StyleGeometry geometry = style::geometry();
			set_corner_radius(6.0f);
			assert(panel_style().radius == pxf(geometry.panel_radius));
			assert(style_panel_radius() == pxf(geometry.panel_radius));
			assert(row_radius() == pxf(geometry.row_radius));
			assert(style_card_radius() == pxf(geometry.card_radius));

			set_corner_radius(10.0f);
			assert(style_panel_radius() == pxf(geometry.panel_radius + 4.0f));
			assert(row_radius() == pxf(geometry.row_radius + 4.0f));
			assert(style_card_radius() == pxf(geometry.card_radius + 4.0f));

			set_corner_radius(0.0f);
			assert(panel_style().radius == 0.0f);
			assert(style_panel_radius() == 0.0f);
			assert(row_radius() == 0.0f);
			assert(style_card_radius() == 0.0f);
		}
		set_corner_radius(16.0f);
		assert(style_panel_radius() == pxf(10.0f));
		assert(row_radius() == pxf(10.0f));
		assert(style_card_radius() == pxf(10.0f));
		set_corner_radius(6.0f);
	};
}