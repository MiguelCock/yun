module yun::render;

import std::core::mem::alloc;
import std::io;

fn int render_smoke_offscreen_main()
{
	RenderError error;
	if (!render_init_kind(RenderBackendKind.VULKAN, &error))
	{
		io::printfn("render smoke: unavailable: %s", error.message);
		return 1;
	}
	defer render_shutdown();
	if (!render_configure_target(64, 48, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	if (!render_begin_frame({ 10, 20, 30, 255 }, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 16.0f, .height = 16.0f }, { 255, 0, 0, 255 });
	render_draw_list_push_clip(&list, { .x = 16.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f });
	render_draw_list_rect(&list, { .x = 24.0f, .y = 8.0f, .width = 16.0f, .height = 16.0f }, { 0, 255, 0, 255 });
	render_draw_list_pop_clip(&list);
	render_draw_list_end(&list);
	if (!render_submit_draw_list(&list, &error) || !render_end_frame(&error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	char[] pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return 1;
	}
	defer alloc::free(mem, pixels.ptr);
	bool ok = pixels.len == 64 * 48 * 4;
	if (ok)
	{
		int clear_index   = (44 * 64 + 60) * 4;
		int red_index     = (4 * 64 + 4) * 4;
		int green_index   = (12 * 64 + 28) * 4;
		int clipped_index = (12 * 64 + 34) * 4;
		ok = ((int)pixels[clear_index] & 0xFF) == 10 && ((int)pixels[clear_index + 1] & 0xFF) == 20
			&& ((int)pixels[clear_index + 2] & 0xFF) == 30
			&& ((int)pixels[red_index] & 0xFF) == 255
			&& ((int)pixels[red_index + 1] & 0xFF) == 0
			&& ((int)pixels[green_index] & 0xFF) == 0
			&& ((int)pixels[green_index + 1] & 0xFF) == 255
			&& ((int)pixels[clipped_index] & 0xFF) == 10
			&& ((int)pixels[clipped_index + 1] & 0xFF) == 20
			&& ((int)pixels[clipped_index + 2] & 0xFF) == 30;
	}
	if (!ok)
	{
		io::printn("render smoke: error: readback pixel check failed");
		return 1;
	}
	RenderDeviceInfo info = render_device_info();
	io::printfn(
		"render smoke: backend=%s offscreen=%dx%d software=%s pixels=ok",
		render_backend_name(),
		64,
		48,
		info.software ? "yes" : "no"
	);
	return 0;
}