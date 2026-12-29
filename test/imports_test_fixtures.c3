module yun::imports @test;

import std::collections::list;
import yun::language;
import yun::test_support;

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