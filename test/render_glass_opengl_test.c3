module yun::render @test;


import std::core::mem::alloc;
import yun::render_glass_helpers;
import yun::test_support;

fn void test_render_glass_opengl_material_blur_tint_edge_clip_and_refraction()
{
	RenderError error;
	if (!render_glass_helpers::glass_opengl_begin(&error, true)) return;
	defer render_glass_helpers::glass_opengl_end();
	RenderTarget target = render_target_create(
		{
			.width = 64,
			.height = 48,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		&error
	);
	assert(target != 0);
	RenderTexture split = render_glass_helpers::create_split_texture(16, 16, &error);
	assert(split != 0);
	RenderMaterialParams shared = {
		.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f },
		.radius = 0.0f,
		.color = { (char)20, (char)20, (char)28, (char)38 },
		.edge_color = { (char)220, (char)230, (char)255, (char)255 },
		.blur_radius = 0.0f,
		.refraction = 0.0f,
		.edge_highlight = 0.0f,
	};
	RenderMaterial sharp = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		shared,
		&error
	);
	RenderMaterialParams blurred_params = shared;
	blurred_params.blur_radius = 8.0f;
	RenderMaterial blurred = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		blurred_params,
		&error
	);
	assert(sharp != 0 && blurred != 0);
	char[] sharp_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		sharp,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&sharp_pixels,
		&error
	));
	defer alloc::free(mem, sharp_pixels.ptr);
	assert(sharp_pixels.len == 64 * 48 * 4);
	int sharp_left    = render_glass_helpers::channel(sharp_pixels, 64, 30, 24, 0);
	int sharp_left_b  = render_glass_helpers::channel(sharp_pixels, 64, 30, 24, 2);
	int sharp_right_b = render_glass_helpers::channel(sharp_pixels, 64, 34, 24, 2);
	int sharp_right_r = render_glass_helpers::channel(sharp_pixels, 64, 34, 24, 0);
	assert(sharp_left > sharp_left_b + 50);
	assert(sharp_right_b > sharp_right_r + 50);
	char[] blur_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		blurred,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&blur_pixels,
		&error
	));
	defer alloc::free(mem, blur_pixels.ptr);
	assert(render_glass_helpers::pixel_difference(
		sharp_pixels,
		64,
		30,
		24,
		0,
		0
	) + render_glass_helpers::pixel_difference(
		blur_pixels,
		64,
		30,
		24,
		0,
		0
	) >= render_glass_helpers::pixel_difference(sharp_pixels, 64, 30, 24, 0, 0));
	int blur_left    = render_glass_helpers::channel(blur_pixels, 64, 30, 24, 0);
	int blur_left_b  = render_glass_helpers::channel(blur_pixels, 64, 30, 24, 2);
	int blur_right_b = render_glass_helpers::channel(blur_pixels, 64, 34, 24, 2);
	int blur_right_r = render_glass_helpers::channel(blur_pixels, 64, 34, 24, 0);
	assert(blur_left > sharp_left - 40 || blur_left_b > sharp_left_b + 30);
	assert(blur_right_b < sharp_right_b + 5 && blur_right_r > sharp_right_r - 5);
	int blur_center_diff  = blur_right_b + blur_left - (blur_left_b + blur_right_r);
	int sharp_center_diff = sharp_right_b + sharp_left - (sharp_left_b + sharp_right_r);
	assert(blur_center_diff < sharp_center_diff);

	RenderMaterialParams tint_params = shared;
	tint_params.color = { (char)0, (char)255, (char)0, (char)255 };
	tint_params.blur_radius = 8.0f;
	RenderMaterial tinted = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		tint_params,
		&error
	);
	assert(tinted != 0);
	char[] tint_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		tinted,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&tint_pixels,
		&error
	));
	defer alloc::free(mem, tint_pixels.ptr);
	assert(render_glass_helpers::pixel_matches(
		tint_pixels,
		64,
		48,
		24,
		24,
		{ (char)0, (char)255, (char)0, (char)255 },
		2
	));

	RenderMaterialParams edge_params = shared;
	edge_params.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f };
	edge_params.radius = 12.0f;
	edge_params.color = { (char)16, (char)18, (char)26, (char)230 };
	edge_params.edge_color = { (char)255, (char)255, (char)255, (char)255 };
	edge_params.blur_radius = 0.0f;
	edge_params.edge_highlight = 0.0f;
	RenderMaterial plain_edge = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		edge_params,
		&error
	);
	edge_params.edge_highlight = 1.0f;
	RenderMaterial lit_edge = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		edge_params,
		&error
	);
	assert(plain_edge != 0 && lit_edge != 0);
	char[] plain_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		plain_edge,
		split,
		{ 0, 0, 0, 0 },
		mem,
		&plain_pixels,
		&error
	));
	defer alloc::free(mem, plain_pixels.ptr);
	assert(render_glass_helpers::pixel_matches(plain_pixels, 64, 48, 9, 9, { 0, 0, 0, 0 }, 0));
	char[] lit_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		lit_edge,
		split,
		{ 0, 0, 0, 0 },
		mem,
		&lit_pixels,
		&error
	));
	defer alloc::free(mem, lit_pixels.ptr);
	assert(render_glass_helpers::pixel_matches(lit_pixels, 64, 48, 9, 9, { 0, 0, 0, 0 }, 0));
	int plain_border = render_glass_helpers::channel(plain_pixels, 64, 32, 9, 0);
	int lit_border   = render_glass_helpers::channel(lit_pixels, 64, 32, 9, 0);
	int plain_center = render_glass_helpers::channel(plain_pixels, 64, 32, 24, 0);
	int lit_center   = render_glass_helpers::channel(lit_pixels, 64, 32, 24, 0);
	assert(lit_border > plain_border + 20);
	assert(lit_center <= plain_center + 2 && lit_center + 2 >= plain_center);

	RenderTexture checker = render_glass_helpers::create_checker_texture(16, 16, &error);
	assert(checker != 0);
	RenderMaterialParams refract_params = shared;
	refract_params.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f };
	refract_params.color = { 0, 0, 0, 0 };
	refract_params.edge_highlight = 0.0f;
	refract_params.blur_radius = 0.0f;
	refract_params.refraction = 0.0f;
	RenderMaterial no_refract = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		refract_params,
		&error
	);
	refract_params.refraction = 6.0f;
	RenderMaterial refracting = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		refract_params,
		&error
	);
	assert(no_refract != 0 && refracting != 0);
	char[] no_refract_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		no_refract,
		checker,
		{ 0, 0, 0, 255 },
		mem,
		&no_refract_pixels,
		&error
	));
	defer alloc::free(mem, no_refract_pixels.ptr);
	char[] refract_pixels;
	assert(render_glass_helpers::glass_opengl_render_material(
		target,
		refracting,
		checker,
		{ 0, 0, 0, 255 },
		mem,
		&refract_pixels,
		&error
	));
	defer alloc::free(mem, refract_pixels.ptr);
	int refract_delta = 0;
	for (int y = 8; y < 40; y++)
	{
		for (int x = 8; x < 56; x++)
		{
			usz index = ((usz)y * 64 + (usz)x) * 4;
			for (int c = 0; c < 3; c++)
			{
				int a = (int)no_refract_pixels[index + (usz)c] & 0xFF;
				int b = (int)refract_pixels[index + (usz)c] & 0xFF;
				int d = a - b;
				if (d < 0) d = -d;
				refract_delta += d;
			}
		}
	}
	assert(refract_delta > 100);

	RenderDrawList clip_list;
	render_draw_list_init(&clip_list, mem);
	defer render_draw_list_destroy(&clip_list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&clip_list, 0, 0);
	assert(render_draw_list_push_clip(&clip_list, { .x = 8.0f, .y = 8.0f, .width = 12.0f, .height = 32.0f }));
	render_draw_list_material_texture(&clip_list, blurred, split, white);
	assert(render_draw_list_pop_clip(&clip_list));
	render_draw_list_end(&clip_list);
	assert(render_begin_frame_target(target, { 0, 0, 0, 0 }, &error));
	assert(render_submit_draw_list(&clip_list, &error));
	assert(render_end_frame(&error));
	char[] clip_pixels;
	assert(render_target_readback(target, RenderPixelFormat.RGBA8, mem, &clip_pixels, &error));
	defer alloc::free(mem, clip_pixels.ptr);
	assert(!render_glass_helpers::pixel_matches(clip_pixels, 64, 48, 12, 24, { 0, 0, 0, 0 }, 0));
	assert(render_glass_helpers::pixel_matches(clip_pixels, 64, 48, 30, 24, { 0, 0, 0, 0 }, 0));

	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.shader_loads == 1 && diagnostics.shader_failures == 0 && diagnostics.draws > 0);
	assert(render_material_destroy(tinted));
	assert(render_material_destroy(blurred));
	assert(render_material_destroy(sharp));
	assert(render_material_destroy(plain_edge));
	assert(render_material_destroy(lit_edge));
	assert(render_material_destroy(no_refract));
	assert(render_material_destroy(refracting));
	assert(render_texture_destroy(split));
	assert(render_texture_destroy(checker));
	assert(render_target_destroy(target));
	render_shutdown();
	assert(!render_material_destroy(tinted));
}