module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::render_primitives_helpers;

fn void test_render_primitives_geometry_degenerate_outlines()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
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
	assert(list.commands.len() == 3);
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(i), null);
		assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES);
		assert(geometry.vertices.len() == 0);
		render_primitive_geometry_destroy(&geometry);
	}
}

fn void test_render_primitives_geometry_adaptive_rounded_segments()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	Rect rect = { .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 16.0f };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rounded_rect_ex(&list, rect, 7.0f, 0, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_rounded_rect_ex(&list, rect, 7.0f, 1, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_rounded_rect_ex(&list, rect, 7.0f, 2, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_rounded_rect_ex(&list, rect, 7.0f, 4, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_rounded_rect_lines(&list, rect, 7.0f, 2.0f, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_end(&list);
	assert(list.commands.get(0).segments == 0 && list.commands.get(1).segments == 1);
	sz[5] counts;
	for (int i = 0; i < 4; i++)
	{
		RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(i), null);
		assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES);
		counts[i] = geometry.vertices.len();
		render_primitive_geometry_destroy(&geometry);
	}
	assert(counts[0] == 54 && counts[1] == 54 && counts[2] == 54 && counts[3] == 78);
	RenderPrimitiveGeometry lines = render_primitives_helpers::geometry_for(&list, list.commands.get(4), null);
	assert(lines.topology == RenderPrimitiveTopology.TRIANGLES && lines.vertices.len() == 120);
	render_primitive_geometry_destroy(&lines);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rounded_rect_lines(&list, rect, 7.0f, 1.0f, { (char)255, (char)0, (char)0, (char)255 });
	render_draw_list_end(&list);
	lines = render_primitives_helpers::geometry_for(&list, list.commands.get(0), null);
	assert(lines.topology == RenderPrimitiveTopology.LINES && lines.vertices.len() == 40);
	render_primitive_geometry_destroy(&lines);
}

fn void test_render_primitives_geometry_winding_matches_raylib()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 8.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_line(&list, { 0.0f, 0.0f }, { 10.0f, 0.0f }, 4.0f, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_circle(&list, { 20.0f, 20.0f }, 8.0f, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_circle_sector(
		&list,
		{ 20.0f, 20.0f },
		8.0f,
		0.0f,
		math::PI,
		8,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		4,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 24.0f, .height = 16.0f },
		6.0f,
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_ring(
		&list,
		{ 20.0f, 20.0f },
		4.0f,
		9.0f,
		0.0f,
		math::PI * 2.0f,
		12,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_quad(
		&list,
		{ { 0.0f, 0.0f }, { 0.0f, 8.0f }, { 8.0f, 8.0f }, { 8.0f, 0.0f } },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		1,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 0.0f, 0.0f },
		{ 0.0f, 4.0f },
		{ 4.0f, 0.0f },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for_texture(
			&list,
			list.commands.get(i),
			null,
			4,
			4
		);
		assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES);
		assert(geometry.vertices.len() >= 3 && geometry.vertices.len() % 3 == 0);
		bool nonzero = false;
		for (sz v = 0; v < geometry.vertices.len(); v += 3)
		{
			Vec2 a     = geometry.vertices.get(v).position;
			Vec2 b     = geometry.vertices.get(v + 1).position;
			Vec2 c     = geometry.vertices.get(v + 2).position;
			float area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
			assert(area <= 0.001f);
			if (area < -0.001f) nonzero = true;
		}
		assert(nonzero);
		render_primitive_geometry_destroy(&geometry);
	}
}

fn void test_render_primitives_geometry_rotation_nonuniform_and_triangle_cull()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 6.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 0.0f, 0.0f },
		{ 0.0f, 4.0f },
		{ 4.0f, 0.0f },
		{ (char)0, (char)255, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	RenderTransformStack stack = { };
	assert(render_transform_stack_push(
		&stack,
		{
			.translation = { 40.0f, 30.0f },
			.scale = { 2.0f, 1.0f },
			.rotation_radians = math::PI * 0.5f,
		}
	));
	RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(0), &stack);
	assert(geometry.vertices.len() == 6);
	Vec2[6] expected = {
		{ 40.0f, 30.0f },
		{ 34.0f, 30.0f },
		{ 34.0f, 50.0f },
		{ 40.0f, 30.0f },
		{ 34.0f, 50.0f },
		{ 40.0f, 50.0f },
	};
	for (int i = 0; i < 6; i++)
	{
		assert(math::is_approx(geometry.vertices.get((usz)i).position[0], expected[i][0], 0.001f));
		assert(math::is_approx(geometry.vertices.get((usz)i).position[1], expected[i][1], 0.001f));
	}
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(1), &stack);
	assert(geometry.vertices.len() == 3);
	render_primitive_geometry_destroy(&geometry);
	RenderTransformStack mirrored = { };
	assert(render_transform_stack_push(
		&mirrored,
		{ .translation = { 0.0f, 0.0f }, .scale = { -1.0f, 1.0f }, .rotation_radians = 0.0f }
	));
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(1), &mirrored);
	assert(geometry.vertices.len() == 0);
	render_primitive_geometry_destroy(&geometry);
}