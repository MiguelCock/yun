module yun::highlight @test;

import std::collections::list;
import yun::language;
import yun::text;

macro bool runs_have_role(highlighter, table, line, want)
{
	usz l = (usz)line;
	List{Span} runs;
	runs.init(tmem);
	usz start = (table).line_start(l);
	usz end   = l + 1 < (table).line_count() ? (table).line_start(l + 1) : (table).length();
	(highlighter).runs_for_line(start, end, &runs);
	bool found = false;
	foreach (Span run : runs)
	{
		if (run.role == want) found = true;
	}
	runs.free();
	return found;
}

fn void test_language_for_path()
{
	assert(language::language_for_path("src/main.c3") == language::Language.C3);
	assert(language::language_for_path("lib/foo.c3i") == language::Language.C3);
	assert(language::language_for_path("src/main.c") == language::Language.C);
	assert(language::language_for_path("include/foo.h") == language::Language.C);
	assert(language::language_for_path("script.py") == language::Language.PYTHON);
	assert(language::language_for_path("app.js") == language::Language.JAVASCRIPT);
	assert(language::language_for_path("app.mjs") == language::Language.JAVASCRIPT);
	assert(language::language_for_path("main.go") == language::Language.GO);
	assert(language::language_for_path("lib.rs") == language::Language.RUST);
	assert(language::language_for_path("build.zig") == language::Language.ZIG);
	assert(language::language_for_path("build.zon") == language::Language.ZIG);
	assert(language::language_for_path("main.odin") == language::Language.ODIN);
	assert(language::language_for_path("main.v") == language::Language.V);
	assert(language::language_for_path("main.nim") == language::Language.NIM);
	assert(language::language_for_path("main.nims") == language::Language.NIM);
	assert(language::language_for_path("main.cpp") == language::Language.CPP);
	assert(language::language_for_path("main.cc") == language::Language.CPP);
	assert(language::language_for_path("main.cxx") == language::Language.CPP);
	assert(language::language_for_path("main.hpp") == language::Language.CPP);
	assert(language::language_for_path("main.hxx") == language::Language.CPP);
	assert(language::language_for_path("Main.java") == language::Language.JAVA);
	assert(language::language_for_path("Main.kt") == language::Language.KOTLIN);
	assert(language::language_for_path("build.gradle.kts") == language::Language.KOTLIN);
	assert(language::language_for_path("Main.scala") == language::Language.SCALA);
	assert(language::language_for_path("build.sc") == language::Language.SCALA);
	assert(language::language_for_path("build.sbt") == language::Language.SCALA);
	assert(language::language_for_path("Program.cs") == language::Language.C_SHARP);
	assert(language::language_for_path("app.ts") == language::Language.TYPESCRIPT);
	assert(language::language_for_path("app.mts") == language::Language.TYPESCRIPT);
	assert(language::language_for_path("app.cts") == language::Language.TYPESCRIPT);
	assert(language::language_for_path("app.tsx") == language::Language.TSX);
	assert(language::language_for_path("app.jsx") == language::Language.JAVASCRIPT);
	assert(language::language_for_path("style.css") == language::Language.CSS);
	assert(language::language_for_path("index.html") == language::Language.HTML);
	assert(language::language_for_path("index.htm") == language::Language.HTML);
	assert(language::language_for_path("init.lua") == language::Language.LUA);
	assert(language::language_for_path("index.php") == language::Language.PHP);
	assert(language::language_for_path("app.rb") == language::Language.RUBY);
	assert(language::language_for_path("analysis.r") == language::Language.R);
	assert(language::language_for_path("analysis.R") == language::Language.R);
	assert(language::language_for_path("main.jl") == language::Language.JULIA);
	assert(language::language_for_path("Main.hs") == language::Language.HASKELL);
	assert(language::language_for_path("app.gleam") == language::Language.GLEAM);
	assert(language::language_for_path("server.erl") == language::Language.ERLANG);
	assert(language::language_for_path("server.hrl") == language::Language.ERLANG);
	assert(language::language_for_path("lib.ex") == language::Language.ELIXIR);
	assert(language::language_for_path("test.exs") == language::Language.ELIXIR);
	assert(language::language_for_path("main.dart") == language::Language.DART);
	assert(language::language_for_path("README.md") == language::Language.MARKDOWN);
	assert(language::language_for_path("doc.markdown") == language::Language.MARKDOWN);
	assert(language::language_for_path("config.json") == language::Language.JSON);
	assert(language::language_for_path("config.jsonc") == language::Language.JSON);
	assert(language::language_for_path("config.yaml") == language::Language.YAML);
	assert(language::language_for_path("config.yml") == language::Language.YAML);
	assert(language::language_for_path("Cargo.toml") == language::Language.TOML);
	assert(language::language_for_path("schema.sql") == language::Language.SQL);
	assert(language::language_for_path("script.sh") == language::Language.BASH);
	assert(language::language_for_path("script.bash") == language::Language.BASH);
	assert(language::language_for_path("doc.xml") == language::Language.XML);
	assert(language::language_for_path("icon.svg") == language::Language.XML);
	assert(language::language_for_path("change.diff") == language::Language.DIFF);
	assert(language::language_for_path("change.patch") == language::Language.DIFF);
	assert(language::language_for_path("build.dockerfile") == language::Language.DOCKERFILE);
	assert(language::language_for_path("app.ini") == language::Language.INI);
	assert(language::language_for_path("data.csv") == language::Language.CSV);
	assert(language::language_for_path("main.tf") == language::Language.HCL);
	assert(language::language_for_path("flake.nix") == language::Language.NIX);
	assert(language::language_for_path("schema.graphql") == language::Language.GRAPHQL);
	assert(language::language_for_path("style.scss") == language::Language.SCSS);
	assert(language::language_for_path("style.sass") == language::Language.SASS);
	assert(language::language_for_path("style.less") == language::Language.LESS);
	assert(language::language_for_path("page.heex") == language::Language.HEEX);
	assert(language::language_for_path("App.vue") == language::Language.VUE);
	assert(language::language_for_path("paper.tex") == language::Language.LATEX);
	assert(language::language_for_path("shader.glsl") == language::Language.GLSL);
	assert(language::language_for_path("vertex.vert") == language::Language.GLSL);
	assert(language::language_for_path("fragment.frag") == language::Language.GLSL);
	assert(language::language_for_path("geometry.geom") == language::Language.GLSL);
	assert(language::language_for_path("control.tesc") == language::Language.GLSL);
	assert(language::language_for_path("evaluation.tese") == language::Language.GLSL);
	assert(language::language_for_path("compute.comp") == language::Language.GLSL);
	assert(language::language_for_path("shader.hlsl") == language::Language.HLSL);
	assert(language::language_for_path("header.hlsli") == language::Language.HLSL);
	assert(language::language_for_path("effect.fx") == language::Language.HLSL);
	assert(language::language_for_path("effect.fxh") == language::Language.HLSL);
	assert(language::language_for_path("shader.wgsl") == language::Language.WGSL);
	assert(language::language_for_path("shader.slang") == language::Language.SLANG);
	assert(language::language_for_path("shader.metal") == language::Language.METAL);
	assert(language::language_for_path("notes.txt") == language::Language.NONE);
	assert(language::language_for_path("Makefile") == language::Language.NONE);
	assert(language::language_for_path("dir.with.dots/file") == language::Language.NONE);
}

fn void test_role_for_name()
{
	assert(role_for_name("keyword") == SyntaxRole.KEYWORD);
	assert(role_for_name("keyword.function") == SyntaxRole.KEYWORD);
	assert(role_for_name("string") == SyntaxRole.STRING);
	assert(role_for_name("string.escape") == SyntaxRole.ESCAPE);
	assert(role_for_name("comment") == SyntaxRole.COMMENT);
	assert(role_for_name("comment.documentation") == SyntaxRole.DOC_COMMENT);
	assert(role_for_name("number") == SyntaxRole.NUMBER);
	assert(role_for_name("float") == SyntaxRole.NUMBER);
	assert(role_for_name("type.builtin") == SyntaxRole.BUILTIN);
	assert(role_for_name("keyword.import") == SyntaxRole.IMPORT);
	assert(role_for_name("keyword.type") == SyntaxRole.TYPE_KEYWORD);
	assert(role_for_name("keyword.operator") == SyntaxRole.OPERATOR);
	assert(role_for_name("conditional") == SyntaxRole.KEYWORD);
	assert(role_for_name("repeat") == SyntaxRole.KEYWORD);
	assert(role_for_name("storageclass") == SyntaxRole.KEYWORD);
	assert(role_for_name("function.macro") == SyntaxRole.MACRO);
	assert(role_for_name("type") == SyntaxRole.TYPE);
	assert(role_for_name("structure") == SyntaxRole.TYPE);
	assert(role_for_name("function.call") == SyntaxRole.FUNCTION);
	assert(role_for_name("variable.parameter") == SyntaxRole.PARAMETER);
	assert(role_for_name("variable.member") == SyntaxRole.PROPERTY);
	assert(role_for_name("variable") == SyntaxRole.VARIABLE);
	assert(role_for_name("property") == SyntaxRole.PROPERTY);
	assert(role_for_name("operator") == SyntaxRole.OPERATOR);
	assert(role_for_name("punctuation.bracket") == SyntaxRole.PUNCTUATION);
	assert(role_for_name("error") == SyntaxRole.ERROR);
	assert(role_for_name("tag.error") == SyntaxRole.TYPE);
	assert(role_for_name("spell") == SyntaxRole.NONE);
	assert(role_for_name("local.definition") == SyntaxRole.NONE);
}

fn void test_semantic_tokens_are_augmenting()
{
	assert(role_for_semantic_token("keyword") == SyntaxRole.NONE);
	assert(role_for_semantic_token("operator") == SyntaxRole.NONE);
	assert(role_for_semantic_token("string") == SyntaxRole.NONE);
	assert(role_for_semantic_token("number") == SyntaxRole.NONE);
	assert(role_for_semantic_token("comment") == SyntaxRole.NONE);
	assert(role_for_semantic_token("variable") == SyntaxRole.NONE);
	assert(role_for_semantic_token("parameter") == SyntaxRole.PARAMETER);
	assert(role_for_semantic_token("property") == SyntaxRole.PROPERTY);
	assert(role_for_semantic_token("function") == SyntaxRole.FUNCTION);
	assert(role_for_semantic_token("type") == SyntaxRole.TYPE);
	assert(role_for_semantic_token("macro") == SyntaxRole.MACRO);
}

fn void test_runs_cover_line_and_inner_wins()
{
	Highlighter highlighter;
	highlighter.spans.init(tmem);
	highlighter.run_cursor = 0;
	highlighter.last_line_start = 0;
	highlighter.spans.push({ .start = 0, .end = 5, .role = SyntaxRole.KEYWORD });
	highlighter.spans.push({ .start = 2, .end = 3, .role = SyntaxRole.NUMBER });

	List{Span} runs;
	runs.init(tmem);
	highlighter.runs_for_line(0, 5, &runs);

	assert(runs.len() == 3);
	assert(runs[0].start == 0 && runs[0].end == 2 && runs[0].role == SyntaxRole.KEYWORD);
	assert(runs[1].start == 2 && runs[1].end == 3 && runs[1].role == SyntaxRole.NUMBER);
	assert(runs[2].start == 3 && runs[2].end == 5 && runs[2].role == SyntaxRole.KEYWORD);

	usz covered = 0;
	foreach (Span run : runs)
	{
		covered += (usz)(run.end - run.start);
	}
	assert(covered == 5);

	runs.free();
	highlighter.spans.free();
}

fn void test_runs_clip_to_line()
{
	Highlighter highlighter;
	highlighter.spans.init(tmem);
	highlighter.run_cursor = 0;
	highlighter.last_line_start = 0;
	highlighter.spans.push({ .start = 3, .end = 20, .role = SyntaxRole.STRING });

	List{Span} runs;
	runs.init(tmem);
	highlighter.runs_for_line(5, 10, &runs);

	assert(runs.len() == 1);
	assert(runs[0].start == 5 && runs[0].end == 10 && runs[0].role == SyntaxRole.STRING);

	runs.free();
	highlighter.spans.free();
}

fn void test_parse_highlights_c3()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nfn int main() { return 0; }\n");

		Highlighter* highlighter = create(tmem, &table, "sample.c3");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.BUILTIN));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_c()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "int main(void) { return 1; } // done\n");

		Highlighter* highlighter = create(tmem, &table, "sample.c");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.TYPE));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.NUMBER));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_python()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "def main():\n    return \"hi\"\n");

		Highlighter* highlighter = create(tmem, &table, "sample.py");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.STRING));

		destroy(highlighter, tmem);
	};
}

fn void test_parse_highlights_javascript()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "function main() { return 42; }\n");

		Highlighter* highlighter = create(tmem, &table, "sample.js");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.KEYWORD));
		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.NUMBER));

		destroy(highlighter, tmem);
	};
}

fn void test_unknown_extension_is_plain()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "plain text\n");
		assert(create(tmem, &table, "notes.txt") == null);
	};
}

fn void test_mark_dirty_reparses()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "int x = 1;\n");

		Highlighter* highlighter = create(tmem, &table, "sample.c");
		assert(highlighter != null);
		highlighter.ensure_parsed();
		assert(!runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));

		(void)table.insert(0, "// added\n");
		highlighter.mark_dirty();
		highlighter.ensure_parsed();

		assert(runs_have_role(highlighter, &table, 0, SyntaxRole.COMMENT));
		assert(runs_have_role(highlighter, &table, 1, SyntaxRole.TYPE));

		destroy(highlighter, tmem);
	};
}

fn void test_registry_is_well_formed()
{
	assert(language::LANGUAGES.len == (usz)language::LANGUAGE_COUNT);
	assert(language::LANGUAGES[0].lib.len == 0);
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		language::LanguageSpec spec = language::LANGUAGES[i];
		assert(spec.name.len > 0);
		assert(spec.lib.len > 0);
		assert(spec.symbol.len > 0);
		assert(spec.highlights_path.len > 0);
		if (spec.extensions.len > 0)
		{
			assert(language::language_for_path(spec.extensions[0]) == (language::Language)i);
		}
		assert(language::grammar_language((language::Language)i) != null);
	}
}

fn void test_highlights_path_for_name()
{
	assert(language::highlights_path_for_name("c").compare_to("lib/tree_sitter_c.c3l/queries/highlights.scm") == 0);
	assert(language::highlights_path_for_name("nope").len == 0);
}

fn void test_all_highlight_queries_compile()
{
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		assert(query_for((language::Language)i) != null);
	}
}

fn void test_language_for_name()
{
	assert(language::language_for_name("javascript") == language::Language.JAVASCRIPT);
	assert(language::language_for_name("JS") == language::Language.JAVASCRIPT);
	assert(language::language_for_name("  HTML \n") == language::Language.HTML);
	assert(language::language_for_name("ts") == language::Language.TYPESCRIPT);
	assert(language::language_for_name("c++") == language::Language.CPP);
	assert(language::language_for_name("csharp") == language::Language.C_SHARP);
	assert(language::language_for_name("c-sharp") == language::Language.C_SHARP);
	assert(language::language_for_name("rs") == language::Language.RUST);
	assert(language::language_for_name("hs") == language::Language.HASKELL);
	assert(language::language_for_name("erl") == language::Language.ERLANG);
	assert(language::language_for_name("ex") == language::Language.ELIXIR);
	assert(language::language_for_name("exs") == language::Language.ELIXIR);
	assert(language::language_for_name("md") == language::Language.MARKDOWN);
	assert(language::language_for_name("markdown") == language::Language.MARKDOWN);
	assert(language::language_for_name("markdown_inline") == language::Language.MARKDOWN_INLINE);
	assert(language::language_for_name("json") == language::Language.JSON);
	assert(language::language_for_name("jsonc") == language::Language.JSON);
	assert(language::language_for_name("yaml") == language::Language.YAML);
	assert(language::language_for_name("yml") == language::Language.YAML);
	assert(language::language_for_name("toml") == language::Language.TOML);
	assert(language::language_for_name("sql") == language::Language.SQL);
	assert(language::language_for_name("psql") == language::Language.SQL);
	assert(language::language_for_name("regex") == language::Language.REGEX);
	assert(language::language_for_name("regexp") == language::Language.REGEX);
	assert(language::language_for_name("comment") == language::Language.COMMENT);
	assert(language::language_for_name("bash") == language::Language.BASH);
	assert(language::language_for_name("sh") == language::Language.BASH);
	assert(language::language_for_name("shell") == language::Language.BASH);
	assert(language::language_for_name("xml") == language::Language.XML);
	assert(language::language_for_name("svg") == language::Language.XML);
	assert(language::language_for_name("diff") == language::Language.DIFF);
	assert(language::language_for_name("patch") == language::Language.DIFF);
	assert(language::language_for_name("dockerfile") == language::Language.DOCKERFILE);
	assert(language::language_for_name("docker") == language::Language.DOCKERFILE);
	assert(language::language_for_name("ini") == language::Language.INI);
	assert(language::language_for_name("csv") == language::Language.CSV);
	assert(language::language_for_name("hcl") == language::Language.HCL);
	assert(language::language_for_name("terraform") == language::Language.HCL);
	assert(language::language_for_name("nix") == language::Language.NIX);
	assert(language::language_for_name("graphql") == language::Language.GRAPHQL);
	assert(language::language_for_name("gql") == language::Language.GRAPHQL);
	assert(language::language_for_name("scss") == language::Language.SCSS);
	assert(language::language_for_name("sass") == language::Language.SASS);
	assert(language::language_for_name("less") == language::Language.LESS);
	assert(language::language_for_name("phpdoc") == language::Language.PHPDOC);
	assert(language::language_for_name("jsdoc") == language::Language.JSDOC);
	assert(language::language_for_name("heex") == language::Language.HEEX);
	assert(language::language_for_name("vue") == language::Language.VUE);
	assert(language::language_for_name("latex") == language::Language.LATEX);
	assert(language::language_for_name("tex") == language::Language.LATEX);
	assert(language::language_for_name("glsl") == language::Language.GLSL);
	assert(language::language_for_name("GLSL") == language::Language.GLSL);
	assert(language::language_for_name("hlsl") == language::Language.HLSL);
	assert(language::language_for_name("wgsl") == language::Language.WGSL);
	assert(language::language_for_name("slang") == language::Language.SLANG);
	assert(language::language_for_name("metal") == language::Language.METAL);
	assert(language::language_for_name("msl") == language::Language.METAL);
	assert(language::language_for_name("haskell_persistent") == language::Language.NONE);
	assert(language::language_for_name("glimmer") == language::Language.NONE);
	assert(language::language_for_name("asm") == language::Language.NONE);
	assert(language::language_for_name("coffeescript") == language::Language.NONE);
	assert(language::language_for_name("nope") == language::Language.NONE);
	assert(language::language_for_name("") == language::Language.NONE);
}

fn void test_all_injection_queries_compile()
{
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		String path = language::injections_query_path((language::Language)i);
		if (path.len == 0) continue;
		assert(injection_query_for((language::Language)i) != null);
	}
}