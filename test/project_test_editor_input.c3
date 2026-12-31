module yun::project @test;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
import yun::config;
import yun::editor;
import yun::editor_test_helpers;
import yun::input;
import yun::keymap;
import yun::test_support;
import yun::ui;

fn void test_editor_comment_and_join_shortcuts()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-comment");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "comments.c3", "foo bar");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+/", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("// foo bar") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+/", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("foo bar") == 0);
	};
}

fn void test_editor_mouse_selection_clicks_and_autoscroll()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	defer input::virtual_activate(false);
	defer ui::interaction_reset();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-mouse");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(
			&p,
			&tmp,
			tmem,
			"mouse.c3",
			"alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega\nline 2\nline 3\nline 4\nline 5\nline 6\nline 7\nline 8\nline 9\nline 10\nline 11\nline 12"
		);
		defer p.destroy();
		FileCard* card = &p.cards[index];
		card.rect = { .x = 100.0f, .y = 100.0f, .width = 240.0f, .height = 100.0f };
		p.set_editor_metrics(editor::default_metrics());
		EditorMetrics metrics = editor::default_metrics();

		p.last_click_time = -1000.0;
		RLVector2 pos = { 10.0f, 10.0f };
		assert(p.register_click(1.0, pos) == 1);
		assert(p.register_click(1.1, pos) == 2);
		assert(p.register_click(1.2, pos) == 3);
		assert(p.register_click(1.3, pos) == 3);
		assert(p.register_click(2.0, pos) == 1);
		assert(p.register_click(2.05, { 40.0f, 40.0f }) == 1);

		p.select_editor_word(card, 2);
		assert(card.selection_anchor == 0 && card.cursor == 5);
		p.select_editor_line(card, 7);
		assert(card.selection_anchor == 0 && card.cursor == card.buffer.line_start(1) - 1);
		usz line1 = card.buffer.line_start(1);
		p.select_editor_line(card, line1 + 2);
		assert(card.selection_anchor == line1 && card.cursor == card.buffer.line_start(2) - 1);

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Canvas canvas;
		canvas.init();
		canvas.camera = { .offset = { 0.0f, 0.0f }, .target = { 0.0f, 0.0f }, .rotation = 0.0f, .zoom = 1.0f };
		canvas.target = canvas.camera;
		p.external_reload = false;
		p.editing = true;
		p.focused = index;
		p.selected = index;
		card.selection_anchor = 0;
		card.cursor = 0;
		Rect text     = editor::text_rect(card.rect, metrics, card.buffer.line_count());
		float click_x = text.x + 8.0f * metrics.char_width;
		float click_y = text.y + metrics.line_height * 0.5f;
		input::InputState previous;
		previous.reset();
		input::InputState current;
		current.reset();
		assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
		assert(current.move_mouse(click_x, click_y));
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(0.0);
		p.update(&canvas, &km, false, metrics, false, null);
		assert(card.selection_anchor == 0 && card.cursor == 8);

		card.selection_anchor = 0;
		card.cursor = 0;
		card.scroll = 0.0f;
		card.scroll_x = 0.0f;
		Rect text_after = editor::text_rect(card.rect, metrics, card.buffer.line_count());
		p.drag_editor_selection(
			card,
			metrics,
			{ text_after.x + 20.0f, text_after.y + text_after.height + 40.0f },
			0.05f
		);
		assert(card.scroll > 0.0f);
		float scrolled = card.scroll;
		p.drag_editor_selection(card, metrics, { text_after.x + 20.0f, text_after.y - 40.0f }, 0.05f);
		assert(card.scroll < scrolled);
		card.scroll = 0.0f;
		card.scroll_x = 0.0f;
		p.drag_editor_selection(
			card,
			metrics,
			{ text_after.x + text_after.width + 80.0f, text_after.y + metrics.line_height * 0.5f },
			0.05f
		);
		assert(card.scroll_x > 0.0f);
	};
}

fn void test_editor_movement_shortcuts_and_selection()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-move");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "move.c3", "    foo bar\nsecond\n");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;

		card.cursor = 11;
		card.selection_anchor = 11;
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 4 && card.selection_anchor == 4);
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 0 && card.selection_anchor == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Home", &changed);
		assert(card.cursor == 4 && card.selection_anchor == 4);

		card.cursor = 4;
		card.selection_anchor = 0;
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+End", &changed);
		assert(card.cursor == 11 && card.selection_anchor == 0);

		card.cursor = 5;
		card.selection_anchor = 5;
		editor_test_helpers::press_editor_chord(&p, &km, "Shift+Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length() && card.selection_anchor == 5);

		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Home", &changed);
		assert(card.cursor == 0 && card.selection_anchor == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+End", &changed);
		assert(card.cursor == card.buffer.length() && card.selection_anchor == card.buffer.length());

		card.cursor = 16;
		card.selection_anchor = 16;
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Right", &changed);
		assert(card.cursor == 18);
		editor_test_helpers::press_editor_chord(&p, &km, "PageUp", &changed);
		assert(card.cursor < 18);
	};
}

fn void test_editor_redo_shift_z_alias_through_keyboard()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-editor-redo-alias");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(&p, &tmp, tmem, "redo.c3", "abc");
		defer p.destroy();
		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		FileCard* card = &p.cards[index];
		bool changed   = false;
		card.selection_anchor = 0;
		card.cursor = 0;
		editor_test_helpers::type_editor_text(&p, &km, "X", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		editor_test_helpers::press_editor_chord(&p, &km, "Ctrl+Shift+Z", &changed);
		assert(changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(card.cursor == 1);
	};
}