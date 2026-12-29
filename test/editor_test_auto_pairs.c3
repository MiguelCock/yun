module yun::editor @test;

import yun::test_support;
import yun::text;

fn void test_auto_pairs_table()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		es.indent_width = 4;
		String[] opens  = { "(", "[", "{", "\"", "'", "`" };
		String[] closes = { ")", "]", "}", "\"", "'", "`" };
		for (usz i = 0; i < opens.len; i++)
		{
			PieceTable t;
			History h;
			t.init_from_buffer(tmem, "");
			h.init(tmem);
			usz cursor          = 0;
			usz anchor          = 0;
			TypeResult open_res = type_text(&t, &h, &cursor, &anchor, opens[i], es, tmem, 1.0);
			assert(open_res.handled && open_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%s%s", opens[i], closes[i])) == 0);
			assert(cursor == 1 && anchor == 1);
			TypeResult inner_res = type_text(&t, &h, &cursor, &anchor, "x", es, tmem, 1.1);
			assert(inner_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%sx%s", opens[i], closes[i])) == 0);
			TypeResult close_res = type_text(&t, &h, &cursor, &anchor, closes[i], es, tmem, 1.2);
			assert(close_res.handled && !close_res.changed);
			assert(t.slice(0, t.length(), tmem).compare_to(string::format(tmem, "%sx%s", opens[i], closes[i])) == 0);
			assert(cursor == 3 && anchor == 3);
			t.destroy();
			h.free();
		}
	};
}

fn void test_auto_pairs_smart_quotes_and_wrap()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "don");
		h.init(tmem);
		usz cursor = 3;
		usz anchor = 3;
		(void)type_text(&t, &h, &cursor, &anchor, "'", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("don'") == 0);
		assert(cursor == 4);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "a\\");
		h.init(tmem);
		cursor = 2;
		anchor = 2;
		(void)type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a\\\"") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "foo bar");
		h.init(tmem);
		anchor = 0;
		cursor = 3;
		TypeResult wrapped = type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		assert(wrapped.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("(foo) bar") == 0);
		assert(anchor == 1 && cursor == 4);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		cursor = 0;
		anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
		(void)type_text(&t, &h, &cursor, &anchor, "x", es, tmem, 1.1);
		TypeResult skip = type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.2);
		assert(!skip.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("\"x\"") == 0);
		assert(cursor == 3);
		t.destroy();
		h.free();
	};
}

fn void test_auto_pairs_disabled_and_backspace()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = false;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "");
		h.init(tmem);
		usz cursor = 0;
		usz anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		(void)type_text(&t, &h, &cursor, &anchor, ")", es, tmem, 1.1);
		assert(t.slice(0, t.length(), tmem).compare_to("()") == 0);
		assert(cursor == 2);
		t.destroy();
		h.free();

		es.auto_closing_pairs = true;
		t.init_from_buffer(tmem, "()");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.length() == 0 && cursor == 0 && anchor == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "''");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.length() == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "(]");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("]") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "()");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, false, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to(")") == 0);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "aé");
		h.init(tmem);
		cursor = t.length();
		anchor = cursor;
		assert(delete_edit(&t, &h, &cursor, &anchor, true, true, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("a") == 0);
		assert(cursor == 1);
		t.destroy();
		h.free();
	};
}

fn void test_quote_escape_parity()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		char[4] slashes = { '\\', '\\', '\\', '\\' };
		for (usz n = 0; n < 4; n++)
		{
			String prefix = (String)slashes[0:n];
			PieceTable t;
			History h;
			t.init_from_buffer(tmem, prefix);
			h.init(tmem);
			usz cursor        = n;
			usz anchor        = n;
			TypeResult result = type_text(&t, &h, &cursor, &anchor, "\"", es, tmem, 1.0);
			assert(result.changed);
			usz expected_len = n + ((n % 2) == 0 ? (usz)2 : (usz)1);
			assert(t.length() == expected_len);
			assert(t.slice(0, n, tmem).compare_to(prefix) == 0);
			assert(t.byte_at(n) == '"');
			if ((n % 2) == 0) assert(t.byte_at(n + (usz)1) == '"');
			assert(cursor == n + (usz)1 && anchor == n + (usz)1);
			t.destroy();
			h.free();
		}
	};
}

fn void test_auto_pair_undo_redo_cursor()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "");
		h.init(tmem);
		usz cursor = 0;
		usz anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, "a(", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(cursor == 2 && anchor == 2);
		assert(h.commands.len() == 1);
		usz undo_cursor = cursor;
		assert(h.undo(&t, &undo_cursor));
		assert(t.length() == 0);
		assert(!h.undo(&t, &undo_cursor));
		assert(t.length() == 0);
		usz redo_cursor = 0;
		assert(h.redo(&t, &redo_cursor));
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(redo_cursor == 2);
		usz undo_cursor2 = redo_cursor;
		assert(h.undo(&t, &undo_cursor2));
		usz undo_cursor3 = 0;
		assert(h.redo(&t, &undo_cursor3));
		assert(undo_cursor3 == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "a");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		(void)type_text(&t, &h, &cursor, &anchor, "(", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(cursor == 2);
		usz u = cursor;
		assert(h.undo(&t, &u));
		assert(t.slice(0, t.length(), tmem).compare_to("a") == 0);
		usz r = 0;
		assert(h.redo(&t, &r));
		assert(t.slice(0, t.length(), tmem).compare_to("a()") == 0);
		assert(r == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "");
		h.init(tmem);
		cursor = 0;
		anchor = 0;
		(void)type_text(&t, &h, &cursor, &anchor, " \"", es, tmem, 1.0);
		assert(t.slice(0, t.length(), tmem).compare_to(" \"\"") == 0);
		assert(cursor == 2);
		usz qu = cursor;
		assert(h.undo(&t, &qu));
		assert(h.commands.len() == 1);
		usz qr = 0;
		assert(h.redo(&t, &qr));
		assert(t.slice(0, t.length(), tmem).compare_to(" \"\"") == 0);
		assert(qr == 2);
		t.destroy();
		h.free();
	};
}