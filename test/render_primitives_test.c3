module yun::render @test;

import raylib6::rl;
import std::core::mem;
import std::math;
import std::math::geometry;
import std::math::vector;
import yun::render_material_helpers;
import yun::test_support;

fn void test_render_primitives_null_recording_and_determinism()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_PRIMITIVES) != 0);
	RenderTexture texture = render_material_helpers::create_solid_texture(
		4,
		4,
		{ (char)10, (char)20, (char)30, (char)255 },
		&error
	);
	assert(texture != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	for (int run = 0; run < 2; run++)
	{
		assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_set_opacity(&list, 0.5f);
		render_draw_list_rect(
			&list,
			{ .x = 1.0f, .y = 2.0f, .width = 3.0f, .height = 4.0f },
			{ (char)100, (char)0, (char)0, (char)255 }
		);
		render_draw_list_set_opacity(&list, 1.0f);
		render_draw_list_rounded_rect_ex(
			&list,
			{ .x = 5.0f, .y = 6.0f, .width = 7.0f, .height = 8.0f },
			2.0f,
			8,
			{ (char)0, (char)100, (char)0, (char)255 }
		);
		render_draw_list_rounded_rect_lines(
			&list,
			{ .x = 9.0f, .y = 10.0f, .width = 11.0f, .height = 12.0f },
			3.0f,
			1.5f,
			{ (char)0, (char)0, (char)100, (char)255 }
		);
		render_draw_list_rect_lines(
			&list,
			{ .x = 9.0f, .y = 10.0f, .width = 11.0f, .height = 12.0f },
			1.0f,
			{ (char)0, (char)0, (char)100, (char)255 }
		);
		render_draw_list_line(
			&list,
			{ 0.0f, 0.0f },
			{ 20.0f, 10.0f },
			2.0f,
			{ (char)255, (char)0, (char)0, (char)255 }
		);
		render_draw_list_hairline(&list, { 0.0f, 5.0f }, { 20.0f, 5.0f }, { (char)255, (char)0, (char)0, (char)255 });
		render_draw_list_circle(&list, { 20.0f, 20.0f }, 6.0f, { (char)255, (char)0, (char)0, (char)255 });
		render_draw_list_circle_sector(
			&list,
			{ 20.0f, 20.0f },
			6.0f,
			0.0f,
			math::PI,
			8,
			{ (char)255, (char)0, (char)0, (char)255 }
		);
		render_draw_list_circle_lines(&list, { 20.0f, 20.0f }, 6.0f, { (char)255, (char)0, (char)0, (char)255 });
		render_draw_list_ring(
			&list,
			{ 20.0f, 20.0f },
			4.0f,
			8.0f,
			0.0f,
			math::PI,
			12,
			{ (char)255, (char)0, (char)0, (char)255 }
		);
		render_draw_list_ring_lines(
			&list,
			{ 20.0f, 20.0f },
			4.0f,
			8.0f,
			0.0f,
			math::PI,
			12,
			{ (char)255, (char)0, (char)0, (char)255 }
		);
		render_draw_list_triangle(
			&list,
			{ 0.0f, 0.0f },
			{ 10.0f, 0.0f },
			{ 0.0f, 10.0f },
			{ (char)255, (char)255, (char)0, (char)255 }
		);
		RenderQuad[2] quads = {
			{
				.positions = { { 0.0f, 0.0f }, { 0.0f, 4.0f }, { 4.0f, 4.0f }, { 4.0f, 0.0f } },
				.colors = {
					{ (char)255, (char)0, (char)0, (char)255 },
					{ (char)255, (char)0, (char)0, (char)255 },
					{ (char)255, (char)0, (char)0, (char)255 },
					{ (char)255, (char)0, (char)0, (char)255 },
				},
			},
			{
				.positions = { { 8.0f, 0.0f }, { 8.0f, 4.0f }, { 12.0f, 4.0f }, { 12.0f, 0.0f } },
				.colors = {
					{ (char)0, (char)255, (char)0, (char)255 },
					{ (char)0, (char)255, (char)0, (char)255 },
					{ (char)0, (char)255, (char)0, (char)255 },
					{ (char)0, (char)255, (char)0, (char)255 },
				},
			},
		};
		render_draw_list_quads(&list, quads[..]);
		render_draw_list_rect_gradient(
			&list,
			{ .x = 0.0f, .y = 10.0f, .width = 8.0f, .height = 8.0f },
			{ (char)255, (char)0, (char)0, (char)255 },
			{ (char)0, (char)255, (char)0, (char)255 },
			{ (char)0, (char)0, (char)255, (char)255 },
			{ (char)255, (char)255, (char)255, (char)255 }
		);
		render_draw_list_texture_pro(
			&list,
			texture,
			{ .x = 1.0f, .y = 2.0f, .width = 2.0f, .height = 2.0f },
			{ .x = 10.0f, .y = 20.0f, .width = 12.0f, .height = 8.0f },
			{ 1.0f, 2.0f },
			0.5f,
			{ (char)255, (char)255, (char)255, (char)128 }
		);
		assert(render_draw_list_push_transform(
			&list,
			{ .translation = { 5.0f, 6.0f }, .scale = { 2.0f, 2.0f }, .rotation_radians = 0.5f }
		));
		render_draw_list_circle(&list, { 1.0f, 2.0f }, 3.0f, { (char)10, (char)20, (char)30, (char)255 });
		assert(render_draw_list_pop_transform(&list));
		assert(render_draw_list_push_camera(
			&list,
			{
				.offset = { 100.0f, 80.0f },
				.target = { 10.0f, 20.0f },
				.rotation_radians = math::deg_to_rad(30.0f),
				.zoom = 2.0f,
			}
		));
		render_draw_list_triangle(
			&list,
			{ 0.0f, 0.0f },
			{ 4.0f, 0.0f },
			{ 0.0f, 4.0f },
			{ (char)1, (char)2, (char)3, (char)255 }
		);
		assert(render_draw_list_pop_transform(&list));
		render_draw_list_end(&list);
		assert(render_submit_draw_list(&list, &error));
		assert(render_end_frame(&error));
		assert(g_null.commands.len() == 21);
		assert(g_null.quads.len() == 3);
		assert(g_null.quad_batches == (ulong)(2 * (run + 1)));
		assert(g_null.quads_submitted == (ulong)(3 * (run + 1)));
		assert(g_null.commands.get(0).kind == RenderDrawCommandKind.RECT);
		assert(g_null.commands.get(0).opacity == 0.5f);
		assert(g_null.commands.get(1).kind == RenderDrawCommandKind.ROUNDED_RECT);
		assert(g_null.commands.get(1).segments == 8 && g_null.commands.get(1).opacity == 1.0f);
		assert(g_null.commands.get(2).kind == RenderDrawCommandKind.RECT_LINES);
		assert(g_null.commands.get(2).radius == 3.0f && g_null.commands.get(2).thickness == 1.5f);
		assert(g_null.commands.get(3).radius == 0.0f && g_null.commands.get(3).thickness == 1.0f);
		assert(g_null.commands.get(4).kind == RenderDrawCommandKind.LINE);
		assert(g_null.commands.get(5).kind == RenderDrawCommandKind.HAIRLINE);
		assert(g_null.commands.get(6).kind == RenderDrawCommandKind.CIRCLE);
		assert(g_null.commands.get(6).radius == 6.0f && g_null.commands.get(6).segments == 36);
		assert(g_null.commands.get(7).kind == RenderDrawCommandKind.CIRCLE_SECTOR);
		assert(g_null.commands.get(8).kind == RenderDrawCommandKind.CIRCLE_LINES);
		assert(g_null.commands.get(9).kind == RenderDrawCommandKind.RING);
		assert(g_null.commands.get(9).inner_radius == 4.0f && g_null.commands.get(9).radius == 8.0f);
		assert(g_null.commands.get(10).kind == RenderDrawCommandKind.RING_LINES);
		assert(g_null.commands.get(11).kind == RenderDrawCommandKind.TRIANGLE);
		assert(g_null.commands.get(12).kind == RenderDrawCommandKind.QUADS);
		assert(g_null.commands.get(12).quad_start == 0 && g_null.commands.get(12).quad_count == 2);
		assert(g_null.commands.get(13).kind == RenderDrawCommandKind.QUADS);
		assert(g_null.commands.get(13).quad_start == 2 && g_null.commands.get(13).quad_count == 1);
		RenderDrawCommand texture_command = g_null.commands.get(14);
		assert(texture_command.kind == RenderDrawCommandKind.TEXTURE);
		assert(texture_command.source.x == 1.0f && texture_command.source.width == 2.0f);
		assert(texture_command.origin[0] == 1.0f && texture_command.rotation == 0.5f);
		assert((int)texture_command.color[3] == 128);
		assert(g_null.commands.get(15).kind == RenderDrawCommandKind.TRANSFORM_PUSH);
		assert(g_null.commands.get(16).kind == RenderDrawCommandKind.CIRCLE);
		assert(g_null.commands.get(17).kind == RenderDrawCommandKind.TRANSFORM_POP);
		assert(g_null.commands.get(18).kind == RenderDrawCommandKind.TRANSFORM_PUSH);
		assert(g_null.commands.get(20).kind == RenderDrawCommandKind.TRANSFORM_POP);
		RenderTransformDiagnostics transform_diagnostics;
		render_draw_list_transform_diagnostics(&list, &transform_diagnostics);
		assert(transform_diagnostics.depth == 0 && transform_diagnostics.pushes == 2
			&& transform_diagnostics.pops == 2);
		assert(transform_diagnostics.invalid == 0 && transform_diagnostics.overflows == 0);
		assert(g_null.transform_commands == (ulong)(4 * (run + 1)));
		assert(g_null.transform_diagnostics.pushes == 2 && g_null.transform_diagnostics.pops == 2);
	}
	assert(render_texture_destroy(texture));
}

fn void test_render_primitives_transform_limits_and_validation()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	render_draw_list_begin(&list, 0, 0);
	RenderTransform identity = render_transform_identity();
	assert(render_draw_list_push_transform(&list, identity));
	assert(render_draw_list_pop_transform(&list));
	assert(!render_draw_list_pop_transform(&list));
	float nan_value         = math::sqrt(-1.0f);
	RenderTransform invalid = { .translation = { nan_value, 0.0f } };
	assert(!render_draw_list_push_transform(&list, invalid));
	for (int i = 0; i < RENDER_MAX_TRANSFORMS; i++)
	{
		assert(render_draw_list_push_transform(&list, { .translation = { (float)i, 0.0f } }));
	}
	assert(!render_draw_list_push_transform(&list, identity));
	for (int i = 0; i < RENDER_MAX_TRANSFORMS; i++) assert(render_draw_list_pop_transform(&list));
	render_draw_list_end(&list);
	RenderTransformDiagnostics diagnostics;
	render_draw_list_transform_diagnostics(&list, &diagnostics);
	assert(diagnostics.pushes == RENDER_MAX_TRANSFORMS + 1);
	assert(diagnostics.pops == RENDER_MAX_TRANSFORMS + 1);
	assert(diagnostics.invalid == 1 && diagnostics.overflows == 1);

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_set_opacity(&list, -2.0f);
	assert(render_draw_list_opacity(&list) == 0.0f);
	render_draw_list_set_opacity(&list, 5.0f);
	assert(render_draw_list_opacity(&list) == 1.0f);
	render_draw_list_set_opacity(&list, nan_value);
	assert(render_draw_list_opacity(&list) == 0.0f);
	RenderColor color = render_color_with_opacity({ (char)10, (char)20, (char)30, (char)200 }, 0.5f);
	assert((int)color[0] == 10 && (int)color[3] == 100);
	color = render_color_with_opacity({ (char)10, (char)20, (char)30, (char)200 }, nan_value);
	assert((int)color[3] == 0);
	render_draw_list_rounded_rect_ex(
		&list,
		{ .width = 10.0f, .height = 10.0f },
		2.0f,
		5000,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_circle_sector(
		&list,
		{ 0.0f, 0.0f },
		4.0f,
		0.0f,
		1.0f,
		-3,
		{ (char)255, (char)255, (char)255, (char)255 }
	);
	render_draw_list_end(&list);
	assert(list.commands.get(0).segments == RENDER_MAX_CURVE_SEGMENTS);
	assert(list.commands.get(1).segments == 0);

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_transform(&list, identity));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f },
				.color = { (char)0, (char)0, (char)0, (char)255 },
				.fade = 2.0f,
			},
		},
		&error
	);
	assert(material != 0);
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_transform(&list, identity));
	render_draw_list_material_rect(&list, material, { (char)255, (char)255, (char)255, (char)255 });
	assert(render_draw_list_pop_transform(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_end(&list);
	list.commands.push(
		{
			.kind = RenderDrawCommandKind.QUADS,
			.quad_start = 0,
			.quad_count = 1,
		}
	);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));
	assert(render_material_destroy(material));
}

fn void test_render_camera_transform_parity_and_queries()
{
	RLCamera2D[3] cameras = {
		{ .offset = { 400.0f, 300.0f }, .target = { 10.0f, 20.0f }, .rotation = 0.0f, .zoom = 1.0f },
		{ .offset = { 400.0f, 300.0f }, .target = { -15.0f, 42.5f }, .rotation = 37.0f, .zoom = 2.0f },
		{ .offset = { 123.0f, 456.0f }, .target = { 55.0f, -12.0f }, .rotation = -125.0f, .zoom = 0.5f },
	};
	Vec2[3] world_points = { { 0.0f, 0.0f }, { 120.0f, -80.0f }, { -50.0f, 230.0f } };
	for (int i = 0; i < 3; i++)
	{
		RenderCamera2D render_camera = {
			.offset = cameras[i].offset,
			.target = cameras[i].target,
			.rotation_radians = math::deg_to_rad(cameras[i].rotation),
			.zoom = cameras[i].zoom,
		};
		for (int p = 0; p < 3; p++)
		{
			Vec2 expected = rl::get_world_to_screen2d(world_points[p], cameras[i]);
			Vec2 actual   = render_camera_world_to_screen(render_camera, world_points[p]);
			assert(math::is_approx(actual[0], expected[0], 0.01f));
			assert(math::is_approx(actual[1], expected[1], 0.01f));
			Vec2 roundtrip = render_camera_screen_to_world(render_camera, actual);
			assert(math::is_approx(roundtrip[0], world_points[p][0], 0.01f));
			assert(math::is_approx(roundtrip[1], world_points[p][1], 0.01f));
		}
		Rect world  = { .x = -20.0f, .y = 5.0f, .width = 80.0f, .height = 60.0f };
		Rect screen = render_camera_world_rect_to_screen(render_camera, world);
		assert(math::is_approx(
			screen.x,
			render_transform_rect(world, render_camera_transform(render_camera)).x,
			0.001f
		));
	}
	RenderCamera2D zero_zoom = { .offset = { 10.0f, 20.0f }, .target = { 1.0f, 2.0f }, .zoom = 0.0f };
	Vec2 normalized          = render_camera_world_to_screen(zero_zoom, { 3.0f, 4.0f });
	assert(math::is_approx(normalized[0], 12.0f, 0.001f));
	assert(math::is_approx(normalized[1], 22.0f, 0.001f));
}