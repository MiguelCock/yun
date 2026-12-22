module yun::connection_details;

import std::collections::list;
import std::io::path;
import yun::language;
import yun::project;
import yun::symbols;
import yun::test_support;

fn void test_named_import_alias_and_usage() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"source.ts",
			"import { foo as bar } from \"target\";\nbar();\nfoo();\n"
		);
		Path target_path = tmp.write_text(tmem, "target.ts", "export function foo() {}\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });
		(void)p.append_card((String)target_path, { 0.0f, 0.0f });

		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();
		List{symbols::Symbol} target_symbols;
		target_symbols.init(mem);
		target_symbols.push({ .name = "foo".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 0, .column = 16 });
		index.store((String)target_path, &target_symbols);

		Details details;
		details.init(mem);
		defer details.destroy(mem);
		details.build(mem, &p, &index, (String)source_path, (String)target_path, 0);
		assert(details.symbols.len() == 1);
		assert(details.symbols[0].name.compare_to("foo") == 0);
		assert(details.symbols[0].alias_name.compare_to("bar") == 0);
		assert(details.symbols[0].usages.len() == 1);
		assert(details.symbols[0].usages[0].line == 1);
		assert(details.total_usages == 1);
	};
}
fn void test_external_named_clause() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-external");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"source.ts",
			"import { foo, bar as baz } from \"pkg\";\nfoo();\nbaz();\n"
		);

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });

		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Details details;
		details.init(mem);
		defer details.destroy(mem);
		details.build(mem, &p, &index, (String)source_path, "", 0);
		assert(details.external);
		assert(details.named);
		assert(details.symbols.len() == 2);
		assert(details.symbols[0].name.compare_to("foo") == 0);
		assert(details.symbols[0].kind.compare_to("import") == 0);
		assert(details.symbols[0].usages.len() == 1);
		assert(details.symbols[1].name.compare_to("bar") == 0);
		assert(details.symbols[1].alias_name.compare_to("baz") == 0);
		assert(details.symbols[1].usages.len() == 1);
		assert(details.total_usages == 2);
	};
}

fn void test_module_only_fallback() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-module");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"source.c3",
			"module app;\nimport util;\nfn void hello()\n{\n\tutil::add(1, 2);\n}\n"
		);
		Path target_path = tmp.write_text(
			tmem,
			"util.c3",
			"module util;\n\nfn int add(int a, int b)\n{\n\treturn a + b;\n}\n"
		);

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });
		(void)p.append_card((String)target_path, { 0.0f, 0.0f });

		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();
		List{symbols::Symbol} target_symbols;
		target_symbols.init(mem);
		target_symbols.push({ .name = "add".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 5 });
		target_symbols.push({ .name = "sub".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 7, .column = 5 });
		index.store((String)target_path, &target_symbols);

		Details details;
		details.init(mem);
		defer details.destroy(mem);
		details.build(mem, &p, &index, (String)source_path, (String)target_path, 1);
		assert(!details.named);
		assert(details.indexed);
		assert(details.symbols.len() == 1);
		assert(details.symbols[0].name.compare_to("add") == 0);
		assert(details.symbols[0].has_target);
		assert(details.symbols[0].line == 2);
		assert(details.symbols[0].column == 5);
		assert(details.symbols[0].usages.len() == 1);
		assert(details.symbols[0].usages[0].line == 4);
		assert(details.total_usages == 1);
	};
}

fn void test_python_from_clause() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-python");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(tmem, "source.py", "from pkg import foo as f\nf()\n");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });

		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Details details;
		details.init(mem);
		defer details.destroy(mem);
		details.build(mem, &p, &index, (String)source_path, "", 0);
		assert(details.external);
		assert(details.named);
		assert(details.symbols.len() == 1);
		assert(details.symbols[0].name.compare_to("foo") == 0);
		assert(details.symbols[0].alias_name.compare_to("f") == 0);
		assert(details.symbols[0].usages.len() == 1);
	};
}
fn void clear_clauses(Allocator allocator, List{ClauseName}* clauses)
{
	for (sz i = 0; i < clauses.len(); i++) clauses.get_ref(i).destroy(allocator);
	clauses.clear();
}

fn void test_clause_extraction_languages() @test
{
	@pool()
	{
		List{ClauseName} names;
		List{ClauseName} aliases;
		names.init(tmem);
		aliases.init(tmem);

		extract_clause_names(tmem, "import com.example.Foo;", "a.java", &names, &aliases);
		assert(names.len() == 1 && names[0].name.compare_to("Foo") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "import com.example.Foo as Bar", "a.kt", &names, &aliases);
		assert(names.len() == 1 && names[0].name.compare_to("Foo") == 0);
		assert(names[0].local_name.compare_to("Bar") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "using F = System.Foo;", "a.cs", &names, &aliases);
		assert(names.len() == 1 && names[0].name.compare_to("Foo") == 0);
		assert(names[0].local_name.compare_to("F") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "import com.example.{Foo => F}", "a.scala", &names, &aliases);
		assert(names.len() == 1 && names[0].name.compare_to("Foo") == 0);
		assert(names[0].local_name.compare_to("F") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "use crate::{foo, bar as baz};", "a.rs", &names, &aliases);
		assert(names.len() == 2 && names[0].name.compare_to("foo") == 0);
		assert(names[1].name.compare_to("bar") == 0);
		assert(names[1].local_name.compare_to("baz") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "import f \"fmt\"", "a.go", &names, &aliases);
		assert(names.len() == 0 && aliases.len() == 1 && aliases[0].name.compare_to("f") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "import numpy as np", "a.py", &names, &aliases);
		assert(names.len() == 0 && aliases.len() == 1 && aliases[0].name.compare_to("np") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		extract_clause_names(tmem, "import * as React from \"react\";", "a.tsx", &names, &aliases);
		assert(names.len() == 0 && aliases.len() == 1 && aliases[0].name.compare_to("React") == 0);
		clear_clauses(tmem, &names);
		clear_clauses(tmem, &aliases);

		names.free();
		aliases.free();
	};
}
fn void test_c3_module_exports_and_qualified_usages() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-c3-module");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"menu.c3",
			"module yun::menu;\nimport yun::card;\nfn void f()\n{\n\tcard::ColorTag tag = card::ColorTag.RED;\n\t(void)card::color_tag_color(tag);\n}\n"
		);
		Path model_path = tmp.write_text(
			tmem,
			"model.c3",
			"module yun::card;\n\nenum ColorTag : int\n{\n\tNONE,\n\tRED,\n}\n\nfn int color_tag_color(ColorTag tag)\n{\n\treturn (int)tag;\n}\n\nfn int unused_helper()\n{\n\treturn 1;\n}\n"
		);
		Path frame_path = tmp.write_text(tmem, "frame.c3", "module yun::card;\n\nfn void draw_frame()\n{\n}\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });
		(void)p.append_card((String)model_path, { 0.0f, 0.0f });
		(void)p.append_card((String)frame_path, { 0.0f, 0.0f });

		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();
		List{symbols::Symbol} model_symbols;
		model_symbols.init(mem);
		symbols::extract_file(mem, (String)model_path, language::Language.C3, &model_symbols);
		assert(model_symbols.len() >= 3);
		index.store((String)model_path, &model_symbols);
		List{symbols::Symbol} frame_symbols;
		frame_symbols.init(mem);
		symbols::extract_file(mem, (String)frame_path, language::Language.C3, &frame_symbols);
		assert(frame_symbols.len() >= 1);
		index.store((String)frame_path, &frame_symbols);

		Details model_details;
		model_details.init(mem);
		defer model_details.destroy(mem);
		model_details.build(mem, &p, &index, (String)source_path, (String)model_path, 1, "yun::card", "");
		assert(model_details.import_kind == DetailImportKind.MODULE);
		assert(model_details.symbols.len() == 2);
		int tag_usages   = 0;
		int color_usages = 0;
		for (sz i = 0; i < model_details.symbols.len(); i++)
		{
			DetailSymbol symbol = model_details.symbols[i];
			if (symbol.name.compare_to("ColorTag") == 0) tag_usages = (int)symbol.usages.len();
			if (symbol.name.compare_to("color_tag_color") == 0) color_usages = (int)symbol.usages.len();
		}
		assert(tag_usages == 2);
		assert(color_usages == 1);
		assert(model_details.used_symbols >= 2);
		assert(model_details.total_usages >= 3);

		Details frame_details;
		frame_details.init(mem);
		defer frame_details.destroy(mem);
		frame_details.build(mem, &p, &index, (String)source_path, (String)frame_path, 1, "yun::card", "");
		assert(frame_details.import_kind == DetailImportKind.MODULE);
		assert(frame_details.symbols.len() == 0);
		assert(frame_details.used_symbols == 0);
	};
}

fn void test_multiline_and_module_import_details() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-multiline");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Path js_source = tmp.write_text(
			tmem,
			"source.ts",
			"import {\n\tfoo as f,\n\tbar\n} from \"target\";\nf();\nbar();\n"
		);
		Path js_target = tmp.write_text(tmem, "target.ts", "export function foo() {}\nexport function bar() {}\n");
		List{symbols::Symbol} js_symbols;
		js_symbols.init(mem);
		js_symbols.push({ .name = "foo".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 0, .column = 16 });
		js_symbols.push({ .name = "bar".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 16 });
		index.store((String)js_target, &js_symbols);
		Details js_details;
		js_details.init(mem);
		js_details.build(mem, &p, &index, (String)js_source, (String)js_target, 0);
		assert(js_details.import_kind == DetailImportKind.NAMED);
		assert(js_details.symbols.len() == 2);
		assert(js_details.symbols[0].alias_name.compare_to("f") == 0);
		assert(js_details.symbols[0].usages.len() == 1 && js_details.symbols[0].usages[0].line == 4);
		assert(js_details.symbols[1].usages.len() == 1 && js_details.symbols[1].usages[0].line == 5);
		js_details.destroy(mem);

		Path py_source = tmp.write_text(tmem, "source.py", "import numpy as np\nnp.array()\narray()\n");
		Path py_target = tmp.write_text(tmem, "numpy.py", "def array():\n    pass\ndef zeros():\n    pass\n");
		List{symbols::Symbol} py_symbols;
		py_symbols.init(mem);
		py_symbols.push({ .name = "array".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 0, .column = 4 });
		py_symbols.push({ .name = "zeros".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 4 });
		index.store((String)py_target, &py_symbols);
		Details py_details;
		py_details.init(mem);
		py_details.build(mem, &p, &index, (String)py_source, (String)py_target, 0, "numpy as np", "");
		assert(py_details.import_kind == DetailImportKind.MODULE);
		assert(py_details.symbols.len() == 1);
		assert(py_details.symbols[0].name.compare_to("array") == 0);
		assert(py_details.symbols[0].usages.len() == 1 && py_details.symbols[0].usages[0].line == 1);
		py_details.destroy(mem);

		Path go_source = tmp.write_text(
			tmem,
			"source.go",
			"package app\nimport f \"fmt\"\nfunc run() { f.Println(); Println() }\n"
		);
		Path go_target = tmp.write_text(tmem, "fmt.go", "package fmt\nfunc Println() {}\nfunc Sprintf() {}\n");
		List{symbols::Symbol} go_symbols;
		go_symbols.init(mem);
		go_symbols.push({ .name = "Println".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 5 });
		go_symbols.push({ .name = "Sprintf".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 2, .column = 5 });
		index.store((String)go_target, &go_symbols);
		Details go_details;
		go_details.init(mem);
		go_details.build(mem, &p, &index, (String)go_source, (String)go_target, 1, "fmt", "");
		assert(go_details.import_kind == DetailImportKind.MODULE);
		assert(go_details.symbols.len() == 1);
		assert(go_details.symbols[0].name.compare_to("Println") == 0);
		assert(go_details.symbols[0].usages.len() == 1 && go_details.symbols[0].usages[0].line == 2);
		go_details.destroy(mem);

		Path rust_source = tmp.write_text(tmem, "source.rs", "use crate::foo;\nfn run() { foo::bar(); bar(); }\n");
		Path rust_target = tmp.write_text(tmem, "foo.rs", "pub fn bar() {}\npub fn baz() {}\n");
		List{symbols::Symbol} rust_symbols;
		rust_symbols.init(mem);
		rust_symbols.push({ .name = "bar".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 0, .column = 7 });
		rust_symbols.push({ .name = "baz".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 7 });
		index.store((String)rust_target, &rust_symbols);
		Details rust_details;
		rust_details.init(mem);
		rust_details.build(mem, &p, &index, (String)rust_source, (String)rust_target, 0, "crate::foo", "");
		assert(rust_details.import_kind == DetailImportKind.MODULE);
		assert(rust_details.symbols.len() == 1);
		assert(rust_details.symbols[0].name.compare_to("bar") == 0);
		assert(rust_details.symbols[0].usages.len() == 1);
		rust_details.destroy(mem);
	};
}

fn void test_asset_and_namespace_dependency_details() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-assets");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Path css_source = tmp.write_text(tmem, "site.css", "@import \"reset.css\";\nbody { color: red; }\n");
		Path css_target = tmp.write_text(tmem, "reset.css", "body { margin: 0; }\n");
		List{symbols::Symbol} no_symbols;
		no_symbols.init(mem);
		index.store((String)css_target, &no_symbols);
		Details css_details;
		css_details.init(mem);
		css_details.build(mem, &p, &index, (String)css_source, (String)css_target, 0, "reset.css", "");
		assert(css_details.import_kind == DetailImportKind.ASSET);
		assert(css_details.is_file_dependency());
		assert(css_details.symbols.len() == 0);
		css_details.destroy(mem);

		Path js_source = tmp.write_text(tmem, "source.ts", "import * as ns from \"target\";\nconst x = ns.foo;\n");
		Path js_target = tmp.write_text(tmem, "target.ts", "export function foo() {}\nexport function bar() {}\n");
		List{symbols::Symbol} ns_symbols;
		ns_symbols.init(mem);
		ns_symbols.push({ .name = "foo".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 0, .column = 16 });
		ns_symbols.push({ .name = "bar".copy(mem), .kind = symbols::SymbolKind.FUNCTION, .line = 1, .column = 16 });
		index.store((String)js_target, &ns_symbols);
		Details ns_details;
		ns_details.init(mem);
		ns_details.build(mem, &p, &index, (String)js_source, (String)js_target, 0);
		assert(ns_details.import_kind == DetailImportKind.NAMESPACE);
		assert(ns_details.symbols.len() == 1);
		assert(ns_details.symbols[0].name.compare_to("foo") == 0);
		assert(ns_details.symbols[0].usages.len() == 1);
		ns_details.destroy(mem);
	};
}
fn void test_external_module_usage_is_kept() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-external-module");
		defer test_support::temp_dir_cleanup(&tmp);
		Path c3_path = tmp.write_text(
			tmem,
			"main.c3",
			"module app;\nimport std::io;\nfn void main()\n{\n\tio::printn(\"hi\");\n}\n"
		);
		Path py_path     = tmp.write_text(tmem, "app.py", "import numpy\nnumpy.array([1])\n");
		Path unused_path = tmp.write_text(tmem, "unused.c3", "module app;\nimport std::mem;\nfn void noop() {}\n");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)c3_path, { 0.0f, 0.0f });
		(void)p.append_card((String)py_path, { 0.0f, 0.0f });
		(void)p.append_card((String)unused_path, { 0.0f, 0.0f });
		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Details c3_details;
		c3_details.init(mem);
		defer c3_details.destroy(mem);
		c3_details.build(mem, &p, &index, (String)c3_path, "", 1, "std::io", "import");
		assert(c3_details.import_kind == DetailImportKind.MODULE);
		assert(c3_details.symbols.len() == 1);
		assert(c3_details.symbols[0].name.compare_to("io") == 0);
		assert(c3_details.symbols[0].kind.compare_to("module") == 0);
		assert(c3_details.symbols[0].module_fallback);
		assert(c3_details.symbols[0].usages.len() == 1);
		assert(c3_details.symbols[0].usages[0].line == 4);
		assert(c3_details.symbols[0].usages[0].token_offset == 0);

		Details py_details;
		py_details.init(mem);
		defer py_details.destroy(mem);
		py_details.build(mem, &p, &index, (String)py_path, "", 0, "numpy", "import");
		assert(py_details.import_kind == DetailImportKind.MODULE);
		assert(py_details.symbols.len() == 1);
		assert(py_details.symbols[0].name.compare_to("numpy") == 0);
		assert(py_details.symbols[0].module_fallback);
		assert(py_details.symbols[0].usages.len() == 1);
		assert(py_details.symbols[0].usages[0].line == 1);

		Details unused_details;
		unused_details.init(mem);
		defer unused_details.destroy(mem);
		unused_details.build(mem, &p, &index, (String)unused_path, "", 1, "std::mem", "import");
		assert(unused_details.import_kind == DetailImportKind.MODULE);
		assert(unused_details.symbols.len() == 0);
		assert(unused_details.total_usages == 0);
	};
}
fn void test_module_qualifier_ignores_local_variables() @test
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connection-details-path-qualifier");
		defer test_support::temp_dir_cleanup(&tmp);
		Path source_path = tmp.write_text(
			tmem,
			"main.c3",
			"module app;\nimport std::io::path;\nfn void f()\n{\n\tString path = \"x\";\n\tif (path.len > 0) path = path + \"y\";\n\tpath::Path p = path::temp_directory();\n}\n"
		);
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		(void)p.append_card((String)source_path, { 0.0f, 0.0f });
		symbols::Symbols index;
		index.init(mem);
		defer index.destroy();

		Details details;
		details.init(mem);
		defer details.destroy(mem);
		details.build(mem, &p, &index, (String)source_path, "", 1, "std::io::path", "import");
		assert(details.import_kind == DetailImportKind.MODULE);
		assert(details.symbols.len() == 1);
		assert(details.symbols[0].name.compare_to("path") == 0);
		assert(details.symbols[0].module_fallback);
		assert(details.symbols[0].usages.len() == 2);
		assert(details.symbols[0].usages[0].line == 6);
		assert(details.symbols[0].usages[1].line == 6);
		assert(details.total_usages == 2);
	};
}