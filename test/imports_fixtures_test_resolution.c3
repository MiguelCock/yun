module yun::imports;

import yun::language;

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