module yun::render @test;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import std::math::geometry;
import yun::test_support;
import yun::ui;

fn void test_render_glass_material_null_params_lifecycle_and_limits()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	RenderMaterialParams params = {
		.rect = { .x = 4.0f, .y = 6.0f, .width = 32.0f, .height = 24.0f },
		.radius = 5.0f,
		.clip_mode = RenderMaterialClipMode.FULL,
		.color = { (char)255, (char)128, (char)0, (char)224 },
		.edge_color = { (char)210, (char)225, (char)255, (char)255 },
		.fade = 2.0f,
		.blur_radius = 8.0f,
		.refraction = 2.0f,
		.edge_highlight = 0.5f,
	};
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = params }, &error) == 0);
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(!render_glass_supported());
	assert(!render_glass_draw(
		{ .rect = params.rect, .radius = 5.0f, .blur_radius = 8.0f, .refraction = 0.0f, .edge_highlight = 0.5f },
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);

	assert(render_init("null-test", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_GLASS) != 0);
	RenderMaterial material = render_material_create(
		{ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = params },
		&error
	);
	assert(material != 0 && error.kind == RenderErrorKind.NONE);
	RenderMaterialInfo material_info;
	assert(render_material_get_info(material, &material_info, &error));
	assert(material_info.kind == RenderMaterialKind.GLASS_BACKDROP);
	assert(material_info.backend == RenderBackendKind.NULL_TEST);
	assert(material_info.params.blur_radius == 8.0f && material_info.params.refraction == 2.0f);
	assert(material_info.params.edge_highlight == 0.5f);
	assert(((int)material_info.params.edge_color[0] & 0xFF) == 210);
	assert(render_material_set_float(material, "blur_radius", 12.0f, &error));
	assert(render_material_set_float(material, "refraction", 4.0f, &error));
	assert(render_material_set_float(material, "edge_highlight", 0.75f, &error));
	assert(render_material_set_float(material, "tint_strength", 0.5f, &error));
	assert(render_material_set_vec4(material, "edge_color", { 0.25f, 0.5f, 1.0f, 1.0f }, &error));
	RenderMaterialParams got;
	assert(render_material_get_params(material, &got, &error));
	assert(got.blur_radius == 12.0f && got.refraction == 4.0f && got.edge_highlight == 0.75f);
	assert(((int)got.color[3] & 0xFF) == 128);
	assert(((int)got.edge_color[0] & 0xFF) == 64 && ((int)got.edge_color[2] & 0xFF) == 255);

	assert(!render_material_set_float(material, "blur_radius", RENDER_GLASS_MAX_BLUR_RADIUS + 1.0f, &error));
	assert(error.kind == RenderErrorKind.LIMIT);
	assert(!render_material_set_float(material, "refraction", RENDER_GLASS_MAX_REFRACTION + 0.5f, &error));
	assert(error.kind == RenderErrorKind.LIMIT);
	assert(!render_material_set_float(material, "blur_radius", -1.0f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_float(material, "edge_highlight", 1.5f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_float(material, "tint_strength", 1.5f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_vec4(material, "edge_color", { 1.5f, 0.0f, 0.0f, 1.0f }, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	RenderMaterialParams bad = params;
	bad.blur_radius = RENDER_GLASS_MAX_BLUR_RADIUS + 1.0f;
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = bad }, &error) == 0);
	assert(error.kind == RenderErrorKind.LIMIT);
	bad = params;
	bad.refraction = -0.1f;
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = bad }, &error) == 0);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.edge_highlight = 1.1f;
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = bad }, &error) == 0);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.blur_radius = RENDER_GLASS_MAX_BLUR_RADIUS;
	bad.refraction = RENDER_GLASS_MAX_REFRACTION;
	bad.edge_highlight = 1.0f;
	RenderMaterial boundary = render_material_create(
		{ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = bad },
		&error
	);
	assert(boundary != 0);
	assert(render_material_set_float(material, "translation_x", 3.0f, &error));
	assert(render_material_set_float(material, "translation_y", -2.0f, &error));
	assert(render_material_set_float(material, "scale_x", 2.0f, &error));
	assert(render_material_set_float(material, "scale_y", 2.0f, &error));
	RenderMaterialParams effective;
	assert(render_material_effective(material, &effective, &error));
	assert(effective.rect.x == 11.0f && effective.rect.y == 10.0f && effective.rect.width == 64.0f);
	assert(effective.blur_radius == 24.0f && effective.refraction == 8.0f);
	assert(effective.edge_highlight == 0.75f && effective.transform.scale[0] == 1.0f);

	RenderMaterial zero = render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP }, &error);
	assert(zero != 0);
	RenderMaterialParams zero_params;
	assert(render_material_get_params(zero, &zero_params, &error));
	assert(render_material_color_is_zero(zero_params.color));
	RenderTexture texture_handle = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture_handle != 0);
	assert(!render_material_get_info(texture_handle, &material_info, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_material_destroy(zero));
	assert(render_material_destroy(boundary));
	assert(render_material_destroy(material));
	assert(!render_material_destroy(material));
	assert(!render_material_get_params(material, &got, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);

	RenderMaterial fresh = render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP }, &error);
	assert(fresh != 0);
	assert(render_material_destroy(fresh));
	RenderMaterial[RENDER_MAX_MATERIALS] table;
	for (int i = 0; i < RENDER_MAX_MATERIALS; i++)
	{
		table[i] = render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP }, &error);
		assert(table[i] != 0);
	}
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP }, &error) == 0);
	assert(error.kind == RenderErrorKind.LIMIT);
	for (int i = 0; i < RENDER_MAX_MATERIALS; i++) assert(render_material_destroy(table[i]));
	RenderMaterial frame_material = render_material_create(
		{ .kind = RenderMaterialKind.GLASS_BACKDROP, .params = params },
		&error
	);
	assert(frame_material != 0);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_material_create({ .kind = RenderMaterialKind.GLASS_BACKDROP }, &error) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_material_destroy(frame_material));
	assert(!render_material_set_float(frame_material, "blur_radius", 4.0f, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));
	assert(render_material_destroy(frame_material));
	assert(render_texture_destroy(texture_handle));
	assert(!render_material_destroy(frame_material));
}

fn void test_render_glass_null_recording_texture_policy_and_clip()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	char[16] pixels = {
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
		(char)255,
		(char)0,
		(char)0,
		(char)255,
	};
	RenderTexture texture = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0);
	assert(render_texture_upload(texture, { .width = 2, .height = 2, .pixels = &pixels[0], .row_stride = 8 }, &error));
	RenderTexture unuploaded = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	RenderTexture transfer_only = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST | RENDER_TEXTURE_USAGE_TRANSFER_SRC,
		},
		&error
	);
	assert(unuploaded != 0 && transfer_only != 0);
	RenderMaterial material = render_material_create(
		{
			.kind = RenderMaterialKind.GLASS_BACKDROP,
			.params = {
				.rect = { .x = 4.0f, .y = 6.0f, .width = 32.0f, .height = 24.0f },
				.radius = 8.0f,
				.color = { (char)30, (char)32, (char)40, (char)224 },
				.edge_color = { (char)210, (char)225, (char)255, (char)255 },
				.blur_radius = 8.0f,
				.refraction = 2.0f,
				.edge_highlight = 0.6f,
			},
		},
		&error
	);
	assert(material != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	RenderColor clear = { 0, 0, 0, (char)255 };
	assert(render_material_diagnostics().draws == 0);
	assert(render_begin_frame(clear, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, texture, white);
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_material_diagnostics().draws == 1);
	assert(g_null.resources.material_draws == 1);

	assert(render_begin_frame(clear, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, material, white);
	render_draw_list_end(&list);
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));
	assert(render_material_diagnostics().draws == 1);

	assert(render_begin_frame(clear, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, unuploaded, white);
	render_draw_list_end(&list);
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	assert(render_begin_frame(clear, &error));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, material, transfer_only, white);
	render_draw_list_end(&list);
	assert(!render_submit_draw_list(&list, &error) && error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));

	assert(render_begin_frame(clear, &error));
	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 4.0f, .y = 6.0f, .width = 8.0f, .height = 8.0f }));
	render_draw_list_material_texture(&list, material, texture, white);
	assert(render_draw_list_pop_clip(&list));
	assert(render_draw_list_push_clip(&list, { .x = 100.0f, .y = 100.0f, .width = 8.0f, .height = 8.0f }));
	render_draw_list_material_texture(&list, material, texture, white);
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	assert(render_material_diagnostics().draws == 2);
	assert(render_material_destroy(material));
	assert(render_texture_destroy(unuploaded));
	assert(render_texture_destroy(transfer_only));
	assert(render_texture_destroy(texture));
}

fn void test_render_glass_backdrop_fallback_budget_and_ui_status()
{
	render_shutdown();
	defer render_shutdown();
	test_support::reset_ui();
	defer test_support::reset_ui();
	RenderError error;
	assert(render_init("null-test", true, "", false, &error));
	render_glass_begin_frame();
	RenderGlassDiagnostics diagnostics = render_glass_diagnostics();
	assert(!diagnostics.supported);
	assert(diagnostics.max_surfaces == RENDER_GLASS_MAX_SURFACES_PER_FRAME);
	assert(diagnostics.surface_texture_size == RENDER_GLASS_SURFACE_TEXTURE_SIZE);
	assert(RENDER_GLASS_MAX_SURFACES_PER_FRAME > 0 && RENDER_GLASS_MAX_SURFACES_PER_FRAME <= 8);
	assert(RENDER_GLASS_BLUR_TAPS == 5);
	assert(RENDER_GLASS_BACKDROP_MAX_DIMENSION <= 320);
	assert(RENDER_GLASS_BACKDROP_MAX_PIXELS <= 65536);
	RenderGlassParams params = {
		.rect = { .x = 10.0f, .y = 10.0f, .width = 200.0f, .height = 120.0f },
		.radius = 8.0f,
		.blur_radius = 8.0f,
		.refraction = 2.0f,
		.edge_highlight = 0.5f,
		.tint = { (char)30, (char)32, (char)40, (char)224 },
		.edge_color = { (char)210, (char)225, (char)255, (char)255 },
	};
	assert(render_glass_validate_params(params, &error));
	RenderGlassParams bad = params;
	bad.rect.width = 0.0f;
	assert(!render_glass_validate_params(bad, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.blur_radius = RENDER_GLASS_MAX_BLUR_RADIUS + 1.0f;
	assert(!render_glass_validate_params(bad, &error) && error.kind == RenderErrorKind.LIMIT);
	bad = params;
	bad.refraction = -1.0f;
	assert(!render_glass_validate_params(bad, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.edge_highlight = 1.5f;
	assert(!render_glass_validate_params(bad, &error) && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_glass_draw(params, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	diagnostics = render_glass_diagnostics();
	assert(diagnostics.fallbacks == 1 && diagnostics.surfaces_drawn == 0 && diagnostics.frame_captures == 0);
	assert(diagnostics.last_reason.compare_to("backend_unsupported") == 0);

	ui::set_glass_mode(ui::GlassMode.FROSTED);
	ui::GlassStatus status = ui::glass_status();
	assert(status.configured == ui::GlassMode.FROSTED && status.effective == ui::GlassMode.OFF);
	assert(status.reason.compare_to("backend_unsupported") == 0 && !status.supported);
	ui::set_glass_mode(ui::GlassMode.LIQUID);
	ui::set_animations(false);
	status = ui::glass_status();
	assert(status.configured_name.compare_to("liquid") == 0 && status.effective_name.compare_to("off") == 0);
	assert(status.reason.compare_to("reduced_motion") == 0);
	ui::set_animations(true);
	status = ui::glass_status();
	assert(status.effective == ui::GlassMode.OFF && status.reason.compare_to("backend_unsupported") == 0);
	assert(!render_glass_note_fallback("budget"));
	diagnostics = render_glass_diagnostics();
	assert(diagnostics.fallbacks == 2 && diagnostics.last_reason.compare_to("budget") == 0);
	ui::set_glass_mode(ui::GlassMode.OFF);
	status = ui::glass_status();
	assert(status.configured == ui::GlassMode.OFF && status.effective == ui::GlassMode.OFF);
	assert(status.reason.compare_to("disabled") == 0);
}