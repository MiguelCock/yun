module yun::highlight @test;

import yun::text;

fn void test_php_injects_html()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "<?php echo 1; ?>\n<div class=\"x\">hi</div>\n");

		Highlighter* highlighter = create(tmem, &table, "index.php");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.ATTRIBUTE));

		destroy(highlighter, tmem);
	};
}

fn void test_php_injects_html_across_blocks()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(
			tmem,
			"<!DOCTYPE html>\n<html>\n<body>\n\n<h1>My First PHP Page</h1>\n\n<?php\necho \"Hello World!\";\n?>\n\n<div></div>\n\n</body>\n</html>\n"
		);

		Highlighter* highlighter = create(tmem, &table, "index.php");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 4, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 10, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 12, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 13, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_html_injects_script_and_style()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "<script>let x = 1;</script>\n<style>.a { color: red; }</style>\n");

		Highlighter* highlighter = create(tmem, &table, "index.html");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.PROPERTY));

		destroy(highlighter, tmem);
	};
}

fn void test_cpp_raw_string_injects_html()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "auto s = R\"html(<div></div>)html\";\n");

		Highlighter* highlighter = create(tmem, &table, "sample.cpp");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_javascript_tagged_template_combined()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "const x = html`<div>${y}</div>`;\n");

		Highlighter* highlighter = create(tmem, &table, "sample.js");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_lua_cdef_predicate_guard()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "cdef([[int x;]])\n");

		Highlighter* highlighter = create(tmem, &table, "sample.lua");
		assert(highlighter != null);
		highlighter.ensure_parsed();
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));
		destroy(highlighter, tmem);
	};
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "foo([[int x;]])\n");

		Highlighter* highlighter = create(tmem, &table, "sample.lua");
		assert(highlighter != null);
		highlighter.ensure_parsed();
		assert(!runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));
		destroy(highlighter, tmem);
	};
}

fn void test_haskell_quasiquote_injects_html()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "x = [hamlet|<div></div>|]\n");

		Highlighter* highlighter = create(tmem, &table, "Main.hs");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_elixir_sigil_injects_javascript()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "x = ~JS[let y = 1]\n");

		Highlighter* highlighter = create(tmem, &table, "lib.ex");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}

fn void test_markdown_fence_injects_language()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "```c\nint x = 1;\n```\n");

		Highlighter* highlighter = create(tmem, &table, "README.md");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_markdown_fence_injects_json()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "```json\n{\"key\": 1}\n```\n");

		Highlighter* highlighter = create(tmem, &table, "README.md");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.STRING));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_markdown_fence_injects_sql()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "```sql\nSELECT id FROM users WHERE id = 1;\n```\n");

		Highlighter* highlighter = create(tmem, &table, "README.md");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}

fn void test_markdown_fence_unknown_language_is_plain()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "```notalang\nplain text here\n```\n");

		Highlighter* highlighter = create(tmem, &table, "README.md");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(!runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}

fn void test_elixir_sigil_injects_sql()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "x = ~SQL[SELECT id FROM users WHERE id = 1]\n");

		Highlighter* highlighter = create(tmem, &table, "lib.ex");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}

fn void test_c3_comment_injects_comment()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// TODO: fix this\nint x = 1;\n");

		Highlighter* highlighter = create(tmem, &table, "main.c3");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));

		destroy(highlighter, tmem);
	};
}

fn void test_php_heredoc_injects_sql()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "<?php\n$sql = <<<SQL\nSELECT 1;\nSQL;\n");

		Highlighter* highlighter = create(tmem, &table, "index.php");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}