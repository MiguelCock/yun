module yun::highlight @test;

import yun::text;

fn void test_cpp_inherits_c_highlights()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nint x = 42;\n");

		Highlighter* highlighter = create(tmem, &table, "sample.cpp");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_v()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "fn main() {\n\tprintln(\"hi\")\n}\n");

		Highlighter* highlighter = create(tmem, &table, "sample.v");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_typescript()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "const x = \"hi\";\n");

		Highlighter* highlighter = create(tmem, &table, "sample.ts");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_tsx()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "const el = <div>hi</div>;\n");

		Highlighter* highlighter = create(tmem, &table, "sample.tsx");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_haskell()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "-- Quicksort implementation\nx = 42\ns = \"hi\"\n");

		Highlighter* highlighter = create(tmem, &table, "Main.hs");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_gleam()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\npub fn main() { 42 }\n");

		Highlighter* highlighter = create(tmem, &table, "app.gleam");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_erlang()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "%% note\nmain() -> \"hi\".\n");

		Highlighter* highlighter = create(tmem, &table, "server.erl");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_elixir()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "# note\ndefmodule Foo do\n  def bar, do: \"hi\"\nend\n");

		Highlighter* highlighter = create(tmem, &table, "lib.ex");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_dart()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nvoid main() { int x = 1; }\n");

		Highlighter* highlighter = create(tmem, &table, "main.dart");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_markdown()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(
			tmem,
			"# Title\n\nSome *emphasis* and **strong** and `code` and [link](http://x).\n\n- item\n"
		);

		Highlighter* highlighter = create(tmem, &table, "README.md");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TITLE));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.EMPHASIS));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.STRONG));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.LITERAL));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.URI));
		assert(runs_have_role(highlighter, &table, 4, SyntaxRole.PUNCTUATION));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_glsl()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nvoid main() {\n  int x = 1;\n  return;\n}\n");

		Highlighter* highlighter = create(tmem, &table, "shader.glsl");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.NUMBER));
		assert(runs_have_role(highlighter, &table, 3, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_hlsl()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nstruct Foo { float x; };\nfloat4 main() : SV_Target { return 1.0; }\n");

		Highlighter* highlighter = create(tmem, &table, "shader.hlsl");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_wgsl()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(
			tmem,
			"// note\nstruct Light {\n  color: vec3<f32>,\n};\nvar<\n  storage\n> data: f32;\nfn main() -> f32 {\n  var i = 0;\n  let y = 1.0;\n  while (i < 4) {\n    if (i > 0) {\n      return y;\n    }\n  }\n  return 0.0;\n}\n"
		);

		Highlighter* highlighter = create(tmem, &table, "shader.wgsl");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 5, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 9, SyntaxRole.NUMBER));
		assert(runs_have_role(highlighter, &table, 10, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 11, SyntaxRole.KEYWORD));

		destroy(highlighter, tmem);
	};
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "fn broken( {\n");

		Highlighter* highlighter = create(tmem, &table, "shader.wgsl");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.ERROR));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_slang()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nlet x = 1;\nfloat4 main() : SV_Target { return 0.0; }\n");

		Highlighter* highlighter = create(tmem, &table, "shader.slang");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_metal()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nkernel float4 add(\n  device float* a\n) {\n  return float4(1.0);\n}\n");

		Highlighter* highlighter = create(tmem, &table, "shader.metal");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 2, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 4, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}