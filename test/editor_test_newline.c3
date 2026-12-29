module yun::editor @test;

import yun::test_support;
import yun::text;

fn void test_newline_pairs_and_brackets()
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
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		usz cursor = 1;
		usz anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n    \n}") == 0);
		assert(cursor == 6);
		t.destroy();
		h.free();

		es.indent_spaces = false;
		t.init_from_buffer(tmem, "  {}");
		h.init(tmem);
		cursor = 3;
		anchor = 3;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("  {\n  \t\n  }") == 0);
		assert(cursor == 7);
		t.destroy();
		h.free();

		es.auto_closing_pairs = false;
		es.indent_spaces = true;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n    }") == 0);
		t.destroy();
		h.free();

		es.auto_indent = false;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}") == 0);
		assert(cursor == 2);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "\"\"");
		h.init(tmem);
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = true;
		cursor = 1;
		anchor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("\"\n\"") == 0);
		t.destroy();
		h.free();
	};
}

fn void test_smart_closing_brace_outdent()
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
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "        ");
		h.init(tmem);
		usz cursor   = t.length();
		usz anchor   = cursor;
		TypeResult r = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(r.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("    }") == 0);
		assert(cursor == 5);
		t.destroy();
		h.free();
	};
}

fn void test_enter_between_pairs_then_close_reuses_closer()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	@pool()
	{
		EditorSettings es = settings();
		es.auto_closing_pairs = true;
		es.auto_indent = true;
		es.indent_spaces = false;
		PieceTable t;
		History h;
		t.init_from_buffer(tmem, "{}");
		h.init(tmem);
		usz anchor = 1;
		usz cursor = 1;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t\n}") == 0);
		assert(cursor == 3);
		TypeResult typed = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(typed.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		es.indent_spaces = true;
		es.indent_width = 4;
		t.init_from_buffer(tmem, "    {}");
		h.init(tmem);
		anchor = 5;
		cursor = 5;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("    {\n        \n    }") == 0);
		assert(cursor == 14);
		TypeResult nested = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(nested.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("    {\n    }") == 0);
		assert(cursor == 11 && anchor == 11);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "{\n\t\n}\nnext");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		TypeResult consumed = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(consumed.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}\nnext") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		t.init_from_buffer(tmem, "{\n\t\n}\n");
		h.init(tmem);
		anchor = 3;
		cursor = 3;
		TypeResult trailing_nl = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 1.0);
		assert(trailing_nl.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n}\n") == 0);
		assert(cursor == 3 && anchor == 3);
		t.destroy();
		h.free();

		es.indent_spaces = false;
		t.init_from_buffer(tmem, "{\n\t{}\n}");
		h.init(tmem);
		usz inner_cursor = 4;
		anchor = inner_cursor;
		cursor = inner_cursor;
		assert(newline_edit(&t, &h, &cursor, &anchor, es, tmem, 1.0));
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t{\n\t\t\n\t}\n}") == 0);
		TypeResult nested_tab = type_text(&t, &h, &cursor, &anchor, "}", es, tmem, 2.0);
		assert(nested_tab.changed);
		assert(t.slice(0, t.length(), tmem).compare_to("{\n\t{\n\t}\n}") == 0);
		t.destroy();
		h.free();
	};
}