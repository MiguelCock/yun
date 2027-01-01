module yun::render @test;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import yun::test_support;

fn void test_render_material_null_lifecycle_handles_params_and_limits()
{
	render_shutdown();
	defer render_shutdown();
	RenderError error;
	RenderMaterialParams params = {
		.rect = { .x = 4.0f, .y = 6.0f, .width = 32.0f, .height = 24.0f },
		.radius = 5.0f,
		.clip_mode = RenderMaterialClipMode.FULL,
		.color = { (char)255, (char)128, (char)0, (char)255 },
		.fade = 8.0f,
	};
	assert(render_material_create({ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP, .params = params }, &error) == 0);
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(render_init("null-test", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_MATERIALS) != 0);
	RenderMaterialDiagnostics initial = render_material_diagnostics();
	assert(initial.active == 0 && initial.capacity == RENDER_MAX_MATERIALS);
	assert(initial.created == 0 && initial.destroyed == 0 && initial.draws == 0);

	RenderMaterial rounded = render_material_create({ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP }, &error);
	assert(rounded != 0 && error.kind == RenderErrorKind.NONE);
	RenderMaterialInfo material_info;
	assert(render_material_get_info(rounded, &material_info, &error));
	assert(material_info.kind == RenderMaterialKind.ROUNDED_SURFACE_CLIP);
	assert(material_info.backend == RenderBackendKind.NULL_TEST);
	assert(material_info.params.color[0] == (char)255 && material_info.params.color[3] == (char)255);
	RenderMaterialParams got;
	assert(render_material_get_params(rounded, &got, &error));
	assert(got.rect.width == 0.0f && got.radius == 0.0f);

	assert(render_material_set_params(rounded, params, &error));
	assert(render_material_get_params(rounded, &got, &error));
	assert(got.rect.x == 4.0f && got.rect.y == 6.0f && got.radius == 5.0f && got.fade == 8.0f);
	assert(got.color[0] == (char)255 && got.color[1] == (char)128 && got.color[2] == (char)0);
	assert(render_material_set_vec4(rounded, "rect", { 10.0f, 12.0f, 40.0f, 20.0f }, &error));
	assert(render_material_set_vec4(rounded, "color", { 0.5f, 0.25f, 1.0f, 1.0f }, &error));
	assert(render_material_set_float(rounded, "radius", 7.5f, &error));
	assert(render_material_set_float(rounded, "fade", 9.0f, &error));
	assert(render_material_set_float(rounded, "top_only", 2.0f, &error));
	assert(render_material_set_float(rounded, "translation_x", 3.0f, &error));
	assert(render_material_set_float(rounded, "translation_y", -2.0f, &error));
	assert(render_material_set_float(rounded, "scale_x", 2.0f, &error));
	assert(render_material_set_float(rounded, "scale_y", 2.0f, &error));
	assert(render_material_get_params(rounded, &got, &error));
	assert(got.rect.x == 10.0f && got.rect.y == 12.0f && got.rect.width == 40.0f && got.rect.height == 20.0f);
	assert(got.radius == 7.5f && got.fade == 9.0f && got.clip_mode == RenderMaterialClipMode.BOTTOM_ONLY);
	assert(((int)got.color[0] & 0xFF) == 128 && ((int)got.color[1] & 0xFF) == 64);
	assert(got.transform.translation[0] == 3.0f && got.transform.scale[0] == 2.0f);
	RenderMaterialParams effective;
	assert(render_material_effective(rounded, &effective, &error));
	assert(effective.rect.x == 23.0f && effective.rect.y == 22.0f && effective.rect.width == 80.0f
		&& effective.rect.height == 40.0f);
	assert(effective.radius == 15.0f && effective.fade == 18.0f && effective.transform.scale[0] == 1.0f);

	assert(!render_material_set_vec4(rounded, "bogus", { 0.0f, 0.0f, 0.0f, 0.0f }, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_vec4(rounded, "color", { 1.5f, 0.0f, 0.0f, 1.0f }, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_float(rounded, "radius", -1.0f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_float(rounded, "clip_mode", 1.5f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(!render_material_set_float(rounded, "rotation_radians", 0.5f, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(!render_material_set_float(rounded, "bogus", 1.0f, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);

	assert(render_material_create({ .kind = RenderMaterialKind.NONE }, &error) == 0);
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	int unknown_kind = 99;
	assert(render_material_create({ .kind = (RenderMaterialKind)unknown_kind }, &error) == 0);
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	RenderMaterialParams bad = params;
	bad.rect.width = -1.0f;
	assert(render_material_create(
		{ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP, .params = bad },
		&error
	) == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.radius = -0.5f;
	assert(render_material_create(
		{ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP, .params = bad },
		&error
	) == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.fade = -1.0f;
	assert(render_material_create(
		{ .kind = RenderMaterialKind.INNER_SHADOW, .params = bad },
		&error
	) == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	int bad_clip_mode = 9;
	bad.clip_mode = (RenderMaterialClipMode)bad_clip_mode;
	assert(render_material_create(
		{ .kind = RenderMaterialKind.INNER_SHADOW, .params = bad },
		&error
	) == 0 && error.kind == RenderErrorKind.INVALID_ARGUMENT);
	bad = params;
	bad.transform.rotation_radians = 1.0f;
	assert(render_material_create(
		{ .kind = RenderMaterialKind.INNER_SHADOW, .params = bad },
		&error
	) == 0 && error.kind == RenderErrorKind.UNSUPPORTED);

	RenderMaterial inner = render_material_create(
		{ .kind = RenderMaterialKind.INNER_SHADOW, .params = params },
		&error
	);
	assert(inner != 0 && inner != rounded);
	assert(!render_material_get_info(rounded + 1, &material_info, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_material_set_params(inner, params, &error));
	assert(error.kind == RenderErrorKind.NONE);
	RenderTexture texture = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8 },
		&error
	);
	assert(texture != 0);
	assert(!render_material_get_info(texture, &material_info, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(!render_material_get_params(0, &got, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);

	assert(render_material_destroy(inner));
	assert(!render_material_destroy(inner));
	assert(!render_material_get_params(inner, &got, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	RenderMaterial[RENDER_MAX_MATERIALS] table;
	int count = 1;
	table[0] = rounded;
	for (int i = 1; i < RENDER_MAX_MATERIALS; i++)
	{
		table[i] = render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW, .params = params }, &error);
		assert(table[i] != 0);
		count++;
	}
	assert(count == RENDER_MAX_MATERIALS);
	assert(render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW }, &error) == 0);
	assert(error.kind == RenderErrorKind.LIMIT);
	for (int i = 0; i < RENDER_MAX_MATERIALS; i++) assert(render_material_destroy(table[i]));
	RenderMaterial replacement = render_material_create({ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP }, &error);
	assert(replacement != 0 && replacement != rounded);

	assert(render_material_set_vec4(replacement, "color", { 0.0f, 0.0f, 0.0f, 0.0f }, &error));
	assert(render_material_get_params(replacement, &got, &error));
	assert(got.color[0] == 0 && got.color[1] == 0 && got.color[2] == 0 && got.color[3] == 0);
	RenderMaterial zero_init_rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = { .color = { (char)0, (char)0, (char)0, (char)0 } },
		},
		&error
	);
	assert(zero_init_rounded != 0);
	RenderMaterialParams transparent_params;
	assert(render_material_get_params(zero_init_rounded, &transparent_params, &error));
	assert(transparent_params.color[0] == (char)255 && transparent_params.color[3] == (char)255);
	RenderMaterialParams clear_params = params;
	clear_params.color = { (char)0, (char)0, (char)0, (char)0 };
	assert(render_material_set_params(replacement, clear_params, &error));
	assert(render_material_get_params(replacement, &transparent_params, &error));
	assert(render_material_color_is_zero(transparent_params.color));
	assert(render_material_set_vec4(replacement, "color", { 0.0f, 0.0f, 0.0f, 0.0f }, &error));
	assert(render_material_get_params(replacement, &transparent_params, &error));
	assert(render_material_color_is_zero(transparent_params.color));
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW }, &error) == 0);
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_material_destroy(replacement));
	assert(!render_material_set_float(replacement, "radius", 1.0f, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_material_set_params(replacement, params, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(!render_material_set_vec4(replacement, "rect", { 1.0f, 2.0f, 3.0f, 4.0f }, &error));
	assert(error.kind == RenderErrorKind.FRAME_ACTIVE);
	assert(render_end_frame(&error));
	assert(render_material_destroy(zero_init_rounded));
	assert(render_material_destroy(replacement));
	RenderMaterialDiagnostics final = render_material_diagnostics();
	assert(final.active == 0 && final.created == final.destroyed);
	assert(final.updates > 0);
	render_shutdown();
	assert(!render_material_destroy(rounded));
	assert(render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW }, &error) == 0);
	assert(error.kind == RenderErrorKind.NOT_INITIALIZED);
	assert(render_init("null-test", true, "", false, &error));
	assert(render_material_get_info(rounded, &material_info, &error) == false);
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
}

fn void test_render_material_null_recording_validation_and_clip()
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
	RenderTextureUpload upload = {
		.width = 2,
		.height = 2,
		.pixels = &pixels[0],
		.row_stride = 8,
	};
	assert(render_texture_upload(texture, upload, &error));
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
	RenderMaterialParams rounded_params = {
		.rect = { .x = 4.0f, .y = 6.0f, .width = 32.0f, .height = 24.0f },
		.radius = 6.0f,
		.clip_mode = RenderMaterialClipMode.FULL,
		.fade = 4.0f,
	};
	RenderMaterial rounded = render_material_create(
		{ .kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP, .params = rounded_params },
		&error
	);
	RenderMaterial inner = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 4.0f, .y = 6.0f, .width = 32.0f, .height = 24.0f },
				.radius = 4.0f,
				.color = { (char)0, (char)0, (char)0, (char)160 },
				.fade = 10.0f,
			},
		},
		&error
	);
	assert(rounded != 0 && inner != 0);
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	for (int run = 0; run < 2; run++)
	{
		assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_rect(&list, { .x = 0.0f, .y = 0.0f, .width = 8.0f, .height = 8.0f }, { 1, 2, 3, 255 });
		assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 32.0f }));
		render_draw_list_material_texture(&list, rounded, texture, { 255, 255, 255, 255 });
		render_draw_list_material_rect(&list, inner, { 255, 255, 255, 255 });
		render_draw_list_texture(
			&list,
			texture,
			{ .x = 1.0f, .y = 1.0f, .width = 2.0f, .height = 2.0f },
			{ 255, 255, 255, 255 }
		);
		render_draw_list_line(&list, { 0.0f, 0.0f }, { 8.0f, 8.0f }, 1.0f, { 255, 0, 0, 255 });
		assert(render_draw_list_pop_clip(&list));
		render_draw_list_end(&list);
		assert(render_submit_draw_list(&list, &error));
		assert(render_end_frame(&error));
		assert(g_null.commands.len() == 7);
		assert(g_null.commands.get(2).kind == RenderDrawCommandKind.MATERIAL);
		assert(g_null.commands.get(2).material == rounded && g_null.commands.get(2).texture == texture);
		assert(g_null.commands.get(3).kind == RenderDrawCommandKind.MATERIAL);
		assert(g_null.commands.get(3).material == inner && g_null.commands.get(3).texture == 0);
		RenderClipDiagnostics diagnostics;
		render_draw_list_clip_diagnostics(&list, &diagnostics);
		assert(diagnostics.pushes == 1 && diagnostics.pops == 1 && diagnostics.depth == 0);
		assert(g_null.clip_diagnostics.pushes == 1 && g_null.clip_diagnostics.pops == 1);
	}
	assert(g_null.resources.material_draws == 4);
	RenderMaterialDiagnostics material_diag = render_material_diagnostics();
	assert(material_diag.draws == 4 && material_diag.active == 2);

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, rounded, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, inner, texture, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, transfer_only, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, unuploaded, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	assert(render_draw_list_push_clip(&list, { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f }));
	render_draw_list_material_texture(&list, rounded, texture, { 255, 255, 255, 255 });
	assert(render_draw_list_pop_clip(&list));
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(render_submit_draw_list(&list, &error));
	assert(render_end_frame(&error));
	RenderClipDiagnostics empty_diag;
	render_draw_list_clip_diagnostics(&list, &empty_diag);
	assert(empty_diag.empty_pushes == 1 && empty_diag.pushes == 1 && empty_diag.pops == 1);

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, 0, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_ARGUMENT);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, 12345, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, 99999, texture, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));

	assert(render_material_destroy(inner));
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, inner, { 255, 255, 255, 255 });
	render_draw_list_end(&list);
	assert(render_begin_frame({ 0, 0, 0, 255 }, &error));
	assert(!render_submit_draw_list(&list, &error));
	assert(error.kind == RenderErrorKind.INVALID_HANDLE);
	assert(render_end_frame(&error));
	assert(render_material_destroy(rounded));
	assert(render_texture_destroy(texture));
	assert(render_texture_destroy(unuploaded));
	assert(render_texture_destroy(transfer_only));
}

fn void test_render_material_opengl_without_window_reports_unsupported()
{
	render_shutdown();
	defer render_shutdown();
	if (rl::is_window_ready())
	{
		test_support::skip("OpenGL no-window material check requires no active raylib window");
		return;
	}
	RenderError error;
	assert(render_init("opengl", true, "", false, &error));
	RenderDeviceInfo info = render_device_info();
	assert((info.capabilities.mask & RENDER_CAPABILITY_MATERIALS) == 0);
	RenderMaterial material = render_material_create({ .kind = RenderMaterialKind.INNER_SHADOW }, &error);
	assert(material == 0 && error.kind == RenderErrorKind.UNSUPPORTED);
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.active == 0 && diagnostics.capacity == RENDER_MAX_MATERIALS && diagnostics.created == 0);
}