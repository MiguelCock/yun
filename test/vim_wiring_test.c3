module yun @test;

import std::io::path;
import yun::canvas;
import yun::editor;
import yun::notify;
import yun::project;
import yun::test_support;
import yun::vim;
import yun::vim_command;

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