module yun @test;

import std::io::file;
import std::collections::list;
import std::io::path;
import raylib6::rl;
import yun::canvas;
import yun::commands;
import yun::completion;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::input;
import yun::lsp;
import yun::notify;
import yun::project;
import yun::test_support;
import yun::vim;
import yun::vim_command;
import yun::vim_test_helpers;

fn void test_vim_command_write_path_and_dirty_quit()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-write-path");
		defer test_support::temp_dir_cleanup(&tmp);
		Path original = tmp.write_text(tmem, "original.txt", "hello");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)original, { 0.0f, 0.0f });
		assert(index >= 0);
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		usz end = p.cards[index].history.replace(p.cards[index].buffer, 5, 0, " world", 0);
		p.cards[index].cursor = end;
		p.cards[index].dirty = true;

		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.EDIT;
		UiMode saved_mode = UiMode.MOVE;
		App app = {
			.project = &p,
			.notifier = &notifier,
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		line.set_text("w copy.txt");
		run_vim_command(&app, &line);
		assert(p.cards[index].buffer != null);
		assert(p.cards[index].dirty);
		Path copied = tmp.child(tmem, "copy.txt");
		assert(path::exists(copied));
		String copied_text = (String)test_support::read_file(tmem, copied);
		assert(copied_text.compare_to("hello world") == 0);
		String original_text = (String)test_support::read_file(tmem, original);
		assert(original_text.compare_to("hello") == 0);

		Path absolute = tmp.child(tmem, "absolute.txt");
		line.show();
		line.set_text(string::format(tmem, "w %s", (String)absolute));
		run_vim_command(&app, &line);
		assert(path::exists(absolute));
		String absolute_text = (String)test_support::read_file(tmem, absolute);
		assert(absolute_text.compare_to("hello world") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-quit-force");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "dirty.txt", "original");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		(void)p.cards[index].history.replace(p.cards[index].buffer, 0, 0, "dirty ", 0);
		p.cards[index].dirty = true;
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.EDIT;
		UiMode saved_mode = UiMode.MOVE;
		App app = {
			.project = &p,
			.notifier = &notifier,
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		line.set_text("q");
		run_vim_command(&app, &line);
		assert(p.cards[index].buffer != null);
		assert(p.cards[index].dirty);
		assert(p.pending_close == index);

		line.show();
		line.set_text("q!");
		run_vim_command(&app, &line);
		assert(p.cards[index].buffer == null);
		assert(!p.cards[index].dirty);
		assert(p.pending_close == -1);
		String disk = (String)test_support::read_file(tmem, file_path);
		assert(disk.compare_to("original") == 0);
	};
}

fn void test_vim_quit_clean_normal_card_exits_edit_mode()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-quit-normal");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "clean.txt", "clean");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		p.editing = true;
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.EDIT;
		UiMode saved_mode = UiMode.MOVE;
		int grace         = 2;
		App app = {
			.project = &p,
			.notifier = &notifier,
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
			.edit_grace_frames = &grace,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		line.set_text("q");
		run_vim_command(&app, &line);
		assert(p.cards[index].buffer == null);
		assert(p.focused == -1);
		assert(mode == UiMode.MOVE);
		assert(grace == 0);
		assert(!line.open);
	};
}

fn void test_vim_search_sync_and_repeat()
{
	@pool()
	{
		project::Project p;
		p.init(tmem);
		defer p.destroy();
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for_direction(find::FindField.QUERY, false);
		(void)bar.append_codepoint('n');
		(void)bar.append_codepoint('e');
		(void)bar.append_codepoint('w');
		p.vim_state.set_search_pattern("old", true, true);
		App app = {
			.project = &p,
			.find_bar = &bar,
		};
		vim_sync_search_state(&app);
		assert(p.vim_state.search_pattern.compare_to("new") == 0);
		assert(p.vim_state.search_forward);
		assert(!p.vim_state.search_word_mode);
		assert(p.vim_state.last_search_valid);

		PieceTable table;
		table.init_from_buffer(tmem, "old new old new");
		defer table.destroy();
		History history;
		history.init(mem);
		defer history.free();
		usz cursor          = 0;
		usz anchor          = 0;
		vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = 'n' };
		(void)p.vim_state.handle_event(&table, &history, &cursor, &anchor, event, 0);
		assert(cursor == 0);
		assert(p.vim_state.take_request() == vim::Request.SEARCH_NEXT);

		bar.open_for_direction(find::FindField.QUERY, true);
		vim_sync_search_state(&app);
		assert(!p.vim_state.search_forward);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-repeat-search");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "search.txt", "abc new new");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for_direction(find::FindField.QUERY, false);
		(void)bar.append_codepoint('n');
		(void)bar.append_codepoint('e');
		(void)bar.append_codepoint('w');
		canvas::Canvas canvas = { };
		canvas.init();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = {
			.project = &p,
			.canvas = &canvas,
			.notifier = &notifier,
			.find_bar = &bar,
			.metrics = editor::default_metrics(),
		};
		p.cards[index].cursor = 0;
		vim_repeat_search(&app, false);
		assert(p.cards[index].cursor == 4);
		assert(p.vim_state.search_pattern.compare_to("new") == 0);
		assert(!p.vim_state.search_word_mode);
		vim_repeat_search(&app, false);
		assert(p.cards[index].cursor == 8);
		vim_repeat_search(&app, true);
		assert(p.cards[index].cursor == 4);
	};
}

fn void test_vim_insert_completion_trigger_match()
{
	String[] triggers = { ".", "->" };
	assert(project::vim_completion_trigger(triggers, "foo.").compare_to(".") == 0);
	assert(project::vim_completion_trigger(triggers, "foo->").compare_to("->") == 0);
	assert(project::vim_completion_trigger(triggers, "foo").len == 0);
}
fn void test_vim_insert_preserves_open_completion()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-completion");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "completion.c3", "");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		p.vim_state.table_identity = p.cards[index].buffer.identity;
		p.vim_state.mode = vim::Mode.INSERT;
		completion::completion_init(tmem);
		defer completion::completion_destroy();
		completion::active_completion.open = true;
		completion::active_completion.start = 0;
		completion::active_completion.items.push(
			{
				.label = "alpha".copy(tmem),
				.filter_text = "alpha".copy(tmem),
				.insert_text = "alpha".copy(tmem),
			}
		);
		input::InputState current;
		current.reset();
		assert(current.push_text_utf8("a"));
		input::InputState previous;
		previous.reset();
		input::InputSnapshot snap = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snap);
		defer input::virtual_activate(false);
		bool changed = false;
		p.handle_vim_keyboard(&p.cards[index], editor::default_metrics(), &changed);
		assert(changed);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.cards[index].cursor == 1);
		assert(completion::completion_is_open());
		input::virtual_activate(false);
	};
}
fn void test_vim_command_substitution_undo_grouping()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-sub-undo");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "sub.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		(void)p.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, '3', 0);
		(void)p.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, 'J', 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		String joined = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(joined.compare_to("a b c\nd") == 0);
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.EDIT;
		UiMode saved_mode = UiMode.MOVE;
		App app = {
			.project = &p,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.show();
		line.set_text("s/a b c/X/");
		run_vim_command(&app, &line);
		String replaced = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(replaced.compare_to("X\nd") == 0);
		(void)p.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, 'u', 0);
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("a b c\nd") == 0);
		(void)p.vim_state.handle(card.buffer, card.history, &card.cursor, &card.selection_anchor, 18, 0);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("X\nd") == 0);
	};
}
fn void test_vim_command_relative_completion_uses_project_root()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-root-complete");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source = tmp.write_text(tmem, "source.txt", "new content");
		Path target = tmp.write_text(tmem, "alphabet.txt", "old content");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)source, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.EDIT;
		UiMode saved_mode = UiMode.MOVE;
		App app = {
			.project = &p,
			.notifier = &notifier,
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.set_root((String)tmp.path);
		line.show();
		line.set_text("w al");
		line.complete();
		assert(line.text_view().compare_to("w alphabet.txt") == 0);
		run_vim_command(&app, &line);
		String saved = (String)test_support::read_file(tmem, target);
		assert(saved.compare_to("new content") == 0);
	};
}
fn void test_vim_command_edit_relative_uses_project_root()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-edit-root");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "opened.txt", "opened content");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		canvas::Canvas canvas = { };
		canvas.init();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		UiMode mode       = UiMode.MOVE;
		UiMode saved_mode = UiMode.MOVE;
		App app = {
			.project = &p,
			.canvas = &canvas,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.ui_mode = &mode,
			.focus_saved_mode = &saved_mode,
		};
		vim_command::CommandLine line;
		line.init(mem);
		defer line.destroy();
		line.set_root((String)tmp.path);
		line.show();
		line.set_text("e op");
		line.complete();
		assert(line.text_view().compare_to("e opened.txt") == 0);
		run_vim_command(&app, &line);
		assert(p.focused >= 0);
		FileCard* card = p.focused_card();
		assert(card != null && card.buffer != null);
		assert(((String)card.path).compare_to((String)file_path) == 0);
		String content = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(content.compare_to("opened content") == 0);
		assert(mode == UiMode.EDIT);
	};
}

fn void test_vim_search_cancel_restores_repeat_and_clears_fresh()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-search-cancel");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "search.txt", "old new new old");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		canvas::Canvas canvas = { };
		canvas.init();
		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = {
			.project = &p,
			.canvas = &canvas,
			.notifier = &notifier,
			.find_bar = &bar,
			.metrics = editor::default_metrics(),
		};
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		vim_open_search(&app, false);
		(void)bar.append_codepoint('o');
		(void)bar.append_codepoint('l');
		(void)bar.append_codepoint('d');
		bar.cancel_vim_search();
		assert(bar.query_view().len == 0);
		vim_repeat_search(&app, false);
		assert(card.cursor == 0);

		bar.open_for_direction(find::FindField.QUERY, false);
		(void)bar.append_codepoint('n');
		(void)bar.append_codepoint('e');
		(void)bar.append_codepoint('w');
		vim_sync_search_state(&app);
		bar.close();
		card.cursor = 4;
		vim_open_search(&app, false);
		(void)bar.append_codepoint('o');
		(void)bar.append_codepoint('l');
		(void)bar.append_codepoint('d');
		bar.cancel_vim_search();
		assert(bar.query_view().compare_to("new") == 0);
		assert(!bar.backward);
		card.cursor = 4;
		vim_repeat_search(&app, false);
		assert(card.cursor == 8);
	};
}

fn void test_vim_insert_keeps_vim_semantics_and_editor_shortcuts()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-shortcuts");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "shortcuts.c3", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		p.vim_state.table_identity = card.buffer.identity;

		assert(editor::settings().auto_closing_pairs);
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_text(&p, card, "(");
		String typed = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(typed.compare_to("(abc") == 0);
		assert(card.cursor == 1);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.cursor == 0);

		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(card.selection_anchor == 0 && card.cursor == 4);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Z");
		String replaced = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(replaced.compare_to("Z") == 0);
		assert(card.cursor == 1 && card.selection_anchor == 1);
		assert(p.vim_state.mode == vim::Mode.INSERT);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("(abc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("Z") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.C, true);
		String copied = p.read_clipboard(tmem);
		assert(copied.compare_to("Z") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.V, true);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("Z") == 0);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
}

fn void test_vim_normal_shortcuts_and_visual_clipboard()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-normal-shortcuts");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "shortcuts.txt", "one\ntwo");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		p.vim_state.table_identity = card.buffer.identity;

		vim_test_helpers::vim_wiring_send_text(&p, card, "x");
		String changed = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(changed.compare_to("ne\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("one\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("ne\ntwo") == 0);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.C, true);
		String copied = p.read_clipboard(tmem);
		assert(copied.compare_to("ne\ntwo") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.V, true);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("ne\ntwo") == 0);
	};
}

fn void test_vim_external_mutations_sync_undo_groups()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-cut");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "cut.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		String joined = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(joined.compare_to("a b c\nd") == 0);
		assert(p.vim_state.undo_groups.len() == 1 && p.vim_state.undo_groups[0] == 2);

		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.X, true);
		String cut = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(cut.compare_to("d") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		String undone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(undone.compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		String redone = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(redone.compare_to("d") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint('a');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('b');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('c');
		bar.research(card.buffer);
		assert(bar.total == 1);
		bar.cycle_field();
		assert(bar.append_codepoint('Z'));
		assert(bar.replace_current(card.buffer, card.history, 0.0, &card.cursor, &card.selection_anchor, &p.vim_state));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-unwrapped");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-direct.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint('a');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('b');
		(void)bar.append_codepoint(' ');
		(void)bar.append_codepoint('c');
		bar.research(card.buffer);
		bar.cycle_field();
		(void)bar.append_codepoint('Z');
		assert(bar.replace_current(card.buffer, card.history, 0.0, &card.cursor, &card.selection_anchor));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Z\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-findbar-replace-all-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-all.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");

		findbar::FindBar bar;
		bar.init(tmem);
		defer bar.destroy();
		bar.open_for(find::FindField.QUERY);
		(void)bar.append_codepoint(' ');
		bar.research(card.buffer);
		assert(bar.total == 2);
		bar.cycle_field();
		(void)bar.append_codepoint('_');
		assert(bar.replace_all(
			card.buffer,
			card.history,
			0.0,
			&card.cursor,
			&card.selection_anchor,
			&p.vim_state
		) == 2);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a_b_c\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a_b_c\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-command-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "command.txt", "one\ntwo\nthree");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("one two three") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.DUPLICATE_LINE,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		String duplicated = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(duplicated.compare_to("one two three") != 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("one two three") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(duplicated) == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-redo-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		result = p.apply_editor_command(commands::CommandId.UNDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b\nc\nd") == 0);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-paste-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "paste.txt", "a\nb\nc\nd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		p.set_clipboard("XYZ");
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.PASTE,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		String pasted = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(pasted.compare_to("a b c\nd") != 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c\nd") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to(pasted) == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-lsp-format-sync");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "format.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		vim_test_helpers::vim_wiring_send_text(&p, card, "3J");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c") == 0);
		List{lsp::FormattingEdit} edits;
		edits.init(tmem);
		defer edits.free();
		edits.push(
			{
				.new_text = "Q",
				.start_line = 0,
				.start_character = 4,
				.end_line = 0,
				.end_character = 5,
			}
		);
		assert(p.apply_formatting((String)file_path, &edits, 0.0));
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b Q") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b c") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a b Q") == 0);
	};
}

fn void test_vim_insert_undo_redo_preserves_group_capture_and_repeat()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-noop-undo");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "noop.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-undo-repeat");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Yabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("YYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-insert-redo-repeat");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "redo.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Y, true);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		String repeated = card.buffer.slice(0, card.buffer.length(), tmem);
		assert(repeated.contains("YY") || repeated.compare_to("XYYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-replace-noop-undo");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "replace-mode.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "R");
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.Z, true);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open);
		assert(p.vim_state.capture_active);
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
	};
}

fn void test_vim_ctrl_a_cancels_pending_into_visual()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-pending-d");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-d.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(p.vim_state.pending == vim::Pending.DELETE);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.selection_anchor == 0 && card.cursor == 2);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-pending-g");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-g.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "g");
		assert(p.vim_state.pending_g);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(!p.vim_state.pending_g);
		assert(card.selection_anchor == 0 && card.cursor == 2);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-awaiting");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-await.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "r");
		assert(p.vim_state.awaiting == vim::AwaitKind.REPLACE_CHAR);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.awaiting == vim::AwaitKind.NONE);
		assert(card.selection_anchor == 0 && card.cursor == 2);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-visual-expand");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "select-visual.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "v");
		vim_test_helpers::vim_wiring_send_text(&p, card, "l");
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 1);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
	};
}

fn void test_vim_noop_external_edits_preserve_insert_group()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-noop-external");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "noop.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(p.vim_state.group_open && p.vim_state.capture_active);

		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.MOVE_LINE_UP,
			editor::default_metrics()
		);
		assert(result.handled && !result.changed);
		result = p.apply_editor_command(commands::CommandId.OUTDENT, editor::default_metrics());
		assert(result.handled && !result.changed);
		result = p.apply_editor_command(commands::CommandId.JOIN_LINES, editor::default_metrics());
		assert(result.handled && !result.changed);
		List{lsp::FormattingEdit} empty_edits;
		empty_edits.init(tmem);
		defer empty_edits.free();
		assert(p.apply_formatting((String)file_path, &empty_edits, 0.0));
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);

		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.R, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
	};
}

fn void test_vim_external_undo_redo_resets_insert_replace_capture()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-insert");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo-insert.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.insert_replay_events.len() == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Yabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("YYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-redo-insert");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "redo-insert.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "i");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xabc") == 0);
		assert(p.vim_state.mode == vim::Mode.INSERT);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.capture.len() == 1);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYabc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYYabc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-external-undo-replace");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "undo-replace.txt", "abc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "R");
		vim_test_helpers::vim_wiring_send_text(&p, card, "X");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		project::EditorCommandResult result = p.apply_editor_command(
			commands::CommandId.UNDO,
			editor::default_metrics()
		);
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abc") == 0);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.replace_edits.len() == 0);
		result = p.apply_editor_command(commands::CommandId.REDO, editor::default_metrics());
		assert(result.handled && result.changed);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		assert(p.vim_state.mode == vim::Mode.REPLACE);
		assert(p.vim_state.group_open && p.vim_state.capture_active);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.replace_edits.len() == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, "Y");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("XYc") == 0);
		assert(p.vim_state.replace_edits.len() == 1);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.H, true);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("Xbc") == 0);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.ESCAPE);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
	};
}

fn void test_vim_ctrl_a_repeatable_visual_and_capture_reset()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-repeat-normal");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat-normal.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		assert(p.vim_state.repeat_events[1].codepoint == 'd');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abcd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-repeat-visual");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "repeat-visual.txt", "abcd");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "v");
		vim_test_helpers::vim_wiring_send_text(&p, card, "l");
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 1);
		assert(p.vim_state.capture.len() == 2);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(card.selection_anchor == 0 && card.cursor == 3);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("abcd") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(card.buffer.length() == 0);
	};
}

fn void test_vim_ctrl_a_visual_line_repeat_preserves_linewise()
{
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-indent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "indent.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		assert(card.selection_anchor == 0 && card.cursor == 4);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, ">");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\ta\n\tb\n\tc") == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == '>');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\t\ta\n\t\tb\n\t\tc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-outdent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "outdent.txt", "\t\ta\n\t\tb\n\t\tc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		assert(p.vim_state.capture.len() == 1);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, "<");
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("\ta\n\tb\n\tc") == 0);
		assert(p.vim_state.repeat_valid);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == '<');
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-vline-delete");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "delete.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_text(&p, card, "V");
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL_LINE);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.register_valid && p.vim_state.register_linewise);
		assert(p.vim_state.register_text.compare_to("a\nb\nc") == 0);
		assert(p.vim_state.repeat_events.len() == 2);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_LINE);
		assert(p.vim_state.repeat_events[1].codepoint == 'd');
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.pending == vim::Pending.NONE);
		assert(p.vim_state.register_valid && p.vim_state.register_linewise);
	};
	@pool()
	{
		defer test_support::reset_editor();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "vim-ctrl-a-char-delete");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file_path = tmp.write_text(tmem, "delete-char.txt", "a\nb\nc");
		project::Project p;
		test_support::init_project(&p, tmem, tmp.path);
		defer p.destroy();
		int index = p.append_card((String)file_path, { 0.0f, 0.0f });
		editor::ensure_buffer(&p.cards[index], p.allocator);
		p.focus(index);
		FileCard* card = &p.cards[index];
		card.cursor = 0;
		card.selection_anchor = 0;
		vim_test_helpers::vim_wiring_send_key(&p, card, rl::RLKeyboardKey.A, true);
		assert(p.vim_state.mode == vim::Mode.VISUAL);
		assert(p.vim_state.capture[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "d");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.mode == vim::Mode.NORMAL);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
		assert(p.vim_state.repeat_events[0].kind == vim::KeyKind.SELECT_ALL_CHAR);
		vim_test_helpers::vim_wiring_send_text(&p, card, "u");
		assert(card.buffer.slice(0, card.buffer.length(), tmem).compare_to("a\nb\nc") == 0);
		vim_test_helpers::vim_wiring_send_text(&p, card, ".");
		assert(card.buffer.length() == 0);
		assert(p.vim_state.register_valid && !p.vim_state.register_linewise);
	};
}