module yun::render_clip_ui_test @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::render;
import yun::test_support;
import yun::ui;

fn void test_render_and_interaction_clip_stack_parity()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input({ 25.0f, 25.0f }, 1.0));
		render::RenderClipStack stack;
		render::render_clip_stack_reset(&stack);
		assert(ui::interaction_clip_depth() == 0);
		assert(render::render_clip_stack_depth(&stack) == 0);

		Rect first = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
		ui::interaction_push_clip(first);
		assert(render::render_clip_stack_push(&stack, first));
		assert(ui::interaction_clip_depth() == 1 && render::render_clip_stack_depth(&stack) == 1);
		assert(render::render_clip_rects_equal(ui::interaction_clip(), render::render_clip_stack_current(&stack)));

		Rect second = { .x = 50.0f, .y = 25.0f, .width = 100.0f, .height = 100.0f };
		ui::interaction_push_clip(second);
		assert(render::render_clip_stack_push(&stack, second));
		Rect expected = { .x = 50.0f, .y = 25.0f, .width = 50.0f, .height = 75.0f };
		assert(render::render_clip_rects_equal(ui::interaction_clip(), expected));
		assert(render::render_clip_rects_equal(render::render_clip_stack_current(&stack), expected));
		assert(ui::interaction_point_in_clip({ 75.0f, 50.0f }));
		assert(render::render_clip_contains_point(expected, { 75.0f, 50.0f }));
		assert(!ui::interaction_point_in_clip({ 25.0f, 50.0f }));
		assert(!render::render_clip_contains_point(expected, { 25.0f, 50.0f }));

		Rect empty_push = { .x = 400.0f, .y = 400.0f, .width = 10.0f, .height = 10.0f };
		ui::interaction_push_clip(empty_push);
		assert(render::render_clip_stack_push(&stack, empty_push));
		assert(render::render_clip_rects_equal(ui::interaction_clip(), render::render_clip_empty()));
		assert(render::render_clip_rects_equal(ui::interaction_clip(), render::render_clip_stack_current(&stack)));
		assert(!ui::interaction_point_in_clip({ 75.0f, 50.0f }));
		assert(render::render_clip_stack_empty(&stack));

		ui::interaction_pop_clip();
		assert(render::render_clip_stack_pop(&stack));
		assert(render::render_clip_rects_equal(ui::interaction_clip(), expected));
		ui::interaction_pop_clip();
		assert(render::render_clip_stack_pop(&stack));
		assert(render::render_clip_rects_equal(ui::interaction_clip(), first));
		ui::interaction_pop_clip();
		assert(render::render_clip_stack_pop(&stack));
		assert(ui::interaction_clip_depth() == 0 && render::render_clip_stack_depth(&stack) == 0);
		assert(render::render_clip_rects_equal(ui::interaction_clip(), render::render_clip_unbounded()));
		assert(render::render_clip_rects_equal(
			ui::interaction_rect_intersect(
				{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f },
				{ .x = 20.0f, .y = 20.0f, .width = 10.0f, .height = 10.0f }
			),
			render::render_clip_empty()
		));

		for (int i = 0; i < render::RENDER_MAX_CLIPS; i++)
		{
			ui::interaction_push_clip(first);
			assert(render::render_clip_stack_push(&stack, first));
		}
		assert(ui::interaction_clip_depth() == render::RENDER_MAX_CLIPS);
		ui::interaction_push_clip(first);
		assert(ui::interaction_clip_depth() == render::RENDER_MAX_CLIPS);
		assert(!render::render_clip_stack_push(&stack, first));
		for (int i = 0; i < render::RENDER_MAX_CLIPS; i++) ui::interaction_pop_clip();
		render::render_clip_stack_reset(&stack);
	};
}

fn void test_render_draw_clip_stack_delegates_to_shared_render_clip()
{
	defer test_support::reset_ui();
	@pool()
	{
		ui::clip_draw_reset();
		render::RenderClipStack stack;
		render::render_clip_stack_reset(&stack);
		Rect first = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f };
		ui::clip_draw_push(first);
		assert(render::render_clip_stack_push(&stack, first));
		assert(ui::clip_draw_depth() == 1 && render::render_clip_stack_depth(&stack) == 1);
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), render::render_clip_stack_current(&stack)));
		Rect second = { .x = 50.0f, .y = 30.0f, .width = 100.0f, .height = 40.0f };
		ui::clip_draw_push(second);
		assert(render::render_clip_stack_push(&stack, second));
		Rect nested = { .x = 50.0f, .y = 30.0f, .width = 60.0f, .height = 40.0f };
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), nested));
		assert(render::render_clip_rects_equal(render::render_clip_stack_current(&stack), nested));
		Rect disjoint = { .x = 120.0f, .y = 100.0f, .width = 20.0f, .height = 20.0f };
		ui::clip_draw_push(disjoint);
		assert(render::render_clip_stack_push(&stack, disjoint));
		assert(ui::clip_draw_depth() == 3 && render::render_clip_stack_depth(&stack) == 3);
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), render::render_clip_empty()));
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), render::render_clip_stack_current(&stack)));
		ui::clip_draw_pop();
		assert(render::render_clip_stack_pop(&stack));
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), nested));
		ui::clip_draw_pop();
		assert(render::render_clip_stack_pop(&stack));
		ui::clip_draw_pop();
		assert(render::render_clip_stack_pop(&stack));
		ui::clip_draw_pop();
		assert(ui::clip_draw_depth() == 0 && render::render_clip_stack_depth(&stack) == 0);
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), render::render_clip_empty()));

		for (int i = 0; i < ui::CLIP_DRAW_MAX; i++)
		{
			Rect clip = {
				.x = (float)i,
				.y = (float)i,
				.width = 100.0f - (float)i,
				.height = 100.0f - (float)i,
			};
			ui::clip_draw_push(clip);
			assert(render::render_clip_stack_push(&stack, clip));
		}
		ui::clip_draw_push(disjoint);
		assert(render::render_clip_stack_depth(&stack) == ui::CLIP_DRAW_MAX);
		assert(ui::clip_draw_depth() == ui::CLIP_DRAW_MAX + 1);
		assert(render::render_clip_rects_equal(ui::clip_draw_current(), render::render_clip_stack_current(&stack)));
		ui::clip_draw_reset();
		render::render_clip_stack_reset(&stack);
		assert(ui::clip_draw_depth() == 0 && render::render_clip_stack_depth(&stack) == 0);
	};
}

fn void test_render_and_interaction_world_clip_transform_parity()
{
	defer test_support::reset_ui();
	@pool()
	{
		RLCamera2D camera = {
			.offset = { 400.0f, 300.0f },
			.target = { 10.0f, 20.0f },
			.rotation = 37.0f,
			.zoom = 2.0f,
		};
		Rect world                        = { .x = -20.0f, .y = 5.0f, .width = 80.0f, .height = 60.0f };
		Rect screen_ui                    = ui::interaction_world_rect_to_screen(world, camera);
		render::RenderTransform transform = ui::interaction_camera_transform(camera);
		Rect screen_render                = render::render_transform_rect(world, transform);
		assert(math::is_approx(screen_ui.x, screen_render.x, 0.001f));
		assert(math::is_approx(screen_ui.y, screen_render.y, 0.001f));
		assert(math::is_approx(screen_ui.width, screen_render.width, 0.001f));
		assert(math::is_approx(screen_ui.height, screen_render.height, 0.001f));

		ui::interaction_reset();
		ui::interaction_begin_frame(ui::interaction_input({ 50.0f, 50.0f }, 2.0));
		for (int i = 0; i < render::RENDER_MAX_CLIPS - 1; i++)
		{
			ui::interaction_push_clip({ -100000.0f, -100000.0f, 1.0e6f, 1.0e6f });
		}
		ui::interaction_push_world_clip(camera, world);
		render::RenderClipStack stack;
		render::render_clip_stack_reset(&stack);
		render::render_clip_stack_push(&stack, render::render_clip_unbounded());
		render::render_clip_stack_push(&stack, screen_render);
		Rect ui_clip = ui::interaction_clip();
		assert(math::is_approx(ui_clip.x, screen_render.x, 0.01f));
		assert(math::is_approx(ui_clip.y, screen_render.y, 0.01f));
		assert(math::is_approx(ui_clip.width, screen_render.width, 0.01f));
		assert(math::is_approx(ui_clip.height, screen_render.height, 0.01f));
		assert(ui::interaction_frame_clip_depth() == render::RENDER_MAX_CLIPS);
	};
}