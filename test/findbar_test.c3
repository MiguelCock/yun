module yun::findbar @test;

import yun::find;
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
fn void test_vim_search_origin_selection()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		PieceTable t;
		t.init_from_buffer(tmem, "old new new");
		defer t.destroy();
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for_direction(find::FindField.QUERY, false);
		(void)b.append_codepoint('n');
		(void)b.append_codepoint('e');
		(void)b.append_codepoint('w');
		b.origin = 0;
		b.research(&t);
		assert(b.total == 2);
		assert(b.current_start() == 4);
		b.close();
		b.open_for_direction(find::FindField.QUERY, true);
		b.origin = 8;
		b.research(&t);
		assert(b.current_start() == 4);
		b.close();
		b.open_for_direction(find::FindField.QUERY, true);
		b.origin = 0;
		b.research(&t);
		assert(b.current_start() == 8);
	};
}
fn void test_vim_search_cancel_restores_query_and_direction()
{
	@pool()
	{
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		FindBar b;
		b.init(tmem);
		defer b.destroy();
		b.open_for_direction(find::FindField.QUERY, false);
		(void)b.append_codepoint('n');
		(void)b.append_codepoint('e');
		(void)b.append_codepoint('w');
		b.close();
		b.open_for_direction(find::FindField.QUERY, true);
		(void)b.append_codepoint('o');
		(void)b.append_codepoint('l');
		(void)b.append_codepoint('d');
		assert(b.query_view().compare_to("newold") == 0);
		assert(b.backward);
		b.cancel_vim_search();
		assert(!b.open);
		assert(b.query_view().compare_to("new") == 0);
		assert(!b.backward);

		FindBar fresh;
		fresh.init(tmem);
		defer fresh.destroy();
		fresh.open_for_direction(find::FindField.QUERY, false);
		(void)fresh.append_codepoint('o');
		(void)fresh.append_codepoint('l');
		(void)fresh.append_codepoint('d');
		fresh.cancel_vim_search();
		assert(!fresh.open);
		assert(fresh.query_view().len == 0);
		assert(!fresh.backward);
	};
}