module yun::render @test;

import std::collections::list;
import std::math::geometry;
import std::math::vector;
import std::os::env;

fn void test_render_backend_parse_and_selection()
{
	RenderBackendKind kind;
	assert(render_backend_parse("auto", &kind) && kind == RenderBackendKind.AUTO);
	assert(render_backend_parse("VULKAN", &kind) && kind == RenderBackendKind.VULKAN);
	assert(render_backend_parse("OpenGL", &kind) && kind == RenderBackendKind.OPENGL);
	assert(render_backend_parse("null-test", &kind) && kind == RenderBackendKind.NULL_TEST);
	assert(!render_backend_parse("bogus", &kind));
	assert(!render_backend_parse("opengl", null));

	RenderSelection selection;
	RenderError error;
	assert(render_select("", false, "", false, &selection, &error));
	assert(selection.requested == RenderBackendKind.AUTO);
	assert(selection.resolved == RenderBackendKind.OPENGL);
	assert(error.kind == RenderErrorKind.NONE);

	assert(render_select("opengl", true, "null-test", true, &selection, &error));
	assert(selection.requested == RenderBackendKind.OPENGL);
	assert(selection.resolved == RenderBackendKind.OPENGL);
	assert(render_select("auto", true, "vulkan", true, &selection, &error));
	assert(selection.requested == RenderBackendKind.AUTO);
	assert(selection.resolved == RenderBackendKind.OPENGL);
	assert(render_select("", false, "null-test", true, &selection, &error));
	assert(selection.requested == RenderBackendKind.NULL_TEST);
	assert(selection.resolved == RenderBackendKind.NULL_TEST);
	assert(render_select("", false, "", true, &selection, &error));
	assert(selection.requested == RenderBackendKind.AUTO);
	assert(selection.resolved == RenderBackendKind.OPENGL);

	assert(!render_select("vulkan", true, "null-test", true, &selection, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(error.message.len > 0);
	assert(!render_select("", false, "vulkan", true, &selection, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(!render_select("bogus", true, "", false, &selection, &error));
	assert(error.kind == RenderErrorKind.INVALID_BACKEND);
	assert(!render_select("", true, "", false, &selection, &error));
	assert(error.kind == RenderErrorKind.INVALID_BACKEND);
	assert(!render_select("", false, "bogus", true, &selection, &error));
	assert(error.kind == RenderErrorKind.INVALID_BACKEND);
}

fn void test_render_init_args_and_diagnostics_state()
{
	render_shutdown();
	defer render_shutdown();

	RenderError error;
	String[] vulkan_args = { "yun", "--renderer=vulkan" };
	assert(!render_init_from_args(vulkan_args, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(!render_initialized());
	assert(render_backend_name() == "none");

	String[] null_args = { "yun", "--renderer=null-test" };
	assert(render_init_from_args(null_args, &error));
	assert(render_initialized());
	assert(render_backend_kind() == RenderBackendKind.NULL_TEST);
	assert(render_requested_backend() == RenderBackendKind.NULL_TEST);
	assert(render_backend_name() == "null-test");
	assert(render_requested_backend_name() == "null-test");
	RenderDeviceInfo info = render_device_info();
	assert(info.kind == RenderBackendKind.NULL_TEST);
	assert(info.software);
	assert(info.name.len > 0);
	assert(info.api_version.len > 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_RENDER_TARGETS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_BUFFERS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_SAMPLERS) != 0);
	assert(info.capabilities.max_texture_size > 0);
	assert(info.capabilities.max_render_targets > 0);
	assert(info.capabilities.max_buffer_size > 0);
	assert(!info.capabilities.prefers_fallback);

	render_shutdown();
	assert(!render_initialized());
	String[] bad_args = { "yun", "--renderer" };
	assert(!render_init_from_args(bad_args, &error));
	assert(error.kind == RenderErrorKind.INVALID_BACKEND);
}


fn void test_render_init_from_env_precedence()
{
	render_shutdown();
	defer render_shutdown();

	assert(env::set_var("YUN_RENDERER", "null-test"));
	String[] args = { "yun", "--selftest" };
	RenderError error;
	assert(render_init_from_args(args, &error));
	assert(render_initialized());
	assert(render_backend_kind() == RenderBackendKind.NULL_TEST);
	assert(render_requested_backend() == RenderBackendKind.NULL_TEST);

	String[] override_args = { "yun", "--renderer=opengl", "--selftest" };
	assert(render_init_from_args(override_args, &error));
	assert(render_backend_kind() == RenderBackendKind.OPENGL);
	assert(render_requested_backend() == RenderBackendKind.OPENGL);

	assert(env::set_var("YUN_RENDERER", "vulkan"));
	assert(!render_init_from_args(args, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(env::set_var("YUN_RENDERER", ""));
}

fn void test_render_null_backend_records_draw_and_clip_commands()
{
	render_shutdown();
	defer render_shutdown();

	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	assert(render_begin_frame({ 1, 2, 3, 4 }, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(list.recording);
	render_draw_list_rect(&list, { .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f }, { 10, 20, 30, 255 });
	render_draw_list_rounded_rect(
		&list,
		{ .x = 5.0f, .y = 6.0f, .width = 7.0f, .height = 8.0f },
		2.0f,
		{ 40, 50, 60, 255 }
	);
	render_draw_list_rect_lines(
		&list,
		{ .x = 9.0f, .y = 10.0f, .width = 11.0f, .height = 12.0f },
		1.5f,
		{ 70, 80, 90, 255 }
	);
	render_draw_list_line(&list, { 0.0f, 0.0f }, { 100.0f, 50.0f }, 2.0f, { 100, 110, 120, 255 });
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_draw_list_push_clip(&list, { .x = 50.0f, .y = 25.0f, .width = 100.0f, .height = 100.0f }));
	Rect clip = render_draw_list_current_clip(&list);
	assert(clip.x == 50.0f && clip.y == 25.0f && clip.width == 50.0f && clip.height == 75.0f);
	assert(render_draw_list_pop_clip(&list));
	assert(render_draw_list_pop_clip(&list));
	assert(!render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(!list.recording);
	assert(list.commands.len() == 8);

	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_frames_rendered() == 1);
	assert(g_null.clear_color[0] == (char)1);
	assert(g_null.clear_color[1] == (char)2);
	assert(g_null.clear_color[2] == (char)3);
	assert(g_null.clear_color[3] == (char)4);
	assert(g_null.commands.len() == 8);
	assert(g_null.commands.get(0).kind == RenderDrawCommandKind.RECT);
	assert(g_null.commands.get(0).rect.width == 3.0f);
	assert(g_null.commands.get(0).color[0] == (char)10);
	assert(g_null.commands.get(1).kind == RenderDrawCommandKind.ROUNDED_RECT);
	assert(g_null.commands.get(1).radius == 2.0f);
	assert(g_null.commands.get(2).kind == RenderDrawCommandKind.RECT_LINES);
	assert(g_null.commands.get(2).thickness == 1.5f);
	assert(g_null.commands.get(3).kind == RenderDrawCommandKind.LINE);
	assert(g_null.commands.get(3).b[0] == 100.0f);
	assert(g_null.commands.get(4).kind == RenderDrawCommandKind.CLIP_PUSH);
	assert(g_null.commands.get(5).kind == RenderDrawCommandKind.CLIP_PUSH);
	assert(g_null.commands.get(5).rect.x == 50.0f);
	assert(g_null.commands.get(5).rect.width == 50.0f);
	assert(g_null.commands.get(6).kind == RenderDrawCommandKind.CLIP_POP);
	assert(g_null.commands.get(7).kind == RenderDrawCommandKind.CLIP_POP);
}

fn void test_render_draw_list_clip_semantics()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);

	render_draw_list_begin(&list, 0, 0);
	Rect full = render_draw_list_current_clip(&list);
	assert(full.width == 1.0e9f && full.height == 1.0e9f);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_draw_list_push_clip(&list, { .x = 200.0f, .y = 200.0f, .width = 10.0f, .height = 10.0f }));
	Rect empty = render_draw_list_current_clip(&list);
	assert(empty.x == 0.0f && empty.y == 0.0f && empty.width == 0.0f && empty.height == 0.0f);
	assert(render_draw_list_pop_clip(&list));
	Rect parent = render_draw_list_current_clip(&list);
	assert(parent.x == 0.0f && parent.y == 0.0f && parent.width == 100.0f && parent.height == 100.0f);
	render_draw_list_end(&list);
	assert(!render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f }));

	render_draw_list_begin(&list, 0, 0);
	for (int i = 0; i < RENDER_MAX_CLIPS; i++)
	{
		assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	}
	assert(!render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	render_draw_list_end(&list);
}

fn void test_render_texture_handles_and_invalid_states()
{
	render_shutdown();
	defer render_shutdown();

	RenderError error;
	RenderTexture texture = render_texture_create(
		{ .width = 16, .height = 8, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture == 0 && error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(render_init("null-test", true, "", false, &error));
	assert(!render_configure_target(0, 8, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_configure_target(32, 24, &error));
	assert(g_null.target_configured && g_null.target_width == 32 && g_null.target_height == 24);
	char[] no_pixels;
	assert(!render_read_pixels(RenderPixelFormat.RGBA8, mem, &no_pixels, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(no_pixels.len == 0);

	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.NOT_IN_FRAME);

	texture = render_texture_create({ .width = 0, .height = 8, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(texture == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	texture = render_texture_create({ .width = 16, .height = 8, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(texture != 0 && error.kind == RenderErrorKind.NONE);
	RenderTexture second = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(second != 0 && second != texture);

	char[64] pixels;
	RenderTextureUpload upload = {
		.x = 4,
		.y = 2,
		.width = 4,
		.height = 4,
		.pixels = &pixels[0],
		.row_stride = 16,
	};
	assert(render_texture_upload(texture, upload, &error));
	assert(g_null.resources.uploads == 1 && g_null.resources.textures[0].uploads == 1);
	RenderTextureUpload outside = {
		.x = 15,
		.y = 0,
		.width = 4,
		.height = 1,
		.pixels = &pixels[0],
		.row_stride = 16,
	};
	assert(!render_texture_upload(texture, outside, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_texture_upload(0, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	RenderTextureUpload overflow = {
		.x = 2147483640,
		.y = 0,
		.width = 4,
		.height = 1,
		.pixels = &pixels[0],
		.row_stride = 16,
	};
	assert(!render_texture_upload(texture, overflow, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	render_texture_destroy(texture);
	assert(!render_texture_upload(texture, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_texture_destroy(texture);
	render_texture_destroy(123456);
	RenderTexture reused = render_texture_create(
		{ .width = 16, .height = 8, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(reused != 0 && reused != texture);
	render_texture_destroy(reused);
	render_texture_destroy(second);

	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	assert(render_end_frame(&error));
	assert(!render_end_frame(&error));
	assert(error.kind == RenderErrorKind.NOT_IN_FRAME);

	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f }));
	render_draw_list_end(&list);
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_draw_list_begin(&list, 0, 0);
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	render_draw_list_end(&list);
	assert(render_end_frame(&error));
}

fn void test_render_null_backend_rejects_stale_handles_after_reinit()
{
	render_shutdown();
	defer render_shutdown();

	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture stale = render_texture_create({ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(stale != 0);
	render_shutdown();
	assert(render_init("null-test", true, "", false, &error));
	RenderTexture fresh = render_texture_create({ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8 }, &error);
	assert(fresh != 0 && fresh != stale);
	char[4] stale_pixels;
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = 1,
		.height = 1,
		.pixels = &stale_pixels[0],
		.row_stride = 4,
	};
	assert(!render_texture_upload(stale, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_texture_upload(fresh, upload, &error));
	render_texture_destroy(stale);
	render_texture_destroy(fresh);
}

fn void test_render_opengl_compatibility_adapter_info_and_limits()
{
	render_shutdown();
	defer render_shutdown();

	RenderError error;
	assert(render_init("auto", true, "", false, &error));
	assert(render_backend_kind() == RenderBackendKind.OPENGL);
	assert(render_requested_backend() == RenderBackendKind.AUTO);
	assert(render_backend_name() == "opengl");
	assert(render_requested_backend_name() == "auto");
	RenderDeviceInfo info = render_device_info();
	assert(info.kind == RenderBackendKind.OPENGL);
	assert(info.name.len > 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_TEXTURES) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_RENDER_TARGETS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_BUFFERS) != 0);
	assert((info.capabilities.mask & RENDER_CAPABILITY_SAMPLERS) != 0);
	assert(info.capabilities.max_texture_size > 0);
	assert(info.capabilities.max_render_targets > 0);
	assert(info.capabilities.max_buffer_size > 0);
	assert(info.capabilities.prefers_fallback);
	assert(!info.software);
	assert(!render_configure_target(8, 8, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	char[] no_pixels;
	assert(!render_read_pixels(RenderPixelFormat.RGBA8, mem, &no_pixels, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTexture texture = render_texture_create(
		{ .width = 8, .height = 8, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	RenderTextureUpload upload = {
		.width = 1,
		.height = 1,
		.pixels = null,
		.row_stride = 4,
	};
	assert(!render_texture_upload(123, upload, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	render_texture_destroy(123);

	render_shutdown();
	assert(!render_initialized());
	assert(!render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
}