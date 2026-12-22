module yun::imports @test;

import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::io::path;
import std::math;
import raylib6::rl;
import tree_sitter;
import yun::card;
import yun::index_cache;
import yun::language;
import yun::project;
import yun::skin;
import yun::theme;
import yun::test_support;

fn void test_extract_c3_module_and_imports()
{
	TSParser* parser = tree_sitter::ts_parser_new();
	defer tree_sitter::ts_parser_delete(parser);
	assert(tree_sitter::ts_parser_set_language(parser, language::grammar_language(language::Language.C3)));

	TSQuery* import_query = make_query(language::Language.C3, language::import_query_text(language::Language.C3));
	TSQuery* module_query = make_query(language::Language.C3, language::module_query_text(language::Language.C3));
	assert(import_query != null);
	assert(module_query != null);
	defer tree_sitter::ts_query_delete(import_query);
	defer tree_sitter::ts_query_delete(module_query);

	String source = "module yun::demo;\nimport yun::highlight;\nimport std::io::file;\n";
	List{ImportRef} refs;
	refs.init(mem);
	String module_name = "";
	bool is_test       = false;
	extract_imports(mem, parser, import_query, module_query, source, &refs, &module_name, &is_test);

	assert(module_name.compare_to("yun::demo") == 0);
	assert(!is_test);
	assert(refs.len() == 2);
	assert(refs[0].specifier.compare_to("yun::highlight") == 0);
	assert(refs[1].specifier.compare_to("std::io::file") == 0);

	for (sz i = 0; i < refs.len(); i++)
	{
		refs.get_ref(i).specifier.free(mem);
	}
	refs.free();
	module_name.free(mem);
}

fn void test_import_cache_roundtrip()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "module a;\nimport b;\n");
		Path b = tmp.write_text(tmem, "b.c3", "module b;\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)a, { 0.0f, 0.0f });
		(void)p.append_card((String)b, { 0.0f, 0.0f });

		ImportIndex first;
		first.init(mem);
		first.refresh_card_paths(&p);
		List{ImportRef} refs;
		refs.init(mem);
		refs.push(
			{
				.specifier = "b".copy(mem),
				.target_path = ((String)b).copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.angled = false,
				.line = 1,
				.column = 0,
			}
		);
		first.store((String)a, &refs, "a".copy(mem), false);
		first.save_cache(&p);
		first.destroy();

		ImportIndex second;
		second.init(mem);
		second.refresh_card_paths(&p);
		assert(second.load_cache(&p));
		assert(second.files.len() == 1);
		assert(second.files[0].module_name.compare_to("a") == 0);
		assert(second.files[0].imports.len() == 1);
		assert(second.files[0].imports[0].specifier.compare_to("b") == 0);
		second.destroy();
	};
}

fn void test_extract_c3_test_module()
{
	TSParser* parser = tree_sitter::ts_parser_new();
	defer tree_sitter::ts_parser_delete(parser);
	assert(tree_sitter::ts_parser_set_language(parser, language::grammar_language(language::Language.C3)));

	TSQuery* import_query = make_query(language::Language.C3, language::import_query_text(language::Language.C3));
	TSQuery* module_query = make_query(language::Language.C3, language::module_query_text(language::Language.C3));
	defer tree_sitter::ts_query_delete(import_query);
	defer tree_sitter::ts_query_delete(module_query);

	String source = "module yun::canvas @test;\nimport yun::text;\n";
	List{ImportRef} refs;
	refs.init(mem);
	String module_name = "";
	bool is_test       = false;
	extract_imports(mem, parser, import_query, module_query, source, &refs, &module_name, &is_test);

	assert(module_name.compare_to("yun::canvas") == 0);
	assert(is_test);

	for (sz i = 0; i < refs.len(); i++)
	{
		refs.get_ref(i).specifier.free(mem);
	}
	refs.free();
	module_name.free(mem);
}

fn void test_extract_sol_module_and_imports()
{
	TSParser* parser = tree_sitter::ts_parser_new();
	defer tree_sitter::ts_parser_delete(parser);
	assert(tree_sitter::ts_parser_set_language(parser, language::grammar_language(language::Language.SOL)));

	TSQuery* import_query = make_query(language::Language.SOL, language::import_query_text(language::Language.SOL));
	TSQuery* module_query = make_query(language::Language.SOL, language::module_query_text(language::Language.SOL));
	assert(import_query != null);
	assert(module_query != null);
	defer tree_sitter::ts_query_delete(import_query);
	defer tree_sitter::ts_query_delete(module_query);

	String source = "module app\n\nimport std::io\nimport geo::shape\n";
	List{ImportRef} refs;
	refs.init(mem);
	String module_name = "";
	bool is_test       = false;
	extract_imports(mem, parser, import_query, module_query, source, &refs, &module_name, &is_test);

	assert(module_name.compare_to("app") == 0);
	assert(!is_test);
	assert(refs.len() == 2);
	assert(refs[0].specifier.compare_to("std::io") == 0);
	assert(refs[1].specifier.compare_to("geo::shape") == 0);

	for (sz i = 0; i < refs.len(); i++)
	{
		refs.get_ref(i).specifier.free(mem);
	}
	refs.free();
	module_name.free(mem);
}

fn void test_extract_shader_imports()
{
	language::Language[] langs = {
		language::Language.GLSL,
		language::Language.HLSL,
		language::Language.SLANG,
		language::Language.METAL,
	};
	foreach (lang : langs)
	{
		TSParser* parser = tree_sitter::ts_parser_new();
		defer tree_sitter::ts_parser_delete(parser);
		assert(tree_sitter::ts_parser_set_language(parser, language::grammar_language(lang)));

		TSQuery* import_query = make_query(lang, language::import_query_text(lang));
		assert(import_query != null);
		defer tree_sitter::ts_query_delete(import_query);

		String source = "#include \"common.h\"\n";
		List{ImportRef} refs;
		refs.init(mem);
		String module_name = "";
		bool is_test       = false;
		extract_imports(mem, parser, import_query, null, source, &refs, &module_name, &is_test);
		assert(refs.len() == 1);
		assert(refs[0].specifier.compare_to("common.h") == 0);
		for (sz r = 0; r < refs.len(); r++) refs.get_ref(r).specifier.free(mem);
		refs.free();
	}

	{
		language::Language lang = language::Language.SLANG;
		TSParser* parser        = tree_sitter::ts_parser_new();
		defer tree_sitter::ts_parser_delete(parser);
		assert(tree_sitter::ts_parser_set_language(parser, language::grammar_language(lang)));
		TSQuery* import_query = make_query(lang, language::import_query_text(lang));
		assert(import_query != null);
		defer tree_sitter::ts_query_delete(import_query);

		String source = "#include \"common.h\"\n"
			"import util.math;\n"
			"import \"foo/bar.slang\";\n"
			"__exported import a.b.c;\n";
		List{ImportRef} refs;
		refs.init(mem);
		String module_name = "";
		bool is_test       = false;
		extract_imports(mem, parser, import_query, null, source, &refs, &module_name, &is_test);
		assert(refs.len() == 4);
		assert(refs[0].specifier.compare_to("common.h") == 0);
		assert(refs[0].kind.len == 0);
		assert(refs[1].specifier.compare_to("util.math") == 0);
		assert(refs[1].kind.compare_to("import") == 0);
		assert(refs[2].specifier.compare_to("foo/bar.slang") == 0);
		assert(refs[2].kind.compare_to("import") == 0);
		assert(refs[3].specifier.compare_to("a.b.c") == 0);
		assert(refs[3].kind.compare_to("import") == 0);
		for (sz r = 0; r < refs.len(); r++)
		{
			refs.get_ref(r).specifier.free(mem);
			if (refs.get_ref(r).kind.len > 0) refs.get_ref(r).kind.free(mem);
		}
		refs.free();
	}
}

fn void test_import_tooltip_keyword()
{
	assert(import_tooltip_keyword(language::Language.C, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.CPP, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.GLSL, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.HLSL, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.METAL, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.SLANG, "").compare_to("#include") == 0);
	assert(import_tooltip_keyword(language::Language.SLANG, "import").compare_to("import") == 0);
	assert(import_tooltip_keyword(language::Language.PYTHON, "").compare_to("import") == 0);
}

fn void test_module_rel_converts_separators()
{
	@pool()
	{
		assert(module_rel(tmem, "yun::text").compare_to("yun/text") == 0);
		assert(module_rel(tmem, "a::b::c").compare_to("a/b/c") == 0);
		assert(module_rel(tmem, "plain").compare_to("plain") == 0);
	};
}

fn void test_strip_quotes_variants()
{
	assert(strip_quotes("\"x\"").compare_to("x") == 0);
	assert(strip_quotes("'y'").compare_to("y") == 0);
	assert(strip_quotes("`z`").compare_to("z") == 0);
	assert(strip_quotes("bare").compare_to("bare") == 0);
}

fn void test_is_angled()
{
	assert(is_angled("<stdio.h>"));
	assert(!is_angled("\"stdio.h\""));
}

fn void test_resolve_c3_by_module_name()
{
	@pool()
	{
		ImportContext ctx;
		context_build(&ctx, tmem, "/proj");
		HashMap{String, int} paths;
		paths.init(tmem);
		CardImports[1] files;
		files[0] = {
			.path = (Path)"/proj/src/highlight.c3",
			.module_name = "yun::highlight",
			.is_test = false,
		};

		List{String} roots;
		roots.init(tmem);
		roots_for(tmem, ctx.root, "/proj/src/card.c3", &roots);

		List{String} targets;
		targets.init(tmem);
		bool ok = resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:1],
			tmem,
			"/proj/src/card.c3",
			"yun::highlight",
			"",
			false,
			&targets
		);
		assert(ok);
		assert(targets.len() == 1);
		assert(targets[0].compare_to("/proj/src/highlight.c3") == 0);

		List{String} miss;
		miss.init(tmem);
		assert(!resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:1],
			tmem,
			"/proj/src/card.c3",
			"std::io::file",
			"",
			false,
			&miss
		));
		assert(miss.len() == 0);
		paths.free();
	};
}

fn void test_resolve_c3_multiple_files_skips_tests()
{
	@pool()
	{
		ImportContext ctx;
		context_build(&ctx, tmem, "/proj");
		HashMap{String, int} paths;
		paths.init(tmem);
		CardImports[3] files;
		files[0] = { .path = (Path)"/proj/src/text/history.c3", .module_name = "yun::text" };
		files[1] = { .path = (Path)"/proj/test/text_test.c3", .module_name = "yun::text", .is_test = true };
		files[2] = { .path = (Path)"/proj/src/text/piece_table.c3", .module_name = "yun::text" };

		List{String} roots;
		roots.init(tmem);
		roots_for(tmem, ctx.root, "/proj/src/main.c3", &roots);

		List{String} targets;
		targets.init(tmem);
		bool ok = resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:3],
			tmem,
			"/proj/src/main.c3",
			"yun::text",
			"",
			false,
			&targets
		);
		assert(ok);
		assert(targets.len() == 2);
		assert(targets[0].compare_to("/proj/src/text/history.c3") == 0);
		assert(targets[1].compare_to("/proj/src/text/piece_table.c3") == 0);
		paths.free();
	};
}

fn void test_resolve_c3_path_fallback()
{
	@pool()
	{
		ImportContext ctx;
		context_build(&ctx, tmem, "/proj");
		HashMap{String, int} paths;
		paths.init(tmem);
		paths.set("/proj/src/util.c3", 0);
		CardImports[1] files;

		List{String} roots;
		roots.init(tmem);
		roots_for(tmem, ctx.root, "/proj/src/main.c3", &roots);

		List{String} targets;
		targets.init(tmem);
		bool ok = resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:1],
			tmem,
			"/proj/src/main.c3",
			"util",
			"",
			false,
			&targets
		);
		assert(ok);
		assert(targets.len() == 1);
		assert(targets[0].compare_to("/proj/src/util.c3") == 0);
		paths.free();
	};
}

fn void test_resolve_c_include_external_is_angled()
{
	@pool()
	{
		ImportContext ctx;
		context_build(&ctx, tmem, "/proj");
		HashMap{String, int} paths;
		paths.init(tmem);
		CardImports[1] files;

		List{String} roots;
		roots.init(tmem);
		roots_for(tmem, ctx.root, "/proj/a.c", &roots);

		List{String} targets;
		targets.init(tmem);
		assert(!resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:1],
			tmem,
			"/proj/a.c",
			"stdio.h",
			"include",
			true,
			&targets
		));
		assert(targets.len() == 0);
		paths.free();
	};
}

fn void test_resolve_shader_include()
{
	@pool()
	{
		ImportContext ctx;
		context_build(&ctx, tmem, "/proj");
		HashMap{String, int} paths;
		paths.init(tmem);
		paths.set("/proj/shaders/common.glsl", 0);
		CardImports[1] files;

		String[] sources = {
			"/proj/shaders/a.glsl",
			"/proj/shaders/a.hlsl",
			"/proj/shaders/a.slang",
			"/proj/shaders/a.metal"
		};
		foreach (source : sources)
		{
			List{String} roots;
			roots.init(tmem);
			roots_for(tmem, ctx.root, source, &roots);

			List{String} targets;
			targets.init(tmem);
			bool ok = resolve_import(
				&ctx,
				roots.entries[0:roots.len()],
				&paths,
				files[0:1],
				tmem,
				source,
				"common.glsl",
				"include",
				false,
				&targets
			);
			assert(ok);
			assert(targets.len() == 1);
			assert(targets[0].compare_to("/proj/shaders/common.glsl") == 0);

			List{String} angled;
			angled.init(tmem);
			assert(!resolve_import(
				&ctx,
				roots.entries[0:roots.len()],
				&paths,
				files[0:1],
				tmem,
				source,
				"common.glsl",
				"include",
				true,
				&angled
			));
			assert(angled.len() == 0);
		}
		paths.free();
	};
}

fn void test_point_segment_distance()
{
	RLVector2 a = { 0.0f, 0.0f };
	RLVector2 b = { 10.0f, 0.0f };
	assert(math::is_approx(point_segment_distance({ 5.0f, 3.0f }, a, b), 3.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ -4.0f, 0.0f }, a, b), 4.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ 14.0f, 0.0f }, a, b), 4.0f, 0.001f));
	assert(math::is_approx(point_segment_distance({ 3.0f, 4.0f }, a, a), 5.0f, 0.001f));
}


fn void test_edit_debounce_elapsed()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.rescan_debounce = 0.25f;
	set_settings(s);
	assert(!edit_debounce_elapsed(10.0, 10.0));
	assert(!edit_debounce_elapsed(10.0, 10.2));
	assert(edit_debounce_elapsed(10.0, 10.25));
	assert(edit_debounce_elapsed(10.0, 11.0));

	s.rescan_debounce = 0.0f;
	set_settings(s);
	assert(edit_debounce_elapsed(10.0, 10.0));
}

fn void test_settings_clamps()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.line_thickness = -1.0f;
	s.hover_thickness = -2.0f;
	s.arrowhead_size = -3.0f;
	s.hit_tolerance = -4.0f;
	s.rescan_debounce = -1.0f;
	s.min_zoom = -1.0f;
	s.scan_workers = 99;
	set_settings(s);
	ImportSettings got = settings();
	assert(got.line_thickness >= 0.0f);
	assert(got.hover_thickness >= 0.0f);
	assert(got.arrowhead_size >= 0.0f);
	assert(got.hit_tolerance >= 0.0f);
	assert(got.rescan_debounce >= 0.0f);
	assert(got.min_zoom >= 0.001f);
	assert(got.scan_workers <= MAX_SCAN_WORKERS);
}

fn void test_resolve_scan_workers()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.scan_workers = 0;
	set_settings(s);
	assert(resolve_scan_workers() >= 1);
	assert(resolve_scan_workers() <= MAX_SCAN_WORKERS);

	s.scan_workers = 3;
	set_settings(s);
	assert(resolve_scan_workers() == 3);
}

fn void test_hit_test_disabled_gate()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = false;
	set_settings(s);
	ImportIndex index;
	RLCamera2D camera = { };
	assert(!index.hit_test(null, camera, { 0.0f, 0.0f }));
}

fn void test_parse_arrow_style()
{
	assert(parse_arrow_style("solid") == ArrowStyle.SOLID);
	assert(parse_arrow_style("dashed") == ArrowStyle.DASHED);
	assert(parse_arrow_style("dotted") == ArrowStyle.DOTTED);
	assert(parse_arrow_style("long-dash") == ArrowStyle.LONG_DASH);
	assert(parse_arrow_style("dash-dot") == ArrowStyle.DASH_DOT);
	assert(parse_arrow_style("nope") == ArrowStyle.SOLID);
	assert(parse_arrow_style("") == ArrowStyle.SOLID);
}

struct ImportFixtureFile
{
	String relative;
	String content;
}

// Embedded import fixtures are materialized under a unique TempDir so tests never
// depend on cwd-relative fixtures/ (ignored in .gitignore despite being tracked).
const ImportFixtureFile[] IMPORT_FIXTURE_FILES = {
	{ "c3/app/util.c3", "module app::util;\n\nfn void hi()\n{\n}" },
	{ "c3/main.c3", "module main;\n\nimport app::util;" },
	{ "cpp/include/util.h", "#pragma once\n" },
	{ "cpp/main.cpp", "#include \"util.h\"\n" },
	{ "csharp/App.cs", "using Demo.Util;\n" },
	{ "csharp/Demo/Util.cs", "namespace Demo.Util { }\n" },
	{ "css/base.css", "body {}\n" },
	{ "css/style.css", "@import \"base.css\";\n" },
	{ "dart/lib/main.dart", "import 'src/util.dart';\nimport 'package:demo/src/util.dart';\n" },
	{ "dart/lib/src/util.dart", "int x = 1;\n" },
	{ "dart/pubspec.yaml", "name: demo\n" },
	{ "elixir/lib/app.ex", "defmodule Demo.App do\n  alias Demo.Util\nend\n" },
	{ "elixir/lib/demo/util.ex", "defmodule Demo.Util do\nend\n" },
	{ "elixir/mix.exs", "defmodule Demo.MixProject do\n  def project, do: [app: :demo]\nend\n" },
	{ "erlang/include/app.hrl", "-define(X, 1).\n" },
	{ "erlang/src/app.erl", "-module(app).\n-include(\"app.hrl\").\n" },
	{ "gleam/gleam.toml", "name = \"demo\"\nversion = \"1.0.0\"\n" },
	{ "gleam/src/app.gleam", "import my/mod\n" },
	{ "gleam/src/my/mod.gleam", "pub fn x() { 1 }\n" },
	{ "go/go.mod", "module example.com/demo\n\ngo 1.21\n" },
	{ "go/main.go", "package main\n\nimport \"example.com/demo/pkg/util\"\n\nfunc main() { util.Hi() }\n" },
	{ "go/pkg/util/util.go", "package util\n\nfunc Hi() {}\n" },
	{ "haskell/demo.cabal", "name: demo\nversion: 0.1.0\nlibrary\n  hs-source-dirs: src\n" },
	{ "haskell/src/Foo/Bar.hs", "module Foo.Bar where\n" },
	{ "haskell/src/Main.hs", "module Main where\n\nimport Foo.Bar\n" },
	{ "html/app.js", "let x = 1;\n" },
	{ "html/index.html", "<script src=\"app.js\"></script>\n<link href=\"style.css\">\n" },
	{ "html/style.css", "body {}\n" },
	{
		"java/src/main/java/com/example/App.java",
		"package com.example;\n\nimport com.example.util.Util;\n\nclass App {}\n"
	},
	{ "java/src/main/java/com/example/util/Util.java", "package com.example.util;\n" },
	{ "julia/main.jl", "include(\"util.jl\")\n" },
	{ "julia/util.jl", "foo() = 1\n" },
	{ "kotlin/src/main/kotlin/com/example/App.kt", "package com.example\n\nimport com.example.util.Util\n" },
	{ "kotlin/src/main/kotlin/com/example/util/Util.kt", "package com.example.util\n" },
	{ "lua/main.lua", "local util = require(\"util\")\n" },
	{ "lua/util.lua", "return {}\n" },
	{ "nim/main.nim", "import util\n" },
	{ "nim/util.nim", "proc foo() = discard\n" },
	{ "odin/main.odin", "package main\n\nimport \"util\"\n" },
	{ "odin/util/util.odin", "package util\n" },
	{ "php/composer.json", "{\n  \"autoload\": {\n    \"psr-4\": { \"App\\\\\": \"src/\" }\n  }\n}\n" },
	{ "php/src/App.php", "<?php\nnamespace App;\n\nuse App\\Util\\Helper;\n" },
	{ "php/src/Util/Helper.php", "<?php\nnamespace App\\Util;\nclass Helper {}\n" },
	{ "r/main.R", "source(\"util.R\")\n" },
	{ "r/util.R", "foo <- function() {}\n" },
	{ "ruby/app.rb", "require_relative \"lib/util\"\n" },
	{ "ruby/lib/util.rb", "module Util; end\n" },
	{ "rust/Cargo.toml", "[package]\nname = \"demo\"\nversion = \"0.1.0\"\n" },
	{ "rust/src/bar.rs", "pub struct Baz;\n" },
	{ "rust/src/foo.rs", "pub fn foo() {}\n" },
	{ "rust/src/main.rs", "mod foo;\nuse crate::bar::Baz;\n\nfn main() { let _ = Baz; }\n" },
	{ "scala/src/main/scala/com/example/App.scala", "package com.example\n\nimport com.example.util.Util\n" },
	{ "scala/src/main/scala/com/example/util/Util.scala", "package com.example.util\nobject Util\n" },
	{ "slang/a/b.slang", "module a.b;\n" },
	{
		"slang/shaders/main.slang",
		"#include \"common.slang\"\nimport util.math;\nimport \"quoted/helper.slang\";\n__exported import a.b;\n"
	},
	{ "slang/shaders/common.slang", "// common\n" },
	{ "slang/shaders/quoted/helper.slang", "// quoted\n" },
	{ "slang/util/math.slang", "module util.math;\n" },
	{ "sol/sol.toml", "[package]\nname = \"demo\"\nversion = \"0.1.0\"\nroot = \"src/app.sol\"\n" },
	{
		"sol/src/app.sol",
		"module app\n\nimport std::io\nimport geo::shape\n\nmain :: (init: Init) -> ()! {\n    $io :: init.io\n    $io |> println(\"{}\", Shape::Circle{ center = Point{ x = 0.0, y = 0.0 }, r = 2.0 })!\n    return\n}\n"
	},
	{ "sol/src/geo/point.sol", "module geo::point\n\npub Point :: struct {\n    pub x: f64,\n    pub y: f64,\n}\n" },
	{
		"sol/src/geo/shape.sol",
		"module geo::shape\n\nimport geo::point\n\npub Shape :: enum {\n    Circle { center: Point, r: f64 },\n    Rect { min: Point, max: Point },\n}\n"
	},
	{ "typescript/src/b.ts", "export const b = 2;\n" },
	{ "typescript/src/index.ts", "import { a } from \"@lib/a\";\nimport { b } from \"./b\";\n" },
	{ "typescript/src/lib/a.ts", "export const a = 1;\n" },
	{
		"typescript/tsconfig.json",
		"{\n  \"compilerOptions\": {\n    \"baseUrl\": \".\",\n    \"paths\": { \"@lib/*\": [\"src/lib/*\"] }\n  }\n}\n"
	},
	{ "v/main.v", "module main\n\nimport my.util\n" },
	{ "v/my/util/util.v", "module util\n" },
	{ "zig/foo.zig", "pub const x = 1;\n" },
	{ "zig/main.zig", "const foo = @import(\"foo.zig\");\n" },
};

macro void materialize_import_fixtures(dir)
{
	foreach (ImportFixtureFile file : IMPORT_FIXTURE_FILES)
	{
		(void)(*dir).write_text(tmem, file.relative, file.content);
	}
}

fn void test_find_module_root()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "imports-module-root");
		defer test_support::temp_dir_cleanup(&dir);
		materialize_import_fixtures(&dir);
		String root = (String)dir.path;
		assert(find_module_root(tmem, root, string::format(tmem, "%s/go/main.go", root), language::Language.GO)
			.compare_to(string::format(tmem, "%s/go", root)) == 0);
		assert(find_module_root(tmem, root, string::format(tmem, "%s/rust/src/main.rs", root), language::Language.RUST)
			.compare_to(string::format(tmem, "%s/rust", root)) == 0);
		assert(find_module_root(
			tmem,
			root,
			string::format(tmem, "%s/typescript/src/index.ts", root),
			language::Language.TYPESCRIPT
		)
			.compare_to(string::format(tmem, "%s/typescript", root)) == 0);
		assert(find_module_root(
			tmem,
			root,
			string::format(tmem, "%s/java/src/main/java/com/example/App.java", root),
			language::Language.JAVA
		)
			.compare_to(string::format(tmem, "%s/java", root)) == 0);
		// no manifest for C3 -> project root
		assert(find_module_root(tmem, root, string::format(tmem, "%s/c3/main.c3", root), language::Language.C3)
			.compare_to(root) == 0);
	};
}

fn void test_roots_for_ancestors()
{
	@pool()
	{
		List{String} roots;
		roots.init(tmem);
		String root = "/project";
		roots_for(tmem, root, "/project/java/src/main/java/com/example/App.java", &roots);
		bool has_file_dir = false;
		bool has_root     = false;
		bool has_java     = false;
		for (sz i = 0; i < roots.len(); i++)
		{
			if (roots[i].compare_to("/project/java") == 0) has_file_dir = true;
			if (roots[i].compare_to(root) == 0) has_root = true;
			if (roots[i].compare_to("/project/java/src/main/java") == 0) has_java = true;
		}
		assert(has_file_dir);
		assert(has_root);
		assert(has_java);
	};
}

fn void test_all_import_queries_compile()
{
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		String text = language::import_query_text((language::Language)i);
		if (text.len == 0) continue;
		TSQuery* q = import_query_for((language::Language)i);
		assert(q != null);
	}
}

fn void test_all_module_queries_compile()
{
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		String text = language::module_query_text((language::Language)i);
		if (text.len == 0) continue;
		assert(module_query_for((language::Language)i) != null);
	}
}

struct FixtureCase
{
	language::Language lang;
	String dir;
	String source;
	String specifier;
	String target;
}

fn void test_fixture_resolution()
{
	FixtureCase[] cases = {
		{
			.lang = language::Language.C3,
			.dir = "c3",
			.source = "main.c3",
			.specifier = "app::util",
			.target = "app/util.c3"
		},
		{
			.lang = language::Language.GO,
			.dir = "go",
			.source = "main.go",
			.specifier = "example.com/demo/pkg/util",
			.target = "pkg/util/util.go"
		},
		{
			.lang = language::Language.RUST,
			.dir = "rust",
			.source = "src/main.rs",
			.specifier = "crate::bar::Baz",
			.target = "src/bar.rs"
		},
		{
			.lang = language::Language.RUST,
			.dir = "rust",
			.source = "src/main.rs",
			.specifier = "foo",
			.target = "src/foo.rs"
		},
		{
			.lang = language::Language.ZIG,
			.dir = "zig",
			.source = "main.zig",
			.specifier = "foo.zig",
			.target = "foo.zig"
		},
		{
			.lang = language::Language.ODIN,
			.dir = "odin",
			.source = "main.odin",
			.specifier = "util",
			.target = "util/util.odin"
		},
		{
			.lang = language::Language.V,
			.dir = "v",
			.source = "main.v",
			.specifier = "my.util",
			.target = "my/util/util.v"
		},
		{
			.lang = language::Language.NIM,
			.dir = "nim",
			.source = "main.nim",
			.specifier = "util",
			.target = "util.nim"
		},
		{
			.lang = language::Language.CPP,
			.dir = "cpp",
			.source = "main.cpp",
			.specifier = "util.h",
			.target = "include/util.h"
		},
		{
			.lang = language::Language.JAVA,
			.dir = "java",
			.source = "src/main/java/com/example/App.java",
			.specifier = "com.example.util.Util",
			.target = "src/main/java/com/example/util/Util.java"
		},
		{
			.lang = language::Language.KOTLIN,
			.dir = "kotlin",
			.source = "src/main/kotlin/com/example/App.kt",
			.specifier = "com.example.util.Util",
			.target = "src/main/kotlin/com/example/util/Util.kt"
		},
		{
			.lang = language::Language.SCALA,
			.dir = "scala",
			.source = "src/main/scala/com/example/App.scala",
			.specifier = "com.example.util.Util",
			.target = "src/main/scala/com/example/util/Util.scala"
		},
		{
			.lang = language::Language.C_SHARP,
			.dir = "csharp",
			.source = "App.cs",
			.specifier = "Demo.Util",
			.target = "Demo/Util.cs"
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.dir = "typescript",
			.source = "src/index.ts",
			.specifier = "@lib/a",
			.target = "src/lib/a.ts"
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.dir = "typescript",
			.source = "src/index.ts",
			.specifier = "./b",
			.target = "src/b.ts"
		},
		{
			.lang = language::Language.CSS,
			.dir = "css",
			.source = "style.css",
			.specifier = "base.css",
			.target = "base.css"
		},
		{
			.lang = language::Language.HTML,
			.dir = "html",
			.source = "index.html",
			.specifier = "app.js",
			.target = "app.js"
		},
		{
			.lang = language::Language.LUA,
			.dir = "lua",
			.source = "main.lua",
			.specifier = "util",
			.target = "util.lua"
		},
		{
			.lang = language::Language.PHP,
			.dir = "php",
			.source = "src/App.php",
			.specifier = "App\\Util\\Helper",
			.target = "src/Util/Helper.php"
		},
		{
			.lang = language::Language.RUBY,
			.dir = "ruby",
			.source = "app.rb",
			.specifier = "lib/util",
			.target = "lib/util.rb"
		},
		{ .lang = language::Language.R, .dir = "r", .source = "main.R", .specifier = "util.R", .target = "util.R" },
		{
			.lang = language::Language.JULIA,
			.dir = "julia",
			.source = "main.jl",
			.specifier = "util.jl",
			.target = "util.jl"
		},
		{
			.lang = language::Language.HASKELL,
			.dir = "haskell",
			.source = "src/Main.hs",
			.specifier = "Foo.Bar",
			.target = "src/Foo/Bar.hs"
		},
		{
			.lang = language::Language.GLEAM,
			.dir = "gleam",
			.source = "src/app.gleam",
			.specifier = "my/mod",
			.target = "src/my/mod.gleam"
		},
		{
			.lang = language::Language.SLANG,
			.dir = "slang",
			.source = "shaders/main.slang",
			.specifier = "common.slang",
			.target = "shaders/common.slang"
		},
		{
			.lang = language::Language.SLANG,
			.dir = "slang",
			.source = "shaders/main.slang",
			.specifier = "util.math",
			.target = "util/math.slang"
		},
		{
			.lang = language::Language.SLANG,
			.dir = "slang",
			.source = "shaders/main.slang",
			.specifier = "quoted/helper.slang",
			.target = "shaders/quoted/helper.slang"
		},
		{
			.lang = language::Language.SLANG,
			.dir = "slang",
			.source = "shaders/main.slang",
			.specifier = "a.b",
			.target = "a/b.slang"
		},
		{
			.lang = language::Language.SOL,
			.dir = "sol",
			.source = "src/app.sol",
			.specifier = "geo::shape",
			.target = "src/geo/shape.sol"
		},
		{
			.lang = language::Language.ERLANG,
			.dir = "erlang",
			.source = "src/app.erl",
			.specifier = "app.hrl",
			.target = "include/app.hrl"
		},
		{
			.lang = language::Language.ELIXIR,
			.dir = "elixir",
			.source = "lib/app.ex",
			.specifier = "Demo.Util",
			.target = "lib/demo/util.ex"
		},
		{
			.lang = language::Language.DART,
			.dir = "dart",
			.source = "lib/main.dart",
			.specifier = "src/util.dart",
			.target = "lib/src/util.dart"
		},
		{
			.lang = language::Language.DART,
			.dir = "dart",
			.source = "lib/main.dart",
			.specifier = "package:demo/src/util.dart",
			.target = "lib/src/util.dart"
		},
	};

	for (usz i = 0; i < cases.len; i++)
	{
		FixtureCase c = cases[i];
		@pool()
		{
			test_support::TempDir dir = test_support::temp_dir(tmem, "imports-fixtures");
			defer test_support::temp_dir_cleanup(&dir);
			materialize_import_fixtures(&dir);
			String project_root = (String)dir.path;
			String source       = string::format(tmem, "%s/%s/%s", project_root, c.dir, c.source);
			String module_root  = find_module_root(tmem, project_root, source, c.lang);
			ImportContext ctx;
			context_build(&ctx, tmem, module_root);
			List{String} roots;
			roots.init(tmem);
			roots_for(tmem, ctx.root, source, &roots);

			HashMap{String, int} paths;
			paths.init(tmem);
			RLFilePathList fl = rl::load_directory_files_ex(project_root.zstr_tcopy(), "".zstr_tcopy(), true);
			for (uint f = 0; f < fl.count; f++)
			{
				paths.set(fl.paths[f].str_view().copy(tmem), (int)f);
			}
			rl::unload_directory_files(fl);

			String text           = (String)test_support::read_file(tmem, (Path)source);
			TSParser* parser      = import_parser_for(c.lang);
			TSQuery* import_query = import_query_for(c.lang);
			assert(parser != null, "missing parser for fixture %s", c.dir);
			assert(import_query != null, "missing import query for fixture %s", c.dir);

			List{ImportRef} refs;
			refs.init(tmem);
			String module_name = "";
			bool is_test       = false;
			extract_imports(
				tmem,
				parser,
				import_query,
				module_query_for(c.lang),
				text,
				&refs,
				&module_name,
				&is_test,
				c.lang
			);

			bool matched = false;
			for (sz r = 0; r < refs.len(); r++)
			{
				if (refs[r].specifier.compare_to(c.specifier) != 0) continue;
				CardImports[1] files;
				List{String} targets;
				targets.init(tmem);
				bool ok = resolve_import(
					&ctx,
					roots.entries[0:roots.len()],
					&paths,
					files[0:0],
					tmem,
					source,
					refs[r].specifier,
					refs[r].kind,
					refs[r].angled,
					&targets
				);
				String want = string::format(tmem, "%s/%s/%s", project_root, c.dir, c.target);
				bool found  = false;
				for (sz t = 0; t < targets.len(); t++)
				{
					if (targets[t].compare_to(want) == 0) found = true;
				}
				assert(ok
					&& found, "fixture %s: %s -> %s failed (ok=%b found=%b targets=%d)", c.dir, c.specifier, c.target, ok, found, targets.len());
				matched = true;
				break;
			}
			assert(matched, "fixture %s: specifier not extracted: %s", c.dir, c.specifier);
		};
	}
}
fn void test_importers_of()
{
	@pool()
	{
		ImportIndex index;
		index.files.init(tmem);

		CardImports a;
		a.path = "/a.c3".copy(tmem);
		a.module_name = "a".copy(tmem);
		a.is_test = false;
		a.imports.init(tmem);
		a.imports.push(
			{
				.specifier = "/b.c3".copy(tmem),
				.target_path = "/b.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 3,
				.column = 8,
			}
		);
		index.files.push(a);

		CardImports b;
		b.path = "/b.c3".copy(tmem);
		b.module_name = "b".copy(tmem);
		b.is_test = false;
		b.imports.init(tmem);
		b.imports.push(
			{
				.specifier = "/c.c3".copy(tmem),
				.target_path = "/c.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
				.column = 0,
			}
		);
		b.imports.push(
			{
				.specifier = "missing".copy(tmem),
				.target_path = "/d.c3".copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = false,
				.line = 2,
				.column = 0,
			}
		);
		index.files.push(b);

		List{ImporterRef} out;
		out.init(tmem);

		index.importers_of("/b.c3", &out);
		assert(out.len() == 1);
		assert(out[0].file == 0);
		assert(out[0].ref == 0);

		index.importers_of("/c.c3", &out);
		assert(out.len() == 1);
		assert(out[0].file == 1);
		assert(out[0].ref == 0);

		index.importers_of("/d.c3", &out);
		assert(out.len() == 0);

		out.free();
	};
}
fn void test_internal_edges_are_file_to_file()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int src = p.add_folder("/root/src", project::ROOT_FOLDER);
		(void)p.add_folder("/root/src/deep", src);
		(void)p.add_folder("/root/lib", project::ROOT_FOLDER);

		int a          = p.append_card("/root/src/a.ts", { 0.0f, 0.0f });
		int b          = p.append_card("/root/src/b.ts", { 0.0f, 0.0f });
		int c          = p.append_card("/root/src/deep/c.ts", { 0.0f, 0.0f });
		int x          = p.append_card("/root/lib/x.ts", { 0.0f, 0.0f });
		int y          = p.append_card("/root/lib/y.ts", { 0.0f, 0.0f });
		int index_card = p.append_card("/root/lib/index.ts", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "./x".copy(mem),
				.target_path = "/root/lib/x.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		refs_a.push(
			{
				.specifier = "./x".copy(mem),
				.target_path = "/root/lib/x.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 1,
			}
		);
		refs_a.push(
			{
				.specifier = "./y".copy(mem),
				.target_path = "/root/lib/y.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 2,
			}
		);
		index.store("/root/src/a.ts", &refs_a, "", false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		refs_b.push(
			{
				.specifier = "./y".copy(mem),
				.target_path = "/root/lib/y.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		refs_b.push({ .specifier = "react".copy(mem), .kind = "import".copy(mem), .line = 1 });
		index.store("/root/src/b.ts", &refs_b, "", false);

		List{ImportRef} refs_c;
		refs_c.init(mem);
		refs_c.push(
			{
				.specifier = "./components".copy(mem),
				.target_path = "/root/lib/index.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
				.line = 0,
			}
		);
		index.store("/root/src/deep/c.ts", &refs_c, "", false);

		List{ImportEdge} edges;
		edges.init(tmem);
		index.build_edges(&p, &edges);
		assert(edges.len() == 4);
		int total = 0;
		for (sz i = 0; i < edges.len(); i++)
		{
			ImportEdge edge = edges[i];
			assert(edge.target_card >= 0);
			assert(edge.target_card != edge.source_card);
			total += edge.count;
			if (edge.source_card == a && edge.target_card == x)
			{
				assert(edge.count == 2);
				assert(edge.label.compare_to("./x") == 0);
			}
			if (edge.source_card == b) assert(edge.target_card == y);
		}
		assert(total == 5);

		ImportHit hit = { .valid = true, .source = a, .ref_index = 0 };
		List{ImporterRef} group;
		group.init(tmem);
		index.collect_group(&p, hit, &group);
		assert(group.len() == 2);
		for (sz i = 0; i < group.len(); i++)
		{
			assert(group[i].file == 0);
			assert(group[i].ref < 3);
		}

		ImportEdge a_x = { .source_card = a, .target_card = x, .count = 1 };
		ImportEdge b_y = { .source_card = b, .target_card = y, .count = 1 };
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[x].rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		Rect src_visible = { .x = -10.0f, .y = -10.0f, .width = 320.0f, .height = 100.0f };
		assert(edge_visible(&p, &a_x, src_visible));
		p.folders[src].collapsed = true;
		assert(!edge_visible(&p, &a_x, src_visible));
		p.folders[src].collapsed = false;

		assert(edge_related(&a_x, a));
		assert(!edge_related(&a_x, b));
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 500.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[x].rect = { .x = 200.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[y].rect = { .x = 700.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		Rect visible = { .x = -10.0f, .y = -10.0f, .width = 320.0f, .height = 100.0f };
		assert(edge_visible(&p, &a_x, visible));
		assert(!edge_visible(&p, &b_y, visible));
		(void)c;
		(void)index_card;

		edges.free();
		index.destroy();
		p.destroy();
	};
}

macro void assert_orthogonal(route)
{
	assert(route.count >= 2);
	for (int i = 1; i < route.count; i++)
	{
		RLVector2 a = route.points[(usz)i - 1];
		RLVector2 b = route.points[(usz)i];
		float dx    = math::abs(b[0] - a[0]);
		float dy    = math::abs(b[1] - a[1]);
		assert(dx < 0.01f || dy < 0.01f);
	}
}

fn void test_focus_keeps_cached_edges()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 100.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		index.refresh_card_paths(&p);
		List{ImportRef} refs;
		refs.init(mem);
		refs.push(
			{
				.specifier = "./b".copy(mem),
				.target_path = "/root/b.ts".copy(mem),
				.kind = "import".copy(mem),
				.resolved = true,
			}
		);
		index.store("/root/a.ts", &refs, "", false);
		index.ensure_edges(&p);
		assert(index.edges.len() == 1);
		assert(index.edges[0].source_card == a);
		assert(index.edges[0].target_card == b);

		int focused = p.focus(a);
		assert(focused == 0);
		index.ensure_edges(&p);
		assert(index.edges.len() == 1);
		assert(index.edges[0].source_card == focused);
		assert(index.edges[0].target_card == p.find_card("/root/b.ts"));

		index.destroy();
		p.destroy();
	};
}

fn void test_orthogonal_routes_make_right_angles()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == 100.0f);
		assert(route.points[0][1] == 40.0f);
		assert(route.points[(usz)route.count - 1][0] == 300.0f);
		assert(route.points[(usz)route.count - 1][1] == 140.0f);
		assert(route_length(&route) > 290.0f);
		RLVector2 mid = route_midpoint(&route);
		assert(route_distance(&route, mid) < 0.01f);

		p.cards[b].rect = { .x = 50.0f, .y = 300.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == 50.0f);
		assert(route.points[0][1] == 80.0f);
		assert(route.points[(usz)route.count - 1][0] == 100.0f);
		assert(route.points[(usz)route.count - 1][1] == 300.0f);

		p.cards[b].rect = { .x = 300.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);

		p.cards[b].rect = { .x = 103.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][1] == 0.0f);
		assert(route.points[(usz)route.count - 1][1] == 0.0f);

		p.cards[b].rect = { .x = 20.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		p.destroy();
	};
}
fn void test_draw_on_top_toggle()
{
	defer test_support::reset_imports();
	set_draw_on_top(true);
	assert(draw_on_top());
	set_draw_on_top(false);
	assert(!draw_on_top());
}
fn void test_arrow_mode_cycles_off_related_all_and_on_top()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = false;
	s.related_only = true;
	s.draw_on_top = false;
	set_settings(s);
	assert(mode() == ArrowMode.OFF);
	cycle_mode();
	assert(mode() == ArrowMode.RELATED);
	assert(!draw_on_top());
	cycle_mode();
	assert(mode() == ArrowMode.ALL);
	assert(!draw_on_top());
	cycle_mode();
	assert(mode() == ArrowMode.ALL_ON_TOP);
	assert(draw_on_top());
	assert(mode_name().compare_to("all on top") == 0);
	cycle_mode();
	assert(mode() == ArrowMode.OFF);
	assert(!draw_on_top());
}
fn void test_import_route_cache_hits_and_tracks_moves()
{
	defer test_support::reset_imports();
	project::Project p;
	p.init(mem);
	defer p.destroy();
	if (p.root.len) p.root.free(mem);
	p.root = (Path)"/root".copy(mem);
	int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
	int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
	p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

	ImportIndex index;
	index.init(mem);
	defer index.destroy();
	index.refresh_card_paths(&p);
	List{ImportRef} refs;
	refs.init(mem);
	refs.push(
		{
			.specifier = "./b".copy(mem),
			.target_path = "/root/b.ts".copy(mem),
			.kind = "import".copy(mem),
			.resolved = true,
			.line = 0,
		}
	);
	index.store("/root/a.ts", &refs, "", false);
	index.ensure_edges(&p);
	assert(index.edges.len() == 1);
	assert(index.route_cache.len() == 1);

	usz builds = index.route_cache_builds;
	EdgeRoute* route;
	float length;
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	assert(route.count >= 2);
	assert(length > 0.0f);
	RLVector2 first_end = route.points[(usz)route.count - 1];
	EdgeRoute fresh;
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);

	p.cards[b].rect = { .x = 500.0f, .y = -40.0f, .width = 100.0f, .height = 80.0f };
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 2);
	assert(route.count >= 2);
	RLVector2 moved_end = route.points[(usz)route.count - 1];
	assert(moved_end[0] != first_end[0] || moved_end[1] != first_end[1]);
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	ImportSettings s = settings();
	s.arrowhead_size = 48.0f;
	set_settings(s);
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 3);
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	p.remove_card(b);
	index.ensure_edges(&p);
	assert(index.edges.len() == 0);
	assert(index.route_cache.len() == 0);
}

fn void test_import_route_cache_tracks_folder_moves_and_collapse()
{
	project::Project p;
	p.init(mem);
	defer p.destroy();
	if (p.root.len) p.root.free(mem);
	p.root = (Path)"/root".copy(mem);
	int folder = p.add_folder("/root/src", project::ROOT_FOLDER);
	int a      = p.append_card("/root/src/a.ts", { 0.0f, 0.0f });
	int b      = p.append_card("/root/src/b.ts", { 0.0f, 0.0f });
	p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
	p.cards[b].rect = { .x = 300.0f, .y = 100.0f, .width = 100.0f, .height = 80.0f };

	ImportIndex index;
	index.init(mem);
	defer index.destroy();
	index.refresh_card_paths(&p);
	List{ImportRef} refs;
	refs.init(mem);
	refs.push(
		{
			.specifier = "./b".copy(mem),
			.target_path = "/root/src/b.ts".copy(mem),
			.kind = "import".copy(mem),
			.resolved = true,
			.line = 0,
		}
	);
	index.store("/root/src/a.ts", &refs, "", false);
	index.ensure_edges(&p);
	assert(index.edges.len() == 1);
	EdgeRoute* route;
	float length;
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	usz builds       = index.route_cache_builds;
	RLVector2 before = route.points[(usz)route.count - 1];

	p.move_cluster(folder, { 120.0f, 60.0f });
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	RLVector2 after = route.points[(usz)route.count - 1];
	assert(math::abs(after[0] - before[0]) > 0.01f || math::abs(after[1] - before[1]) > 0.01f);
	EdgeRoute fresh;
	assert(edge_route(&p, &index.edges[0], 1.0f, &fresh));
	assert(fresh.count == route.count);
	for (int i = 0; i < fresh.count; i++)
	{
		assert(fresh.points[(usz)i][0] == route.points[(usz)i][0]);
		assert(fresh.points[(usz)i][1] == route.points[(usz)i][1]);
	}

	Rect visible = { .x = -1000.0f, .y = -1000.0f, .width = 3000.0f, .height = 3000.0f };
	assert(edge_visible(&p, &index.edges[0], visible));
	p.folders[folder].collapsed = true;
	assert(!edge_visible(&p, &index.edges[0], visible));
	assert(index.edge_route_cached(&p, &index.edges[0], 0, 1.0f, &route, &length));
	assert(index.route_cache_builds == builds + 1);
	p.folders[folder].collapsed = false;
	assert(edge_visible(&p, &index.edges[0], visible));
}

fn void test_import_module_index_resolution_and_invalidation()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		defer p.destroy();
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		(void)p.append_card("/root/a.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/b.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/c.c3", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push({ .specifier = "app::util".copy(mem), .kind = "import".copy(mem), .line = 1 });
		index.store("/root/a.c3", &refs_a, "app::app".copy(mem), false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		index.store("/root/b.c3", &refs_b, "app::util".copy(mem), false);

		List{ImportRef} refs_c;
		refs_c.init(mem);
		index.store("/root/c.c3", &refs_c, "app::util".copy(mem), true);

		CardImports[] all_files = index.files.entries[0:index.files.len()];
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(index.files[0].imports[0].target_path.compare_to("/root/b.c3") == 0);

		List{ImportRef} refs_b_new;
		refs_b_new.init(mem);
		index.store("/root/b.c3", &refs_b_new, "app::new".copy(mem), false);
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(!index.files[0].imports[0].resolved);
		assert(index.files[0].imports[0].target_path.len == 0);

		List{ImportRef} refs_a_new;
		refs_a_new.init(mem);
		refs_a_new.push({ .specifier = "app::new".copy(mem), .kind = "import".copy(mem), .line = 2 });
		index.store("/root/a.c3", &refs_a_new, "app::app".copy(mem), false);
		index.resolve_file(&p, all_files, &index.files[0]);
		assert(index.files[0].imports.len() == 1);
		assert(index.files[0].imports[0].target_path.compare_to("/root/b.c3") == 0);
	};
}

fn void test_import_resolution_is_idempotent()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		defer p.destroy();
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		(void)p.append_card("/root/a.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/b.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/c.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/d.c3", { 0.0f, 0.0f });
		(void)p.append_card("/root/t.c3", { 0.0f, 0.0f });

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);

		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "app::util".copy(mem),
				.kind = "import".copy(mem),
				.line = 1,
				.column = 0,
			}
		);
		index.store("/root/a.c3", &refs_a, "app::app".copy(mem), false);

		List{ImportRef} refs_b;
		refs_b.init(mem);
		index.store("/root/b.c3", &refs_b, "app::util".copy(mem), false);
		List{ImportRef} refs_c;
		refs_c.init(mem);
		index.store("/root/c.c3", &refs_c, "app::util".copy(mem), false);
		List{ImportRef} refs_d;
		refs_d.init(mem);
		index.store("/root/d.c3", &refs_d, "app::util".copy(mem), false);
		List{ImportRef} refs_t;
		refs_t.init(mem);
		index.store("/root/t.c3", &refs_t, "app::util".copy(mem), true);

		CardImports[] all_files = index.files.entries[0:index.files.len()];
		for (int pass = 0; pass < 4; pass++)
		{
			index.resolve_file(&p, all_files, &index.files[0]);
			assert(index.files[0].imports.len() == 3);
			bool found_b = false;
			bool found_c = false;
			bool found_d = false;
			for (sz r = 0; r < index.files[0].imports.len(); r++)
			{
				ImportRef ref = index.files[0].imports[r];
				assert(ref.resolved);
				if (ref.target_path.compare_to("/root/b.c3") == 0) found_b = true;
				if (ref.target_path.compare_to("/root/c.c3") == 0) found_c = true;
				if (ref.target_path.compare_to("/root/d.c3") == 0) found_d = true;
			}
			assert(found_b && found_c && found_d);
		}
	};
}

fn void test_import_cache_resolution_is_idempotent()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache-idempotent");
		defer test_support::temp_dir_cleanup(&tmp);
		Path a = tmp.write_text(tmem, "a.c3", "module app::app;\nimport app::util;\n");
		Path b = tmp.write_text(tmem, "b.c3", "module app::util;\n");
		Path c = tmp.write_text(tmem, "c.c3", "module app::util;\n");
		Path d = tmp.write_text(tmem, "d.c3", "module app::util;\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)a, { 0.0f, 0.0f });
		(void)p.append_card((String)b, { 0.0f, 0.0f });
		(void)p.append_card((String)c, { 0.0f, 0.0f });
		(void)p.append_card((String)d, { 0.0f, 0.0f });

		ImportIndex first;
		first.init(mem);
		first.refresh_card_paths(&p);
		List{ImportRef} refs_a;
		refs_a.init(mem);
		refs_a.push(
			{
				.specifier = "app::util".copy(mem),
				.kind = "import".copy(mem),
				.line = 1,
				.column = 0,
			}
		);
		first.store((String)a, &refs_a, "app::app".copy(mem), false);
		List{ImportRef} refs_b;
		refs_b.init(mem);
		first.store((String)b, &refs_b, "app::util".copy(mem), false);
		List{ImportRef} refs_c;
		refs_c.init(mem);
		first.store((String)c, &refs_c, "app::util".copy(mem), false);
		List{ImportRef} refs_d;
		refs_d.init(mem);
		first.store((String)d, &refs_d, "app::util".copy(mem), false);

		CardImports[] all_files = first.files.entries[0:first.files.len()];
		first.resolve_file(&p, all_files, &first.files[0]);
		assert(first.files[0].imports.len() == 3);
		first.save_cache(&p);
		first.destroy();

		ImportIndex second;
		second.init(mem);
		defer second.destroy();
		second.refresh_card_paths(&p);
		assert(second.load_cache(&p));
		int source_index = -1;
		for (sz i = 0; i < second.files.len(); i++)
		{
			if (second.files[i].path.compare_to((String)a) == 0) source_index = (int)i;
		}
		assert(source_index >= 0);
		CardImports[] loaded_files = second.files.entries[0:second.files.len()];
		for (int pass = 0; pass < 3; pass++)
		{
			second.resolve_file(&p, loaded_files, &second.files[source_index]);
			assert(second.files[source_index].imports.len() == 3);
		}
	};
}

fn void test_import_cache_rejects_inflated_record()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-cache-inflated");
		defer test_support::temp_dir_cleanup(&tmp);

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();

		DString body;
		body.init(mem, 64);
		index_cache::write_string(&body, "a.c3");
		index_cache::write_u64(&body, 0);
		index_cache::write_u64(&body, 0);
		index_cache::write_u8(&body, (char)language::Language.C3);
		index_cache::write_u8(&body, 0);
		index_cache::write_string(&body, "app::app");
		index_cache::write_varint(&body, MAX_CACHED_REFS_PER_FILE + 1);
		String view = body.str_view();
		(void)tmp.make_dir(tmem, ".yun/cache");
		Path cache_path = tmp.child(tmem, ".yun/cache/imports.bin");
		assert(index_cache::save_file(
			mem,
			(String)cache_path,
			IMPORT_CACHE_MAGIC,
			index_cache::query_stamp(),
			1,
			view.ptr[0:view.len]
		));
		body.free();

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.refresh_card_paths(&p);
		assert(!index.load_cache(&p));
	};
}

fn void test_import_worker_extract_cache_reuses_parser_and_queries()
{
	defer shutdown_queries();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-worker-cache");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(tmem, "sample.c3", "module sample::demo;\nimport sample::other;\n");

		List{ImportRef} first;
		first.init(mem);
		String module_name = "";
		bool is_test       = false;
		import_extract_file(mem, (String)source_path, language::Language.C3, &first, &module_name, &is_test);
		assert(first.len() == 1);
		assert(first[0].specifier.compare_to("sample::other") == 0);
		assert(module_name.compare_to("sample::demo") == 0);
		assert(!is_test);
		ImportExtractCache* cache = t_import_extract_cache;
		assert(cache != null);
		TSParser* parser = cache.parsers[(int)language::Language.C3];
		TSQuery* query   = cache.import_queries[(int)language::Language.C3];
		assert(parser != null);
		assert(query != null);
		free_refs(mem, &first);
		first.free();
		if (module_name.len) module_name.free(mem);

		List{ImportRef} second;
		second.init(mem);
		String module_second = "";
		bool is_test_second  = false;
		import_extract_file(mem, (String)source_path, language::Language.C3, &second, &module_second, &is_test_second);
		assert(second.len() == 1);
		assert(module_second.compare_to("sample::demo") == 0);
		assert(t_import_extract_cache == cache);
		assert(cache.parsers[(int)language::Language.C3] == parser);
		assert(cache.import_queries[(int)language::Language.C3] == query);
		free_refs(mem, &second);
		second.free();
		if (module_second.len) module_second.free(mem);
	};
}

fn void test_draw_on_top_overrides_related_only_and_prioritizes_all_on_top()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = true;
	s.related_only = true;
	s.draw_on_top = true;
	set_settings(s);
	assert(!settings().related_only);
	assert(mode() == ArrowMode.ALL_ON_TOP);
	assert(draw_on_top());
	assert(!settings().related_only);
}

fn void test_overlapping_cards_route_uses_title_lane()
{
	@pool()
	{
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 80.0f };
		p.cards[b].rect = { .x = 22.0f, .y = 40.0f, .width = 100.0f, .height = 80.0f };
		assert(project::rect_intersects(p.cards[a].rect, p.cards[b].rect));
		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		float lane_y = math::min(p.cards[a].rect.y, p.cards[b].rect.y) - 10.0f;
		assert(route.points[0][1] == p.cards[a].rect.y);
		assert(route.points[1][1] <= p.cards[a].rect.y);
		assert(route.points[(usz)route.count - 1][1] == p.cards[b].rect.y);
		assert(route.points[1][1] < 0.0f && route.points[1][1] <= lane_y + 0.01f);
		p.destroy();
	};
}

fn void test_closed_card_arrow_route_uses_effective_rect_and_cache_invalidates()
{
	@pool()
	{
		test_support::reset_skin(mem);
		defer skin::shutdown();
		project::Project p;
		p.init(mem);
		if (p.root.len) p.root.free(mem);
		p.root = (Path)"/root".copy(mem);
		int a = p.append_card("/root/a.ts", { 0.0f, 0.0f });
		int b = p.append_card("/root/b.ts", { 0.0f, 0.0f });
		p.cards[a].rect = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 240.0f };
		p.cards[b].rect = { .x = 300.0f, .y = 0.0f, .width = 100.0f, .height = 240.0f };
		p.cards[a].open = false;
		p.cards[b].open = false;
		Rect source = p.cards[a].effective_rect();
		Rect target = p.cards[b].effective_rect();
		assert(source.height > 0.0f && target.height > 0.0f);
		ImportEdge edge = { .source_card = a, .target_card = b, .count = 1 };
		EdgeRoute route;
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert_orthogonal(&route);
		assert(route.points[0][0] == source.x + source.width);
		assert(route.points[0][1] == source.y + source.height * 0.5f);
		assert(route.points[(usz)route.count - 1][0] == target.x);
		assert(route.points[(usz)route.count - 1][1] == target.y + target.height * 0.5f);

		p.cards[a].open = true;
		p.cards[b].open = true;
		Rect open_source = p.cards[a].effective_rect();
		assert(edge_route(&p, &edge, 1.0f, &route));
		assert(route.points[0][1] == open_source.y + open_source.height * 0.5f);
		p.destroy();
	};
}
fn void test_edge_connects_card_helper()
{
	ImportEdge edge = { .source_card = 2, .target_card = 5 };
	assert(edge_connects_card(&edge, 2, 5));
	assert(edge_connects_card(&edge, 5, 2));
	assert(!edge_connects_card(&edge, 2, 2));
	assert(!edge_connects_card(&edge, 1, 5));
	assert(!edge_connects_card(&edge, 2, 6));
	assert(!edge_connects_card(&edge, -1, 5));
}
fn void test_connected_card_ring_color()
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "import-ring-color");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.c3", "module a;\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card         = p.append_card((String)file, { 0.0f, 0.0f });
		RLColor selected = theme::current().focus_ring;
		p.cards[card].color = card::ColorTag.RED;
		RLColor tagged = connected_card_ring_color(&p, card, selected);
		RLColor red    = card::color_tag_color(card::ColorTag.RED);
		assert(tagged[0] == red[0] && tagged[1] == red[1] && tagged[2] == red[2]);
		p.cards[card].color = card::ColorTag.NONE;
		RLColor plain = connected_card_ring_color(&p, card, selected);
		assert(color_distance_sq(plain, selected) >= 1.0f);
	};
}