module yun::skin @test;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::io::path;
import yun::image;
import yun::settings;
import yun::test_support;

const usz MB = 1024 * 1024;

macro void push_synthetic_asset(String path, int width, int height, int frame_count, int refs, ulong last_used)
{
	Asset entry;
	entry.path = path.copy(g_allocator);
	entry.frames.init(g_allocator);
	entry.source_frames = frame_count;
	entry.loaded_limit = frame_count;
	entry.frame_width = width;
	entry.frame_height = height;
	entry.last_used = last_used;
	entry.refs = refs;
	entry.attempted = true;
	entry.ok = frame_count > 0;
	for (int f = 0; f < frame_count; f++)
	{
		RLTexture2D tex = {
			.id = (uint)(f + 1),
			.width = width,
			.height = height,
			.mipmaps = 1,
			.format = rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8,
		};
		usz bytes = image::texture_memory_bytes(width, height);
		entry.frames.push(tex);
		entry.texture_bytes += bytes;
		g_asset_texture_bytes += bytes;
	}
	g_assets.push(entry);
}

macro bool asset_present(String path)
{
	Asset* found = find_asset(path);
	return found != null;
}

fn void test_texture_memory_budget_accounting()
{
	assert(image::texture_memory_bytes(0, 10) == 0);
	assert(image::texture_memory_bytes(10, 0) == 0);
	assert(image::texture_memory_bytes(-1, 5) == 0);
	assert(image::texture_memory_bytes(2, 2) == 16);
	assert(image::texture_memory_bytes(1024, 1024) == 4 * MB);

	assert(TEXTURE_BUDGET_BYTES == 128 * MB);
	assert(texture_budget_for_assets(0) == TEXTURE_BUDGET_BYTES);
	assert(texture_budget_for_assets(1) == TEXTURE_BUDGET_BYTES);
	assert(texture_budget_for_assets(2) == TEXTURE_BUDGET_BYTES / 2);
	assert(texture_budget_for_assets(14) * 14 <= TEXTURE_BUDGET_BYTES);
	assert(texture_budget_for_assets(14) <= texture_budget_for_assets(2));

	assert(frames_memory_bytes(1024, 1024, 0) == 0);
	assert(frames_memory_bytes(1024, 1024, 32) == TEXTURE_BUDGET_BYTES);
	assert(frame_limit_for_budget(1024, 1024, 120, TEXTURE_BUDGET_BYTES) == 32);
	assert(frame_limit_for_budget(1024, 1024, 120, TEXTURE_BUDGET_BYTES / 4) == 8);
	assert(frame_limit_for_budget(1024, 1024, 120, 4 * MB - 1) == 0);
	assert(frame_limit_for_budget(1024, 1024, 120, 4 * MB) == 1);
	assert(frame_limit_for_budget(1024, 1024, 120, 120 * 4 * MB) == 120);
	assert(frame_limit_for_budget(256, 256, 200, MB) == 4);
	assert(frame_limit_for_budget(0, 1024, 120, TEXTURE_BUDGET_BYTES) == 0);
	assert(frame_limit_for_budget(1024, 1024, 0, TEXTURE_BUDGET_BYTES) == 0);

	assert(frame_limit_for_asset(1024, 1024, 120, 1) == 32);
	assert(frame_limit_for_asset(1024, 1024, 120, 4) == 8);
	int limit_14 = frame_limit_for_asset(1024, 1024, 120, 14);
	assert(limit_14 >= 1);
	assert(frames_memory_bytes(1024, 1024, limit_14 * 14) <= TEXTURE_BUDGET_BYTES);

	int width  = 0;
	int height = 0;
	image::scaled_dimensions(2048, 1024, 1024, &width, &height);
	assert(width == 1024 && height == 512);
	image::scaled_dimensions(2, 2, 1024, &width, &height);
	assert(width == 2 && height == 2);
	image::scaled_dimensions(2000, 3000, 1024, &width, &height);
	assert(width > 0 && width <= 1024 && height == 1024);
}

fn void test_real_small_image_fixture_uses_budget()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-asset-fixture");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png                    = tmp.write_small_png(tmem);
		image::DecodedImage? loaded = image::load_still((String)png);
		if (catch err = loaded)
		{
			test_support::fail("test setup: tiny PNG fixture did not decode");
			return;
		}
		image::DecodedImage still = loaded;
		int limit                 = frame_limit_for_asset(still.image.width, still.image.height, 1, 1);
		assert(limit == 1);
		assert(frames_memory_bytes(still.image.width, still.image.height, limit) == image::texture_memory_bytes(2, 2));
		still.free();
	};
}

fn void test_load_animation_real_fixtures()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-animation-fixture");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png                         = tmp.write_small_png(tmem);
		Path jpg                         = tmp.write_small_jpeg(tmem);
		image::DecodedAnimation? png_opt = image::load_animation((String)png);
		if (catch err = png_opt)
		{
			test_support::fail("test setup: tiny PNG animation fixture did not decode");
			return;
		}
		image::DecodedAnimation png_anim = png_opt;
		assert(png_anim.frames == 1);
		assert(!png_anim.fallback);
		assert(png_anim.image.width == 2 && png_anim.image.height == 2);
		png_anim.free();

		image::DecodedAnimation? jpg_opt = image::load_animation((String)jpg);
		if (catch err = jpg_opt)
		{
			test_support::fail("test setup: tiny JPEG animation fixture did not decode");
			return;
		}
		image::DecodedAnimation jpg_anim = jpg_opt;
		assert(jpg_anim.frames == 1);
		assert(jpg_anim.fallback);
		assert(jpg_anim.image.width == 2 && jpg_anim.image.height == 2);
		jpg_anim.free();
	};
}

fn void test_reduced_motion_static_frame_preserved_with_budget()
{
	int limit_1  = frame_limit_for_asset(1024, 1024, 120, 1);
	int limit_14 = frame_limit_for_asset(1024, 1024, 120, 14);
	assert(limit_1 == 32);
	assert(limit_14 >= 1);
	for (int i = 0; i < 6; i++)
	{
		double now = (double)i * 0.37;
		assert(animated_frame(now, limit_1, 24.0f, 1.0f, true) == 0);
		assert(animated_frame(now, limit_14, 24.0f, 1.0f, true) == 0);
		int frame = animated_frame(now, limit_14, 24.0f, 1.0f, false);
		assert(frame >= 0 && frame < limit_14);
	}
	assert(animated_frame(0.0, 1, 24.0f, 1.0f, false) == 0);
	assert(animated_frame(0.5, 1, 24.0f, 1.0f, false) == 0);
}

fn void test_asset_lru_eviction_respects_refcounts()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		clear_assets();
		push_synthetic_asset("a.png", 1024, 1024, 8, 0, 1);
		push_synthetic_asset("b.png", 1024, 1024, 8, 0, 2);
		push_synthetic_asset("c.png", 1024, 1024, 8, 1, 3);
		assert(g_assets.len() == 3);
		assert(g_asset_texture_bytes == 96 * MB);

		assert(evict_unreferenced_to_fit(40 * MB));
		assert(g_assets.len() == 2);
		assert(g_asset_texture_bytes == 64 * MB);
		assert(!asset_present("a.png"));
		assert(asset_present("b.png"));
		assert(asset_present("c.png"));

		assert(evict_unreferenced_to_fit(70 * MB));
		assert(g_assets.len() == 1);
		assert(g_asset_texture_bytes == 32 * MB);
		assert(!asset_present("b.png"));
		assert(asset_present("c.png"));
		Asset* c_found = find_asset("c.png");
		assert(c_found != null && c_found.refs == 1);

		assert(!evict_unreferenced_to_fit(100 * MB));
		assert(g_assets.len() == 1);
		assert(g_asset_texture_bytes == 32 * MB);
		assert(asset_present("c.png"));

		clear_assets();
		push_synthetic_asset("x.png", 1024, 1024, 8, 0, 1);
		push_synthetic_asset("y.png", 1024, 1024, 8, 0, 2);
		Asset* x_found = find_asset("x.png");
		Asset* y_found = find_asset("y.png");
		assert(x_found != null && y_found != null);
		touch_asset(y_found);
		touch_asset(x_found);
		assert(evict_unreferenced_to_fit(68 * MB));
		assert(!asset_present("y.png"));
		assert(asset_present("x.png"));
		assert(g_asset_texture_bytes == 32 * MB);
	};
}

fn void test_asset_trim_and_unload_accounting()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		clear_assets();
		push_synthetic_asset("trim.png", 1024, 1024, 4, 1, 1);
		assert(g_asset_texture_bytes == 16 * MB);
		Asset* entry = find_asset("trim.png");
		if (!entry)
		{
			assert(false);
			return;
		}
		assert(entry.texture_bytes == 16 * MB);
		trim_asset_frames(entry, 2);
		assert(entry.frames.len() == 2);
		assert(entry.texture_bytes == 8 * MB);
		assert(entry.loaded_limit == 2);
		assert(g_asset_texture_bytes == 8 * MB);
		assert(entry.ok);
		trim_asset_frames(entry, 0);
		assert(entry.frames.len() == 0);
		assert(entry.texture_bytes == 0);
		assert(entry.loaded_limit == 0);
		assert(!entry.ok);
		assert(g_asset_texture_bytes == 0);
	};
}

fn void test_asset_refcounts_and_reset_lifecycle()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		clear_assets();
		set_surface_image(SurfaceId.APP, "pics/a.png", settings::SettingLayer.GLOBAL);
		assert(g_assets.len() == 1);
		Asset* a_found = find_asset("pics/a.png");
		assert(a_found != null && a_found.refs == 1);

		set_surface_image(SurfaceId.CARD, "pics/a.png", settings::SettingLayer.GLOBAL);
		assert(g_assets.len() == 1);
		Asset* shared = find_asset("pics/a.png");
		assert(shared != null && shared.refs == 2);

		set_surface_fit(SurfaceId.CARD, SurfaceFit.TILE, settings::SettingLayer.GLOBAL);
		set_surface_opacity(SurfaceId.CARD, 0.5f, settings::SettingLayer.GLOBAL);
		assert(math::abs(surface(SurfaceId.CARD).opacity - 0.5f) < 0.0001f);
		assert(g_assets.len() == 1);
		Asset* still_shared = find_asset("pics/a.png");
		assert(still_shared != null && still_shared.refs == 2);

		set_surface_image(SurfaceId.APP, "pics/b.png", settings::SettingLayer.GLOBAL);
		assert(g_assets.len() == 2);
		Asset* a_unref = find_asset("pics/a.png");
		assert(a_unref != null && a_unref.refs == 1);
		Asset* b_ref = find_asset("pics/b.png");
		assert(b_ref != null && b_ref.refs == 1);

		set_surface_image(SurfaceId.CARD, "", settings::SettingLayer.GLOBAL);
		Asset* a_cached = find_asset("pics/a.png");
		assert(a_cached != null && a_cached.refs == 0);
		Asset* b_cached = find_asset("pics/b.png");
		assert(b_cached != null && b_cached.refs == 1);
		assert(g_assets.len() == 2);

		Asset failed;
		failed.path = "pics/missing.png".copy(g_allocator);
		failed.frames.init(g_allocator);
		failed.attempted = true;
		g_assets.push(failed);
		assert(g_assets.len() == 3);

		reset();
		assert(g_assets.len() == 2);
		assert(!asset_present("pics/missing.png"));
		assert(asset_present("pics/a.png"));
		assert(asset_present("pics/b.png"));
		Asset* a_zero = find_asset("pics/a.png");
		assert(a_zero != null && a_zero.refs == 0);
		Asset* b_zero = find_asset("pics/b.png");
		assert(b_zero != null && b_zero.refs == 0);

		clear_assets();
		assert(g_assets.len() == 0);
		assert(g_asset_texture_bytes == 0);
	};
}