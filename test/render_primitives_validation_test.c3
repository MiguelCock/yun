module yun::render @test;

import std::core::mem;
import std::math;
import std::math::geometry;

fn void test_render_primitives_validation_degenerate_and_malformed_transforms()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);

	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f },
		2.0f,
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
		4.0f,
		0.0f,
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 10.0f },
		4.0f,
		2.0f,
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(g_null.commands.len() == 3);
	for (sz i = 0; i < g_null.commands.len(); i++)
	{
		assert(g_null.commands.get(i).kind == RenderDrawCommandKind.RECT_LINES);
	}

	float nan_value = math::sqrt(-1.0f);
	for (int mode = 0; mode < 4; mode++)
	{
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_end(&list);
		if (mode == 0)
		{
			list.commands.push(
				{
					.kind = RenderDrawCommandKind.TRANSFORM_PUSH,
					.transform = { .translation = { nan_value, 0.0f } },
				}
			);
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else if (mode == 1)
		{
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				list.commands.push(
					{
						.kind = RenderDrawCommandKind.TRANSFORM_PUSH,
						.transform = { .translation = { (float)i, 0.0f } },
					}
				);
			}
			for (int i = 0; i < RENDER_MAX_TRANSFORMS + 1; i++)
			{
				list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
			}
		}
		else if (mode == 2)
		{
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_POP });
		}
		else
		{
			list.commands.push({ .kind = RenderDrawCommandKind.TRANSFORM_PUSH });
		}
		assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
		assert(!g_render.backend.submit(g_render.backend.ctx, &list, &error));
		assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
		assert(!render_submit_draw_list(&list, &error));
		assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
		assert(render_end_frame(&error));
	}
}