module yun::vim_bar @test;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::input;
import yun::keymap;
import yun::project;
import yun::test_support;
import yun::text;
import yun::ui;
import yun::vim;
import yun::vim_bar_test_helpers;
import yun::vim_command;

fn void test_bar_visibility_and_geometry()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		assert(!visible(false, true, true, true));
		assert(!visible(true, false, true, true));
		assert(!visible(true, true, false, true));
		assert(!visible(true, true, true, false));
		assert(visible(true, true, true, true));

		EditorMetrics metrics = editor::default_metrics();
		Rect card             = { .x = 20.0f, .y = 30.0f, .width = 420.0f, .height = 200.0f };
		Rect bar              = bar_rect(card, metrics);
		Rect inner            = editor::inner_rect(card, metrics);
		assert(bar_height(metrics) > 0.0f);
		assert(bar.height == bar_height(metrics));
		assert(bar.x >= card.x && bar.x + bar.width <= card.x + card.width);
		assert(bar.y >= card.y && bar.y + bar.height <= card.y + card.height);
		assert(bar.y + bar.height == inner.y + inner.height);
		assert(contains(card, metrics, { bar.x + bar.width * 0.5f, bar.y + bar.height * 0.5f }));
		assert(!contains(card, metrics, { bar.x + bar.width * 0.5f, bar.y - 1.0f }));

		Rect text_full     = editor::text_rect(card, metrics, 10);
		Rect text_reserved = editor::text_rect(card, metrics, 10, bar.height);
		assert(text_reserved.y == text_full.y);
		assert(text_reserved.height + bar.height == text_full.height);
		assert(text_reserved.y + text_reserved.height == bar.y);

		PieceTable table;
		table.init_from_buffer(tmem, "l0\nl1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9");
		defer table.destroy();
		usz last              = table.line_start(9);
		float full_scroll     = editor::scroll_to_reveal(&table, metrics, text_full.height, last, 0.0f);
		float reserved_scroll = editor::scroll_to_reveal(&table, metrics, text_reserved.height, last, 0.0f);
		assert(editor::max_scroll(
			10,
			metrics,
			text_reserved.height
		) > editor::max_scroll(10, metrics, text_full.height));
		assert(reserved_scroll > full_scroll);
	};
}

fn void test_project_bar_visibility_and_reserve()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		editor::EditorSettings es = editor::settings();
		es.vim_mode = true;
		editor::set_settings(es);
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-bar-visibility");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = test_support::project_add_file(&p, &tmp, "a.txt", "abc");
		assert(index >= 0);
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		p.editing = true;
		EditorMetrics metrics = editor::default_metrics();
		assert(p.vim_bar_visible());
		assert(p.vim_bar_visible_for(index));
		assert(!p.vim_bar_visible_for(index + 1));
		assert(p.editor_bottom_reserve(index, metrics, true) == bar_height(metrics));
		assert(p.editor_bottom_reserve(index, metrics, false) == 0.0f);
		assert(p.vim_bar_contains(
			index,
			metrics,
			{
				p.cards[index].rect.x + 40.0f,
				editor::inner_rect(
					p.cards[index].rect,
					metrics
				).y + editor::inner_rect(p.cards[index].rect, metrics).height - 2.0f
			},
			true
		));

		p.editing = false;
		assert(!p.vim_bar_visible());
		assert(p.editor_bottom_reserve(index, metrics, false) == 0.0f);
		p.editing = true;
		p.cards[index].open = false;
		assert(!p.vim_bar_visible());
		assert(p.editor_bottom_reserve(index, metrics, true) == 0.0f);
		p.cards[index].open = true;
		p.cards[index].preview = true;
		assert(!p.vim_bar_visible());
		p.cards[index].preview = false;

		canvas::Canvas canvas = { };
		canvas.init();
		assert(p.begin_focus(index, &canvas));
		p.editing = true;
		assert(p.focus_card == index);
		assert(p.vim_bar_visible());
		p.end_focus(&canvas);
		assert(p.focus_card == -1);
		p.editing = true;

		es.vim_mode = false;
		editor::set_settings(es);
		assert(!p.vim_bar_visible());
	};
}

fn void test_mode_and_pending_status_formatting()
{
	@pool()
	{
		assert(vim::mode_badge(vim::Mode.NORMAL).compare_to("NORMAL") == 0);
		assert(vim::mode_badge(vim::Mode.INSERT).compare_to("INSERT") == 0);
		assert(vim::mode_badge(vim::Mode.VISUAL).compare_to("VISUAL") == 0);
		assert(vim::mode_badge(vim::Mode.VISUAL_LINE).compare_to("VISUAL-LINE") == 0);
		assert(vim::mode_badge(vim::Mode.REPLACE).compare_to("REPLACE") == 0);

		PieceTable table;
		table.init_from_buffer(tmem, "abc def ghi");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();
		vim::State s;
		s.init(tmem);
		defer s.destroy();
		usz cursor = 4;
		usz anchor = 4;

		assert(s.pending_text(tmem).len == 0);
		assert(s.status_text(tmem).compare_to("NORMAL") == 0);
		(void)s.handle(&table, &history, &cursor, &anchor, '3', 0);
		assert(s.pending_text(tmem).compare_to("3") == 0);
		assert(s.status_text(tmem).compare_to("NORMAL 3") == 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 'd', 0);
		assert(s.pending_text(tmem).compare_to("3d") == 0);
		assert(s.status_text(tmem).compare_to("NORMAL 3d") == 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 'g', 0);
		assert(s.pending_text(tmem).compare_to("3dg") == 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 27, 0);
		assert(s.pending_text(tmem).len == 0);
		assert(s.status_text(tmem).compare_to("NORMAL") == 0);

		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, '"', 0);
		assert(s.pending_text(tmem).compare_to("\"") == 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 'a', 0);
		assert(s.pending_text(tmem).compare_to("\"a") == 0);
		assert(s.status_text(tmem).compare_to("NORMAL \"a") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'd', 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 'i', 0);
		assert(s.pending_text(tmem).compare_to("di") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, '2', 0);
		(void)s.handle(&table, &history, &cursor, &anchor, 'f', 0);
		assert(s.pending_text(tmem).compare_to("2f") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'g', 0);
		assert(s.pending_text(tmem).compare_to("g") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'q', 0);
		assert(s.pending_text(tmem).compare_to("q") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'V', 0);
		assert(s.mode == vim::Mode.VISUAL_LINE);
		assert(s.status_text(tmem).compare_to("VISUAL-LINE") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'R', 0);
		assert(s.status_text(tmem).compare_to("REPLACE") == 0);
		s.enter_normal(&cursor, &anchor);
		(void)s.handle(&table, &history, &cursor, &anchor, 'i', 0);
		assert(s.status_text(tmem).compare_to("INSERT") == 0);
	};
}

fn void test_command_line_messages_and_input_routing()
{
	@pool()
	{
		defer test_support::reset_ui();
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		assert(!line.message_is_error);
		line.set_message("written");
		assert(line.message_view().compare_to("written") == 0);
		assert(!line.message_is_error);
		line.set_message("bad command", true);
		assert(line.message_view().compare_to("bad command") == 0);
		assert(line.message_is_error);
		line.show();
		assert(line.message_view().len == 0);
		assert(!line.message_is_error);

		bool submitted = false;
		vim_bar_test_helpers::command_frame(&line, "wq", rl::RLKeyboardKey.NONE, false, &submitted);
		assert(!submitted);
		assert(line.text_view().compare_to("wq") == 0);
		assert(line.cursor == 2);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.LEFT, false, &submitted);
		assert(line.cursor == 1);
		vim_bar_test_helpers::command_frame(&line, "x", rl::RLKeyboardKey.NONE, false, &submitted);
		assert(line.text_view().compare_to("wxq") == 0);
		assert(line.cursor == 2);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.BACKSPACE, false, &submitted);
		assert(line.text_view().compare_to("wq") == 0);
		assert(line.cursor == 1);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.HOME, false, &submitted);
		assert(line.cursor == 0);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.END, false, &submitted);
		assert(line.cursor == 2);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.ENTER, false, &submitted);
		assert(submitted);
		line.close();
		assert(!line.open);

		line.show();
		vim_bar_test_helpers::command_frame(&line, "ignored", rl::RLKeyboardKey.NONE, true, &submitted);
		assert(line.text_view().len == 0);
		vim_bar_test_helpers::command_frame(&line, "", rl::RLKeyboardKey.ESCAPE, false, &submitted);
		assert(!line.open);

		line.show();
		line.set_text("s/abcdefghijklmnopqrstuvwxyz/ABCDEFGHIJKLMNOPQRSTUVWXYZ/");
		assert(line.text_view().len > 32);
		assert(line.cursor == line.len);
	};
}

fn void test_prompt_scroll_and_caret_geometry()
{
	@pool()
	{
		defer test_support::reset_ui();
		assert(prompt_scroll(40.0f, 200.0f) == 0.0f);
		float scroll = prompt_scroll(260.0f, 200.0f);
		assert(scroll > 0.0f);
		assert(scroll == 62.0f);
		float caret_x = prompt_caret_x(10.0f, scroll, 260.0f, 200.0f);
		assert(caret_x >= 10.0f);
		assert(caret_x <= 10.0f + 200.0f - 2.0f);
		assert(prompt_caret_x(10.0f, 0.0f, 0.0f, 200.0f) == 10.0f);
		assert(prompt_scroll(100.0f, 2.0f) == 0.0f);

		ui::set_ui_scale(2.0f);
		assert(prompt_scroll(260.0f, 200.0f) == 64.0f);
		float hidpi_caret = prompt_caret_x(10.0f, 64.0f, 260.0f, 200.0f);
		assert(hidpi_caret <= 10.0f + 200.0f - 4.0f);
		assert(hidpi_caret >= 10.0f);
	};
}

fn void test_findbar_search_prompt_sync()
{
	@pool()
	{
		defer test_support::reset_ui();
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		bar.open_for_direction(find::FindField.QUERY, false);
		assert(bar.append_codepoint('n'));
		assert(bar.append_codepoint('e'));
		assert(bar.append_codepoint('w'));
		assert(prompt_active(&line, &bar));
		assert(prompt_prefix(&line, &bar).compare_to("/") == 0);
		assert(prompt_text(&line, &bar).compare_to("new") == 0);
		assert(prompt_cursor(&line, &bar) == 3);
		bar.backward = true;
		assert(prompt_prefix(&line, &bar).compare_to("?") == 0);
		line.show();
		line.set_text("w");
		assert(prompt_prefix(&line, &bar).compare_to(":") == 0);
		assert(prompt_text(&line, &bar).compare_to("w") == 0);
		assert(prompt_cursor(&line, &bar) == 1);
		line.close();
		bar.close();
		assert(!prompt_active(&line, &bar));
		assert(prompt_prefix(&line, &bar).len == 0);
		assert(prompt_text(&line, &bar).len == 0);
	};
}

fn void test_findbar_search_virtual_input_routing()
{
	@pool()
	{
		defer test_support::reset_ui();
		defer input::virtual_activate(false);
		PieceTable table;
		table.init_from_buffer(tmem, "abc new def");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for_direction(find::FindField.QUERY, false);
		keymap::Keymap keymap;
		keymap.init(tmem);
		defer keymap.destroy();
		usz reveal    = 0;
		bool replaced = false;
		bool jumped   = false;
		input::InputState previous;
		previous.reset();
		input::InputState typed;
		typed.reset();
		assert(typed.push_text_utf8("new"));
		input::virtual_begin_frame(input::input_snapshot_from_state(&typed, &previous));
		assert(bar.update(&keymap, &table, &history, false, &reveal, &replaced, &jumped) == 1);
		assert(bar.query_view().compare_to("new") == 0);
		assert(bar.total == 1);
		input::InputState enter;
		enter.reset();
		assert(enter.set_key(rl::RLKeyboardKey.ENTER, true));
		input::virtual_begin_frame(input::input_snapshot_from_state(&enter, &previous));
		assert(bar.update(&keymap, &table, &history, false, &reveal, &replaced, &jumped) == 1);
		assert(!bar.open);
		assert(jumped);
		assert(reveal == 4);
	};
}

fn void test_findbar_vim_search_tab_keeps_query_field()
{
	@pool()
	{
		defer test_support::reset_ui();
		defer input::virtual_activate(false);
		PieceTable table;
		table.init_from_buffer(tmem, "abc new def");
		defer table.destroy();
		History history;
		history.init(tmem);
		defer history.free();
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for_direction(find::FindField.QUERY, false);
		assert(bar.append_codepoint('n'));
		assert(bar.append_codepoint('e'));
		assert(bar.append_codepoint('w'));
		keymap::Keymap keymap;
		keymap.init(tmem);
		defer keymap.destroy();
		keymap.set_chord((int)commands::CommandId.FIND_CYCLE_FIELD, keymap::parse_chord("Tab"));
		usz reveal    = 0;
		bool replaced = false;
		bool jumped   = false;
		input::InputState previous;
		previous.reset();
		input::InputState tab;
		tab.reset();
		assert(tab.set_key(rl::RLKeyboardKey.TAB, true));
		input::virtual_begin_frame(input::input_snapshot_from_state(&tab, &previous));
		assert(bar.update(&keymap, &table, &history, false, &reveal, &replaced, &jumped) == 1);
		assert(bar.field == find::FindField.QUERY);
		assert(bar.query_view().compare_to("new") == 0);
		assert(bar.replace_view().len == 0);
		input::InputState typed;
		typed.reset();
		assert(typed.push_text_utf8("x"));
		input::virtual_begin_frame(input::input_snapshot_from_state(&typed, &previous));
		assert(bar.update(&keymap, &table, &history, false, &reveal, &replaced, &jumped) == 1);
		assert(bar.field == find::FindField.QUERY);
		assert(bar.query_view().compare_to("newx") == 0);
		assert(bar.replace_view().len == 0);
		vim_command::CommandLine line;
		line.init(tmem);
		defer line.destroy();
		assert(prompt_active(&line, &bar));
		assert(prompt_prefix(&line, &bar).compare_to("/") == 0);
		assert(prompt_text(&line, &bar).compare_to("newx") == 0);
		assert(prompt_cursor(&line, &bar) == 4);
	};
}