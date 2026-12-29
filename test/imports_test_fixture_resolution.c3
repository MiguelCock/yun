module yun::imports @test;

import std::collections::list;
import std::collections::map;
import std::io::path;
import raylib6::rl;
import tree_sitter;
import yun::language;
import yun::test_support;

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