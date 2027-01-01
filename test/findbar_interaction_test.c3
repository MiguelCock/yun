module yun::findbar @test;

import raylib6::rl;
import std::math::geometry;
import yun::config;
import yun::editor;
import yun::find;
import yun::input;
import yun::keymap;
import yun::test_support;
import yun::text;
import yun::ui;

macro bool findbar_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput findbar_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_findbar_pointer_layers_focus_outside_and_parked()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_editor();
	defer test_support::reset_editor();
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
		PieceTable table;
		table.init_from_buffer(tmem, "Hello hello helloworld Hello");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();

		Rect card_rect        = { .x = 100.0f, .y = 120.0f, .width = 500.0f, .height = 300.0f };
		EditorMetrics metrics = { };
		RLCamera2D camera     = { };
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 55);
		ui::interaction_focus_set(prior);
		b.open_for(find::FindField.QUERY);
		(void)b.paste_text("Hello");
		b.needs_search = true;
		assert(b.open);
		assert(b.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		usz reveal    = 0;
		bool replaced = false;
		bool jumped   = false;
		ui::interaction_begin_frame_parked(1.0);
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(!b.consumed);
		assert(ui::interaction_hovered() == 0);
		assert(b.total == 4);

		Rect query   = b.query_rect(card_rect, metrics);
		Rect replace = b.replace_rect(card_rect, metrics);
		Rect word    = b.word_rect(card_rect, metrics);
		Rect case_r  = b.case_rect(card_rect, metrics);
		Rect target;
		assert(ui::interaction_target_rect("findbar", &target));
		assert(ui::interaction_target_rect("findbar.query", &target));
		assert(target.x == query.x && target.y == query.y && target.width == query.width);
		assert(ui::interaction_target_rect("findbar.replace", &target));
		assert(ui::interaction_target_rect("findbar.word", &target));
		assert(ui::interaction_target_rect("findbar.case", &target));
		assert(ui::interaction_widget_name(b.query_widget()).compare_to("findbar.query") == 0);
		assert(ui::interaction_widget_name(b.replace_widget()).compare_to("findbar.replace") == 0);
		RLVector2 query_point   = { query.x + query.width * 0.5f, query.y + query.height * 0.5f };
		RLVector2 replace_point = { replace.x + replace.width * 0.5f, replace.y + replace.height * 0.5f };
		ui::reset_cursor();
		ui::interaction_begin_frame(ui::interaction_input(query_point, 2.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(ui::interaction_is_hovered(b.query_widget()));
		assert(ui::cursor_requested() == rl::RLMouseCursor.IBEAM);
		assert(!b.consumed);

		ui::interaction_begin_frame(findbar_press_at(replace_point[0], replace_point[1], 3.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.field == find::FindField.REPLACE);
		assert(b.consumed);
		assert(ui::interaction_is_pressed(b.replace_widget()));
		assert(ui::interaction_pointer_consumed());
		assert(findbar_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!findbar_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		ui::interaction_begin_frame(findbar_press_at(query_point[0], query_point[1], 4.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.field == find::FindField.QUERY);
		RLVector2 word_point = { word.x + word.width * 0.5f, word.y + word.height * 0.5f };
		ui::interaction_begin_frame(findbar_press_at(word_point[0], word_point[1], 5.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.whole_word);
		assert(!b.needs_search);
		assert(b.total == 3);
		assert(ui::interaction_is_pressed(b.word_widget()));
		assert(b.query_view().compare_to("Hello") == 0);
		RLVector2 case_point = { case_r.x + case_r.width * 0.5f, case_r.y + case_r.height * 0.5f };
		ui::interaction_begin_frame(findbar_press_at(case_point[0], case_point[1], 6.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.case_sensitive);
		assert(b.total == 2);
		assert(ui::interaction_is_pressed(b.case_widget()));
		assert(b.query_view().compare_to("Hello") == 0);
		assert(b.consumed);

		RLVector2 outside = { card_rect.x + 20.0f, card_rect.y + card_rect.height - 10.0f };
		ui::interaction_begin_frame(findbar_press_at(outside[0], outside[1], 7.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.open);
		assert(b.consumed);
		assert(findbar_consumed_in_layer(ui::InteractionLayer.PANEL, (int)ui::InteractionLayer.PANEL));
		assert(!findbar_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		ui::interaction_begin_frame(findbar_press_at(outside[0], outside[1], 8.0));
		ui::interaction_push_layer(
			ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 901),
			(int)ui::InteractionLayer.OVERLAY
		);
		ui::interaction_consume_pointer();
		ui::interaction_pop_layer();
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.open);
		assert(!b.consumed);

		ui::WidgetId extra = ui::interaction_focus_capture_overlay();
		assert(extra != 0);
		b.close();
		assert(!b.open);
		assert(b.focus_capture == 0);
		assert(ui::interaction_focus_scope() == extra);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_release(extra);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
		assert(!ui::interaction_target_rect("findbar", &target));
		assert(!ui::interaction_target_rect("findbar.query", &target));

		b.open_for_direction(find::FindField.QUERY, true);
		assert(b.focus_capture != 0);
		b.cancel_vim_search();
		assert(!b.open);
		assert(b.focus_capture == 0);
		assert(ui::interaction_focused() == prior);

		FindBar q;
		q.init(tmem);
		q.open_for(find::FindField.QUERY);
		assert(q.focus_capture != 0);
		q.destroy();
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);

		ui::interaction_focus_set(prior);
		FindBar r;
		r.init(tmem);
		r.open_for(find::FindField.QUERY);
		ui::WidgetId buried = ui::interaction_focus_capture_overlay();
		assert(buried != 0);
		r.destroy();
		assert(ui::interaction_focus_scope() == buried);
		assert(ui::interaction_focused() == 0);
		ui::interaction_focus_release(buried);
		assert(ui::interaction_focus_scope() == 0);
		assert(ui::interaction_focused() == prior);
	};
}

fn void test_findbar_text_input_and_field_focus_preserved()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		defer input::virtual_activate(false);
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		PieceTable table;
		table.init_from_buffer(tmem, "hello world hello");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();

		Rect card_rect        = { .x = 100.0f, .y = 120.0f, .width = 500.0f, .height = 300.0f };
		EditorMetrics metrics = { };
		RLCamera2D camera     = { };
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		usz reveal    = 0;
		bool replaced = false;
		bool jumped   = false;
		test_support::input_type_text("hello");
		ui::interaction_begin_frame_parked(1.0);
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.query_view().compare_to("hello") == 0);
		assert(b.field == find::FindField.QUERY);
		assert(b.total == 2);

		Rect replace            = b.replace_rect(card_rect, metrics);
		RLVector2 replace_point = { replace.x + replace.width * 0.5f, replace.y + replace.height * 0.5f };
		ui::interaction_begin_frame(findbar_press_at(replace_point[0], replace_point[1], 2.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.field == find::FindField.REPLACE);
		test_support::input_type_text("hi");
		ui::interaction_begin_frame_parked(3.0);
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.query_view().compare_to("hello") == 0);
		assert(b.replace_view().compare_to("hi") == 0);
		assert(b.field == find::FindField.REPLACE);

		Rect query            = b.query_rect(card_rect, metrics);
		RLVector2 query_point = { query.x + query.width * 0.5f, query.y + query.height * 0.5f };
		ui::interaction_begin_frame(findbar_press_at(query_point[0], query_point[1], 4.0));
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.field == find::FindField.QUERY);
		test_support::input_type_text("!");
		ui::interaction_begin_frame_parked(5.0);
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.query_view().compare_to("hello!") == 0);
		assert(b.replace_view().compare_to("hi") == 0);
		assert(b.field == find::FindField.QUERY);
		input::clipboard_mock_set(true);
		input::clipboard_set("?");
		test_support::input_press_key(rl::RLKeyboardKey.V, true);
		ui::interaction_begin_frame_parked(6.0);
		b.update(
			&km,
			&table,
			&history,
			false,
			&reveal,
			&replaced,
			&jumped,
			null,
			null,
			null,
			true,
			camera,
			card_rect,
			metrics
		);
		assert(b.query_view().compare_to("hello!?") == 0);
		assert(b.field == find::FindField.QUERY);
	};
}