module yun @test;

import std::io::path;
import yun::test_support;

fn void test_visual_clear_output_removes_stale_artifacts()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "visual-suite-output");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir            = tmp.path;
		Path stale_png      = tmp.write_text(tmem, "canvas.png", "stale");
		Path stale_manifest = tmp.write_text(tmem, "manifest.json", "{}");
		Path stale_snapshot = tmp.write_text(tmem, "snapshots/canvas.json", "{}");
		Path stale_extra    = tmp.write_text(tmem, "extra.txt", "x");
		assert(visual_clear_output((String)dir));
		assert(path::is_dir(dir));
		assert(!path::exists(stale_png));
		assert(!path::exists(stale_manifest));
		assert(!path::exists(stale_snapshot));
		assert(!path::exists(stale_extra));
		assert(!path::exists(tmp.child(tmem, "snapshots")));
		assert(visual_clear_output((String)tmp.child(tmem, "missing-output")));
		Path file = tmp.write_text(tmem, "not-a-dir", "x");
		assert(!visual_clear_output((String)file));
	};
}

fn void test_visual_helpers()
{
	@pool()
	{
		assert(visual_string_count("$ printf\nYun terminal ready\n$ ", "$") == 2);
		assert(visual_string_count("no prompt", "$") == 0);
		assert(visual_string_count("abc", "") == 0);
		assert(visual_join_path(tmem, "out", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_join_path(tmem, "out/", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_shot_path(tmem, "out", "canvas").compare_to("out/canvas.png") == 0);
		assert(visual_join_path(tmem, ".yun/visual-out", "x").ends_with("/x"));
	};
}