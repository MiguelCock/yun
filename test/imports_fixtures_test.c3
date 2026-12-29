module yun::imports;

import std::collections::list;
import std::collections::map;
import std::io::path;
import raylib6::rl;
import tree_sitter;
import yun::language;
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
		String source_path = (String)dir.child(tmem, c.source);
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
				String want  = (String)dir.child(tmem, c.targets[e]);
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