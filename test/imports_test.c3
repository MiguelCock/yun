module yun::imports @test;

import std::collections::list;
import tree_sitter;
import yun::language;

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