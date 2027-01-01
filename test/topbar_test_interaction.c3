module yun::topbar @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::commands;
import yun::imports;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

macro void topbar_begin_frame(x, y, down, pressed, released, enter)
{
	ui::reset_cursor();
	ui::InteractionInput _input = ui::interaction_input({ x, y }, 1.0);
	_input.set_button(rl::RLMouseButton.LEFT, down, pressed, released);
	_input.enter_pressed = enter;
	ui::interaction_begin_frame(_input);
}

fn void test_topbar_icon_button_backdrop_geometry_all_positions()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	float[4] scales = { 0.75f, 1.0f, 1.25f, 2.0f };
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale(scales[s]);
		ui::set_dpi(1.0f, 1.0f);
		for (usz p = 0; p < positions.len; p++)
		{
			TopBarPosition pos = positions[p];
			TopBar bar;
			bar.init();
			Rect button   = bar.button_rect_for(pos, 1, 3000.0f, 2000.0f);
			Rect backdrop = topbar_action_backdrop(button, pos);
			Rect icon     = topbar_icon_box(button, pos);
			assert(button.width > 0.0f && button.height > 0.0f);
			assert(backdrop.width > 0.0f && backdrop.height > 0.0f);
			assert(icon.width >= 15.0f);
			if (horizontal_position(pos))
			{
				assert(backdrop.width == button.height && backdrop.height == button.height);
				assert(test_support::rect_inside(backdrop, button));
				assert(math::is_approx(backdrop.x + backdrop.width * 0.5f, icon.x + icon.width * 0.5f, 0.01f));
				assert(math::is_approx(backdrop.y + backdrop.height * 0.5f, icon.y + icon.height * 0.5f, 0.01f));
			}
			else
			{
				assert(backdrop.x == button.x && backdrop.y == button.y && backdrop.width == button.width
					&& backdrop.height == button.height);
				assert(math::is_approx(backdrop.x + backdrop.width * 0.5f, icon.x + icon.width * 0.5f, 0.01f));
				assert(math::is_approx(backdrop.y + backdrop.height * 0.5f, icon.y + icon.height * 0.5f, 0.01f));
			}
			assert(topbar_action_backdrop_radius(backdrop) == math::min(backdrop.width, backdrop.height) * 0.5f);
			Rect before = button;
			bar.expand[1] = 1.0f;
			Rect expanded = bar.button_rect_for(pos, 1, 3000.0f, 2000.0f);
			if (horizontal_position(pos))
			{
				assert(expanded.width == ui::pxf(BUTTON_WIDTH));
				Rect wide_backdrop = topbar_action_backdrop(expanded, pos);
				Rect wide_icon     = topbar_icon_box(expanded, pos);
				assert(wide_backdrop.width == before.height);
				assert(math::is_approx(
					wide_backdrop.x + wide_backdrop.width * 0.5f,
					wide_icon.x + wide_icon.width * 0.5f,
					0.01f
				));
				assert(math::is_approx(
					wide_backdrop.x + wide_backdrop.width * 0.5f,
					backdrop.x + backdrop.width * 0.5f,
					0.01f
				));
				bar.expand[1] = 0.0f;
				bar.action_hovered[1] = true;
				bar.action_pressed[1] = true;
				bar.selected = 1;
				Rect hovered = bar.button_rect_for(pos, 1, 3000.0f, 2000.0f);
				assert(hovered.x == before.x && hovered.y == before.y && hovered.width == before.width
					&& hovered.height == before.height);
			}
			else
			{
				assert(expanded.x == before.x && expanded.y == before.y && expanded.width == before.width
					&& expanded.height == before.height);
			}
		}
	}
	set_position(TopBarPosition.TOP);
}

fn void test_topbar_update_interaction_hover_press_click_and_targets()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	float sw = 1280.0f;
	float sh = 720.0f;
	TopBar bar;
	bar.init();
	ui::interaction_reset();
	defer ui::interaction_reset();
	usz open_index = 1;
	assert(commands::bar_command(open_index).id == commands::CommandId.OPEN);
	Rect open = bar.button_rect_for(TopBarPosition.TOP, open_index, sw, sh);
	float cx  = open.x + open.width * 0.5f;
	float cy  = open.y + open.height * 0.5f;
	topbar_begin_frame(cx, cy, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 1.0, false) == -1);
	assert(bar.action_hovered[open_index] && !bar.action_pressed[open_index]);
	assert(!bar.action_hovered[0]);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Open") == 0);
	assert(ui::g_tooltip_shortcut.compare_to("Ctrl+O") == 0);
	assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
	Rect target;
	assert(ui::interaction_target_rect("topbar.action.1", &target));
	assert(target.x == open.x && target.y == open.y && target.width == open.width && target.height == open.height);
	Rect panel_target;
	assert(ui::interaction_target_rect("topbar", &panel_target));
	Rect expected_bar = bar_rect_for(TopBarPosition.TOP, sw, sh);
	assert(panel_target.x == expected_bar.x && panel_target.y == expected_bar.y
		&& panel_target.width == expected_bar.width
		&& panel_target.height == expected_bar.height);
	assert(ui::interaction_target_rect("topbar.action.10", &target));

	topbar_begin_frame(cx, cy, true, true, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 2.0, false) == -1);
	assert(bar.action_hovered[open_index] && bar.action_pressed[open_index]);
	assert(bar.active == (int)commands::CommandId.OPEN);
	assert(ui::interaction_pointer_consumed());

	topbar_begin_frame(cx, cy, false, false, true, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 3.0, false) == (int)commands::CommandId.OPEN);
	assert(!bar.action_pressed[open_index]);
	assert(bar.active == -1);
	assert(ui::interaction_pointer_consumed());
	ui::reset_cursor();
	topbar_begin_frame(cx, cy, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 4.0, false) == -1);
	assert(bar.action_hovered[open_index]);

	usz save_index = 2;
	assert(commands::bar_command(save_index).id == commands::CommandId.SAVE);
	Rect save = bar.button_rect_for(TopBarPosition.TOP, save_index, sw, sh);
	float sx  = save.x + save.width * 0.5f;
	float sy  = save.y + save.height * 0.5f;
	topbar_begin_frame(sx, sy, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 5.0, false) == -1);
	assert(bar.action_hovered[save_index]);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Save") == 0);
	assert(ui::cursor_requested() == rl::RLMouseCursor.DEFAULT);
	topbar_begin_frame(sx, sy, true, true, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 6.0, false) == -1);
	assert(bar.active == -1);
	assert(ui::interaction_pointer_consumed());
	topbar_begin_frame(sx, sy, false, false, true, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 7.0, false) == -1);
	assert(bar.active == -1);
	topbar_begin_frame(sx, sy, true, true, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 8.0, false) == -1);
	topbar_begin_frame(sx, sy, false, false, true, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 9.0, false) == (int)commands::CommandId.SAVE);
}

fn void test_topbar_tooltips_labels_and_dynamic_arrow_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_imports();
	defer test_support::reset_imports();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	float sw = 1280.0f;
	float sh = 720.0f;
	TopBar bar;
	bar.init();
	ui::interaction_reset();
	defer ui::interaction_reset();

	usz search_index = 3;
	assert(commands::bar_command(search_index).id == commands::CommandId.SEARCH_REPLACE_PROJECT);
	assert(topbar_button_label(commands::bar_command(search_index)).compare_to("Search") == 0);
	Rect search = bar.button_rect_for(TopBarPosition.TOP, search_index, sw, sh);
	topbar_begin_frame(search.x + search.width * 0.5f, search.y + search.height * 0.5f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 1.0, false) == -1);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Search and Replace in Project") == 0);
	assert(ui::g_tooltip_shortcut.compare_to("Ctrl+Shift+H") == 0);

	usz arrows_index = 8;
	assert(commands::bar_command(arrows_index).id == commands::CommandId.TOGGLE_ARROWS_OVERLAY);
	Rect arrows = bar.button_rect_for(TopBarPosition.TOP, arrows_index, sw, sh);
	topbar_begin_frame(arrows.x + arrows.width * 0.5f, arrows.y + arrows.height * 0.5f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 2.0, false) == -1);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Connections: related") == 0);
	assert(ui::g_tooltip_shortcut.compare_to("Ctrl+Shift+A") == 0);
	imports::cycle_mode();
	topbar_begin_frame(arrows.x + arrows.width * 0.5f, arrows.y + arrows.height * 0.5f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, false, 3.0, false) == -1);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Connections: all") == 0);

	usz settings_index = 9;
	usz agents_index   = 10;
	assert(commands::bar_command(settings_index).icon_only);
	bar.expand[settings_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, settings_index, sw, sh).width == ui::pxf(ICON_BUTTON_WIDTH));
	bar.expand[agents_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, agents_index, sw, sh).width == ui::pxf(BUTTON_WIDTH));
	set_position(TopBarPosition.LEFT);
	bar.expand[agents_index] = 1.0f;
	Rect vertical = bar.button_rect_for(TopBarPosition.LEFT, agents_index, sw, sh);
	assert(vertical.width == ui::pxf(VERTICAL_WIDTH - PADDING_X * 2.0f));
	assert(topbar_button_label(commands::bar_command(agents_index)).compare_to("Agents") == 0);
	set_position(TopBarPosition.TOP);
}

fn void test_topbar_keyboard_focus_order_activation_and_restoration()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	float sw = 1280.0f;
	float sh = 720.0f;
	(void)sh;
	TopBar bar;
	bar.init();
	bar.selected = 1;
	ui::interaction_reset();
	defer ui::interaction_reset();
	topbar_begin_frame(-200.0f, -200.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 1.0, true) == -1);
	assert(ui::interaction_focused() == topbar_action_widget(1));
	assert(bar.selected == 1);
	ui::WidgetId next = ui::interaction_focus_next(false);
	assert(next == topbar_action_widget(2));
	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 2.0, true) == -1);
	assert(ui::interaction_focused() == topbar_action_widget(1));

	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, true);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 3.0, true) == (int)commands::CommandId.OPEN);

	bar.move_selection(1, true, true);
	assert(bar.selected == 2);
	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 4.0, true) == -1);
	assert(ui::interaction_focused() == topbar_action_widget(2));

	ui::InteractionScope saved = ui::interaction_focus_capture_overlay();
	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 5.0, true) == -1);
	assert(ui::interaction_focused() == 0);
	ui::interaction_focus_release(saved);
	assert(ui::interaction_focused() == topbar_action_widget(2));

	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 6.0, false) == -1);
	assert(ui::interaction_focused() == 0);

	ui::WidgetId other = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 9999);
	ui::interaction_focus_set(other);
	topbar_begin_frame(sw + 50.0f, sh + 50.0f, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 7.0, false) == -1);
	assert(ui::interaction_focused() == other);
}

fn void test_topbar_zoom_targets_and_hover_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	ui::interaction_reset();
	defer ui::interaction_reset();
	ZoomLayout expected = layout_zoom_controls(bar_rect_for(TopBarPosition.TOP, 1280.0f, 720.0f), 0.0f);
	float zoom_cx       = expected.out.x + expected.out.width * 0.5f;
	float zoom_cy       = expected.out.y + expected.out.height * 0.5f;
	topbar_begin_frame(zoom_cx, zoom_cy, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 1.0, false) == -1);
	assert(bar.zoom_out_hit.x == expected.out.x && bar.zoom_out_hit.width == expected.out.width);
	assert(bar.zoom_pct_hit.x == expected.pct.x && bar.zoom_pct_hit.width == expected.pct.width);
	assert(bar.zoom_in_hit.x == expected.in.x && bar.zoom_in_hit.width == expected.in.width);
	assert(bar.zoom_out_state == ui::ControlState.HOVER);
	assert(bar.zoom_pct_state == ui::ControlState.NORMAL);
	assert(ui::g_tooltip_active && ui::g_tooltip.compare_to("Zoom Out") == 0);
	assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
	Rect target;
	assert(ui::interaction_target_rect("topbar.zoom.out", &target));
	assert(target.x == expected.out.x && target.width == expected.out.width);
	topbar_begin_frame(zoom_cx, zoom_cy, true, true, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 2.0, false) == (int)commands::CommandId.ZOOM_OUT);
	assert(bar.zoom_repeat.direction == -1);
	assert(ui::interaction_pointer_consumed());
}

fn void test_topbar_reduced_motion_and_states_do_not_shift_layout()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	float sw = 1280.0f;
	float sh = 720.0f;
	TopBar bar;
	bar.init();
	Rect base = bar.button_rect_for(TopBarPosition.TOP, 1, sw, sh);
	float cx  = base.x + base.width * 0.5f;
	float cy  = base.y + base.height * 0.5f;
	ui::interaction_reset();
	defer ui::interaction_reset();
	ui::set_animations(true);
	topbar_begin_frame(cx, cy, false, false, false, false);
	(void)bar.update_for(1280.0f, 720.0f, true, true, 1.0, true);
	bar.selected = 1;
	topbar_begin_frame(cx, cy, false, false, false, false);
	(void)bar.update_for(1280.0f, 720.0f, true, true, 2.0, true);
	Rect animated = bar.button_rect_for(TopBarPosition.TOP, 1, sw, sh);
	assert(animated.x == base.x && animated.y == base.y && animated.width == base.width
		&& animated.height == base.height);
	assert(bar.expand[1] == 0.0f);
	ui::set_animations(false);
	topbar_begin_frame(cx, cy, false, false, false, false);
	assert(bar.update_for(1280.0f, 720.0f, true, true, 3.0, true) == -1);
	Rect reduced = bar.button_rect_for(TopBarPosition.TOP, 1, sw, sh);
	assert(reduced.x == base.x && reduced.y == base.y && reduced.width == base.width && reduced.height == base.height);
	assert(bar.expand[1] == 0.0f);
	assert(bar.action_hovered[1]);
	assert(ui::reduced_motion());
}

fn void test_topbar_style_contrast_across_themes_and_presets()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[] presets = { "classic", "paper", "blueprint", "terminal" };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < presets.len; pi++)
			{
				skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t              = theme::current();
				ui::ButtonStyle style = topbar_button_style();
				assert(style.normal[3] == (char)0);
				assert(style.disabled[3] == (char)0);
				assert(test_support::color_same_rgba(style.hover, t.topbar_hover));
				assert(test_support::color_same_rgba(style.pressed, t.control_pressed));
				assert(test_support::color_same_rgba(style.selected, t.control_selected));
				assert(test_support::color_same_rgba(style.toggled, t.control_toggled));
				assert(theme::contrast(topbar_icon_color(ui::ControlState.NORMAL, style), t.topbar_bg) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.HOVER, style), style.hover) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.FOCUSED, style), style.hover) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.PRESSED, style), style.pressed) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.TOGGLED, style), style.toggled) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.DISABLED, style), t.topbar_bg) >= 3.0f);
				assert(theme::contrast(style.selected_text, style.selected) >= 4.5f);
				assert(theme::contrast(style.selected_text, style.toggled) >= 4.5f);
			}
		}
	};
}