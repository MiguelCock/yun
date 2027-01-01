module yun::render @test;

import std::io::path;
import yun::render_workspace_helpers;
import yun::test_support;

fn void test_migrated_core_modules_have_no_direct_raylib_draw_calls()
{
	@pool()
	{
		assert(render_workspace_helpers::workspace_source_has_direct_raylib_draw("rl::draw_rectangle_rec(r, color);"));
		assert(render_workspace_helpers::workspace_source_has_direct_raylib_draw("rl::@mode2d(camera) { }"));
		assert(!render_workspace_helpers::workspace_source_has_direct_raylib_draw(
			"render::render_workspace_rect(r, color);"
		));
		String[] directories = {
			"src/canvas",
			"src/project",
			"src/card",
			"src/imports",
			"src/editor",
			"src/mods",
			"src/style",
		};
		for (usz d = 0; d < directories.len; d++)
		{
			Path dir       = (Path)directories[d];
			PathList? list = path::ls(tmem, dir, no_dirs: true, recursive: true, relative: false);
			if (try entries = list)
			{
				if (entries.len() == 0) test_support::fail(
					string::format(tmem, "no source files found in %s", directories[d])
				);
				bool scanned = false;
				for (sz i = 0; i < entries.len(); i++)
				{
					String file = (String)entries[i];
					if (!file.ends_with(".c3")) continue;
					scanned = true;
					String source = (String)test_support::read_file(tmem, (Path)file);
					if (render_workspace_helpers::workspace_source_has_direct_raylib_draw(source))
					{
						test_support::fail(string::format(tmem, "direct raylib draw call remains in %s", file));
					}
				}
				if (!scanned) test_support::fail(string::format(tmem, "no C3 files scanned in %s", directories[d]));
			}
			else
			{
				test_support::fail(string::format(tmem, "unable to list %s", directories[d]));
			}
		}
		String[] source_files = {
			"src/minimap.c3",
			"src/app/draw.c3",
			"src/app/settings_fonts.c3",
		};
		for (usz i = 0; i < source_files.len; i++)
		{
			String source = (String)test_support::read_file(tmem, (Path)source_files[i]);
			if (source.len == 0) test_support::fail(string::format(tmem, "source file is empty: %s", source_files[i]));
			if (render_workspace_helpers::workspace_source_has_direct_raylib_draw(source))
			{
				test_support::fail(string::format(tmem, "direct raylib draw call remains in %s", source_files[i]));
			}
		}
	};
}