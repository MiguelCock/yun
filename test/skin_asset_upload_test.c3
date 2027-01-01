module yun::skin @test;

import std::core::mem;
import std::core::mem::alloc;
import std::encoding::base64;
import std::io::path;
import yun::render;
import yun::skin::asset_upload_helpers;
import yun::test_support;

const String TINY_ANIMATED_GIF_BASE64 = "R0lGODlhAgACAIEAAP8AAAD/AAAA/////yH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAAAgACAAAIBwABBBAwICAAIfkEAQoABAAsAAAAAAIAAgCB/wAAAP8AAAD/////CAcABwgIACAgADs=";

macro Path write_gif(dir, allocator)
{
	char[]? bytes = base64::decode(tmem, (char[])TINY_ANIMATED_GIF_BASE64);
	if (catch err = bytes) unreachable("test setup: invalid embedded GIF fixture");
	char[] data = bytes;
	return dir.write_bytes(allocator, "tiny.gif", data);
}

fn void test_texture_budget_tracker_accounting()
{
	TextureBudget budget;
	texture_budget_init(&budget, 10);
	assert(budget.limit == 10 && budget.used == 0);
	assert(texture_budget_remaining(&budget) == 10);
	assert(texture_budget_reserve(&budget, 4));
	assert(budget.used == 4 && texture_budget_remaining(&budget) == 6);
	assert(!texture_budget_reserve(&budget, 7));
	assert(budget.used == 4);
	assert(texture_budget_reserve(&budget, 6));
	assert(budget.used == 10 && texture_budget_remaining(&budget) == 0);
	assert(!texture_budget_reserve(&budget, 1));
	texture_budget_release(&budget, 4);
	assert(budget.used == 6 && texture_budget_remaining(&budget) == 4);
	texture_budget_release(&budget, 100);
	assert(budget.used == 0);
	assert(!texture_budget_reserve(&budget, (~(usz)0)));
	assert(budget.used == 0);
	assert(!texture_budget_reserve(null, 1));
	texture_budget_release(null, 1);
	assert(texture_budget_remaining(null) == 0);
	texture_budget_init(null, 100);
}

fn void test_render_asset_loads_png_jpeg_and_gif_with_budget()
{
	render::render_shutdown();
	defer render::render_shutdown();
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png = tmp.write_small_png(tmem);
		Path jpg = tmp.write_small_jpeg(tmem);
		Path gif = write_gif(&tmp, tmem);
		TextureBudget budget;
		texture_budget_init(&budget, 1024);
		RenderAsset asset;
		render_asset_init(&asset, mem);
		defer render_asset_destroy(&asset, &budget);

		assert(render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 1);
		assert(asset.source_frames == 1 && asset.loaded_limit == 1);
		assert(asset.frame_width == 2 && asset.frame_height == 2);
		assert(asset.texture_bytes == 16 && budget.used == 16);
		RenderTexture first_png = asset.frames[0];
		char[] png_pixels;
		assert(render::render_texture_readback(first_png, render::RenderPixelFormat.RGBA8, mem, &png_pixels, &error));
		assert(png_pixels.len == 16);
		alloc::free(mem, png_pixels.ptr);

		assert(render_asset_load(&asset, (String)jpg, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 1 && asset.source_frames == 1);
		assert(asset.texture_bytes == 16 && budget.used == 16);
		char[] stale_pixels;
		assert(!render::render_texture_readback(
			first_png,
			render::RenderPixelFormat.RGBA8,
			mem,
			&stale_pixels,
			&error
		));
		assert(error.kind == render::RenderErrorKind.INVALID_HANDLE);

		assert(render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 2 && asset.source_frames == 2);
		assert(asset.loaded_limit == 2 && asset.texture_bytes == 32 && budget.used == 32);
		RenderTexture gif_frame_0 = asset.frames[0];
		RenderTexture gif_frame_1 = asset.frames[1];
		char[] gif_pixels;
		assert(render::render_texture_readback(gif_frame_0, render::RenderPixelFormat.RGBA8, mem, &gif_pixels, &error));
		assert(gif_pixels.len == 16);
		alloc::free(mem, gif_pixels.ptr);
		assert(render_asset_trim(&asset, 1, &budget));
		assert(asset.frames.len() == 1 && asset.loaded_limit == 1 && asset.texture_bytes == 16);
		assert(budget.used == 16);
		char[] trimmed_pixels;
		assert(render::render_texture_readback(
			gif_frame_0,
			render::RenderPixelFormat.RGBA8,
			mem,
			&trimmed_pixels,
			&error
		));
		alloc::free(mem, trimmed_pixels.ptr);
		assert(!render::render_texture_readback(
			gif_frame_1,
			render::RenderPixelFormat.RGBA8,
			mem,
			&trimmed_pixels,
			&error
		));
		assert(error.kind == render::RenderErrorKind.INVALID_HANDLE);
		render_asset_destroy(&asset, &budget);
		assert(asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(!render::render_texture_readback(
			gif_frame_0,
			render::RenderPixelFormat.RGBA8,
			mem,
			&trimmed_pixels,
			&error
		));
		assert(error.kind == render::RenderErrorKind.INVALID_HANDLE);
		render_asset_init(&asset, mem);
	};
}

fn void test_render_asset_budget_max_frames_max_dim_and_errors()
{
	render::render_shutdown();
	defer render::render_shutdown();
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset-limits");
		defer test_support::temp_dir_cleanup(&tmp);
		Path gif = write_gif(&tmp, tmem);
		TextureBudget small_budget;
		texture_budget_init(&small_budget, 16);
		RenderAsset limited;
		render_asset_init(&limited, mem);
		defer render_asset_destroy(&limited, &small_budget);
		assert(render_asset_load(&limited, (String)gif, &small_budget, 64, 0, &error));
		assert(limited.frames.len() == 1 && limited.source_frames == 2 && limited.loaded_limit == 1);
		assert(small_budget.used == 16);

		TextureBudget tiny_budget;
		texture_budget_init(&tiny_budget, 15);
		RenderAsset tiny;
		render_asset_init(&tiny, mem);
		defer render_asset_destroy(&tiny, &tiny_budget);
		assert(!render_asset_load(&tiny, (String)gif, &tiny_budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.LIMIT);
		assert(tiny.frames.len() == 0 && tiny_budget.used == 0 && !tiny.ok);

		TextureBudget big_budget;
		texture_budget_init(&big_budget, 1024);
		RenderAsset capped;
		render_asset_init(&capped, mem);
		defer render_asset_destroy(&capped, &big_budget);
		assert(render_asset_load(&capped, (String)gif, &big_budget, 64, 1, &error));
		assert(capped.frames.len() == 1 && capped.source_frames == 2 && big_budget.used == 16);

		RenderAsset scaled;
		render_asset_init(&scaled, mem);
		defer render_asset_destroy(&scaled, &big_budget);
		assert(render_asset_load(&scaled, (String)gif, &big_budget, 1, 0, &error));
		assert(scaled.frame_width == 1 && scaled.frame_height == 1);
		assert(scaled.frames.len() == 2 && scaled.texture_bytes == 8 && big_budget.used == 24);

		RenderAsset missing;
		render_asset_init(&missing, mem);
		defer render_asset_destroy(&missing, &big_budget);
		usz before = big_budget.used;
		assert(!render_asset_load(&missing, "does/not/exist.png", &big_budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
		assert(missing.frames.len() == 0 && big_budget.used == before);
		assert(!render_asset_load(null, (String)gif, &big_budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
	};
}

fn void test_render_asset_cleanup_after_renderer_shutdown()
{
	render::render_shutdown();
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset-cleanup");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png = tmp.write_small_png(tmem);
		TextureBudget budget;
		texture_budget_init(&budget, 1024);
		RenderAsset loaded;
		render_asset_init(&loaded, mem);
		assert(render_asset_load(&loaded, (String)png, &budget, 64, 0, &error));
		RenderTexture handle = loaded.frames[0];
		assert(budget.used == 16);
		render::render_shutdown();
		render_asset_destroy(&loaded, &budget);
		assert(budget.used == 0 && loaded.frames.len() == 0);

		assert(render::render_init("null-test", true, "", false, &error));
		RenderAsset failed;
		render_asset_init(&failed, mem);
		defer render_asset_destroy(&failed, &budget);
		render::render_shutdown();
		assert(!render_asset_load(&failed, (String)png, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.NOT_INITIALIZED);
		assert(!failed.ok && failed.frames.len() == 0 && budget.used == 0);
		char[] pixels;
		assert(!render::render_texture_readback(handle, render::RenderPixelFormat.RGBA8, mem, &pixels, &error));
	};
	render::render_shutdown();
}

fn void test_render_asset_create_and_upload_failure_seam()
{
	render::render_shutdown();
	defer render::render_shutdown();
	defer g_render_asset_ops = { };
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset-failures");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png = tmp.write_small_png(tmem);
		Path gif = write_gif(&tmp, tmem);
		TextureBudget budget;
		texture_budget_init(&budget, 1024);
		RenderAsset asset;
		render_asset_init(&asset, mem);
		defer render_asset_destroy(&asset, &budget);
		asset_upload_helpers::reset();
		g_render_asset_ops = asset_upload_helpers::create_upload_ops();

		asset_upload_helpers::reset();
		asset_upload_helpers::set_create_fail_at(1);
		assert(!render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.LIMIT);
		assert(!asset.ok && asset.attempted && asset.frames.len() == 0);
		assert(asset.texture_bytes == 0 && budget.used == 0 && asset.loaded_limit == 0);
		assert(asset.frame_width == 0 && asset.frame_height == 0);
		assert(asset_upload_helpers::created_count() == 0);

		asset_upload_helpers::reset();
		asset_upload_helpers::set_upload_fail_at(1);
		assert(!render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.BACKEND_FAILURE);
		assert(!asset.ok && asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(asset.frame_width == 0 && asset.frame_height == 0 && asset.loaded_limit == 0);
		assert(asset_upload_helpers::created_count() == 1);
		assert(asset_upload_helpers::all_created_destroyed());

		asset_upload_helpers::reset();
		asset_upload_helpers::set_upload_fail_at(2);
		assert(!render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.BACKEND_FAILURE);
		assert(!asset.ok && asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(asset.frame_width == 0 && asset.frame_height == 0 && asset.loaded_limit == 0);
		assert(asset_upload_helpers::created_count() == 2);
		assert(asset_upload_helpers::all_created_destroyed());

		asset_upload_helpers::reset();
		asset_upload_helpers::set_create_fail_at(2);
		assert(!render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.LIMIT);
		assert(!asset.ok && asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(asset.frame_width == 0 && asset.frame_height == 0);
		assert(asset_upload_helpers::created_count() == 1);
		assert(asset_upload_helpers::all_created_destroyed());

		g_render_asset_ops = { };
		assert(render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 1 && budget.used == 16);
	};
	g_render_asset_ops = { };
}

fn void test_render_asset_active_frame_and_destroy_refusal_preserve_state()
{
	render::render_shutdown();
	defer render::render_shutdown();
	defer g_render_asset_ops = { };
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset-preserve");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png = tmp.write_small_png(tmem);
		Path gif = write_gif(&tmp, tmem);
		TextureBudget budget;
		texture_budget_init(&budget, 1024);
		RenderAsset asset;
		render_asset_init(&asset, mem);
		defer render_asset_destroy(&asset, &budget);
		assert(render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 2 && asset.texture_bytes == 32 && budget.used == 32);
		assert(asset.frame_width == 2 && asset.frame_height == 2 && asset.source_frames == 2);
		assert(asset.loaded_limit == 2);
		RenderTexture first  = asset.frames[0];
		RenderTexture second = asset.frames[1];

		assert(render::render_begin_frame({ 0, 0, 0, 255 }, &error));
		assert(!render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.FRAME_ACTIVE);
		assert(asset.ok && asset.frames.len() == 2 && asset.texture_bytes == 32 && budget.used == 32);
		assert(asset.frame_width == 2 && asset.frame_height == 2 && asset.source_frames == 2);
		assert(asset.loaded_limit == 2 && asset.frames[0] == first && asset.frames[1] == second);
		assert(!render_asset_trim(&asset, 1, &budget));
		assert(asset.frames.len() == 2 && asset.loaded_limit == 2 && asset.ok);
		assert(asset.texture_bytes == 32 && budget.used == 32);
		render_asset_destroy(&asset, &budget);
		assert(asset.frames.len() == 2 && asset.texture_bytes == 32 && budget.used == 32);
		assert(asset.frame_width == 2 && asset.frame_height == 2 && asset.ok);
		assert(render::render_end_frame(&error));

		char[] pixels;
		assert(render::render_texture_readback(first, render::RenderPixelFormat.RGBA8, mem, &pixels, &error));
		assert(pixels.len == 16);
		alloc::free(mem, pixels.ptr);
		assert(render_asset_trim(&asset, 1, &budget));
		assert(asset.frames.len() == 1 && asset.loaded_limit == 1 && asset.texture_bytes == 16);
		assert(budget.used == 16 && asset.ok);
		assert(render::render_texture_live(first) && !render::render_texture_live(second));
		assert(!render_asset_trim(&asset, -1, &budget));
		assert(render_asset_trim(&asset, 0, &budget));
		assert(asset.frames.len() == 0 && asset.loaded_limit == 0 && asset.texture_bytes == 0);
		assert(budget.used == 0 && !asset.ok && !render::render_texture_live(first));

		assert(render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 2 && budget.used == 32);
		RenderTexture live_first = asset.frames[0];
		g_render_asset_ops = asset_upload_helpers::refused_destroy_ops();
		assert(!render_asset_trim(&asset, 1, &budget));
		assert(asset.ok && asset.frames.len() == 2 && asset.loaded_limit == 2);
		assert(asset.texture_bytes == 32 && budget.used == 32);
		assert(!render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(error.kind == render::RenderErrorKind.BACKEND_FAILURE);
		assert(asset.ok && asset.frames.len() == 2 && asset.loaded_limit == 2);
		assert(asset.texture_bytes == 32 && budget.used == 32);
		assert(asset.frame_width == 2 && asset.frame_height == 2 && asset.source_frames == 2);
		render_asset_destroy(&asset, &budget);
		assert(asset.frames.len() == 2 && asset.texture_bytes == 32 && budget.used == 32);
		g_render_asset_ops = { };
		render_asset_destroy(&asset, &budget);
		assert(asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(!render::render_texture_live(live_first));
		render_asset_init(&asset, mem);
	};
}

fn void test_render_asset_backend_switch_replaces_stale_frames()
{
	render::render_shutdown();
	defer render::render_shutdown();
	render::RenderError error;
	assert(render::render_init("null-test", true, "", false, &error));
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "skin-render-asset-switch");
		defer test_support::temp_dir_cleanup(&tmp);
		Path png = tmp.write_small_png(tmem);
		Path gif = write_gif(&tmp, tmem);
		TextureBudget budget;
		texture_budget_init(&budget, 1024);
		RenderAsset asset;
		render_asset_init(&asset, mem);
		defer render_asset_destroy(&asset, &budget);
		assert(render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(asset.frames.len() == 2 && budget.used == 32 && asset.texture_bytes == 32);
		RenderTexture old0 = asset.frames[0];
		RenderTexture old1 = asset.frames[1];

		assert(render::render_init_kind(render::RenderBackendKind.OPENGL, &error));
		assert(!render::render_texture_live(old0) && !render::render_texture_live(old1));
		assert(render_asset_trim(&asset, 1, &budget));
		assert(asset.frames.len() == 1 && asset.loaded_limit == 1 && asset.frames[0] == old0);
		assert(asset.texture_bytes == 16 && budget.used == 16);
		render_asset_destroy(&asset, &budget);
		assert(asset.frames.len() == 0 && asset.texture_bytes == 0 && budget.used == 0);
		assert(!render::render_texture_live(old0));

		assert(render::render_init_kind(render::RenderBackendKind.NULL_TEST, &error));
		render_asset_init(&asset, mem);
		assert(render_asset_load(&asset, (String)gif, &budget, 64, 0, &error));
		assert(asset.frames.len() == 2 && budget.used == 32);
		RenderTexture stale0 = asset.frames[0];
		RenderTexture stale1 = asset.frames[1];
		assert(render::render_init_kind(render::RenderBackendKind.NULL_TEST, &error));
		assert(!render::render_texture_live(stale0) && !render::render_texture_live(stale1));
		assert(render_asset_load(&asset, (String)png, &budget, 64, 0, &error));
		assert(asset.ok && asset.frames.len() == 1 && asset.source_frames == 1);
		assert(asset.loaded_limit == 1 && asset.texture_bytes == 16 && budget.used == 16);
		assert(asset.frames[0] != stale0 && asset.frames[0] != stale1);
		assert(render::render_texture_live(asset.frames[0]));
		assert(!render::render_texture_live(stale0) && !render::render_texture_live(stale1));
	};
}