module yun::icons @test;

import std::io::path;
import yun::render;
import yun::test_support;

fn void test_render_icon_cache_eviction_and_active_frame_group_clear()
{
	render::render_shutdown();
	defer render::render_shutdown();
	RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	icons::init(mem);
	defer icons::shutdown();
	@pool()
	{
		String[3] theme_names = { "codicons", "material", "vscode" };
		String[96] groups;
		String[96] names;
		int count             = 0;
		for (int g = 0; g < 3 && count < 65; g++)
		{
			Path dir       = (Path)string::format(tmem, "assets/icons/%s", theme_names[g]);
			PathList? list = path::ls(tmem, dir, no_dirs: true, mask: "*.png", relative: true);
			if (try entries = list)
			{
				for (sz i = 0; i < entries.len() && count < 65; i++)
				{
					String name = (String)entries[i];
					if (!name.ends_with(".png")) continue;
					groups[count] = theme_names[g];
					names[count] = name[0:name.len - 4];
					count++;
				}
			}
		}
		assert(count >= 65);
		for (int i = 0; i < MAX_RENDER_ICONS; i++)
		{
			if (!render_icon_prepare(groups[i], names[i]))
			{
				test_support::fail(string::format(tmem, "icon %d %s/%s", (long)i, groups[i], names[i]));
			}
		}
		RenderIconEntry* oldest = render_icon_find(groups[0], names[0]);
		assert(oldest != null);
		RenderTexture evicted_handle = oldest.texture;
		assert(render::render_texture_live(evicted_handle));
		assert(render_icon_prepare(groups[64], names[64]));
		assert(render_icon_find(groups[64], names[64]) != null);
		assert(render_icon_find(groups[0], names[0]) == null);
		assert(!render::render_texture_live(evicted_handle));
		int active = 0;
		for (int i = 0; i < MAX_RENDER_ICONS; i++)
		{
			if (g_render_icons[i].active) active++;
		}
		assert(active == MAX_RENDER_ICONS);

		assert(render_icon_prepare("codicons", "preview"));
		RenderIconEntry* preview = render_icon_find("codicons", "preview");
		assert(preview != null && preview.texture != 0);
		RenderTexture preview_handle = preview.texture;
		assert(render::render_begin_frame({ 0, 0, 0, 255 }, &error));
		render_icon_cache_clear_group("codicons");
		assert(render_icon_find("codicons", "preview") == null);
		assert(g_pending_icon_destroy_count > 0);
		assert(render::render_texture_live(preview_handle));
		assert(render::render_end_frame(&error));
		assert(render::render_texture_live(preview_handle));
		render_icon_cache_flush_pending();
		assert(g_pending_icon_destroy_count == 0);
		assert(!render::render_texture_live(preview_handle));

		assert(render_icon_prepare("codicons", "preview"));
		RenderIconEntry* immediate = render_icon_find("codicons", "preview");
		assert(immediate != null);
		RenderTexture immediate_handle = immediate.texture;
		render_icon_cache_clear_group("codicons");
		assert(!render::render_texture_live(immediate_handle));
	};
}