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
import yun::topbar_test_helpers;
import yun::ui;

macro void topbar_regression_begin(x, y, enter)
{
	ui::reset_cursor();
	ui::InteractionInput _input = ui::interaction_input({ x, y }, 1.0);
	_input.enter_pressed = enter;
	ui::interaction_begin_frame(_input);
}

fn void test_topbar_update_layout_first_frame_resize_label_dpi()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	RLGlyphInfo[128] glyphs;
	RLFont font = topbar_test_helpers::topbar_test_font(&glyphs[0]);
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	topbar_regression_begin(-200.0f, -200.0f, false);
	assert(bar.update_frame(
		1280.0f,
		720.0f,
		topbar_test_helpers::topbar_test_frame(font, 1.0f, true),
		1.0,
		false
	) == -1);
	assert(math::is_approx(bar.zoom_label_width, 64.0f, 0.01f));
	ZoomLayout expected = layout_zoom_controls(bar_rect_for(TopBarPosition.TOP, 1280.0f, 720.0f), 64.0f);
	assert(bar.zoom_out_hit.x == expected.out.x && bar.zoom_out_hit.width == expected.out.width);
	assert(bar.zoom_pct_hit.x == expected.pct.x && bar.zoom_pct_hit.width == expected.pct.width);
	assert(bar.zoom_in_hit.x == expected.in.x && bar.zoom_in_hit.width == expected.in.width);
	assert(test_support::rect_visible(bar.counter_hit));
	Rect target;
	assert(ui::interaction_target_rect("topbar.action.1", &target));
	assert(ui::interaction_target_rect("topbar.zoom.out", &target));
	assert(target.x == expected.out.x && target.y == expected.out.y && target.width == expected.out.width);
	assert(ui::interaction_target_rect("topbar.problems", &target));
	assert(target.x == bar.counter_hit.x && target.y == bar.counter_hit.y);
	assert(ui::interaction_target_rect("topbar.zoom.pct", &target));
	assert(target.x == expected.pct.x && target.width == expected.pct.width);

	assert(bar.update_frame(
		1280.0f,
		720.0f,
		topbar_test_helpers::topbar_test_frame(font, 10.0f, true),
		2.0,
		false
	) == -1);
	assert(math::is_approx(bar.zoom_label_width, 80.0f, 0.01f));
	ZoomLayout wide = layout_zoom_controls(bar_rect_for(TopBarPosition.TOP, 1280.0f, 720.0f), 80.0f);
	assert(math::is_approx(wide.pct.width, 80.0f + ui::pxf(ZOOM_PCT_PADDING) * 2.0f, 0.01f));
	assert(math::is_approx(bar.zoom_pct_hit.width, wide.pct.width, 0.01f));
	assert(bar.zoom_out_hit.x == wide.out.x && bar.zoom_in_hit.x == wide.in.x);
	assert(ui::interaction_target_rect("topbar.zoom.pct", &target));
	assert(target.x == wide.pct.x && target.width == wide.pct.width);

	assert(bar.update_frame(
		1600.0f,
		900.0f,
		topbar_test_helpers::topbar_test_frame(font, 10.0f, true),
		3.0,
		false
	) == -1);
	Rect resized            = bar_rect_for(TopBarPosition.TOP, 1600.0f, 900.0f);
	ZoomLayout resized_zoom = layout_zoom_controls(resized, 80.0f);
	assert(bar.zoom_in_hit.x == resized_zoom.in.x && bar.zoom_out_hit.y == resized_zoom.out.y);
	assert(test_support::rect_inside(bar.zoom_out_hit, resized));
	assert(ui::interaction_target_rect("topbar.zoom.in", &target));
	assert(target.x == resized_zoom.in.x);

	assert(bar.update_frame(
		480.0f,
		720.0f,
		topbar_test_helpers::topbar_test_frame(font, 10.0f, true),
		4.0,
		false
	) == -1);
	Rect compact_bar = bar_rect_for(TopBarPosition.TOP, 480.0f, 720.0f);
	assert(test_support::rect_inside(bar.zoom_out_hit, compact_bar));
	assert(test_support::rect_inside(bar.zoom_pct_hit, compact_bar));
	assert(test_support::rect_inside(bar.zoom_in_hit, compact_bar));
	Rect backdrop = topbar_action_backdrop(
		bar.button_rect_for(TopBarPosition.TOP, 0, 480.0f, 720.0f),
		TopBarPosition.TOP
	);
	Rect button0 = bar.button_rect_for(TopBarPosition.TOP, 0, 480.0f, 720.0f);
	assert(test_support::rect_inside(backdrop, button0));

	set_position(TopBarPosition.LEFT);
	assert(bar.update_frame(
		1280.0f,
		720.0f,
		topbar_test_helpers::topbar_test_frame(font, 10.0f, true),
		5.0,
		false
	) == -1);
	Rect vertical_bar = bar_rect_for(TopBarPosition.LEFT, 1280.0f, 720.0f);
	assert(!bar.status_horizontal);
	assert(!bar.status_layout_valid);
	assert(!test_support::rect_visible(bar.zoom_out_hit));
	assert(!ui::interaction_target_rect("topbar.zoom.out", &target));
	set_position(TopBarPosition.TOP);

	float[3] layout_scales = { 1.0f, 1.5f, 2.0f };
	float[4] ui_scales     = { 0.75f, 1.0f, 1.25f, 2.0f };
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	for (usz li = 0; li < layout_scales.len; li++)
	{
		for (usz ui_i = 0; ui_i < ui_scales.len; ui_i++)
		{
			ui::set_dpi(layout_scales[li], layout_scales[li]);
			ui::set_ui_scale(ui_scales[ui_i]);
			for (usz pi = 0; pi < positions.len; pi++)
			{
				TopBarPosition pos = positions[pi];
				set_position(pos);
				bar.init();
				assert(bar.update_frame(
					1280.0f,
					720.0f,
					topbar_test_helpers::topbar_test_frame(font, 10.0f, true),
					6.0 + (double)li,
					false
				) == -1);
				Rect bar_r = bar_rect_for(pos, 1280.0f, 720.0f);
				if (horizontal_position(pos))
				{
					assert(bar.status_layout_valid);
					assert(math::is_approx(bar.status_geometry.text_size, status_text_size(pos), 0.01f));
					if (test_support::rect_visible(bar.zoom_out_hit))
					{
						assert(test_support::rect_inside(bar.zoom_out_hit, bar_r));
					}
					if (test_support::rect_visible(bar.counter_hit))
					{
						assert(test_support::rect_inside(bar.counter_hit, bar_r));
					}
				}
				else
				{
					assert(!bar.status_layout_valid);
					assert(!test_support::rect_visible(bar.zoom_out_hit));
					assert(!test_support::rect_visible(bar.counter_hit));
				}
				for (usz i = 0; i < commands::bar_command_count(); i++)
				{
					Rect button = bar.button_rect_for(pos, i, 1280.0f, 720.0f);
					if (!test_support::rect_visible(button)) continue;
					Rect chrome = topbar_action_backdrop(button, pos);
					assert(test_support::rect_visible(chrome));
					assert(test_support::rect_inside(chrome, button));
				}
			}
		}
	}
	ui::set_dpi(1.0f, 1.0f);
	ui::set_ui_scale(1.0f);
	set_position(TopBarPosition.TOP);
}

fn void test_topbar_compact_backdrop_dot_geometry_and_active_contrast()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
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
				Rect compact = {
					.x = 20.0f,
					.y = 12.0f,
					.width = ui::pxf(ZOOM_BUTTON_WIDTH),
					.height = ui::pxf(BUTTON_HEIGHT),
				};
				Rect backdrop = topbar_action_backdrop(compact, pos);
				if (horizontal_position(pos))
				{
					assert(math::is_approx(backdrop.width, math::min(compact.width, compact.height), 0.001f));
					assert(backdrop.width <= compact.width + 0.001f);
					assert(test_support::rect_inside(backdrop, compact));
				}
				else
				{
					assert(backdrop.x == compact.x && backdrop.width == compact.width);
					assert(backdrop.y == compact.y && backdrop.height == compact.height);
				}
				TopBarActiveDot dot = topbar_active_dot_geometry(compact, pos, backdrop);
				assert(dot.radius > 0.0f);
				if (horizontal_position(pos))
				{
					RLVector2 center = {
						backdrop.x + backdrop.width * 0.5f,
						backdrop.y + backdrop.height * 0.5f,
					};
					float required = topbar_action_backdrop_radius(backdrop) + 3.0f + dot.radius + ui::pxf(0.5f);
					assert(topbar_point_distance(dot.center, center) >= required - 0.01f);
				}
				else
				{
					assert(dot.center[0] >= compact.x + compact.width + ui::pxf(5.0f) - 0.01f);
					assert(dot.center[1] >= compact.y && dot.center[1] <= compact.y + compact.height);
				}
				set_position(pos);
				for (usz w = 0; w < 3; w++)
				{
					float screen_w = w == 0 ? 300.0f : (w == 1 ? 420.0f : 560.0f);
					Rect bar_r     = bar_rect_for(pos, screen_w, 720.0f);
					for (usz i = 0; i < commands::bar_command_count(); i++)
					{
						Rect button = bar.button_rect_for(pos, i, screen_w, 720.0f);
						if (!test_support::rect_visible(button)) continue;
						Rect chrome = topbar_action_backdrop(button, pos);
						assert(test_support::rect_visible(chrome));
						assert(test_support::rect_inside(chrome, button));
						TopBarActiveDot d = topbar_active_dot_geometry(button, pos, chrome);
						assert(d.radius > 0.0f);
						if (horizontal_position(pos))
						{
							assert(chrome.width <= button.width + 0.001f);
							assert(d.center[0] >= bar_r.x && d.center[0] <= bar_r.x + bar_r.width);
							assert(d.center[1] >= bar_r.y && d.center[1] <= bar_r.y + bar_r.height);
						}
						else
						{
							assert(d.center[0] + d.radius <= bar_r.x + bar_r.width + 0.001f);
							assert(d.center[0] >= bar_r.x + bar_r.width - ui::pxf(PADDING_X) + 0.01f);
						}
					}
				}
			}
		}
		set_position(TopBarPosition.TOP);
		ui::set_ui_scale(1.0f);
		ui::set_dpi(1.0f, 1.0f);
		String[] presets = { "classic", "paper", "blueprint", "terminal" };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < presets.len; pi++)
			{
				skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t    = theme::current();
				RLColor dot = topbar_active_dot_color(commands::CommandId.TOGGLE_EXPLORER, imports::ArrowMode.OFF);
				assert(theme::contrast(dot, t.topbar_bg) >= 3.0f);
				RLColor warn = topbar_active_dot_color(
					commands::CommandId.TOGGLE_ARROWS_OVERLAY,
					imports::ArrowMode.ALL
				);
				assert(theme::contrast(warn, t.topbar_bg) >= 3.0f);
				ui::ButtonStyle style = topbar_button_style();
				assert(ui::control_focus_visible(ui::ControlState.TOGGLED, true));
				assert(theme::contrast(topbar_icon_color(ui::ControlState.TOGGLED, style), style.toggled) >= 4.5f);
				assert(theme::contrast(topbar_icon_color(ui::ControlState.TOGGLED, style), t.topbar_bg) >= 3.0f);
			}
		}
	};
}

fn void test_topbar_overlay_keyboard_suppression_and_focus_scope()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	TopBar bar;
	bar.init();
	bar.selected = 1;
	TopBarFrame frame = { .has_project = true, .has_buffer = true, .zoom = 1.0f };
	topbar_regression_begin(-200.0f, -200.0f, true);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 1.0, true, false) == -1);
	assert(bar.focus_scope == 0);
	assert(ui::interaction_focused() == 0);
	topbar_regression_begin(-200.0f, -200.0f, true);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 2.0, true, true) == (int)commands::CommandId.OPEN);
	assert(bar.focus_scope != 0);
	assert(ui::interaction_focus_scope() == bar.focus_scope);
	assert(ui::interaction_focused() == topbar_action_widget(1));
	ui::InteractionScope overlay = ui::interaction_focus_capture_overlay();
	assert(ui::interaction_focus_scope() == overlay && ui::interaction_focused() == 0);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 3.0, true, true) == -1);
	assert(ui::interaction_focus_scope() == overlay);
	assert(ui::interaction_focused() == 0);
	assert(ui::interaction_focus_next(false) == 0);
	ui::interaction_focus_release(overlay);
	assert(ui::interaction_focus_scope() == bar.focus_scope);
	assert(ui::interaction_focused() == topbar_action_widget(1));
	assert(ui::interaction_focus_next(false) == topbar_action_widget(2));
	topbar_regression_begin(-200.0f, -200.0f, false);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 4.0, false, true) == -1);
	assert(bar.focus_scope == 0);
	assert(ui::interaction_focused() == 0);

	ui::InteractionScope foreign = ui::interaction_focus_capture_overlay();
	bar.selected = 1;
	topbar_regression_begin(-200.0f, -200.0f, true);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 5.0, true, true) == (int)commands::CommandId.OPEN);
	assert(bar.focus_scope != 0 && bar.focus_scope != foreign);
	assert(ui::interaction_focus_scope() == bar.focus_scope);
	assert(ui::interaction_focused() == topbar_action_widget(1));
	assert(ui::interaction_focus_next(false) == topbar_action_widget(2));
	topbar_regression_begin(-200.0f, -200.0f, false);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 6.0, false, true) == -1);
	assert(ui::interaction_focus_scope() == foreign);
	assert(ui::interaction_focused() == 0);
	ui::interaction_focus_release(foreign);
	assert(ui::interaction_focus_scope() == 0);
}

fn void test_topbar_finish_frame_clears_skipped_state_and_targets()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	TopBarFrame frame = { .has_project = true, .has_buffer = true, .zoom = 1.0f };
	Rect open         = bar.button_rect_for(TopBarPosition.TOP, 1, 1280.0f, 720.0f);
	topbar_regression_begin(open.x + open.width * 0.5f, open.y + open.height * 0.5f, false);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 1.0, false, true) == -1);
	assert(bar.action_hovered[1]);
	bar.zoom_repeat.start(1, 1.0);
	bar.zoom_out_state = ui::ControlState.HOVER;
	Rect target;
	assert(ui::interaction_target_rect("topbar.action.1", &target));
	assert(ui::interaction_target_rect("topbar", &target));
	ui::WidgetId other = ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, 4455);
	ui::interaction_register_target(other, "other.widget", { .x = 1.0f, .y = 1.0f, .width = 4.0f, .height = 4.0f });

	bar.begin_frame();
	assert(!bar.action_hovered[1] && bar.zoom_out_state == ui::ControlState.NORMAL);
	assert(ui::interaction_target_rect("topbar.action.1", &target));
	bar.finish_frame();
	assert(!bar.action_hovered[1] && bar.action_pressed[1] == false);
	assert(bar.zoom_out_state == ui::ControlState.NORMAL && bar.zoom_pct_state == ui::ControlState.NORMAL);
	assert(bar.zoom_in_state == ui::ControlState.NORMAL && bar.zoom_repeat.direction == 0);
	assert(bar.active == -1);
	assert(!ui::interaction_target_rect("topbar", &target));
	assert(!ui::interaction_target_rect("topbar.action.1", &target));
	assert(!ui::interaction_target_rect("topbar.zoom.out", &target));
	assert(!ui::interaction_target_rect("topbar.problems", &target));
	assert(ui::interaction_target_rect("other.widget", &target));

	topbar_regression_begin(open.x + open.width * 0.5f, open.y + open.height * 0.5f, false);
	assert(bar.update_frame(1280.0f, 720.0f, frame, 2.0, false, true) == -1);
	assert(bar.action_hovered[1]);
	bar.finish_frame();
	assert(bar.action_hovered[1]);
	assert(ui::interaction_target_rect("topbar.action.1", &target));
	bar.begin_frame();
	bar.finish_frame();
	assert(!bar.action_hovered[1]);
	assert(!ui::interaction_target_rect("topbar.action.1", &target));
}