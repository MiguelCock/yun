module yun::ui @test;

import raylib6::rl;
import std::math::geometry;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;

const String[] VISUAL_SYSTEM_PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

fn void test_visual_system_spacing_and_typography_tokens()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	set_font((RLFont) { }, 16);
	set_ui_scale(1.0f);
	set_dpi(1.0f, 1.0f);

	assert(SPACE_2 < SPACE_4 && SPACE_4 < SPACE_6 && SPACE_6 < SPACE_8 && SPACE_8 < SPACE_10);
	assert(SPACE_10 < SPACE_12 && SPACE_12 < SPACE_16);
	assert(PANEL_PAD == SPACE_10 && CONTROL_PAD_X == SPACE_8 && CONTROL_PAD_Y == SPACE_4);
	assert(ROW_PAD_X == SPACE_8 && ROW_GAP == SPACE_8 && HEADER_PAD_X == SPACE_10);
	Insets panel   = panel_insets();
	Insets header  = header_insets();
	Insets control = control_insets();
	Insets row     = row_insets();
	assert(panel.left == pxf((float)PANEL_PAD) && panel.top == panel.left);
	assert(header.left == pxf((float)HEADER_PAD_X) && header.top == header.left);
	assert(control.left == pxf((float)CONTROL_PAD_X) && control.top == pxf((float)CONTROL_PAD_Y));
	assert(row.left == pxf((float)ROW_PAD_X) && row.top == 0.0f);
	Rect box = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	assert(text_center_y(box, 14.0f) == 33.0f);
	assert(text_center_y({ .x = 0.0f, .y = 5.0f, .width = 10.0f, .height = 8.0f }, 14.0f) == 5.0f);

	assert(TYPE_MICRO == 10 && TYPE_CAPTION == 11 && TYPE_SMALL == 12 && TYPE_BODY == 13);
	assert(TYPE_LABEL == 14 && TYPE_TITLE == 16 && TYPE_HEADING == 18);
	assert(TYPE_MICRO < TYPE_CAPTION && TYPE_CAPTION < TYPE_SMALL && TYPE_SMALL < TYPE_BODY);
	assert(TYPE_BODY < TYPE_LABEL && TYPE_LABEL < TYPE_TITLE && TYPE_TITLE < TYPE_HEADING);
	assert(type_micro() == (float)tpx(TYPE_MICRO));
	assert(type_caption() == (float)tpx(TYPE_CAPTION));
	assert(type_small() == (float)tpx(TYPE_SMALL));
	assert(type_body() == (float)tpx(TYPE_BODY));
	assert(type_label() == (float)tpx(TYPE_LABEL));
	assert(type_title() == (float)tpx(TYPE_TITLE));
	assert(type_heading() == (float)tpx(TYPE_HEADING));

	assert(BORDER_HAIRLINE == 1.0f && BORDER_STRONG > BORDER_HAIRLINE);
	assert(FOCUS_RING_WIDTH == 1.0f && FOCUS_RING_HALO_WIDTH > FOCUS_RING_WIDTH);
	assert(ICON_CHEVRON < ICON_INLINE && ICON_INLINE < ICON_BODY && ICON_BODY < ICON_ACTION);

	set_ui_scale(1.25f);
	assert(px(SPACE_8) == 10);
	assert(type_body() == (float)tpx(TYPE_BODY));
	assert(type_body() > 13.0f);
	set_ui_scale(1.0f);
	set_font((RLFont) { }, 24);
	assert(text_scale() == 1.5f);
	assert(type_body() == 20.0f);
}

fn void test_visual_system_focus_ring_and_elevation_tokens()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	set_font((RLFont) { }, 16);
	set_ui_scale(1.0f);
	set_dpi(1.0f, 1.0f);

	Rect r                     = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	FocusRingRadiusGeometry rg = focus_ring_radius_geometry(r, 6.0f);
	assert(rg.valid && rg.inner == FOCUS_RING_WIDTH && rg.outer == FOCUS_RING_HALO_WIDTH);
	FocusRingCircleGeometry cg = focus_ring_circle_geometry({ .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 24.0f });
	assert(cg.valid && cg.color_outer - cg.color_inner == FOCUS_RING_WIDTH);
	assert(cg.halo_inner == cg.color_outer);
	assert(cg.halo_outer - cg.halo_inner == FOCUS_RING_HALO_WIDTH);

	PanelStyle panel = panel_style();
	PanelStyle modal = modal_style();
	PanelStyle tip   = tooltip_style();
	assert(panel.elevation == PanelElevation.LOW && !panel.shadow_enabled);
	assert(modal.elevation == PanelElevation.MEDIUM && modal.shadow_enabled);
	assert(tip.elevation == PanelElevation.LOW && !tip.shadow_enabled);
	PanelElevationStyle low    = panel_elevation_style(PanelElevation.LOW);
	PanelElevationStyle medium = panel_elevation_style(PanelElevation.MEDIUM);
	assert(low.dx > 0.0f && low.dy > 0.0f && low.spread > 0.0f);
	assert(low.dy >= low.dx && medium.dy > low.dy && medium.dx > low.dx);
	assert(medium.spread > low.spread);
	assert(low.min_alpha == ELEVATION_MIN_ALPHA && medium.min_alpha == ELEVATION_MIN_ALPHA);
	RLColor shadow                = { 20, 24, 30, 0 };
	RLColor expected_panel_shadow = theme::current().shadow;
	for (int layer = 1; layer <= 3; layer++)
	{
		PanelShadowLayer low_layer = panel_shadow_layer(r, 0.0f, shadow, PanelElevation.LOW, layer);
		assert(low_layer.flat);
		float expand = low.spread * (float)(layer - 1) * 0.5f;
		assert(low_layer.rect.x == r.x + low.dx && low_layer.rect.y == r.y + low.dy);
		assert(low_layer.rect.width == r.width + expand && low_layer.rect.height == r.height + expand);
		assert(low_layer.right.x == r.x + r.width && low_layer.right.y == r.y + low.dy);
		assert(low_layer.bottom.x == r.x + low.dx && low_layer.bottom.y == r.y + r.height);
		assert(low_layer.right.x >= r.x + r.width && low_layer.bottom.y >= r.y + r.height);
		float scale = layer == 1 ? 0.62f : (layer == 2 ? 0.38f : 0.24f);
		assert(((int)low_layer.color[3] & 0xFF) == (int)((float)ELEVATION_MIN_ALPHA * scale));
		PanelShadowLayer medium_layer = panel_shadow_layer(r, 0.0f, shadow, PanelElevation.MEDIUM, layer);
		assert(medium_layer.rect.x > low_layer.rect.x && medium_layer.rect.y > low_layer.rect.y);
		assert(medium_layer.rect.width > low_layer.rect.width || layer == 1);
	}
	PanelShadowLayer rounded = panel_shadow_layer(r, 12.0f, shadow, PanelElevation.LOW, 2);
	assert(!rounded.flat && rounded.radius == 12.0f + low.spread * 0.5f);
	PanelShadowLayer floor = panel_shadow_layer(r, 0.0f, expected_panel_shadow, PanelElevation.LOW, 1);
	assert(((int)floor.color[3] & 0xFF) >= (int)((float)ELEVATION_MIN_ALPHA * 0.62f));
	panel_shadow_styled(r, 0.0f, shadow, PanelElevation.LOW);
}

fn void test_visual_system_component_metrics_and_radii()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		Theme* t = theme::current();
		assert(button_style().padding_x == pxf((float)CONTROL_PAD_X));
		assert(button_style().radius == row_radius());
		assert(button_style().border_enabled == style::geometry().control_border);
		assert(chip_style().padding_x == pxf((float)CONTROL_PAD_X));
		assert(chip_style().radius == row_radius());
		assert(list_row_style().padding_x == pxf((float)ROW_PAD_X));
		assert(list_row_style().gap == pxf((float)ROW_GAP));
		assert(text_field_style().padding_x == pxf((float)CONTROL_PAD_X));
		assert(text_field_style().padding_y == pxf((float)CONTROL_PAD_Y));
		assert(text_field_style().radius == row_radius());
		assert(menu_item_style().radius == row_radius());
		assert(test_support::color_same_rgba(button_style().normal, t.control_bg));
		assert(test_support::color_same_rgba(button_style().hover, t.control_hover));
		assert(test_support::color_same_rgba(button_style().pressed, t.control_pressed));
		assert(test_support::color_same_rgba(button_style().selected, t.control_selected));
		assert(test_support::color_same_rgba(button_style().disabled, t.control_disabled));
		assert(test_support::color_same_rgba(list_row_style().selected, t.list_selected));
		assert(test_support::color_same_rgba(list_row_style().hover, t.list_hover));
		assert(test_support::color_same_rgba(menu_item_style().selected_fill, t.list_selected));
		assert(test_support::color_same_rgba(text_field_style().focus_border, t.focus_ring));
		assert(control_focus_visible(ControlState.DISABLED, true) == false);
		assert(control_focus_visible(ControlState.FOCUSED, false) == true);
		assert(control_focus_visible(ControlState.HOVER, true) == true);
		for (usz pi = 0; pi < VISUAL_SYSTEM_PRESETS.len; pi++)
		{
			skin::set_preset(VISUAL_SYSTEM_PRESETS[pi], settings::SettingLayer.PROJECT);
			style::sync_chrome();
			style::StyleGeometry geometry = style::geometry();
			assert(panel_style().radius == style_panel_radius());
			assert(style_panel_radius() == pxf(geometry.panel_radius));
			assert(row_radius() == pxf(geometry.row_radius));
			assert(style_card_radius() == pxf(geometry.card_radius));
			assert(button_style().radius == row_radius());
			assert(chip_style().radius == row_radius());
			assert(menu_item_style().radius == row_radius());
			PanelStyle panel = panel_style();
			assert(panel.radius == style_panel_radius());
			if (VISUAL_SYSTEM_PRESETS[pi].compare_to(
				"blueprint"
			) == 0 || VISUAL_SYSTEM_PRESETS[pi].compare_to("terminal") == 0)
			{
				assert(style_panel_radius() == 0.0f && row_radius() == 0.0f);
			}
		}
		set_corner_radius(10.0f);
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		style::sync_chrome();
		assert(style_panel_radius() == pxf(style::geometry().panel_radius + 4.0f));
		assert(row_radius() == pxf(style::geometry().row_radius + 4.0f));
		set_corner_radius(6.0f);
	};
}

fn void test_visual_system_state_contrast_across_themes_and_presets()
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
			for (usz pi = 0; pi < VISUAL_SYSTEM_PRESETS.len; pi++)
			{
				skin::set_preset(VISUAL_SYSTEM_PRESETS[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t             = theme::current();
				ButtonStyle button   = button_style();
				ChipStyle chip       = chip_style();
				ListRowStyle row     = list_row_style();
				TextFieldStyle field = text_field_style();
				MenuItemStyle menu   = menu_item_style();
				PanelStyle panel     = panel_style();
				RLColor panel_bg     = theme::blend(panel.fill, theme::base().window_bg);
				RLColor header_bg    = theme::blend(panel.header_bg, theme::base().window_bg);
				assert(theme::contrast(t.panel_text, panel_bg) >= 4.5f);
				assert(theme::contrast(panel.header_text, header_bg) >= 4.5f);
				assert(theme::contrast(t.focus_ring, panel_bg) >= 3.0f);
				assert(theme::contrast(button.text, button.normal) >= 4.5f);
				assert(theme::contrast(button.text, button.hover) >= 4.5f);
				assert(theme::contrast(button.text, button.pressed) >= 4.5f);
				assert(theme::contrast(button.selected_text, button.selected) >= 4.5f);
				assert(theme::contrast(chip.text, chip.bg) >= 4.5f);
				assert(theme::contrast(chip.selected_text, chip.selected) >= 4.5f);
				assert(theme::contrast(row.text, row.hover) >= 4.5f);
				assert(theme::contrast(row.text_selected, row.selected) >= 4.5f);
				assert(theme::contrast(field.text, field.bg) >= 4.5f);
				assert(theme::contrast(field.placeholder, field.bg) >= 3.2f);
				assert(theme::contrast(field.caret, field.bg) >= 4.5f);
				assert(theme::contrast(menu.text, menu.hover_fill) >= 4.5f);
				assert(theme::contrast(menu.selected_text, menu.selected_fill) >= 4.5f);
				assert(theme::contrast(t.tooltip_text, t.tooltip_bg) >= 4.5f);
				assert(test_support::color_same_rgba(button_fill(ControlState.DISABLED, button), t.control_disabled));
				assert(test_support::color_same_rgba(button_fill(ControlState.SELECTED, button), t.control_selected));
				assert(test_support::color_same_rgba(button_fill(ControlState.HOVER, button), t.control_hover));
				assert(test_support::color_same_rgba(list_row_fill(ControlState.HOVER, row), t.list_hover));
				assert(test_support::color_same_rgba(list_row_fill(ControlState.SELECTED, row), t.list_selected));
			}
		}
	};
}

fn void test_visual_system_reduced_motion_and_dpi()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	set_animations(false);
	assert(reduced_motion());
	assert(tooltip_ready(0.0, 0.0));
	Motion motion;
	motion.update(true);
	assert(motion.value == 1.0f && motion.offset(12.0f) == 0.0f);
	set_animations(true);
	assert(!reduced_motion());
	assert(!tooltip_ready(0.0, 0.1));
	assert(tooltip_ready(0.0, 0.35));

	set_font((RLFont) { }, 16);
	set_ui_scale(1.25f);
	set_dpi(1.0f, 1.0f);
	assert(px(SPACE_8) == 10);
	assert(pxf((float)SPACE_8) == 10.0f);
	assert(tpx(TYPE_BODY) == (int)(13.0f * 1.25f + 0.5f));
	assert(type_body() == (float)tpx(TYPE_BODY));
	set_ui_scale(1.0f);
	set_dpi(2.0f, 2.0f);
	assert(px(SPACE_8) == 16);
	assert(tpx(TYPE_BODY) == 26);
	set_dpi(1.0f, 1.0f);
	set_font((RLFont) { }, 16);
}