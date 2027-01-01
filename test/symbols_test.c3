module yun::symbols @test;

import std::collections::list;
import std::core::dstring;
import std::io::path;
import tree_sitter;
import yun::index_cache;
import yun::language;
import yun::project;
import yun::test_support;
import yun::theme;
import yun::ui;

macro bool has_symbol(list, name)
{
	for (sz i = 0; i < (*list).len(); i++)
	{
		if ((*list)[i].name.compare_to(name) == 0) return true;
	}
	return false;
}

macro void free_symbols(list)
{
	for (sz i = 0; i < (*list).len(); i++) (*list)[i].name.free(mem);
	(*list).free();
}

fn void test_symbols_query_buffer_max_fill()
{
	@pool()
	{
		Symbols s = { };
		s.query_len = 0;
		s.query[0] = 0;
		for (int i = 0; i < QUERY_MAX; i++)
		{
			assert(ui::field_text_append_sz(&s.query[0], &s.query_len, QUERY_MAX, 'a'));
		}
		assert(s.query_len == (usz)QUERY_MAX);
		assert(s.query[QUERY_MAX] == 0);
		assert(!ui::field_text_append_sz(&s.query[0], &s.query_len, QUERY_MAX, 'b'));
		assert(s.query_len == (usz)QUERY_MAX);
		assert(s.query[QUERY_MAX] == 0);
	};
}

fn void test_extract_c3()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-c3");
		defer test_support::temp_dir_cleanup(&dir);
		String src = "module demo;\nstruct Foo { int x; }\nenum Bar { A, B }\nfn int add(int a, int b) { return a + b; }\n";
		Path f     = dir.write_text(tmem, "a.c3", src);

		List{Symbol} out;
		out.init(mem);
		extract_file(mem, (String)f, language::Language.C3, &out);
		assert(has_symbol(&out, "Foo"));
		assert(has_symbol(&out, "Bar"));
		assert(has_symbol(&out, "add"));
		free_symbols(&out);
	};
}

fn void test_extract_c()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-c");
		defer test_support::temp_dir_cleanup(&dir);
		String src = "int add(int a, int b) { return a + b; }\nstruct Foo { int x; };\nenum Bar { A, B };\nint g;\n";
		Path f     = dir.write_text(tmem, "a.c", src);

		List{Symbol} out;
		out.init(mem);
		extract_file(mem, (String)f, language::Language.C, &out);
		assert(has_symbol(&out, "add"));
		assert(has_symbol(&out, "Foo"));
		assert(has_symbol(&out, "Bar"));
		assert(has_symbol(&out, "g"));
		free_symbols(&out);
	};
}

fn void test_extract_python()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-python");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "a.py", "def add(a, b):\n    return a + b\n\nclass Foo:\n    pass\n");

		List{Symbol} out;
		out.init(mem);
		extract_file(mem, (String)f, language::Language.PYTHON, &out);
		assert(has_symbol(&out, "add"));
		assert(has_symbol(&out, "Foo"));
		free_symbols(&out);
	};
}

fn void test_extract_javascript()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-javascript");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "a.js", "function add(a, b) { return a + b; }\nclass Foo {}\nconst g = 1;\n");

		List{Symbol} out;
		out.init(mem);
		extract_file(mem, (String)f, language::Language.JAVASCRIPT, &out);
		assert(has_symbol(&out, "add"));
		assert(has_symbol(&out, "Foo"));
		assert(has_symbol(&out, "g"));
		free_symbols(&out);
	};
}

fn void test_symbols_defer_does_not_scan()
{
	project::Project p;
	p.init(mem);
	Symbols s;
	s.init(mem);
	s.defer_project(&p);
	assert(!s.auto_scan);
	assert(!s.scanning);
	assert(s.known_cards == (usz)p.cards.len());
	s.destroy();
	p.destroy();
}

fn void test_symbol_cache_roundtrip()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-cache");
		defer test_support::temp_dir_cleanup(&dir);
		String src = "module demo;\nfn int add(int a, int b) { return a + b; }\n";
		Path f     = dir.write_text(tmem, "a.c3", src);

		project::Project p;
		test_support::init_project(&p, mem, dir.path);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });

		Symbols first;
		first.init(mem);
		List{Symbol} symbols;
		symbols.init(mem);
		symbols.push({ .name = "add".copy(mem), .kind = SymbolKind.FUNCTION, .line = 1, .column = 3 });
		first.store((String)f, &symbols);
		first.save_cache(&p);
		first.destroy();

		Symbols second;
		second.init(mem);
		assert(second.load_cache(&p));
		assert(second.files.len() == 1);
		assert(second.files[0].symbols.len() == 1);
		assert(second.files[0].symbols[0].name.compare_to("add") == 0);
		second.destroy();
	};
}

fn void test_refilter_filters()
{
	@pool()
	{
		Symbols s;
		s.init(mem);
		List{Symbol} syms;
		syms.init(mem);
		syms.push({ .name = "alpha".copy(mem), .kind = SymbolKind.FUNCTION, .line = 0, .column = 0 });
		syms.push({ .name = "beta".copy(mem), .kind = SymbolKind.TYPE, .line = 0, .column = 0 });
		s.store("/root/a.c3", &syms);

		s.query[0] = 'b';
		s.query[1] = 'e';
		s.query[2] = 0;
		s.query_len = 2;
		s.refilter();
		assert(s.matches.len() == 1);
		Symbol* symbol = s.symbol_of(s.matches[0]);
		assert(symbol.name.compare_to("beta") == 0);
		s.destroy();
	};
}

struct SymCase
{
	language::Language lang;
	String path;
	String source;
}

// Embedded symbol fixtures are written under a unique TempDir so tests never
// depend on cwd-relative fixtures/ (ignored in .gitignore despite being tracked).
const SymCase[] SYMBOL_FIXTURES = {
	{ .lang = language::Language.C3, .path = "c3/app/util.c3", .source = "module app::util;\n\nfn void hi()\n{\n}\n" },
	{ .lang = language::Language.GO, .path = "go/pkg/util/util.go", .source = "package util\n\nfunc Hi() {}\n" },
	{ .lang = language::Language.RUST, .path = "rust/src/foo.rs", .source = "pub fn foo() {}\n" },
	{ .lang = language::Language.ZIG, .path = "zig/foo.zig", .source = "pub const x = 1;\n" },
	{ .lang = language::Language.NIM, .path = "nim/util.nim", .source = "proc foo() = discard\n" },
	{
		.lang = language::Language.JAVA,
		.path = "java/src/main/java/com/example/App.java",
		.source = "package com.example;\n\nimport com.example.util.Util;\n\nclass App {}\n"
	},
	{
		.lang = language::Language.SCALA,
		.path = "scala/src/main/scala/com/example/util/Util.scala",
		.source = "package com.example.util\nobject Util\n"
	},
	{
		.lang = language::Language.PHP,
		.path = "php/src/Util/Helper.php",
		.source = "<?php\nnamespace App\\Util;\nclass Helper {}\n"
	},
	{ .lang = language::Language.RUBY, .path = "ruby/lib/util.rb", .source = "module Util; end\n" },
	{ .lang = language::Language.R, .path = "r/util.R", .source = "foo <- function() {}\n" },
	{ .lang = language::Language.GLEAM, .path = "gleam/src/my/mod.gleam", .source = "pub fn x() { 1 }\n" },
	{
		.lang = language::Language.ELIXIR,
		.path = "elixir/lib/demo/util.ex",
		.source = "defmodule Demo.Util do\nend\n"
	},
	{ .lang = language::Language.DART, .path = "dart/lib/src/util.dart", .source = "int x = 1;\n" },
	{ .lang = language::Language.TYPESCRIPT, .path = "typescript/src/lib/a.ts", .source = "export const a = 1;\n" },
	{ .lang = language::Language.GLSL, .path = "glsl/shader.glsl", .source = "float shade() { return 1.0; }\n" },
	{ .lang = language::Language.HLSL, .path = "hlsl/shader.hlsl", .source = "float4 shade() { return 1.0; }\n" },
	{ .lang = language::Language.WGSL, .path = "wgsl/shader.wgsl", .source = "fn shade() -> f32 { return 1.0; }\n" },
	{ .lang = language::Language.SLANG, .path = "slang/shader.slang", .source = "float4 shade() { return 1.0; }\n" },
	{ .lang = language::Language.METAL, .path = "metal/shader.metal", .source = "float4 shade() { return 1.0; }\n" },
};

fn void test_fixture_symbols()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "symbols-fixtures");
		defer test_support::temp_dir_cleanup(&dir);
		for (usz i = 0; i < SYMBOL_FIXTURES.len; i++)
		{
			SymCase c = SYMBOL_FIXTURES[i];
			Path path = dir.write_text(tmem, c.path, c.source);
			List{Symbol} out;
			out.init(mem);
			extract_file(mem, (String)path, c.lang, &out);
			assert(out.len() > 0, "no symbols extracted from %s", c.path);
			free_symbols(&out);
		}
	};
}

fn void test_all_symbols_queries_compile()
{
	for (int i = 1; i < language::LANGUAGE_COUNT; i++)
	{
		String text = language::symbols_query_text((language::Language)i);
		if (text.len == 0) continue;
		TSQuery* q = make_query((language::Language)i, text);
		assert(q != null);
		tree_sitter::ts_query_delete(q);
	}
}
fn void test_lsp_kind_mapping()
{
	assert(kind_from_lsp(5) == SymbolKind.CLASS);
	assert(kind_from_lsp(6) == SymbolKind.METHOD);
	assert(kind_from_lsp(10) == SymbolKind.ENUM);
	assert(kind_from_lsp(12) == SymbolKind.FUNCTION);
	assert(kind_from_lsp(13) == SymbolKind.VARIABLE);
	assert(kind_from_lsp(14) == SymbolKind.CONST);
	assert(kind_from_lsp(23) == SymbolKind.TYPE);
}

fn void test_symbol_cache_rejects_inflated_record()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "symbol-cache-inflated");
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
		index_cache::write_varint(&body, MAX_CACHED_SYMBOLS_PER_FILE + 1);
		String view = body.str_view();
		(void)tmp.make_dir(tmem, ".yun/cache");
		Path cache_path = tmp.child(tmem, ".yun/cache/symbols.bin");
		assert(index_cache::save_file(
			mem,
			(String)cache_path,
			SYMBOLS_CACHE_MAGIC,
			index_cache::query_stamp(),
			1,
			view.ptr[0:view.len]
		));
		body.free();

		Symbols index;
		index.init(mem);
		defer index.destroy();
		assert(!index.load_cache(&p));
		assert(index.files.len() == 0);
	};
}
fn void test_symbols_row_state_selected_meta_and_text()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	ui::ListRowStyle style = ui::list_row_style();
	assert(symbols_row_state(false, false, false) == ui::ControlState.NORMAL);
	assert(symbols_row_state(false, true, false) == ui::ControlState.HOVER);
	assert(symbols_row_state(false, true, true) == ui::ControlState.PRESSED);
	assert(symbols_row_state(true, false, false) == ui::ControlState.SELECTED);
	assert(symbols_row_state(true, true, true) == ui::ControlState.SELECTED);
	ui::ControlState selected = symbols_row_state(true, true, true);
	assert(test_support::color_same_rgba(symbols_row_text_color(selected, style), style.text_selected));
	assert(test_support::color_same_rgba(symbols_row_meta_color(selected, style), style.text_selected));
	assert(test_support::color_same_rgba(symbols_row_meta_color(ui::ControlState.NORMAL, style), style.meta));
	assert(test_support::color_same_rgba(
		symbols_row_meta_color(ui::ControlState.DISABLED, style),
		style.text_disabled
	));
	assert(theme::contrast(symbols_row_text_color(selected, style), style.selected) >= 4.5f);
}