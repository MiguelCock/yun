module yun::render @test;

import std::core::mem;
import yun::render_glass_helpers;
import yun::test_support;

fn void test_render_glass_vulkan_pipeline_failure_preserves_backend()
{
	render_shutdown();
	defer render_shutdown();
	render::g_test_fail_vulkan_glass_pipeline = true;
	defer render::g_test_fail_vulkan_glass_pipeline = false;
	RenderError error;
	if (!render_init_kind(RenderBackendKind.VULKAN, &error))
	{
		if (error.kind == RenderErrorKind.UNSUPPORTED)
		{
			test_support::skip(error.message);
			return;
		}
		test_support::fail("Vulkan initialization failed with glass pipeline disabled");
		return;
	}
	render::g_test_fail_vulkan_glass_pipeline = false;
	assert(render_configure_target(64, 48, &error));
	RenderTexture split = render_glass_helpers::create_split_texture(16, 16, &error);
	assert(split != 0);
	RenderMaterial rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 0.0f,
				.color = { (char)255, (char)255, (char)255, (char)255 },
			},
		},
		&error
	);
	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 4.0f,
				.color = { (char)220, (char)20, (char)20, (char)220 },
				.fade = 4.0f,
			},
		},
		&error
	);
	RenderMaterial glass = render_glass_helpers::create_glass_material(
		RenderMaterialKind.GLASS_BACKDROP,
		{
			.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
			.radius = 4.0f,
			.color = { (char)20, (char)20, (char)30, (char)200 },
			.edge_color = { (char)220, (char)230, (char)255, (char)255 },
			.blur_radius = 4.0f,
		},
		&error
	);
	assert(rounded != 0 && shadow != 0 && glass != 0);
	char[] rounded_pixels;
	assert(render_glass_helpers::glass_render_material_offscreen(
		rounded,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&rounded_pixels,
		&error
	));
	mem::free(rounded_pixels.ptr);
	char[] shadow_pixels;
	assert(render_glass_helpers::glass_render_material_offscreen(
		shadow,
		0,
		{ (char)255, (char)255, (char)255, (char)255 },
		mem,
		&shadow_pixels,
		&error
	));
	mem::free(shadow_pixels.ptr);
	char[] glass_pixels;
	assert(!render_glass_helpers::glass_render_material_offscreen(
		glass,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&glass_pixels,
		&error
	));
	assert(error.kind == RenderErrorKind.UNSUPPORTED);
	char[] rounded_after_pixels;
	assert(render_glass_helpers::glass_render_material_offscreen(
		rounded,
		split,
		{ 0, 0, 0, 255 },
		mem,
		&rounded_after_pixels,
		&error
	));
	mem::free(rounded_after_pixels.ptr);
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	assert(diagnostics.shader_failures >= 1);
	assert(diagnostics.draws == 3);
	assert(render_material_destroy(rounded));
	assert(render_material_destroy(shadow));
	assert(render_material_destroy(glass));
	assert(render_texture_destroy(split));
}