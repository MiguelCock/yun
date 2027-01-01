module yun::findbar @test;

import raylib6::rl;
import std::math::geometry;
import std::math::vector;
import yun::config;
import yun::editor;
import yun::find;
import yun::keymap;
import yun::test_support;
import yun::text;
import yun::ui;

macro ui::InteractionInput findbar_mapping_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_findbar_world_to_screen_pointer_mapping()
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
		table.init_from_buffer(tmem, "hello world hello");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();

		Rect card_rect        = { .x = 40.0f, .y = 80.0f, .width = 500.0f, .height = 300.0f };
		EditorMetrics metrics = { };
		RLCamera2D camera = {
			.offset = { 320.0f, 140.0f },
			.target = { 60.0f, 20.0f },
			.rotation = 0.0f,
			.zoom = 1.75f,
		};
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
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
		Rect replace_world  = b.replace_rect(card_rect, metrics);
		Rect replace_screen = ui::interaction_world_rect_to_screen(replace_world, camera);
		Rect word_world     = b.word_rect(card_rect, metrics);
		Rect word_screen    = ui::interaction_world_rect_to_screen(word_world, camera);
		Rect target;
		assert(ui::interaction_target_rect("findbar.replace", &target));
		assert(target.x == replace_screen.x && target.y == replace_screen.y);
		assert(target.width == replace_screen.width && target.height == replace_screen.height);
		assert(ui::interaction_target_rect("findbar.word", &target));
		assert(target.x == word_screen.x && target.y == word_screen.y);

		RLVector2 replace_point = {
			replace_screen.x + replace_screen.width * 0.5f,
			replace_screen.y + replace_screen.height * 0.5f,
		};
		ui::interaction_begin_frame(findbar_mapping_press_at(replace_point[0], replace_point[1], 2.0));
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
		assert(ui::interaction_is_pressed(b.replace_widget()));
		assert(b.consumed);

		Vec2 replace_center;
		assert(ui::interaction_target_center("findbar.replace", &replace_center));
		assert(replace_center[0] == replace_point[0] && replace_center[1] == replace_point[1]);
		RLVector2 word_point = {
			word_screen.x + word_screen.width * 0.5f,
			word_screen.y + word_screen.height * 0.5f,
		};
		ui::interaction_begin_frame(findbar_mapping_press_at(word_point[0], word_point[1], 3.0));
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
		assert(b.whole_word);
		assert(b.consumed);
	};
}