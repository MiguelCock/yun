module yun::imports;

import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import std::math;
import std::thread;
import tree_sitter;
import yun::language;
import yun::test_support;

struct ExtractionCase
{
	language::Language lang;
	String source;
	String[] specs;
}

fn void assert_extracted(ExtractionCase c)
{
	@pool()
	{
		TSParser* parser      = import_parser_for(c.lang);
		TSQuery* import_query = import_query_for(c.lang);
		assert(parser != null, "missing parser for language %d", (long)c.lang);
		assert(import_query != null, "missing import query for language %d", (long)c.lang);
		List{ImportRef} refs;
		refs.init(tmem);
		String module_name = "";
		bool is_test       = false;
		extract_imports(
			tmem,
			parser,
			import_query,
			module_query_for(c.lang),
			c.source,
			&refs,
			&module_name,
			&is_test,
			c.lang
		);
		assert(refs.len()
			== (sz)c.specs.len, "language %d extracted %d refs, expected %d (first=%s)", (long)c.lang, (long)refs.len(), (long)c.specs.len, refs.len() > 0
			? refs[0].specifier
			: "");
		bool[] matched = alloc::new_array(tmem, bool, c.specs.len);
		for (sz r = 0; r < refs.len(); r++)
		{
			bool found = false;
			for (usz e = 0; e < c.specs.len; e++)
			{
				if (matched[e]) continue;
				if (refs[r].specifier.compare_to(c.specs[e]) != 0) continue;
				matched[e] = true;
				found = true;
				break;
			}
			assert(found, "language %d unexpected specifier: %s", (long)c.lang, refs[r].specifier);
		}
		for (usz e = 0; e < c.specs.len; e++) assert(matched[e], "missing specifier in language %d: %s", (long)c.lang, c.specs[e]);
		for (sz r = 0; r < refs.len(); r++)
		{
			if (refs[r].specifier.len) refs[r].specifier.free(tmem);
			if (refs[r].kind.len) refs[r].kind.free(tmem);
		}
		refs.free();
		if (module_name.len) module_name.free(tmem);
	};
}

fn void test_language_import_extraction_cases() @test
{
	String[] s_c3     = { "app::util", "std::io" };
	String[] s_c      = { "local.h", "<stdio.h>" };
	String[] s_odin   = { "util", "core:fmt", "../shared" };
	String[] s_go     = { "fmt", "example.com/demo/raw" };
	String[] s_rust   = { "foo", "crate::foo", "crate::bar", "crate::bar::Baz", "super::sibling::Thing" };
	String[] s_zig    = { "foo.zig" };
	String[] s_v      = { "os", "my.util" };
	String[] s_nim    = { "util", "extra", "foo", "inc", "./rel" };
	String[] s_sol    = { "std::io", "geo::shape", "geo::line" };
	String[] s_python = { "pkg.util", ".helper", ".pkg", "..top" };
	String[] s_js     = { "./a", "./b", "./c", "./d", "./t" };
	String[] s_ts     = { "./a", "./y", "./z" };
	String[] s_css    = { "base.css", "reset.css", "fonts.css" };
	String[] s_scss   = { "base", "theme", "print", "sass:math", "./corners", "list", "reset.css" };
	String[] s_sass   = { "base", "plain", "theme", "list" };
	String[] s_less   = { "base", "theme.less", "reset.css" };
	String[] s_html   = { "style.css", "app.js", "logo.png", "APP.JS", "plain.js" };
	String[] s_lua    = { "a.b", "single", "longmod", "data.lua" };
	String[] s_php = {
		"App\\Util\\Helper",
		"App",
		"App\\Util\\fnx",
		"App\\Util\\ClassA",
		"App\\Util\\ClassB",
		"inc.php",
		"once.php",
		"double.php",
		"./nested/inc.php"
	};
	String[] s_ruby    = { "json", "./lib/util", "tasks.rb" };
	String[] s_r       = { "util.R", "sys.R" };
	String[] s_julia   = { "util.jl", "Foo.Bar", "Baz", ".Relative", "Qux" };
	String[] s_bash    = { "./lib.sh", "lib/util.sh" };
	String[] s_haskell = { "Foo.Bar", "Safe.Util" };
	String[] s_gleam   = { "my/mod", "my/mod" };
	String[] s_erlang  = { "app.hrl", "kernel/include/file.hrl" };
	String[] s_elixir  = { "Demo.Util", "Demo.One", "Demo.Two", "Demo.Other", "Demo.Req", "Demo.Web" };
	String[] s_dart = {
		"./src/util.dart",
		"../shared/x.dart",
		"src/io.dart",
		"src/stub.dart",
		"package:demo/a.dart",
		"src/api.dart",
		"src/b.dart",
		"src/c.dart",
		"src/part.dart",
		"main.dart",
		"src/raw.dart"
	};
	String[] s_java   = { "Single", "com.example.util", "com.example.util.Util.helper" };
	String[] s_kotlin = { "com.example.util.Util", "com.example.util", "com.example.util.`Util`" };
	String[] s_scala = {
		"com.example.util.Util",
		"com.example.util.A",
		"com.example.util.B",
		"com.example.util",
		"a.b.X",
		"c.d.Y"
	};
	String[] s_csharp = { "Demo.Util", "Demo.Util.Helper", "global::Demo.Root", "Demo.Math" };

	ExtractionCase[] cases = {
		{
			.lang = language::Language.C3,
			.source = "module main;\nimport app::util;\nimport std::io @norecurse;\n",
			.specs = s_c3,
		},
		{
			.lang = language::Language.C,
			.source = "#include \"local.h\"\n#include <stdio.h>\n",
			.specs = s_c,
		},
		{
			.lang = language::Language.ODIN,
			.source = "package main\nimport \"util\"\nimport \"core:fmt\"\nimport \"../shared\"\n",
			.specs = s_odin,
		},
		{
			.lang = language::Language.GO,
			.source = "package main\nimport \"fmt\"\nimport `example.com/demo/raw`\n",
			.specs = s_go,
		},
		{
			.lang = language::Language.RUST,
			.source = "mod foo;\nmod inline { fn x() {} }\nuse crate::{foo, bar};\nuse crate::bar::Baz as Qux;\nuse super::sibling::Thing;\n",
			.specs = s_rust,
		},
		{
			.lang = language::Language.ZIG,
			.source = "const foo = @import(\"foo.zig\");\nconst data = @embedFile(\"data.txt\");\n",
			.specs = s_zig,
		},
		{
			.lang = language::Language.V,
			.source = "module main\nimport os\nimport my.util as u\n",
			.specs = s_v,
		},
		{
			.lang = language::Language.NIM,
			.source = "import util, extra\nimport foo except bar\ninclude inc\nimport ./rel\n",
			.specs = s_nim,
		},
		{
			.lang = language::Language.SOL,
			.source = "module app\nimport std::io\nimport geo::shape, geo::line @norecurse\n",
			.specs = s_sol,
		},
		{
			.lang = language::Language.PYTHON,
			.source = "import pkg.util\nfrom . import helper\nfrom .pkg import y\nfrom .. import top\n",
			.specs = s_python,
		},
		{
			.lang = language::Language.JAVASCRIPT,
			.source = "import a from \"./a\";\nexport { b } from \"./b\";\nconst c = require(\"./c\");\nconst d = import(\"./d\");\nconst t = require(`./t`);\nfoo(\"noise\");\n",
			.specs = s_js,
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.source = "import x from \"./a\";\nimport y = require(\"./y\");\nconst z = import(\"./z\");\nfoo(\"noise\");\n",
			.specs = s_ts,
		},
		{
			.lang = language::Language.CSS,
			.source = "@import \"base.css\";\n@import url(\"reset.css\");\n@import url(fonts.css);\n",
			.specs = s_css,
		},
		{
			.lang = language::Language.SCSS,
			.source = "@import \"base\";\n@import \"theme\", \"print\";\n@use \"sass:math\";\n@use \"./corners\";\n@forward \"list\";\n@import url(\"reset.css\");\n",
			.specs = s_scss,
		},
		{
			.lang = language::Language.SASS,
			.source = "@import \"base\"\n@import plain\n@use \"theme\"\n@forward \"list\"\n",
			.specs = s_sass,
		},
		{
			.lang = language::Language.LESS,
			.source = "@import \"base\";\n@import (reference) \"theme.less\";\n@import url(\"reset.css\");\n",
			.specs = s_less,
		},
		{
			.lang = language::Language.HTML,
			.source = "<link rel=\"stylesheet\" href=\"style.css\">\n<script src=\"app.js\"></script>\n<img src=\"logo.png\">\n<SCRIPT SRC=\"APP.JS\"></SCRIPT>\n<script src=plain.js></script>\n",
			.specs = s_html,
		},
		{
			.lang = language::Language.LUA,
			.source = "require(\"a.b\")\nrequire \"single\"\nrequire([[longmod]])\ndofile(\"data.lua\")\nprint(\"noise\")\n",
			.specs = s_lua,
		},
		{
			.lang = language::Language.PHP,
			.source = "<?php\nuse App\\Util\\Helper;\nuse App;\nuse function App\\Util\\fnx;\nuse App\\Util\\{ClassA, ClassB};\nrequire \"inc.php\";\nrequire_once('once.php');\ninclude \"double.php\";\ninclude_once(\"./nested/inc.php\");\n",
			.specs = s_php,
		},
		{
			.lang = language::Language.RUBY,
			.source = "require \"json\"\nrequire_relative \"./lib/util\"\nload 'tasks.rb'\nputs \"noise\"\n",
			.specs = s_ruby,
		},
		{
			.lang = language::Language.R,
			.source = "source(\"util.R\")\nsys.source(file = \"sys.R\")\nprint(\"noise\")\n",
			.specs = s_r,
		},
		{
			.lang = language::Language.JULIA,
			.source = "include(\"util.jl\")\nusing Foo.Bar\nusing Baz: qux\nimport .Relative\nimport Qux\nprintln(\"noise\")\n",
			.specs = s_julia,
		},
		{
			.lang = language::Language.BASH,
			.source = "source ./lib.sh\n. lib/util.sh\necho noise\n",
			.specs = s_bash,
		},
		{
			.lang = language::Language.HASKELL,
			.source = "import qualified Foo.Bar as B\nimport Safe.Util hiding (x)\n",
			.specs = s_haskell,
		},
		{
			.lang = language::Language.GLEAM,
			.source = "import my/mod as m\nimport my/mod.{one, two}\n",
			.specs = s_gleam,
		},
		{
			.lang = language::Language.ERLANG,
			.source = "-module(app).\n-include(\"app.hrl\").\n-include_lib(\"kernel/include/file.hrl\").\n",
			.specs = s_erlang,
		},
		{
			.lang = language::Language.ELIXIR,
			.source = "defmodule Demo.App do\n  alias Demo.Util\n  alias Demo.{One, Two}\n  import Demo.Other\n  require Demo.Req\n  use Demo.Web\n  local(Some.Mod)\nend\n",
			.specs = s_elixir,
		},
		{
			.lang = language::Language.DART,
			.source = "import './src/util.dart';\nimport '../shared/x.dart';\nimport 'src/io.dart' if (dart.library.io) 'src/stub.dart';\nimport 'package:demo/a.dart' deferred as a;\nimport r'src/raw.dart';\nexport 'src/api.dart';\nexport 'src/b.dart' if (dart.library.html) 'src/c.dart';\npart 'src/part.dart';\npart of 'main.dart';\n",
			.specs = s_dart,
		},
		{
			.lang = language::Language.JAVA,
			.source = "import Single;\nimport com.example.util.*;\nimport static com.example.util.Util.helper;\n",
			.specs = s_java,
		},
		{
			.lang = language::Language.KOTLIN,
			.source = "import com.example.util.Util\nimport com.example.util.*\nimport com.example.util.`Util`\n",
			.specs = s_kotlin,
		},
		{
			.lang = language::Language.SCALA,
			.source = "import com.example.util.Util\nimport com.example.util.{A, B as C}\nimport com.example.util.*\nimport a.b.X, c.d.Y\n",
			.specs = s_scala,
		},
		{
			.lang = language::Language.C_SHARP,
			.source = "using Demo.Util;\nusing Alias = Demo.Util.Helper;\nusing global::Demo.Root;\nusing static Demo.Math;\n",
			.specs = s_csharp,
		},
	};

	for (usz i = 0; i < cases.len; i++) assert_extracted(cases[i]);
}