module yun::imports;

import std::collections::list;
import std::collections::map;
import std::thread;
import std::io::path;
import raylib6::rl;
import tree_sitter;
import yun::language;
import yun::project;
import yun::test_support;

struct ImportLangFixture
{
	String path;
	String content;
}

const ImportLangFixture[] IMPORT_LANG_FILES = { // C / C++
	{ "c/src/main.c", "#include \"./util.h\"\n" },
	{ "c/src/util.h", "" },
	{ "cpp/sub/main.cpp", "#include \"../include/util.h\"\n" },
	{ "cpp/include/util.h", "" }, // Zig
	{ "zig/src/main.zig", "const foo = @import(\"../foo.zig\");\nconst data = @embedFile(\"data.txt\");\n" },
	{ "zig/foo.zig", "pub const x = 1;\n" },
	{ "zig/data.txt", "payload\n" }, // Odin
	{ "odin/sub/main.odin", "package sub\nimport \"../shared\"\nimport \"../util\"\nimport \"core:fmt\"\n" },
	{ "odin/shared/shared.odin", "package shared\n" },
	{ "odin/util/util.odin", "package util\n" },
	{ "odin/util/extra.odin", "package util\n" }, // V
	{ "v/main.v", "module main\nimport plain\nimport my.util\n" },
	{ "v/plain/plain.v", "module plain\n" },
	{ "v/my/util/util.v", "module util\n" }, // Nim
	{ "nim/sub/main.nim", "import ../util\n" },
	{ "nim/util.nim", "proc x() = discard\n" },
	{ "nim/main.nim", "import util, extra\n" },
	{ "nim/extra.nim", "proc y() = discard\n" }, // Rust
	{ "rust/Cargo.toml", "[package]\nname = \"demo\"\nversion = \"0.1.0\"\n" },
	{ "rust/src/main.rs", "mod foo;\nmod inline {}\nuse crate::{foo, bar};\n" },
	{ "rust/src/foo.rs", "" },
	{ "rust/src/bar.rs", "" },
	{ "rust/src/outer.rs", "mod inner;\nuse super::sibling::Thing;\nuse crate::bar::Baz;\n" },
	{ "rust/src/outer/inner.rs", "" },
	{ "rust/src/sibling.rs", "" },
	{ "rust/src/inline.rs", "" }, // Go
	{ "go/go.mod", "module example.com/demo\n\ngo 1.21\n" },
	{ "go/main.go", "package main\nfunc main() {}\n" },
	{ "go/rawpkg/raw.go", "package rawpkg\n" },
	{ "go/rawpkg/extra.go", "package rawpkg\n" },
	{ "go/rawuse/main.go", "package main\nimport _ `example.com/demo/rawpkg`\n" },
	{ "go/cmd/run.go", "package main\nimport \"example.com/demo\"\n" },
	{ "go/baduse/main.go", "package main\nimport \"example.com/demoevil/pkg\"\n" },
	{ "go/evil/pkg/x.go", "package pkg\n" }, // Python
	{ "py/pkg/__init__.py", "" },
	{ "py/pkg/util.py", "" },
	{ "py/pkg/helper.py", "" },
	{ "py/pkg/main.py", "from . import helper\n" },
	{ "py/pkg/other.py", "from .pkg2 import y\n" },
	{ "py/pkg/pkg2/__init__.py", "" },
	{ "py/pkg/pkg2/y.py", "" },
	{ "py/main.py", "import pkg.util\n" }, // JavaScript
	{
		"js/main.js",
		"import a from './shared/a.js'\nimport c from './sub/c'\nexport { b } from './sub/b.js'\nconst d = import('./shared/d.js')\n"
	},
	{ "js/sub/up.js", "import a from '../shared/a.js'\n" },
	{ "js/shared/a.js", "" },
	{ "js/shared/d.js", "" },
	{ "js/sub/b.js", "" },
	{ "js/sub/c.js", "" }, // TypeScript / TSX
	{ "typescript/tsconfig.json", "{\"compilerOptions\":{\"baseUrl\":\"src\",\"paths\":{\"@lib/*\":[\"lib/*\"]}}}" },
	{
		"typescript/src/index.ts",
		"import { a } from '@lib/a'\nimport { comp } from '@lib/components'\nimport { y } from '../shared/y'\nimport { raw } from 'raw'\n"
	},
	{ "typescript/src/lib/a.ts", "" },
	{ "typescript/src/lib/components/index.ts", "" },
	{ "typescript/shared/y.ts", "" },
	{ "typescript/src/raw.ts", "" },
	{ "typescript/src/lazy.tsx", "const Lazy = import('./lib/a')\n" }, // CSS / SCSS / Sass / Less
	{ "css/sub/style.css", "@import \"./base.css\";\n@import url(\"reset.css\");\n@import \"../shared.css\";\n" },
	{ "css/sub/base.css", "" },
	{ "css/sub/reset.css", "" },
	{ "css/shared.css", "" },
	{
		"scss/main.scss",
		"@use \"src/corners\";\n@use \"sass:math\";\n@import url(\"reset.css\");\n@forward \"list\";\n"
	},
	{ "scss/src/_corners.scss", "" },
	{ "scss/reset.css", "" },
	{ "scss/list.scss", "" },
	{ "sass/main.sass", "@import plain\n@use \"theme\"\n" },
	{ "sass/plain.sass", "" },
	{ "sass/theme.sass", "" },
	{ "less/main.less", "@import (reference) \"theme.less\";\n@import (css) url(\"print.css\");\n" },
	{ "less/theme.less", "" },
	{ "less/print.css", "" }, // HTML
	{
		"html/sub/page.html",
		"<script src=plain.js></script>\n<SCRIPT SRC=\"app.js\"></SCRIPT>\n<link href=\"../shared/site.css\">\n<script src=\"/root.js\"></script>\n<a href=\"#top\">x</a>\n"
	},
	{ "html/sub/plain.js", "" },
	{ "html/sub/app.js", "" },
	{ "html/shared/site.css", "" },
	{ "root.js", "" }, // Lua
	{ "lua/main.lua", "require(\"a.b\")\ndofile(\"./data.lua\")\n" },
	{ "lua/a/b.lua", "" },
	{ "lua/data.lua", "" }, // PHP
	{ "php/composer.json", "{\n  \"autoload\": {\n    \"psr-4\": { \"App\\\\\": \"src/\" }\n  }\n}\n" },
	{
		"php/src/App.php",
		"<?php\nuse App\\Util\\Helper;\nuse Demo;\nuse App\\Util\\{ClassA, ClassB};\nrequire_once \"./inc_once.php\";\ninclude \"double.php\";\ninclude_once(\"./nested/inc.php\");\n"
	},
	{ "php/src/Util/Helper.php", "<?php\nnamespace App\\Util;\n" },
	{ "php/src/Util/ClassA.php", "<?php\nnamespace App\\Util;\n" },
	{ "php/src/Util/ClassB.php", "<?php\nnamespace App\\Util;\n" },
	{ "php/src/Demo.php", "<?php\n" },
	{ "php/src/inc_once.php", "<?php\n" },
	{ "php/src/double.php", "<?php\n" },
	{ "php/src/nested/inc.php", "<?php\n" }, // Ruby
	{ "ruby/sub/main.rb", "require_relative \"../lib/util\"\nrequire \"sub/mod.rb\"\n" },
	{ "ruby/lib/util.rb", "" },
	{ "ruby/sub/mod.rb", "" }, // R
	{ "r/sub/main.R", "source(\"../shared/s.R\")\n" },
	{ "r/shared/s.R", "" },
	{ "r/main.R", "source(\"./util.R\")\n" },
	{ "r/util.R", "" }, // Julia
	{ "julia/src/main.jl", "include(\"./inc.jl\")\nusing Foo.Bar\nusing .Local\n" },
	{ "julia/src/inc.jl", "" },
	{ "julia/src/Foo/Bar.jl", "" },
	{ "julia/src/Local.jl", "" }, // Bash
	{ "bash/main.sh", "source ./lib.sh\n. ./sub/util.sh\necho noise\n" },
	{ "bash/lib.sh", "" },
	{ "bash/sub/util.sh", "" }, // Haskell
	{ "haskell/demo.cabal", "name: demo\nversion: 0.1.0\nlibrary\n  hs-source-dirs: ./src, generated\n" },
	{ "haskell/src/Main.hs", "import Gen.Foo\nimport Lib.Bar\n" },
	{ "haskell/generated/Gen/Foo.hs", "" },
	{ "haskell/src/Lib/Bar.hs", "" }, // Erlang
	{
		"erlang/src/app.erl",
		"-module(app).\n-include(\"../include/app.hrl\").\n-include_lib(\"kernel/include/file.hrl\").\n"
	},
	{ "erlang/include/app.hrl", "" },
	{ "erlang/kernel/include/file.hrl", "" }, // Elixir
	{ "elixir/mix.exs", "defmodule Demo.MixProject do\nend\n" },
	{ "elixir/lib/app.ex", "defmodule Demo.App do\n  alias Demo.{Util, Other}\n  import Demo.Req\nend\n" },
	{ "elixir/lib/demo/util.ex", "" },
	{ "elixir/lib/demo/other.ex", "" },
	{ "elixir/lib/demo/req.ex", "" }, // Dart
	{ "dart/pubspec.yaml", "name: demo # comment\n" },
	{
		"dart/lib/main.dart",
		"import './src/util.dart';\nimport '../shared/x.dart';\nimport 'package:demo/src/util.dart';\nimport r'src/raw.dart';\nexport 'src/api.dart';\n"
	},
	{ "dart/lib/src/util.dart", "" },
	{ "dart/shared/x.dart", "" },
	{ "dart/lib/src/raw.dart", "" },
	{ "dart/lib/src/api.dart", "" }, // Java
	{
		"java/src/main/java/com/example/App.java",
		"package com.example;\nimport Single;\nimport com.example.util.*;\nimport static com.example.util.Util.helper;\n"
	},
	{ "java/src/main/java/Single.java", "" },
	{ "java/src/main/java/com/example/util/Util.java", "" },
	{ "java/src/main/java/com/example/util/Other.java", "" }, // Kotlin
	{
		"kotlin/src/main/kotlin/com/example/App.kt",
		"package com.example\nimport com.example.util.Util\nimport com.example.util.*\nimport com.example.util.`Util`\n"
	},
	{ "kotlin/src/main/kotlin/com/example/util/Util.kt", "" },
	{ "kotlin/src/main/kotlin/com/example/util/Other.kt", "" }, // Scala
	{
		"scala/src/main/scala/com/example/App.scala",
		"package com.example\nimport com.example.util.{A, B as C}\nimport com.example.util.*\n"
	},
	{ "scala/src/main/scala/com/example/util/A.scala", "" },
	{ "scala/src/main/scala/com/example/util/B.scala", "" }, // C#
	{
		"csharp/App.cs",
		"using Demo.Util;\nusing Demo.Util.Helper;\nusing Alias = Demo.Util.Helper;\nusing global::Demo.Root;\nusing Systematic.Tools;\n"
	},
	{ "csharp/Demo/Util/Helper.cs", "namespace Demo.Util { class Helper {} }\n" },
	{ "csharp/Demo/Root/Thing.cs", "namespace Demo.Root { class Thing {} }\n" },
	{ "csharp/Systematic/Tools/Tool.cs", "namespace Systematic.Tools { class Tool {} }\n" },
	{ "csharp/Alias.cs", "class Alias {}\n" }, // Shaders
	{ "glsl/src/main.glsl", "#include \"../common.glsl\"\n" },
	{ "glsl/common.glsl", "" },
	{ "hlsl/main.hlsl", "#include \"./mod.hlsl\"\n" },
	{ "hlsl/mod.hlsl", "" },
	{ "metal/sub/main.metal", "#include \"../common.h\"\n" },
	{ "metal/common.h", "" },
	{ "slang/sub/main.slang", "#include \"../common.slang\"\nimport \"./local.slang\";\n" },
	{ "slang/common.slang", "" },
	{ "slang/sub/local.slang", "" },
};

struct ImportResolveCase
{
	language::Language lang;
	String source;
	String specifier;
	String[] targets;
	bool unresolved;
}

fn void assert_resolution_case(ImportResolveCase c)
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "imports-lang-fixture");
		defer test_support::temp_dir_cleanup(&dir);
		foreach (ImportLangFixture file : IMPORT_LANG_FILES)
		{
			(void)dir.write_text(tmem, file.path, file.content);
		}
		String root        = (String)dir.path;
		String source_path = string::format(tmem, "%s/%s", root, c.source);
		String text        = (String)test_support::read_file(tmem, (Path)source_path);
		TSParser* parser   = import_parser_for(c.lang);
		TSQuery* query     = import_query_for(c.lang);
		assert(parser != null && query != null);
		List{ImportRef} refs;
		refs.init(tmem);
		String module_name = "";
		bool is_test       = false;
		extract_imports(tmem, parser, query, module_query_for(c.lang), text, &refs, &module_name, &is_test, c.lang);
		ImportRef ref = { };
		bool found    = false;
		for (sz r = 0; r < refs.len(); r++)
		{
			if (refs[r].specifier.compare_to(c.specifier) == 0)
			{
				ref = refs[r];
				found = true;
				break;
			}
		}
		assert(found, "resolution case source %s missing extracted specifier %s", c.source, c.specifier);

		HashMap{String, int} paths;
		paths.init(tmem);
		RLFilePathList fl = rl::load_directory_files_ex(root.zstr_tcopy(), "".zstr_tcopy(), true);
		for (uint f = 0; f < fl.count; f++) paths.set(fl.paths[f].str_view().copy(tmem), (int)f);
		rl::unload_directory_files(fl);

		String module_root = find_module_root(tmem, root, source_path, c.lang);
		ImportContext ctx;
		context_build(&ctx, tmem, module_root);
		List{String} roots;
		roots.init(tmem);
		roots_for(tmem, ctx.root, source_path, &roots);
		List{String} targets;
		targets.init(tmem);
		CardImports[1] files;
		bool ok = resolve_import(
			&ctx,
			roots.entries[0:roots.len()],
			&paths,
			files[0:0],
			tmem,
			source_path,
			ref.specifier,
			ref.kind,
			ref.angled,
			&targets
		);
		if (c.unresolved)
		{
			assert(!ok
				&& targets.len()
					== 0, "expected unresolved %s in %s but got %d targets", c.specifier, c.source, (long)targets.len());
		}
		else
		{
			assert(ok, "expected resolved %s in %s (kind=%s)", c.specifier, c.source, ref.kind);
			assert(targets.len()
				== c.targets.len, "%s -> %s expected %d targets, got %d", c.source, c.specifier, (long)c.targets.len, (long)targets.len());
			for (usz e = 0; e < c.targets.len; e++)
			{
				String want  = string::format(tmem, "%s/%s", root, c.targets[e]);
				bool matched = false;
				for (sz t = 0; t < targets.len(); t++)
				{
					if (targets[t].compare_to(want) == 0)
					{
						matched = true;
						break;
					}
				}
				assert(matched, "%s -> %s missing target %s", c.source, c.specifier, c.targets[e]);
			}
		}
		for (sz r = 0; r < refs.len(); r++)
		{
			if (refs[r].specifier.len) refs[r].specifier.free(tmem);
			if (refs[r].kind.len) refs[r].kind.free(tmem);
		}
		refs.free();
		paths.free();
		roots.free();
		targets.free();
		context_destroy(&ctx);
	};
}

fn void test_language_import_resolution_cases() @test
{
	String[] t1      = { "c/src/util.h" };
	String[] t2      = { "cpp/include/util.h" };
	String[] t3      = { "zig/foo.zig" };
	String[] t4      = { "odin/shared/shared.odin" };
	String[] t5      = { "odin/util/util.odin", "odin/util/extra.odin" };
	String[] t6      = { "v/plain/plain.v" };
	String[] t7      = { "v/my/util/util.v" };
	String[] t8      = { "nim/util.nim" };
	String[] t9      = { "nim/util.nim", "nim/extra.nim" };
	String[] t_extra = { "nim/extra.nim" };
	String[] t10     = { "rust/src/foo.rs" };
	String[] t11     = { "rust/src/bar.rs" };
	String[] t12     = { "rust/src/outer/inner.rs" };
	String[] t13     = { "rust/src/sibling.rs" };
	String[] t14     = { "go/rawpkg/raw.go", "go/rawpkg/extra.go" };
	String[] t15     = { "go/main.go" };
	String[] t16     = { "py/pkg/util.py" };
	String[] t17     = { "py/pkg/helper.py" };
	String[] t18     = { "py/pkg/pkg2/__init__.py" };
	String[] t19     = { "js/shared/a.js" };
	String[] t20     = { "js/sub/b.js" };
	String[] t21     = { "js/sub/c.js" };
	String[] t22     = { "js/shared/d.js" };
	String[] t23     = { "typescript/src/lib/a.ts" };
	String[] t24     = { "typescript/src/lib/components/index.ts" };
	String[] t25     = { "typescript/shared/y.ts" };
	String[] t26     = { "typescript/src/raw.ts" };
	String[] t27     = { "typescript/src/lazy.tsx" };
	String[] t28     = { "css/sub/base.css" };
	String[] t29     = { "css/sub/reset.css" };
	String[] t30     = { "css/shared.css" };
	String[] t31     = { "scss/src/_corners.scss" };
	String[] t32     = { "scss/reset.css" };
	String[] t33     = { "scss/list.scss" };
	String[] t34     = { "sass/plain.sass" };
	String[] t35     = { "sass/theme.sass" };
	String[] t36     = { "less/theme.less" };
	String[] t37     = { "less/print.css" };
	String[] t38     = { "html/sub/plain.js" };
	String[] t39     = { "html/sub/app.js" };
	String[] t40     = { "html/shared/site.css" };
	String[] t41     = { "root.js" };
	String[] t42     = { "lua/a/b.lua" };
	String[] t43     = { "lua/data.lua" };
	String[] t44     = { "php/src/Util/Helper.php" };
	String[] t45     = { "php/src/Demo.php" };
	String[] t46     = { "php/src/Util/ClassA.php" };
	String[] t47     = { "php/src/Util/ClassB.php" };
	String[] t48     = { "php/src/inc_once.php" };
	String[] t49     = { "php/src/double.php" };
	String[] t50     = { "php/src/nested/inc.php" };
	String[] t51     = { "ruby/lib/util.rb" };
	String[] t52     = { "ruby/sub/mod.rb" };
	String[] t53     = { "r/shared/s.R" };
	String[] t54     = { "r/util.R" };
	String[] t55     = { "julia/src/inc.jl" };
	String[] t56     = { "julia/src/Foo/Bar.jl" };
	String[] t57     = { "julia/src/Local.jl" };
	String[] t58     = { "bash/lib.sh" };
	String[] t59     = { "bash/sub/util.sh" };
	String[] t60     = { "haskell/generated/Gen/Foo.hs" };
	String[] t61     = { "haskell/src/Lib/Bar.hs" };
	String[] t62     = { "erlang/include/app.hrl" };
	String[] t63     = { "elixir/lib/demo/util.ex" };
	String[] t64     = { "elixir/lib/demo/other.ex" };
	String[] t65     = { "elixir/lib/demo/req.ex" };
	String[] t66     = { "dart/lib/src/util.dart" };
	String[] t67     = { "dart/shared/x.dart" };
	String[] t68     = { "dart/lib/src/raw.dart" };
	String[] t69     = { "dart/lib/src/api.dart" };
	String[] t70     = { "java/src/main/java/Single.java" };
	String[] t71 = {
		"java/src/main/java/com/example/util/Util.java",
		"java/src/main/java/com/example/util/Other.java"
	};
	String[] t72 = { "java/src/main/java/com/example/util/Util.java" };
	String[] t73 = { "kotlin/src/main/kotlin/com/example/util/Util.kt" };
	String[] t74 = {
		"kotlin/src/main/kotlin/com/example/util/Util.kt",
		"kotlin/src/main/kotlin/com/example/util/Other.kt"
	};
	String[] t75 = { "scala/src/main/scala/com/example/util/A.scala" };
	String[] t76 = { "scala/src/main/scala/com/example/util/B.scala" };
	String[] t77 = { "scala/src/main/scala/com/example/util/A.scala", "scala/src/main/scala/com/example/util/B.scala" };

	String[] t78  = { "csharp/Demo/Util/Helper.cs" };
	String[] t79  = { "csharp/Demo/Root/Thing.cs" };
	String[] t80  = { "csharp/Systematic/Tools/Tool.cs" };
	String[] t81  = { "glsl/common.glsl" };
	String[] t82  = { "hlsl/mod.hlsl" };
	String[] t83  = { "metal/common.h" };
	String[] t84  = { "slang/common.slang" };
	String[] t85  = { "slang/sub/local.slang" };
	String[] none = { };

	ImportResolveCase[] cases = {
		{ .lang = language::Language.C, .source = "c/src/main.c", .specifier = "./util.h", .targets = t1 },
		{
			.lang = language::Language.CPP,
			.source = "cpp/sub/main.cpp",
			.specifier = "../include/util.h",
			.targets = t2
		},
		{ .lang = language::Language.ZIG, .source = "zig/src/main.zig", .specifier = "../foo.zig", .targets = t3 },
		{ .lang = language::Language.ODIN, .source = "odin/sub/main.odin", .specifier = "../shared", .targets = t4 },
		{ .lang = language::Language.ODIN, .source = "odin/sub/main.odin", .specifier = "../util", .targets = t5 },
		{
			.lang = language::Language.ODIN,
			.source = "odin/sub/main.odin",
			.specifier = "core:fmt",
			.targets = none,
			.unresolved = true
		},
		{ .lang = language::Language.V, .source = "v/main.v", .specifier = "plain", .targets = t6 },
		{ .lang = language::Language.V, .source = "v/main.v", .specifier = "my.util", .targets = t7 },
		{ .lang = language::Language.NIM, .source = "nim/sub/main.nim", .specifier = "../util", .targets = t8 },
		{ .lang = language::Language.NIM, .source = "nim/main.nim", .specifier = "util", .targets = t8 },
		{ .lang = language::Language.NIM, .source = "nim/main.nim", .specifier = "extra", .targets = t_extra },
		{ .lang = language::Language.RUST, .source = "rust/src/main.rs", .specifier = "foo", .targets = t10 },
		{ .lang = language::Language.RUST, .source = "rust/src/main.rs", .specifier = "crate::foo", .targets = t10 },
		{ .lang = language::Language.RUST, .source = "rust/src/main.rs", .specifier = "crate::bar", .targets = t11 },
		{
			.lang = language::Language.RUST,
			.source = "rust/src/outer.rs",
			.specifier = "crate::bar::Baz",
			.targets = t11
		},
		{
			.lang = language::Language.RUST,
			.source = "rust/src/outer.rs",
			.specifier = "super::sibling::Thing",
			.targets = t13
		},
		{
			.lang = language::Language.GO,
			.source = "go/rawuse/main.go",
			.specifier = "example.com/demo/rawpkg",
			.targets = t14
		},
		{ .lang = language::Language.GO, .source = "go/cmd/run.go", .specifier = "example.com/demo", .targets = t15 },
		{
			.lang = language::Language.GO,
			.source = "go/baduse/main.go",
			.specifier = "example.com/demoevil/pkg",
			.targets = none,
			.unresolved = true
		},
		{ .lang = language::Language.PYTHON, .source = "py/main.py", .specifier = "pkg.util", .targets = t16 },
		{ .lang = language::Language.PYTHON, .source = "py/pkg/main.py", .specifier = ".helper", .targets = t17 },
		{ .lang = language::Language.PYTHON, .source = "py/pkg/other.py", .specifier = ".pkg2", .targets = t18 },
		{
			.lang = language::Language.JAVASCRIPT,
			.source = "js/sub/up.js",
			.specifier = "../shared/a.js",
			.targets = t19
		},
		{ .lang = language::Language.JAVASCRIPT, .source = "js/main.js", .specifier = "./sub/b.js", .targets = t20 },
		{ .lang = language::Language.JAVASCRIPT, .source = "js/main.js", .specifier = "./sub/c", .targets = t21 },
		{
			.lang = language::Language.JAVASCRIPT,
			.source = "js/main.js",
			.specifier = "./shared/d.js",
			.targets = t22
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.source = "typescript/src/index.ts",
			.specifier = "@lib/a",
			.targets = t23
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.source = "typescript/src/index.ts",
			.specifier = "@lib/components",
			.targets = t24
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.source = "typescript/src/index.ts",
			.specifier = "../shared/y",
			.targets = t25
		},
		{
			.lang = language::Language.TYPESCRIPT,
			.source = "typescript/src/index.ts",
			.specifier = "raw",
			.targets = t26
		},
		{
			.lang = language::Language.TSX,
			.source = "typescript/src/lazy.tsx",
			.specifier = "./lib/a",
			.targets = t23
		},
		{ .lang = language::Language.CSS, .source = "css/sub/style.css", .specifier = "./base.css", .targets = t28 },
		{ .lang = language::Language.CSS, .source = "css/sub/style.css", .specifier = "reset.css", .targets = t29 },
		{
			.lang = language::Language.CSS,
			.source = "css/sub/style.css",
			.specifier = "../shared.css",
			.targets = t30
		},
		{ .lang = language::Language.SCSS, .source = "scss/main.scss", .specifier = "src/corners", .targets = t31 },
		{
			.lang = language::Language.SCSS,
			.source = "scss/main.scss",
			.specifier = "sass:math",
			.targets = none,
			.unresolved = true
		},
		{ .lang = language::Language.SCSS, .source = "scss/main.scss", .specifier = "reset.css", .targets = t32 },
		{ .lang = language::Language.SCSS, .source = "scss/main.scss", .specifier = "list", .targets = t33 },
		{ .lang = language::Language.SASS, .source = "sass/main.sass", .specifier = "plain", .targets = t34 },
		{ .lang = language::Language.SASS, .source = "sass/main.sass", .specifier = "theme", .targets = t35 },
		{ .lang = language::Language.LESS, .source = "less/main.less", .specifier = "theme.less", .targets = t36 },
		{ .lang = language::Language.LESS, .source = "less/main.less", .specifier = "print.css", .targets = t37 },
		{ .lang = language::Language.HTML, .source = "html/sub/page.html", .specifier = "plain.js", .targets = t38 },
		{ .lang = language::Language.HTML, .source = "html/sub/page.html", .specifier = "app.js", .targets = t39 },
		{
			.lang = language::Language.HTML,
			.source = "html/sub/page.html",
			.specifier = "../shared/site.css",
			.targets = t40
		},
		{ .lang = language::Language.HTML, .source = "html/sub/page.html", .specifier = "/root.js", .targets = t41 },
		{ .lang = language::Language.LUA, .source = "lua/main.lua", .specifier = "a.b", .targets = t42 },
		{ .lang = language::Language.LUA, .source = "lua/main.lua", .specifier = "./data.lua", .targets = t43 },
		{
			.lang = language::Language.PHP,
			.source = "php/src/App.php",
			.specifier = "App\\Util\\Helper",
			.targets = t44
		},
		{ .lang = language::Language.PHP, .source = "php/src/App.php", .specifier = "Demo", .targets = t45 },
		{
			.lang = language::Language.PHP,
			.source = "php/src/App.php",
			.specifier = "App\\Util\\ClassA",
			.targets = t46
		},
		{
			.lang = language::Language.PHP,
			.source = "php/src/App.php",
			.specifier = "App\\Util\\ClassB",
			.targets = t47
		},
		{ .lang = language::Language.PHP, .source = "php/src/App.php", .specifier = "./inc_once.php", .targets = t48 },
		{ .lang = language::Language.PHP, .source = "php/src/App.php", .specifier = "double.php", .targets = t49 },
		{
			.lang = language::Language.PHP,
			.source = "php/src/App.php",
			.specifier = "./nested/inc.php",
			.targets = t50
		},
		{ .lang = language::Language.RUBY, .source = "ruby/sub/main.rb", .specifier = "../lib/util", .targets = t51 },
		{ .lang = language::Language.RUBY, .source = "ruby/sub/main.rb", .specifier = "sub/mod.rb", .targets = t52 },
		{ .lang = language::Language.R, .source = "r/sub/main.R", .specifier = "../shared/s.R", .targets = t53 },
		{ .lang = language::Language.R, .source = "r/main.R", .specifier = "./util.R", .targets = t54 },
		{ .lang = language::Language.JULIA, .source = "julia/src/main.jl", .specifier = "./inc.jl", .targets = t55 },
		{ .lang = language::Language.JULIA, .source = "julia/src/main.jl", .specifier = "Foo.Bar", .targets = t56 },
		{ .lang = language::Language.JULIA, .source = "julia/src/main.jl", .specifier = ".Local", .targets = t57 },
		{ .lang = language::Language.BASH, .source = "bash/main.sh", .specifier = "./lib.sh", .targets = t58 },
		{ .lang = language::Language.BASH, .source = "bash/main.sh", .specifier = "./sub/util.sh", .targets = t59 },
		{
			.lang = language::Language.HASKELL,
			.source = "haskell/src/Main.hs",
			.specifier = "Gen.Foo",
			.targets = t60
		},
		{
			.lang = language::Language.HASKELL,
			.source = "haskell/src/Main.hs",
			.specifier = "Lib.Bar",
			.targets = t61
		},
		{
			.lang = language::Language.ERLANG,
			.source = "erlang/src/app.erl",
			.specifier = "../include/app.hrl",
			.targets = t62
		},
		{
			.lang = language::Language.ERLANG,
			.source = "erlang/src/app.erl",
			.specifier = "kernel/include/file.hrl",
			.targets = none,
			.unresolved = true
		},
		{ .lang = language::Language.ELIXIR, .source = "elixir/lib/app.ex", .specifier = "Demo.Util", .targets = t63 },
		{
			.lang = language::Language.ELIXIR,
			.source = "elixir/lib/app.ex",
			.specifier = "Demo.Other",
			.targets = t64
		},
		{ .lang = language::Language.ELIXIR, .source = "elixir/lib/app.ex", .specifier = "Demo.Req", .targets = t65 },
		{
			.lang = language::Language.DART,
			.source = "dart/lib/main.dart",
			.specifier = "./src/util.dart",
			.targets = t66
		},
		{
			.lang = language::Language.DART,
			.source = "dart/lib/main.dart",
			.specifier = "../shared/x.dart",
			.targets = t67
		},
		{
			.lang = language::Language.DART,
			.source = "dart/lib/main.dart",
			.specifier = "package:demo/src/util.dart",
			.targets = t66
		},
		{
			.lang = language::Language.DART,
			.source = "dart/lib/main.dart",
			.specifier = "src/raw.dart",
			.targets = t68
		},
		{
			.lang = language::Language.DART,
			.source = "dart/lib/main.dart",
			.specifier = "src/api.dart",
			.targets = t69
		},
		{
			.lang = language::Language.JAVA,
			.source = "java/src/main/java/com/example/App.java",
			.specifier = "Single",
			.targets = t70
		},
		{
			.lang = language::Language.JAVA,
			.source = "java/src/main/java/com/example/App.java",
			.specifier = "com.example.util",
			.targets = t71
		},
		{
			.lang = language::Language.JAVA,
			.source = "java/src/main/java/com/example/App.java",
			.specifier = "com.example.util.Util.helper",
			.targets = t72
		},
		{
			.lang = language::Language.KOTLIN,
			.source = "kotlin/src/main/kotlin/com/example/App.kt",
			.specifier = "com.example.util.Util",
			.targets = t73
		},
		{
			.lang = language::Language.KOTLIN,
			.source = "kotlin/src/main/kotlin/com/example/App.kt",
			.specifier = "com.example.util",
			.targets = t74
		},
		{
			.lang = language::Language.KOTLIN,
			.source = "kotlin/src/main/kotlin/com/example/App.kt",
			.specifier = "com.example.util.`Util`",
			.targets = t73
		},
		{
			.lang = language::Language.SCALA,
			.source = "scala/src/main/scala/com/example/App.scala",
			.specifier = "com.example.util.A",
			.targets = t75
		},
		{
			.lang = language::Language.SCALA,
			.source = "scala/src/main/scala/com/example/App.scala",
			.specifier = "com.example.util.B",
			.targets = t76
		},
		{
			.lang = language::Language.SCALA,
			.source = "scala/src/main/scala/com/example/App.scala",
			.specifier = "com.example.util",
			.targets = t77
		},
		{ .lang = language::Language.C_SHARP, .source = "csharp/App.cs", .specifier = "Demo.Util", .targets = t78 },
		{
			.lang = language::Language.C_SHARP,
			.source = "csharp/App.cs",
			.specifier = "Demo.Util.Helper",
			.targets = t78
		},
		{
			.lang = language::Language.C_SHARP,
			.source = "csharp/App.cs",
			.specifier = "global::Demo.Root",
			.targets = t79
		},
		{
			.lang = language::Language.C_SHARP,
			.source = "csharp/App.cs",
			.specifier = "Systematic.Tools",
			.targets = t80
		},
		{
			.lang = language::Language.GLSL,
			.source = "glsl/src/main.glsl",
			.specifier = "../common.glsl",
			.targets = t81
		},
		{ .lang = language::Language.HLSL, .source = "hlsl/main.hlsl", .specifier = "./mod.hlsl", .targets = t82 },
		{
			.lang = language::Language.METAL,
			.source = "metal/sub/main.metal",
			.specifier = "../common.h",
			.targets = t83
		},
		{
			.lang = language::Language.SLANG,
			.source = "slang/sub/main.slang",
			.specifier = "../common.slang",
			.targets = t84
		},
		{
			.lang = language::Language.SLANG,
			.source = "slang/sub/main.slang",
			.specifier = "./local.slang",
			.targets = t85
		},
	};

	for (usz i = 0; i < cases.len; i++) assert_resolution_case(cases[i]);
}

fn void test_import_full_pipeline_finds_c3_odin_and_js_edges() @test
{
	@pool()
	{
		defer shutdown_queries();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "imports-full-pipeline");
		defer test_support::temp_dir_cleanup(&tmp);
		Path c3_app      = tmp.write_text(tmem, "c3/app.c3", "module app;\nimport app::util;\n");
		Path c3_util     = tmp.write_text(tmem, "c3/util.c3", "module app::util;\n");
		Path odin_main   = tmp.write_text(tmem, "odin/main.odin", "package main\nimport \"shared\"\n");
		Path odin_shared = tmp.write_text(tmem, "odin/shared/shared.odin", "package shared\n");
		Path odin_extra  = tmp.write_text(tmem, "odin/shared/extra.odin", "package shared\n");
		Path js_a        = tmp.write_text(tmem, "js/a.js", "import './b.js';\n");
		Path js_b        = tmp.write_text(tmem, "js/b.js", "");

		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int app_idx    = p.append_card((String)c3_app, { 0.0f, 0.0f });
		int util_idx   = p.append_card((String)c3_util, { 0.0f, 0.0f });
		int odin_idx   = p.append_card((String)odin_main, { 0.0f, 0.0f });
		int shared_idx = p.append_card((String)odin_shared, { 0.0f, 0.0f });
		int extra_idx  = p.append_card((String)odin_extra, { 0.0f, 0.0f });
		int js_a_idx   = p.append_card((String)js_a, { 0.0f, 0.0f });
		int js_b_idx   = p.append_card((String)js_b, { 0.0f, 0.0f });
		p.cards[app_idx].rect = { .x = 0.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[util_idx].rect = { .x = 300.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[odin_idx].rect = { .x = 600.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[shared_idx].rect = { .x = 900.0f, .y = 0.0f, .width = 240.0f, .height = 160.0f };
		p.cards[extra_idx].rect = { .x = 900.0f, .y = 200.0f, .width = 240.0f, .height = 160.0f };
		p.cards[js_a_idx].rect = { .x = 0.0f, .y = 300.0f, .width = 240.0f, .height = 160.0f };
		p.cards[js_b_idx].rect = { .x = 300.0f, .y = 300.0f, .width = 240.0f, .height = 160.0f };
		p.invalidate_bounds();

		ImportIndex index;
		index.init(mem);
		defer index.destroy();
		index.start_scan(&p);
		for (int i = 0; i < 1000 && (index.scanning || index.received < index.pending); i++)
		{
			(void)thread::sleep_ms(2);
			index.pump(&p);
		}
		index.pump(&p);
		assert(!index.scanning);
		assert(index.received >= index.pending);
		index.ensure_edges(&p);
		assert(index.edges.len() == 4);

		bool c3_edge          = false;
		bool odin_shared_edge = false;
		bool odin_extra_edge  = false;
		bool js_edge          = false;
		for (sz i = 0; i < index.edges.len(); i++)
		{
			ImportEdge e = index.edges[i];
			if (e.source_card == app_idx && e.target_card == util_idx) c3_edge = true;
			if (e.source_card == odin_idx && e.target_card == shared_idx) odin_shared_edge = true;
			if (e.source_card == odin_idx && e.target_card == extra_idx) odin_extra_edge = true;
			if (e.source_card == js_a_idx && e.target_card == js_b_idx) js_edge = true;
		}
		assert(c3_edge, "missing C3 import edge");
		assert(odin_shared_edge && odin_extra_edge, "missing Odin package import edges");
		assert(js_edge, "missing JS import edge");
	};
}