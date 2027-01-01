module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::render_primitives_helpers;

fn void test_render_primitives_geometry_rect_and_transform_stack()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	RenderDrawCommand command        = list.commands.get(0);
	RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, command, null);
	defer render_primitive_geometry_destroy(&geometry);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES);
	assert(geometry.vertices.len() == 6);
	assert(geometry.vertices.get(0).position[0] == 0.0f && geometry.vertices.get(0).position[1] == 0.0f);
	assert(geometry.vertices.get(1).position[0] == 0.0f && geometry.vertices.get(1).position[1] == 4.0f);
	assert(geometry.vertices.get(2).position[0] == 4.0f && geometry.vertices.get(2).position[1] == 4.0f);

	RenderTransformStack stack = { };
	assert(render_transform_stack_push(
		&stack,
		{
			.translation = { 10.0f, 20.0f },
			.scale = { 2.0f, 2.0f },
			.rotation_radians = 0.0f,
		}
	));
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, command, &stack);
	assert(geometry.vertices.len() == 6);
	assert(geometry.vertices.get(0).position[0] == 10.0f && geometry.vertices.get(0).position[1] == 20.0f);
	assert(geometry.vertices.get(2).position[0] == 18.0f && geometry.vertices.get(2).position[1] == 28.0f);
	assert(render_transform_stack_push(
		&stack,
		{
			.translation = { 0.0f, 0.0f },
			.scale = { 0.5f, 0.5f },
			.rotation_radians = 0.0f,
		}
	));
	Vec2 point = render_transform_stack_point(&stack, { 4.0f, 4.0f });
	assert(math::is_approx(point[0], 14.0f, 0.001f) && math::is_approx(point[1], 24.0f, 0.001f));
	RenderCamera2D camera = {
		.offset = { 100.0f, 50.0f },
		.target = { 0.0f, 0.0f },
		.rotation_radians = 0.0f,
		.zoom = 1.0f
	};
	RenderTransformStack camera_stack = { };
	assert(render_transform_stack_push(&camera_stack, render_camera_transform(camera)));
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, command, &camera_stack);
	Vec2 expected = render_camera_world_to_screen(camera, { 4.0f, 4.0f });
	assert(math::is_approx(geometry.vertices.get(2).position[0], expected[0], 0.001f));
	assert(math::is_approx(geometry.vertices.get(2).position[1], expected[1], 0.001f));
}

fn void test_render_primitives_geometry_rounded_and_lines()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 32.0f, .height = 24.0f },
		8.0f,
		4,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 32.0f, .height = 24.0f },
		8.0f,
		1.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rounded_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 32.0f, .height = 24.0f },
		8.0f,
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_rect_lines(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 20.0f, .height = 10.0f },
		2.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_line(&list, { 0.0f, 0.0f }, { 10.0f, 0.0f }, 2.0f, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_hairline(&list, { 0.0f, 0.0f }, { 10.0f, 0.0f }, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_end(&list);
	RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(0), null);
	defer render_primitive_geometry_destroy(&geometry);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 78);
	for (sz i = 0; i < geometry.vertices.len(); i++)
	{
		Vec2 position = geometry.vertices.get((usz)i).position;
		assert(position[0] >= -0.001f && position[0] <= 32.001f);
		assert(position[1] >= -0.001f && position[1] <= 24.001f);
	}
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(1), null);
	assert(geometry.topology == RenderPrimitiveTopology.LINES && geometry.vertices.len() == 40);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(2), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 120);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(3), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 24);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(4), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 6);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(5), null);
	assert(geometry.topology == RenderPrimitiveTopology.LINES && geometry.vertices.len() == 2);
	RenderDrawList zero_radius;
	render_draw_list_init(&zero_radius, mem);
	defer render_draw_list_destroy(&zero_radius);
	render_draw_list_begin(&zero_radius, 0, 0);
	render_draw_list_rounded_rect(
		&zero_radius,
		{ .width = 8.0f, .height = 8.0f },
		0.0f,
		{ (char)1, (char)2, (char)3, (char)255 }
	);
	render_draw_list_end(&zero_radius);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&zero_radius, zero_radius.commands.get(0), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 6);
}

fn void test_render_primitives_geometry_curves()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_circle(&list, { 20.0f, 20.0f }, 10.0f, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_circle_sector(
		&list,
		{ 20.0f, 20.0f },
		10.0f,
		0.0f,
		math::PI,
		8,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_circle_lines(&list, { 20.0f, 20.0f }, 10.0f, { (char)255, (char)255, (char)255, (char)255 });
	render_draw_list_ring(
		&list,
		{ 20.0f, 20.0f },
		4.0f,
		10.0f,
		0.0f,
		math::PI,
		12,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_ring_lines(
		&list,
		{ 20.0f, 20.0f },
		4.0f,
		10.0f,
		0.0f,
		math::PI,
		12,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 0.0f, 0.0f },
		{ 0.0f, 4.0f },
		{ 4.0f, 0.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_triangle(
		&list,
		{ 0.0f, 0.0f },
		{ 4.0f, 0.0f },
		{ 0.0f, 4.0f },
		{ (char)255, (char)0, (char)0, (char)255 }
	);
	render_draw_list_end(&list);
	RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(0), null);
	defer render_primitive_geometry_destroy(&geometry);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 108);
	for (int i = 0; i < 3; i++)
	{
		Vec2 center = geometry.vertices.get((usz)(i * 3)).position;
		assert(math::is_approx(center[0], 20.0f, 0.001f) && math::is_approx(center[1], 20.0f, 0.001f));
		Vec2 outer   = geometry.vertices.get((usz)(i * 3 + 1)).position;
		float radius = math::sqrt((outer[0] - 20.0f) * (outer[0] - 20.0f) + (outer[1] - 20.0f) * (outer[1] - 20.0f));
		assert(math::is_approx(radius, 10.0f, 0.01f));
	}
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(1), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 24);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(2), null);
	assert(geometry.topology == RenderPrimitiveTopology.LINES && geometry.vertices.len() == 72);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(3), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 72);
	for (sz i = 0; i < geometry.vertices.len(); i++)
	{
		Vec2 position = geometry.vertices.get((usz)i).position;
		float radius = math::sqrt(
			(position[0] - 20.0f) * (position[0] - 20.0f) + (position[1] - 20.0f) * (position[1] - 20.0f)
		);
		assert(radius >= 3.99f && radius <= 10.01f);
	}
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(4), null);
	assert(geometry.topology == RenderPrimitiveTopology.LINES && geometry.vertices.len() == 52);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(5), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 3);
	assert(geometry.vertices.get(2).position[0] == 4.0f);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(6), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 0);
}

fn void test_render_primitives_geometry_quads_texture_and_opacity()
{
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_set_opacity(&list, 0.5f);
	render_draw_list_rect(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ (char)10, (char)20, (char)30, (char)200 }
	);
	render_draw_list_set_opacity(&list, 1.0f);
	render_draw_list_rect_gradient(
		&list,
		{ .x = 0.0f, .y = 0.0f, .width = 10.0f, .height = 20.0f },
		{ (char)255, (char)0, (char)0, (char)255 },
		{ (char)0, (char)255, (char)0, (char)255 },
		{ (char)0, (char)0, (char)255, (char)255 },
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		1,
		{ .x = 1.0f, .y = 1.0f, .width = 2.0f, .height = 2.0f },
		{ .x = 10.0f, .y = 20.0f, .width = 12.0f, .height = 8.0f },
		{ 1.0f, 2.0f },
		0.5f,
		{ (char)255, (char)255, (char)255, (char)128 }
	);
	render_draw_list_texture_pro(
		&list,
		1,
		{ .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_texture_pro(
		&list,
		1,
		{ .x = 0.0f, .y = 0.0f, .width = -2.0f, .height = -2.0f },
		{ .x = 0.0f, .y = 0.0f, .width = -4.0f, .height = -4.0f },
		{ 0.0f, 0.0f },
		0.0f,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	RenderPrimitiveGeometry geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(0), null);
	defer render_primitive_geometry_destroy(&geometry);
	assert(geometry.vertices.len() == 6);
	assert((int)geometry.vertices.get(0).color[3] == 100);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(1), null);
	assert(geometry.topology == RenderPrimitiveTopology.TRIANGLES && geometry.vertices.len() == 6);
	assert((int)geometry.vertices.get(0).color[0] == 255 && (int)geometry.vertices.get(0).color[1] == 0);
	assert((int)geometry.vertices.get(
		2
	).color[2] == 255 && (int)geometry.vertices.get(
		5
	).color[0] == 255 && (int)geometry.vertices.get(5).color[1] == 255);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(2), null);
	assert(geometry.vertices.len() == 6);
	assert(math::is_approx(geometry.vertices.get(0).uv[0], 0.25f, 0.001f));
	assert(math::is_approx(geometry.vertices.get(0).uv[1], 0.25f, 0.001f));
	Vec2 expected_tl = {
		10.0f + math::cos(0.5f) * -1.0f - math::sin(0.5f) * -2.0f,
		20.0f + math::sin(0.5f) * -1.0f + math::cos(0.5f) * -2.0f,
	};
	assert(math::is_approx(geometry.vertices.get(0).position[0], expected_tl[0], 0.001f));
	assert(math::is_approx(geometry.vertices.get(0).position[1], expected_tl[1], 0.001f));
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(3), null);
	assert(geometry.vertices.len() == 6);
	assert(geometry.vertices.get(0).uv[0] == 0.0f && geometry.vertices.get(0).uv[1] == 0.0f);
	assert(geometry.vertices.get(1).uv[0] == 0.0f && geometry.vertices.get(1).uv[1] == 1.0f);
	assert(geometry.vertices.get(2).uv[0] == 1.0f && geometry.vertices.get(2).uv[1] == 1.0f);
	render_primitive_geometry_destroy(&geometry);
	geometry = render_primitives_helpers::geometry_for(&list, list.commands.get(4), null);
	assert(geometry.vertices.len() == 6);
	assert(geometry.vertices.get(0).uv[0] == 0.5f && geometry.vertices.get(0).uv[1] == 0.5f);
	assert(geometry.vertices.get(1).uv[0] == 0.5f && geometry.vertices.get(1).uv[1] == 0.0f);
	assert(geometry.vertices.get(2).uv[0] == 0.0f && geometry.vertices.get(2).uv[1] == 0.0f);
	assert(geometry.vertices.get(0).position[0] == 0.0f && geometry.vertices.get(0).position[1] == 0.0f);
	assert(geometry.vertices.get(1).position[0] == 0.0f && geometry.vertices.get(1).position[1] == 4.0f);
	assert(geometry.vertices.get(2).position[0] == 4.0f && geometry.vertices.get(2).position[1] == 4.0f);
}