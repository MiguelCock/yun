module yun::render @test;

import std::math;
import std::math::geometry;
import std::math::vector;

fn void test_render_clip_intersection_empty_and_containment()
{
	Rect a       = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f };
	Rect b       = { .x = 50.0f, .y = 25.0f, .width = 100.0f, .height = 100.0f };
	Rect overlap = render_clip_intersection(a, b);
	assert(overlap.x == 50.0f && overlap.y == 25.0f && overlap.width == 50.0f && overlap.height == 75.0f);
	Rect disjoint = render_clip_intersection(a, { .x = 200.0f, .y = 200.0f, .width = 10.0f, .height = 10.0f });
	assert(render_clip_rects_equal(disjoint, render_clip_empty()));
	Rect touching = render_clip_intersection(a, { .x = 100.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f });
	assert(render_clip_rects_equal(touching, render_clip_empty()));
	Rect zero = { .x = 10.0f, .y = 20.0f, .width = 0.0f, .height = 5.0f };
	assert(render_clip_rects_equal(render_clip_intersection(a, zero), render_clip_empty()));
	Rect negative = { .x = 0.0f, .y = 0.0f, .width = -1.0f, .height = 10.0f };
	assert(render_clip_rects_equal(render_clip_intersection(a, negative), render_clip_empty()));
	float nan_value = math::sqrt(-1.0f);
	Rect nan_rect   = { .x = nan_value, .y = 0.0f, .width = 10.0f, .height = 10.0f };
	assert(render_clip_rects_equal(render_clip_intersection(a, nan_rect), render_clip_empty()));
	assert(render_clip_rect_is_empty(nan_rect));
	assert(render_clip_rects_equal(render_clip_sanitize(zero), render_clip_empty()));
	assert(render_clip_rects_equal(
		render_clip_unbounded(),
		{ .x = 0.0f, .y = 0.0f, .width = 1.0e9f, .height = 1.0e9f }
	));

	assert(render_clip_contains_point(a, { 0.0f, 0.0f }));
	assert(render_clip_contains_point(a, { 50.0f, 50.0f }));
	assert(!render_clip_contains_point(a, { -1.0f, 50.0f }));
	assert(!render_clip_contains_point(render_clip_empty(), { 0.0f, 0.0f }));
	assert(!render_clip_contains_point(a, { nan_value, 1.0f }));
}

fn void test_render_clip_stack_depth_pop_overflow_and_reset()
{
	RenderClipStack stack;
	render_clip_stack_reset(&stack);
	assert(render_clip_stack_depth(&stack) == 0);
	Rect full = render_clip_stack_current(&stack);
	assert(render_clip_rects_equal(full, render_clip_unbounded()));
	assert(!render_clip_stack_empty(&stack));
	assert(!render_clip_stack_pop(&stack));
	assert(render_clip_stack_push(&stack, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_clip_stack_push(&stack, { .x = 50.0f, .y = 25.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_clip_stack_depth(&stack) == 2);
	Rect current = render_clip_stack_current(&stack);
	assert(current.x == 50.0f && current.y == 25.0f && current.width == 50.0f && current.height == 75.0f);
	assert(!render_clip_stack_empty(&stack));
	assert(render_clip_stack_pop(&stack));
	current = render_clip_stack_current(&stack);
	assert(current.width == 100.0f && current.height == 100.0f);
	assert(render_clip_stack_pop(&stack));
	assert(render_clip_stack_depth(&stack) == 0);

	assert(render_clip_stack_push(&stack, { .x = 10.0f, .y = 10.0f, .width = 0.0f, .height = 10.0f }));
	assert(render_clip_stack_empty(&stack));
	assert(render_clip_rects_equal(render_clip_stack_current(&stack), render_clip_empty()));
	assert(render_clip_stack_push(&stack, { .x = 0.0f, .y = 0.0f, .width = 500.0f, .height = 500.0f }));
	assert(render_clip_stack_empty(&stack));
	assert(render_clip_rects_equal(render_clip_stack_current(&stack), render_clip_empty()));
	render_clip_stack_reset(&stack);

	for (int i = 0; i < RENDER_MAX_CLIPS; i++)
	{
		assert(render_clip_stack_push(&stack, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	}
	assert(render_clip_stack_depth(&stack) == RENDER_MAX_CLIPS);
	assert(!render_clip_stack_push(&stack, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_clip_stack_depth(&stack) == RENDER_MAX_CLIPS);
	render_clip_stack_reset(&stack);
	assert(render_clip_stack_depth(&stack) == 0);
	assert(!render_clip_stack_empty(&stack));
}

fn void test_render_clip_draw_list_diagnostics_and_validation()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 100.0f }));
	assert(render_draw_list_push_clip(&list, { .x = 50.0f, .y = 25.0f, .width = 100.0f, .height = 100.0f }));
	RenderClipDiagnostics diagnostics;
	render_draw_list_clip_diagnostics(&list, &diagnostics);
	assert(diagnostics.depth == 2);
	assert(diagnostics.pushes == 2);
	assert(diagnostics.intersections == 1 && diagnostics.pops == 0 && diagnostics.empty_pushes == 0);
	assert(!diagnostics.empty);
	assert(diagnostics.current.x == 50.0f && diagnostics.current.width == 50.0f);
	Rect recorded = render_draw_list_current_clip(&list);
	assert(render_clip_rects_equal(recorded, diagnostics.current));
	assert(render_draw_list_push_clip(&list, { .x = 400.0f, .y = 400.0f, .width = 10.0f, .height = 10.0f }));
	render_draw_list_clip_diagnostics(&list, &diagnostics);
	assert(diagnostics.depth == 3 && diagnostics.empty && diagnostics.empty_pushes == 1);
	assert(render_clip_rects_equal(diagnostics.current, render_clip_empty()));
	assert(render_draw_list_pop_clip(&list));
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_clip_diagnostics(&list, &diagnostics);
	assert(diagnostics.depth == 1 && diagnostics.pops == 2 && !diagnostics.empty);
	assert(render_draw_list_pop_clip(&list));
	assert(!render_draw_list_pop_clip(&list));
	render_draw_list_clip_diagnostics(&list, &diagnostics);
	assert(diagnostics.depth == 0 && diagnostics.pops == 3);
	assert(render_clip_rects_equal(diagnostics.current, render_clip_unbounded()));
	render_draw_list_end(&list);
	assert(!render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 1.0f, .height = 1.0f }));
	assert(!render_draw_list_pop_clip(&list));
	render_draw_list_clip_diagnostics(null, &diagnostics);
	assert(diagnostics.depth == 0 && diagnostics.pushes == 0);
}

fn void test_render_clip_scissor_dpi_and_transform_parity()
{
	RenderClipScissor scissor;
	assert(render_clip_to_scissor({ .x = -5.0f, .y = -2.0f, .width = 20.0f, .height = 15.0f }, 100, 80, &scissor));
	assert(scissor.x == 0 && scissor.y == 0 && scissor.width == 15 && scissor.height == 13);
	assert(render_clip_to_scissor({ .x = 0.5f, .y = 0.5f, .width = 10.5f, .height = 5.5f }, 100, 80, &scissor));
	assert(scissor.x == 0 && scissor.y == 0 && scissor.width == 11 && scissor.height == 6);
	assert(render_clip_to_scissor({ .x = 1.2f, .y = 1.2f, .width = 3.1f, .height = 2.1f }, 100, 80, &scissor));
	assert(scissor.x == 1 && scissor.y == 1 && scissor.width == 4 && scissor.height == 3);
	assert(render_clip_to_scissor({ .x = 0.0f, .y = 0.0f, .width = 10.2f, .height = 10.2f }, 10, 10, &scissor));
	assert(scissor.x == 0 && scissor.y == 0 && scissor.width == 10 && scissor.height == 10);
	assert(!render_clip_to_scissor({ .x = 100.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f }, 100, 80, &scissor));
	assert(!render_clip_to_scissor(render_clip_empty(), 100, 80, &scissor));
	assert(!render_clip_to_scissor({ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f }, 0, 80, &scissor));
	assert(!render_clip_to_scissor({ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 10.0f }, 100, 0, &scissor));

	Rect logical  = { .x = 10.0f, .y = 20.0f, .width = 40.0f, .height = 30.0f };
	Rect physical = render_clip_to_physical(logical, 1.25f);
	assert(physical.x == 12.5f && physical.y == 25.0f && physical.width == 50.0f && physical.height == 37.5f);
	assert(render_clip_to_scissor(physical, 100, 100, &scissor));
	assert(scissor.x == 12 && scissor.y == 25 && scissor.width == 51 && scissor.height == 38);
	Rect nonuniform = render_clip_to_physical_xy(logical, 2.0f, 0.5f);
	assert(nonuniform.x == 20.0f && nonuniform.y == 10.0f && nonuniform.width == 80.0f && nonuniform.height == 15.0f);
	assert(render_clip_rects_equal(render_clip_to_physical(logical, 0.0f), render_clip_empty()));
	assert(render_clip_rects_equal(render_clip_to_physical(logical, -1.0f), render_clip_empty()));
	float nan_scale = math::sqrt(-1.0f);
	assert(render_clip_rects_equal(render_clip_to_physical_xy(logical, 1.0f, nan_scale), render_clip_empty()));

	RenderTransform transform = {
		.translation = { 100.0f, 50.0f },
		.scale = { 2.0f, 2.0f },
		.rotation_radians = math::PI * 0.5f,
	};
	Vec2 point = render_transform_point(transform, { 10.0f, 0.0f });
	assert(math::is_approx(point[0], 100.0f, 0.001f));
	assert(math::is_approx(point[1], 70.0f, 0.001f));
	Rect rotated = render_transform_rect({ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 20.0f }, transform);
	assert(math::is_approx(rotated.x, 60.0f, 0.001f));
	assert(math::is_approx(rotated.y, 50.0f, 0.001f));
	assert(math::is_approx(rotated.width, 40.0f, 0.001f));
	assert(math::is_approx(rotated.height, 20.0f, 0.001f));
	Rect identity = render_transform_rect(
		{ .x = 3.0f, .y = 4.0f, .width = 5.0f, .height = 6.0f },
		render_transform_identity()
	);
	assert(identity.x == 3.0f && identity.y == 4.0f && identity.width == 5.0f && identity.height == 6.0f);
	RenderTransform zero_scale = { .translation = { 5.0f, 6.0f }, .scale = { 0.0f, 0.0f }, .rotation_radians = 0.0f };
	Rect translated = render_transform_rect({ .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f }, zero_scale);
	assert(translated.x == 6.0f && translated.y == 8.0f && translated.width == 3.0f && translated.height == 4.0f);
	float nan_value = math::sqrt(-1.0f);
	assert(render_clip_rects_equal(
		render_transform_rect(logical, { .scale = { nan_value, 1.0f } }),
		render_clip_empty()
	));
}

fn void test_render_clip_null_backend_diagnostics_and_determinism()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	for (int run = 0; run < 2; run++)
	{
		assert(render_begin_frame({ 1, 2, 3, 255 }, &error));
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f }, { 255, 0, 0, 255 });
		assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 20.0f, .height = 20.0f }));
		render_draw_list_line(&list, { 0.0f, 0.0f }, { 10.0f, 10.0f }, 1.0f, { 0, 255, 0, 255 });
		assert(render_draw_list_push_clip(&list, { .x = 10.0f, .y = 0.0f, .width = 20.0f, .height = 20.0f }));
		render_draw_list_rect(&list, { .x = 12.0f, .y = 2.0f, .width = 4.0f, .height = 4.0f }, { 0, 0, 255, 255 });
		assert(render_draw_list_pop_clip(&list));
		assert(render_draw_list_pop_clip(&list));
		render_draw_list_end(&list);
		assert(render_submit_draw_list(&list, &error));
		assert(render_end_frame(&error));
		RenderClipDiagnostics expected;
		render_draw_list_clip_diagnostics(&list, &expected);
		RenderClipDiagnostics actual = g_null.clip_diagnostics;
		assert(actual.depth == expected.depth && actual.pushes == expected.pushes && actual.pops == expected.pops);
		assert(actual.intersections == expected.intersections && actual.empty_pushes == expected.empty_pushes);
		assert(render_clip_rects_equal(actual.current, expected.current));
		assert(actual.depth == 0 && actual.pushes == 2 && actual.pops == 2 && actual.intersections == 1);
		assert(g_null.commands.len() == 7);
		assert(g_null.commands.get(3).kind == RenderDrawCommandKind.CLIP_PUSH);
		assert(g_null.commands.get(3).rect.x == 10.0f && g_null.commands.get(3).rect.width == 10.0f);
	}
}