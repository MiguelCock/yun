module yun::imports @test;

import std::collections::list;
import std::collections::map;
import std::io::path;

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