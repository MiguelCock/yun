module yun @test;

import std::io::path;
import yun::canvas;
import yun::completion;
import yun::editor;
import yun::find;
import yun::findbar;
import yun::input;
import yun::notify;
import yun::project;
import yun::test_support;
import yun::vim;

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
		test_support::input_type_text("a");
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