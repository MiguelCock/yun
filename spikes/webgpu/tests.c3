module webgpu_spike;

import std::core::mem::alloc;
import yun::render;

fn void test_clip_and_line_fidelity(Stats* stats)
{
	RenderError error;
	check(stats, render::render_configure_target(160, 120, &error), "configure fidelity target");
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_push_clip(&list, { .x = 10.2, .y = 10.2, .width = 20.2, .height = 20.2 });
	render::render_draw_list_rect(&list, { .x = 0, .y = 0, .width = 160, .height = 120 }, { 0, 255, 0, 255 });
	render::render_draw_list_pop_clip(&list);
	render::render_draw_list_line(&list, { 20, 100 }, { 60, 100 }, 0.0f, { 255, 255, 255, 255 });
	render::render_draw_list_rect_lines(
		&list,
		{ .x = 80, .y = 20, .width = 40, .height = 40 },
		0.0f,
		{ 255, 255, 255, 255 }
	);
	render::render_draw_list_line(&list, { 20, 80 }, { 60, 80 }, 2.0f, { 255, 255, 0, 255 });
	render::render_draw_list_end(&list);
	check(stats, render::render_begin_frame({ 0, 0, 0, 255 }, &error), "begin fidelity frame");
	check(stats, render::render_submit_draw_list(&list, &error), "submit fidelity list");
	check(stats, render::render_end_frame(&error), "end fidelity frame");
	char[] pixels;
	if (!render::render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, &error))
	{
		check(stats, false, "read fidelity pixels");
		return;
	}
	defer alloc::free(mem, pixels.ptr);
	check(stats, pixels.len == 160 * 120 * 4, "fidelity readback length");
	if (pixels.len != 160 * 120 * 4) return;
	check_pixel(stats, pixels, 160, 120, 10, 10, { 0, 255, 0, 255 }, 1, "fractional clip floor left/top");
	check_pixel(stats, pixels, 160, 120, 9, 9, { 0, 0, 0, 255 }, 1, "fractional clip outside left/top");
	check_pixel(stats, pixels, 160, 120, 29, 29, { 0, 255, 0, 255 }, 1, "fractional clip floor right/bottom");
	check_pixel(stats, pixels, 160, 120, 30, 30, { 0, 0, 0, 255 }, 1, "fractional clip outside right/bottom");
	check_pixel(stats, pixels, 160, 120, 40, 99, { 0, 0, 0, 255 }, 1, "zero thickness line skipped row above");
	check_pixel(stats, pixels, 160, 120, 40, 100, { 0, 0, 0, 255 }, 1, "zero thickness line skipped row");
	check_pixel(stats, pixels, 160, 120, 100, 20, { 0, 0, 0, 255 }, 1, "zero thickness rect_lines skipped");
	check_pixel(stats, pixels, 160, 120, 40, 80, { 255, 255, 0, 255 }, 1, "positive line drawn");
}