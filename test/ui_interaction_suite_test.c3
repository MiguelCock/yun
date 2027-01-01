module yun @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::commands;
import yun::config;
import yun::editor;
import yun::editor_test_helpers;
import yun::input;
import yun::keymap;
import yun::menu;
import yun::palette;
import yun::project;
import yun::test_support;
import yun::ui;

fn void test_interaction_semantic_targets_and_frame_isolation()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		ui::WidgetId panel = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 11);
		Rect bounds        = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
		ui::interaction_register_target(panel, "panel", bounds);
		ui::interaction_register_target_indexed(
			ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 12),
			"row.",
			3,
			{ .x = 20.0f, .y = 30.0f, .width = 50.0f, .height = 20.0f }
		);
		Rect found;
		Vec2 center;
		assert(ui::interaction_target_rect("panel", &found));
		assert(found.x == 10.0f && found.y == 20.0f && found.width == 100.0f && found.height == 40.0f);
		assert(ui::interaction_target_center("row.3", &center));
		assert(center[0] == 45.0f && center[1] == 40.0f);
		assert(ui::interaction_widget_name(panel).compare_to("panel") == 0);
		assert(!ui::interaction_target_rect("row.2", &found));
		assert(ui::interaction_target_count() == 2);

		Rect moved = { .x = 60.0f, .y = 70.0f, .width = 80.0f, .height = 30.0f };
		ui::interaction_register_target(panel, "panel", moved);
		assert(ui::interaction_target_rect("panel", &found));
		assert(found.x == 60.0f && found.y == 70.0f);
		ui::interaction_unregister_target_prefix("row.");
		assert(!ui::interaction_target_rect("row.3", &found));
		assert(ui::interaction_target_rect("panel", &found));
		ui::interaction_unregister_target("panel");
		assert(!ui::interaction_target_rect("panel", &found));
		assert(ui::interaction_target_count() == 0);

		input::InputSnapshot stale = { };
		stale.mouse_x = 45.0f;
		stale.mouse_y = 40.0f;
		stale.mouse_down[(int)rl::RLMouseButton.LEFT] = true;
		stale.mouse_pressed[(int)rl::RLMouseButton.LEFT] = true;
		input::virtual_begin_frame(stale);
		assert(input::window_focused());
		visual_suite_reset_input();
		visual_suite_begin_input_frame(1.0);
		assert(!ui::interaction_pointer_valid());
		assert(ui::interaction_pointer()[0] < -1000.0f);
		assert(input::window_focused());
		assert(!ui::interaction_pointer_down(rl::RLMouseButton.LEFT));
		assert(input::mouse_position()[0] < -1000.0f);

		visual_suite_set_pointer({ 50.0f, 60.0f });
		visual_suite_begin_input_frame(2.0);
		assert(ui::interaction_pointer_valid());
		assert(ui::interaction_pointer()[0] == 50.0f && ui::interaction_pointer()[1] == 60.0f);
		assert(input::mouse_position()[0] == 50.0f && input::mouse_position()[1] == 60.0f);
		visual_suite_set_pointer_button(true, true);
		visual_suite_begin_input_frame(3.0);
		assert(ui::interaction_pointer_down(rl::RLMouseButton.LEFT));
		assert(ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT));
		assert(input::mouse_button_down(rl::RLMouseButton.LEFT));
		assert(input::mouse_button_pressed(rl::RLMouseButton.LEFT));
		visual_suite_reset_input();
	};
}

fn void test_pointer_hover_drift_regression_for_menu_and_palette()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);

		menu::Menu m;
		m.init(tmem);
		defer m.destroy();
		String[3] items = { "New file", "New folder", "Rename" };
		m.open_at({ 0.0f, 0.0f }, items[..]);
		Rect panel                 = m.panel_rect();
		float row1_y               = panel.y + (float)ui::px(6) + (float)ui::px(26) * 1.5f;
		input::InputSnapshot stale = { };
		stale.mouse_x = panel.x + 8.0f;
		stale.mouse_y = row1_y;
		stale.mouse_down[(int)rl::RLMouseButton.LEFT] = true;
		stale.mouse_pressed[(int)rl::RLMouseButton.LEFT] = true;
		input::virtual_begin_frame(stale);
		visual_suite_reset_input();
		visual_suite_begin_input_frame(1.0);
		assert(m.update(&km) == -1);
		assert(m.open && m.selected == 0);
		assert(!ui::interaction_pointer_consumed());
		Rect target;
		assert(ui::interaction_target_rect("menu", &target));
		assert(ui::interaction_target_rect("menu.row.1", &target));
		assert(!ui::interaction_target_rect("menu.row.9", &target));
		m.close();
		assert(!ui::interaction_target_rect("menu", &target));
		assert(!ui::interaction_target_rect("menu.row.1", &target));

		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::set_animations(false);
		p.show();
		p.filter();
		p.selected = 0;
		Rect ppanel                        = p.panel_rect();
		Rect list                          = p.list_bounds(ppanel);
		input::InputSnapshot stale_palette = { };
		stale_palette.mouse_x = list.x + 20.0f;
		stale_palette.mouse_y = list.y + (float)ui::px(26) * 2.5f;
		stale_palette.mouse_down[(int)rl::RLMouseButton.LEFT] = true;
		stale_palette.mouse_pressed[(int)rl::RLMouseButton.LEFT] = true;
		input::virtual_begin_frame(stale_palette);
		visual_suite_begin_input_frame(2.0);
		assert(p.update(&km, true, true, 2.0) == -1);
		assert(p.open && p.selected == 0);
		assert(!p.consumed);
		assert(!ui::interaction_pointer_valid());
		Rect palette_target;
		Vec2 target_center;
		assert(ui::interaction_target_rect("palette", &palette_target));
		assert(ui::interaction_target_rect("palette.field", &palette_target));
		assert(ui::interaction_target_center("palette.row.0", &target_center));
		assert(ui::interaction_target_center("palette.row.2", &target_center));
		p.close();
		assert(!ui::interaction_target_rect("palette", &palette_target));
	};
}

fn void test_overlay_focus_capture_click_through_and_drag_cancel()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		WidgetId canvas_card = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 5);
		WidgetId overlay_btn = ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 6);
		Rect card            = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		Rect btn             = { .x = 120.0f, .y = 0.0f, .width = 60.0f, .height = 30.0f };

		ui::InteractionInput down = ui::interaction_input({ 20.0f, 20.0f }, 1.0);
		down.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(down);
		ui::interaction_push_layer(canvas_card, (int)ui::InteractionLayer.CANVAS);
		assert(ui::interaction_press(canvas_card, card));
		ui::interaction_capture_pointer(canvas_card, rl::RLMouseButton.LEFT);
		assert(ui::interaction_drag_active(canvas_card));
		ui::interaction_pop_layer();
		assert(ui::interaction_is_pressed(canvas_card));
		ui::interaction_focus_set(canvas_card);

		ui::InteractionScope overlay_scope = ui::interaction_focus_capture_overlay();
		assert(overlay_scope != 0);
		assert(ui::interaction_pointer_capture() == 0);
		assert(ui::interaction_press_origin() == 0);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_set(overlay_btn);

		ui::InteractionInput click = ui::interaction_input({ 140.0f, 10.0f }, 2.0);
		click.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(click);
		ui::interaction_push_layer(overlay_btn, (int)ui::InteractionLayer.POPUP);
		assert(ui::interaction_press(overlay_btn, btn));
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		assert(ui::interaction_pointer_consumed());
		ui::interaction_push_layer(canvas_card, (int)ui::InteractionLayer.CANVAS);
		assert(!ui::interaction_press(canvas_card, card));
		assert(!ui::interaction_click(canvas_card, card));
		ui::interaction_pop_layer();

		ui::InteractionInput outside = ui::interaction_input({ 300.0f, 300.0f }, 3.0);
		outside.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(outside);
		ui::interaction_push_layer(overlay_scope, (int)ui::InteractionLayer.POPUP);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		ui::interaction_focus_release(overlay_scope);
		assert(ui::interaction_focused() == canvas_card);
		assert(ui::interaction_focus_scope() == 0);
		ui::interaction_push_layer(canvas_card, (int)ui::InteractionLayer.CANVAS);
		assert(!ui::interaction_pointer_in(card));
		ui::interaction_pop_layer();

		ui::interaction_focus_set(canvas_card);
		ui::InteractionScope escape_scope = ui::interaction_focus_capture_overlay();
		assert(escape_scope != 0 && ui::interaction_focused() == 0);
		ui::InteractionInput escape = ui::interaction_input({ 0.0f, 0.0f }, 4.0);
		escape.tab_pressed = true;
		ui::interaction_begin_frame(escape);
		ui::interaction_focus_register(overlay_btn, 1);
		assert(ui::interaction_focus_handle_input());
		assert(ui::interaction_focused() == overlay_btn);
		ui::InteractionInput close_in = ui::interaction_input({ 0.0f, 0.0f }, 5.0);
		close_in.escape_pressed = true;
		ui::interaction_begin_frame(close_in);
		assert(ui::interaction_focus_handle_input());
		assert(ui::interaction_focus_scope() == 0 && ui::interaction_focused() == canvas_card);
	};
}

fn void test_hover_press_drag_capture_and_disabled_states()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		WidgetId id = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 21);
		Rect bounds = { .x = 10.0f, .y = 10.0f, .width = 80.0f, .height = 30.0f };
		ui::interaction_begin_frame(ui::interaction_input({ 20.0f, 20.0f }, 1.0));
		assert(ui::interaction_hover(id, bounds));
		assert(ui::interaction_is_hovered(id));
		ui::InteractionInput press = ui::interaction_input({ 20.0f, 20.0f }, 2.0);
		press.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(press);
		assert(ui::interaction_press(id, bounds));
		assert(ui::interaction_is_pressed(id));
		ui::interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
		ui::InteractionInput release = ui::interaction_input({ 40.0f, 20.0f }, 3.0);
		release.set_button(rl::RLMouseButton.LEFT, false, false, true);
		ui::interaction_begin_frame(release);
		assert(ui::interaction_pointer_capture() == id);
		assert(!ui::interaction_drag_active(id));
		ui::interaction_begin_frame(ui::interaction_input({ 40.0f, 20.0f }, 4.0));
		assert(ui::interaction_pointer_capture() == 0);

		ui::Control control;
		Rect r = { .x = 0.0f, .y = 0.0f, .width = 50.0f, .height = 20.0f };
		assert(!control.update(r, ui::control_input({ 10.0f, 10.0f }, true, true, true, false, true)));
		assert(control.state == ui::ControlState.DISABLED);
		assert(!control.pressed && !control.press_origin && !control.clicked);
		assert(control.focused && control.disabled);
	};
}

fn void test_menu_and_palette_disabled_items_do_not_activate()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		menu::Menu m;
		m.init(tmem);
		defer m.destroy();
		String[3] items = { "Open", "Disabled", "Rename" };
		bool[3] enabled = { true, false, true };
		m.open_at({ 0.0f, 0.0f }, items[..]);
		m.open_with({ 0.0f, 0.0f }, items[..], enabled[..]);
		Rect panel = m.panel_rect();
		Rect row1 = {
			.x = panel.x + 8.0f,
			.y = panel.y + (float)ui::px(6) + (float)ui::px(26) * 1.5f,
			.width = 1.0f,
			.height = 1.0f,
		};
		ui::InteractionInput press = ui::interaction_input({ row1.x, row1.y }, 1.0);
		press.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(press);
		assert(m.update(&km) == -1);
		assert(m.open && m.selected == 0 && !m.is_enabled(1));
		m.close();

		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::set_animations(false);
		p.show();
		(void)p.paste_text("save");
		p.filter();
		int save_index = -1;
		for (sz i = 0; i < p.results.len(); i++)
		{
			if (p.results[i] == (int)commands::CommandId.SAVE)
			{
				save_index = (int)i;
				break;
			}
		}
		assert(save_index >= 0);
		assert(!p.enabled_of((int)commands::CommandId.SAVE, true, false));
		p.selected = save_index;
		p.scroll = 0;
		Rect palette_panel = p.panel_rect();
		Rect list          = p.list_bounds(palette_panel);
		Rect row_rect = {
			.x = list.x + 10.0f,
			.y = list.y + (float)ui::px(26) * ((float)save_index - (float)p.scroll) + 4.0f,
			.width = 1.0f,
			.height = 1.0f,
		};
		ui::InteractionInput palette_press = ui::interaction_input({ row_rect.x, row_rect.y }, 2.0);
		palette_press.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(palette_press);
		assert(p.update(&km, true, false, 2.0) == -1);
		assert(p.open);
		assert(ui::interaction_pointer_consumed());
	};
}

fn void test_scroll_clipping_and_wheel_state()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		ui::ScrollList list = {
			.bounds = { .x = 5.0f, .y = 10.0f, .width = 100.0f, .height = 50.0f },
			.row_height = 10.0f,
			.row_count = 20,
			.scroll = 0,
		};
		assert(list.visible_rows() == 5 && list.max_scroll() == 15);
		assert(list.row_at({ 15.0f, 15.0f }) == 0);
		assert(list.row_at({ 15.0f, 100.0f }) == -1);
		assert(list.handle_wheel({ 15.0f, 15.0f }, -1.0f));
		assert(list.scroll == 3);
		assert(!list.handle_wheel({ 200.0f, 15.0f }, -1.0f));
		list.scroll_by(100);
		assert(list.scroll == 15);
		list.ensure_visible(2);
		assert(list.scroll == 2);
		list.ensure_visible(19);
		assert(list.scroll == 15);
		list.ensure_visible(7);
		assert(list.scroll == 7 && list.row_visible(7) && !list.row_visible(12));

		Rect viewport = { .x = 0.0f, .y = 0.0f, .width = 80.0f, .height = 20.0f };
		ui::interaction_begin_frame(ui::interaction_input({ 50.0f, 10.0f }, 1.0));
		assert(ui::interaction_pointer_over(viewport));
		ui::interaction_push_clip({ .x = 0.0f, .y = 0.0f, .width = 30.0f, .height = 20.0f });
		assert(!ui::interaction_pointer_over(viewport));
		assert(!ui::interaction_hover(ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 22), viewport));
		ui::interaction_pop_clip();
		assert(ui::interaction_pointer_over(viewport));
	};
}

fn void test_selection_clipboard_copy_cut_paste_deterministic()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
	@pool()
	{
		input::clipboard_reset();
		input::clipboard_mock_set(true);
		test_support::TempDir tmp = test_support::temp_dir(tmem, "interaction-clipboard");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "clip.c3", "alpha\nbeta\ngamma\n");
		defer p.destroy();
		FileCard* card = &p.cards[index];
		card.selection_anchor = 0;
		card.cursor = 5;
		assert(p.copy_selection());
		assert(input::clipboard_view().compare_to("alpha") == 0);
		assert(input::clipboard_equals("alpha"));
		assert(p.read_clipboard(tmem).compare_to("alpha") == 0);

		card.selection_anchor = 6;
		card.cursor = 10;
		assert(p.cut_selection(1.0));
		assert(input::clipboard_view().compare_to("beta") == 0);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\n\ngamma\n") == 0);
		assert(card.cursor == 6 && card.selection_anchor == 6);
		assert(p.paste_clipboard(2.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("alpha\nbeta\ngamma\n") == 0);

		input::clipboard_set("X");
		card.selection_anchor = 0;
		card.cursor = 0;
		assert(p.paste_clipboard(3.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xalpha\nbeta\ngamma\n") == 0);
		input::clipboard_clear();
		assert(input::clipboard_empty());
		assert(!p.paste_clipboard(4.0));
		input::clipboard_reset();
	};
}

fn void test_editor_paste_uses_authoritative_host_clipboard()
{
	defer input::virtual_activate(false);
	defer test_support::reset_ui();
	@pool()
	{
		input::clipboard_reset();
		input::virtual_activate(false);
		test_support::TempDir tmp = test_support::temp_dir(tmem, "editor-host-clipboard");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "host.c3", "alpha");
		defer p.destroy();
		FileCard* card = &p.cards[index];
		input::clipboard_host_test_set(true, true, true, "host paste");
		p.set_clipboard("cached");
		assert(p.read_clipboard(tmem).compare_to("host paste") == 0);
		card.cursor = 0;
		card.selection_anchor = 0;
		assert(p.paste_clipboard(1.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("host pastealpha") == 0);

		input::clipboard_host_test_set(true, true, false, "");
		assert(p.read_clipboard(tmem).len == 0);
		card.cursor = 0;
		card.selection_anchor = 0;
		assert(!p.paste_clipboard(2.0));
		assert(p.clipboard.compare_to("cached") == 0);

		input::clipboard_host_test_set(true, true, true, "external");
		assert(p.read_clipboard(tmem).compare_to("external") == 0);
		input::clipboard_host_test_set(true, true, false, "");
		assert(p.read_clipboard(tmem).len == 0);
		input::clipboard_host_test_set(false, false, false, "");
		assert(p.read_clipboard(tmem).compare_to("cached") == 0);
		card.cursor = 0;
		card.selection_anchor = 0;
		assert(p.paste_clipboard(3.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("cachedhost pastealpha") == 0);
	};
}