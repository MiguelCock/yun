module yun @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::ai;
import yun::config;
import yun::input;
import yun::keymap;
import yun::menu;
import yun::palette;
import yun::prompt;
import yun::settings;
import yun::settings_panel;
import yun::test_support;
import yun::text;
import yun::ui;

fn void test_interaction_frame_summary_retains_peak_state()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		WidgetId low                 = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 1);
		WidgetId high                = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 2);
		Rect bounds                  = { .x = 5.0f, .y = 5.0f, .width = 60.0f, .height = 30.0f };
		Rect clip                    = { .x = 10.0f, .y = 10.0f, .width = 40.0f, .height = 20.0f };
		ui::InteractionInput pressed = ui::interaction_input({ 20.0f, 20.0f }, 1.0);
		pressed.set_button(rl::RLMouseButton.LEFT, true, true, false);
		ui::interaction_begin_frame(pressed);
		ui::interaction_push_layer(low, (int)ui::InteractionLayer.CANVAS);
		ui::interaction_push_layer(high, (int)ui::InteractionLayer.PANEL);
		assert(ui::interaction_hover(high, bounds));
		ui::interaction_push_clip(bounds);
		ui::interaction_push_clip(clip);
		assert(ui::interaction_press(high, bounds));
		ui::interaction_consume_pointer();
		assert(ui::interaction_frame_layer_depth() == 2);
		assert(ui::interaction_frame_layer_id() == high);
		assert(ui::interaction_frame_clip_depth() == 2);
		Rect recorded = ui::interaction_frame_clip();
		assert(recorded.x == 10.0f && recorded.y == 10.0f);
		assert(recorded.width == 40.0f && recorded.height == 20.0f);
		assert(ui::interaction_frame_pointer_consumed());
		ui::interaction_pop_clip();
		ui::interaction_pop_clip();
		ui::interaction_pop_layer();
		ui::interaction_pop_layer();
		assert(ui::interaction_layer_depth() == 0 && ui::interaction_clip_depth() == 0);
		assert(ui::interaction_frame_layer_depth() == 2 && ui::interaction_frame_clip_depth() == 2);
		assert(ui::interaction_frame_pointer_consumed());

		ui::interaction_begin_frame(ui::interaction_input({ 0.0f, 0.0f }, 2.0));
		assert(ui::interaction_frame_layer_depth() == 0);
		assert(ui::interaction_frame_clip_depth() == 0);
		assert(!ui::interaction_frame_pointer_consumed());
		Rect empty = ui::interaction_frame_clip();
		assert(empty.width == 0.0f && empty.height == 0.0f);
	};
}

fn void test_peak_summary_keeps_first_sibling_clip_and_layer()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		WidgetId first_layer  = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 31);
		WidgetId second_layer = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 32);
		Rect first_clip       = { .x = 10.0f, .y = 12.0f, .width = 40.0f, .height = 30.0f };
		Rect second_clip      = { .x = 60.0f, .y = 70.0f, .width = 20.0f, .height = 15.0f };
		ui::interaction_begin_frame(ui::interaction_input({ 20.0f, 20.0f }, 1.0));
		ui::interaction_push_clip(first_clip);
		ui::interaction_pop_clip();
		ui::interaction_push_clip(second_clip);
		ui::interaction_pop_clip();
		assert(ui::interaction_frame_clip_depth() == 1);
		Rect recorded = ui::interaction_frame_clip();
		assert(recorded.x == 10.0f && recorded.y == 12.0f && recorded.width == 40.0f && recorded.height == 30.0f);

		ui::interaction_push_layer(first_layer, (int)ui::InteractionLayer.CANVAS);
		ui::interaction_pop_layer();
		ui::interaction_push_layer(second_layer, (int)ui::InteractionLayer.CANVAS);
		ui::interaction_pop_layer();
		assert(ui::interaction_frame_layer_depth() == 1);
		assert(ui::interaction_frame_layer_id() == first_layer);
	};
}

fn void test_hover_resolution_is_layer_aware()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		WidgetId low  = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 1);
		WidgetId high = ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 2);
		Rect bounds   = { .x = 10.0f, .y = 10.0f, .width = 80.0f, .height = 30.0f };
		ui::interaction_begin_frame(ui::interaction_input({ 20.0f, 20.0f }, 1.0));
		ui::interaction_push_layer(low, (int)ui::InteractionLayer.CANVAS);
		assert(ui::interaction_hover(low, bounds));
		ui::interaction_push_layer(high, (int)ui::InteractionLayer.POPUP);
		assert(ui::interaction_hover(high, bounds));
		assert(ui::interaction_hovered() == high);
		ui::interaction_pop_layer();
		assert(!ui::interaction_hover(low, bounds));
		assert(ui::interaction_hovered() == high);
		ui::interaction_pop_layer();

		ui::interaction_begin_frame(ui::interaction_input({ 20.0f, 20.0f }, 2.0));
		ui::interaction_push_layer(high, (int)ui::InteractionLayer.POPUP);
		assert(ui::interaction_hover(high, bounds));
		ui::interaction_pop_layer();
		ui::interaction_push_layer(low, (int)ui::InteractionLayer.CANVAS);
		assert(!ui::interaction_hover(low, bounds));
		assert(ui::interaction_hovered() == high);
		ui::interaction_pop_layer();
	};
}

fn void test_palette_hover_overrides_canvas_regardless_of_call_order()
{
	defer input::virtual_activate(false);
	defer visual_suite_reset_input();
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
		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::set_animations(false);
		p.show();
		p.filter();
		Rect panel = p.panel_rect();
		Rect list  = p.list_bounds(panel);
		Vec2 point = { list.x + 12.0f, list.y + (float)ui::px(13) };
		visual_suite_reset_input();
		visual_suite_set_pointer(point);
		visual_suite_begin_input_frame(1.0);
		WidgetId canvas_widget = ui::interaction_widget_id((uint)ui::InteractionLayer.CANVAS, 5);
		ui::interaction_push_layer(canvas_widget, (int)ui::InteractionLayer.CANVAS);
		assert(ui::interaction_hover(canvas_widget, list));
		ui::interaction_pop_layer();
		(void)p.update(&km, true, true, 1.0);
		assert(ui::interaction_hovered() == palette::palette_row_widget(0));
		assert(ui::interaction_focused() == palette::palette_field_widget());
		ui::interaction_push_layer(canvas_widget, (int)ui::InteractionLayer.CANVAS);
		assert(!ui::interaction_hover(canvas_widget, list));
		ui::interaction_pop_layer();
		assert(ui::interaction_hovered() == palette::palette_row_widget(0));
		p.close();
	};
}

fn void test_palette_field_press_and_focus_are_reported()
{
	defer input::virtual_activate(false);
	defer visual_suite_reset_input();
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
		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::set_animations(false);
		p.show();
		p.filter();
		Rect field = p.field_rect();
		visual_suite_reset_input();
		visual_suite_set_pointer({ field.x + field.width * 0.5f, field.y + field.height * 0.5f });
		visual_suite_set_pointer_button(true, true);
		visual_suite_begin_input_frame(1.0);
		(void)p.update(&km, true, true, 1.0);
		assert(ui::interaction_focused() == palette::palette_field_widget());
		assert(ui::interaction_press_origin() == palette::palette_field_widget());
		assert(ui::interaction_is_pressed(palette::palette_field_widget()));
		assert(ui::interaction_pointer_consumed());
		assert(ui::interaction_frame_layer_depth() == 1);
		Rect target;
		assert(ui::interaction_target_rect("palette.field", &target));
		assert(ui::interaction_widget_name(palette::palette_field_widget()).compare_to("palette.field") == 0);
		p.close();
	};
}

fn void test_palette_and_menu_targets_refresh_without_stale_rows()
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
		String[3] items = { "One", "Two", "Three" };
		m.open_at({ 0.0f, 0.0f }, items[..]);
		ui::interaction_begin_frame_parked(1.0);
		assert(m.update(&km) == -1);
		Rect target;
		assert(ui::interaction_target_rect("menu.row.2", &target));
		m.open_at({ 0.0f, 0.0f }, items[0:1]);
		ui::interaction_begin_frame_parked(2.0);
		assert(m.update(&km) == -1);
		assert(ui::interaction_target_rect("menu.row.0", &target));
		assert(!ui::interaction_target_rect("menu.row.1", &target));
		assert(!ui::interaction_target_rect("menu.row.2", &target));
		m.set_color_row(1);
		ui::interaction_begin_frame_parked(3.0);
		assert(m.update(&km) == -1);
		assert(ui::interaction_target_rect("menu.swatch.0", &target));
		m.open_at({ 0.0f, 0.0f }, items[0:1]);
		ui::interaction_begin_frame_parked(4.0);
		assert(m.update(&km) == -1);
		assert(!ui::interaction_target_rect("menu.swatch.0", &target));
		m.close();
		assert(!ui::interaction_target_rect("menu", &target));

		palette::Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::set_animations(false);
		p.show();
		p.filter();
		ui::interaction_begin_frame_parked(5.0);
		(void)p.update(&km, true, true, 5.0);
		assert(ui::interaction_target_rect("palette.row.0", &target));
		assert(ui::interaction_target_rect("palette.row.9", &target));

		(void)p.paste_text("zzzz");
		p.filter();
		ui::interaction_begin_frame_parked(6.0);
		(void)p.update(&km, true, true, 6.0);
		assert(!ui::interaction_target_rect("palette.row.0", &target));
		assert(ui::interaction_target_rect("palette", &target));

		p.close();
		assert(!ui::interaction_target_rect("palette", &target));
		p.show();
		p.filter();
		p.move_selection(12);
		ui::interaction_begin_frame_parked(7.0);
		(void)p.update(&km, true, true, 7.0);
		assert(p.scroll > 0);
		assert(ui::interaction_target_rect("palette.row.12", &target));
		assert(!ui::interaction_target_rect("palette.row.0", &target));
		p.close();
		p.show();
		p.filter();
		ui::interaction_begin_frame_parked(8.0);
		(void)p.update(&km, true, true, 8.0);
		assert(ui::interaction_target_rect("palette.row.0", &target));
	};
}

fn void test_parked_frames_isolate_settings_and_legacy_prompt_hover()
{
	defer input::virtual_activate(false);
	defer visual_suite_reset_input();
	defer test_support::reset_topbar();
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

		settings_panel::Panel sp;
		sp.init(tmem);
		defer sp.destroy();
		sp.show_page(settings::SettingPage.EDITOR);
		int selected                 = sp.selected;
		settings::SettingPage page   = sp.page;
		settings::SettingLayer scope = sp.scope;
		Rect panel                   = sp.panel_rect();
		input::InputSnapshot stale   = { };
		stale.mouse_x = panel.x + 20.0f;
		stale.mouse_y = panel.y + 100.0f;
		stale.mouse_down[(int)rl::RLMouseButton.LEFT] = true;
		stale.mouse_pressed[(int)rl::RLMouseButton.LEFT] = true;
		input::virtual_begin_frame(stale);
		visual_suite_reset_input();
		visual_suite_begin_input_frame(1.0);
		sp.update(&km, &cfg, true, "", null);
		assert(sp.open && sp.selected == selected && sp.page == page && sp.scope == scope);
		assert(ui::interaction_hovered() == 0);
		assert(!ui::interaction_pointer_consumed());

		Rect field = sp.field_rect();
		visual_suite_set_pointer({ field.x + 4.0f, field.y + field.height * 0.5f });
		visual_suite_begin_input_frame(2.0);
		assert(ui::interaction_pointer_valid());
		sp.update(&km, &cfg, true, "", null);
		assert(sp.open);
		assert(ui::interaction_hovered() != 0);

		prompt::Prompt prompt;
		prompt.init();
		prompt.open_with("Name", "");
		Rect prompt_panel = prompt.panel_rect();
		stale.mouse_x = prompt_panel.x - 50.0f;
		stale.mouse_y = prompt_panel.y - 50.0f;
		input::virtual_begin_frame(stale);
		visual_suite_reset_input();
		visual_suite_begin_input_frame(3.0);
		assert(!prompt.update(&km));
		assert(prompt.open);
		assert(input::mouse_position()[0] < -1000.0f);
		visual_suite_set_pointer({ prompt_panel.x + 10.0f, prompt_panel.y + 40.0f });
		visual_suite_begin_input_frame(4.0);
		assert(!prompt.update(&km));
		assert(prompt.open);
		assert(input::mouse_position()[0] == prompt_panel.x + 10.0f);
	};
}

fn void test_visual_snapshot_selection_clamping_and_utf8()
{
	defer test_support::reset_ui();
	@pool()
	{
		VisualSnapshot snap = { };
		PieceTable table;
		table.init_from_buffer(tmem, "hello");
		defer table.destroy();
		visual_snapshot_copy_selection(&table, 999, 5000, &snap);
		assert(snap.selection_anchor == 5 && snap.selection_cursor == 5);
		assert(snap.selection_start == 5 && snap.selection_end == 5 && snap.selection_text_len == 0);

		String long_text = "";
		for (int i = 0; i < 200; i++) long_text = string::format(tmem, "%sé", long_text);
		PieceTable utf8;
		utf8.init_from_buffer(tmem, long_text);
		defer utf8.destroy();
		VisualSnapshot selected = { };
		visual_snapshot_copy_selection(&utf8, 0, utf8.length(), &selected);
		assert(selected.selection_text_len == 254);
		String text = (String)selected.selection_text[0:(usz)selected.selection_text_len];
		assert(input::input_text_validate(text, null));

		String odd = "aa";
		for (int i = 0; i < 130; i++) odd = string::format(tmem, "%sé", odd);
		PieceTable odd_table;
		odd_table.init_from_buffer(tmem, odd);
		defer odd_table.destroy();
		VisualSnapshot odd_selected = { };
		visual_snapshot_copy_selection(&odd_table, 0, odd_table.length(), &odd_selected);
		assert(odd_selected.selection_text_len <= 255);
		assert(odd_selected.selection_text_len % 2 == 0);
		String odd_text = (String)odd_selected.selection_text[0:(usz)odd_selected.selection_text_len];
		assert(input::input_text_validate(odd_text, null));

		PieceTable inner;
		inner.init_from_buffer(tmem, "a\xC3\xA9bc");
		defer inner.destroy();
		VisualSnapshot inner_selected = { };
		visual_snapshot_copy_selection(&inner, 2, inner.length(), &inner_selected);
		assert(inner_selected.selection_text_len == 2);
		String inner_text = (String)inner_selected.selection_text[0:2];
		assert(inner_text.compare_to("bc") == 0);
		assert(input::input_text_validate(inner_text, null));
		VisualSnapshot orphan = { };
		visual_snapshot_copy_selection(&inner, 2, 3, &orphan);
		assert(orphan.selection_text_len == 0);

		PieceTable pair;
		pair.init_from_buffer(tmem, "a\xC3\xA9\xC3\xA9");
		defer pair.destroy();
		VisualSnapshot pair_selected = { };
		visual_snapshot_copy_selection(&pair, 2, pair.length(), &pair_selected);
		assert(pair_selected.selection_text_len == 2);
		String pair_text = (String)pair_selected.selection_text[0:2];
		assert(pair_text.compare_to("\xC3\xA9") == 0);
		assert(input::input_text_validate(pair_text, null));
	};
}

fn void test_ai_panel_clipboard_empty_preserves_global_clipboard()
{
	defer test_support::reset_ui();
	@pool()
	{
		input::clipboard_reset();
		input::clipboard_mock_set(true);
		input::clipboard_set("keep");
		ai::AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.clipboard_set("");
		assert(input::clipboard_view().compare_to("keep") == 0);
		panel.clipboard_set("panel text");
		assert(panel.clipboard.compare_to("panel text") == 0);
		assert(input::clipboard_view().compare_to("panel text") == 0);
	};
}

fn void test_reset_ui_resets_clipboard_and_mock()
{
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	input::clipboard_set("leak");
	test_support::reset_ui();
	assert(input::clipboard_empty());
	assert(!input::clipboard_mocked());
}

fn void test_visual_suite_prepare_config_disables_animations()
{
	defer test_support::reset_ui();
	@pool()
	{
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		visual_suite_prepare_config(&cfg, "");
		assert(!cfg.settings.get_bool(settings::SettingId.APP_ANIMATIONS));
		assert(cfg.settings.get_float(settings::SettingId.APP_UI_SCALE) == 1.0);
	};
}