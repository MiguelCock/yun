module yun::findbar @test;

import yun::editor;
import yun::find;
import yun::project;
import yun::test_support;
import yun::text;

fn void test_query_editing()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		assert(b.open);

		assert(b.append_codepoint('a'));
		assert(b.append_codepoint('b'));
		assert(b.query_view().compare_to("ab") == 0);
		b.backspace();
		assert(b.query_view().compare_to("a") == 0);

		b.cycle_field();
		assert(b.field == find::FindField.REPLACE);
		assert(b.append_codepoint('x'));
		assert(b.replace_view().compare_to("x") == 0);
		assert(b.query_view().compare_to("a") == 0);
		b.cycle_field();
		assert(b.field == find::FindField.QUERY);
		b.close();
		assert(!b.open);
	};
}

fn void test_navigation_wrap()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		assert(!b.move_next());
		assert(!b.move_prev());
	};
}

fn void test_research_and_navigation()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		PieceTable t;
		t.init_from_buffer(tmem, "aXbXcX");

		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		b.append_codepoint('X');
		b.research(&t);

		assert(b.total == 3);
		assert(b.current == 0);
		assert(b.current_start() == 1);

		assert(b.move_next());
		assert(b.current == 1 && b.current_start() == 3);
		assert(b.move_next());
		assert(b.current == 2 && b.current_start() == 5);
		assert(b.move_next());
		assert(b.current == 0 && b.current_start() == 1);
		assert(b.move_prev());
		assert(b.current == 2 && b.current_start() == 5);

		b.close();
		t.destroy();
	};
}
fn void test_backward_and_repeat()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		PieceTable t;
		t.init_from_buffer(tmem, "aXbXcX");

		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for_direction(find::FindField.QUERY, true);
		b.append_codepoint('X');
		b.research(&t);
		assert(b.backward);
		assert(b.vim_search);
		assert(b.total == 3);
		assert(b.current == 2);
		assert(b.current_start() == 5);

		usz start = 0;
		assert(b.repeat(&t, 5, false, &start));
		assert(start == 3);
		assert(b.repeat(&t, 1, false, &start));
		assert(start == 5);
		assert(b.repeat(&t, 1, true, &start));
		assert(start == 3);

		t.destroy();
	};
}
fn void test_utf8_paste_and_backspace()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		assert(!b.append_codepoint(10));
		assert(!b.append_codepoint(0xD800));
		assert(b.append_codepoint(0x00E9));
		assert(b.query_len == 2);
		assert(b.query_view().compare_to("é") == 0);
		b.backspace();
		assert(b.query_len == 0);
		assert(b.query_view().len == 0);

		b.open_for(find::FindField.REPLACE);
		assert(b.paste_text("aé\n😀"));
		assert(b.replace_len == 7);
		assert(b.replace_view().compare_to("aé😀") == 0);
		b.backspace();
		assert(b.replace_len == 3);
		assert(b.replace_view().compare_to("aé") == 0);
		assert(!b.replace_view().contains("😀"));
		b.backspace();
		assert(b.replace_len == 1);
		assert(b.replace_view().compare_to("a") == 0);
		b.backspace();
		assert(b.replace_len == 0);
		b.backspace();
		assert(b.replace_len == 0);
	};
}

fn void test_replace_marks_search_dirty_and_undoes()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		PieceTable t;
		t.init_from_buffer(tmem, "X a X");
		History h;
		h.init(tmem);
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		assert(b.append_codepoint('X'));
		b.research(&t);
		assert(b.total == 2);
		b.cycle_field();
		assert(b.append_codepoint('Y'));
		assert(b.replace_current(&t, &h, 0.0));
		assert(b.needs_search);
		assert(t.slice(0, t.length(), tmem).compare_to("Y a X") == 0);
		b.research(&t);
		assert(b.total == 1);
		assert(b.replace_all(&t, &h, 0.0) == 1);
		assert(b.needs_search);
		assert(t.slice(0, t.length(), tmem).compare_to("Y a Y") == 0);
		usz cursor = 0;
		assert(h.undo(&t, &cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("Y a X") == 0);
		assert(h.undo(&t, &cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("X a X") == 0);
		h.free();
		t.destroy();
	};
}

fn void test_replace_commits_dirty_state_and_undo()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "findbar-replace");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int index = test_support::project_add_file(&p, &tmp, "sample.md", "hello world\nhello again\n");
		assert(index == 0);
		p.focus(index);
		editor::ensure_buffer(&p.cards[index], p.allocator);
		assert(p.cards[index].buffer != null);
		assert(p.cards[index].history != null);
		assert(p.cards[index].highlight != null);
		assert(p.cards[index].view != null);

		p.cards[index].dirty = false;
		p.cards[index].highlight.dirty = false;
		p.cards[index].view.dirty = false;

		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for(find::FindField.QUERY);
		assert(b.append_codepoint('h'));
		assert(b.append_codepoint('e'));
		assert(b.append_codepoint('l'));
		assert(b.append_codepoint('l'));
		assert(b.append_codepoint('o'));
		b.research(p.cards[index].buffer);
		assert(b.total == 2);
		b.cycle_field();
		assert(b.append_codepoint('h'));
		assert(b.append_codepoint('i'));
		assert(b.replace_current(p.cards[index].buffer, p.cards[index].history, 0.0));
		assert(b.needs_search);
		assert(p.cards[index].buffer.slice(0, p.cards[index].buffer.length(), tmem)
			.compare_to("hi world\nhello again\n") == 0);

		p.finish_edit(editor::default_metrics());
		assert(p.cards[index].dirty);
		assert(p.cards[index].highlight.dirty);
		assert(p.cards[index].view.dirty);

		b.research(p.cards[index].buffer);
		assert(b.total == 1);
		assert(p.editor_undo());
		assert(p.cards[index].buffer.slice(0, p.cards[index].buffer.length(), tmem)
			.compare_to("hello world\nhello again\n") == 0);
		p.finish_edit(editor::default_metrics());
		assert(p.cards[index].dirty);
		assert(p.cards[index].highlight.dirty);
		assert(p.cards[index].view.dirty);
	};
}