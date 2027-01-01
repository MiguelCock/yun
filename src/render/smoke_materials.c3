module yun::render;

import std::core::mem;
import std::core::mem::alloc;

fn bool render_smoke_vulkan_material_checks(RenderError* error)
{
	if (!render_configure_target(64, 48, error)) return false;
	RenderTexture texture = render_texture_create(
		{
			.width = 32,
			.height = 32,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return false;
	usz bytes             = 32 * 32 * 4;
	char[] texture_pixels = alloc::alloc_array(mem, char, (sz)bytes);
	for (usz i = 0; i < bytes; i += 4)
	{
		texture_pixels[i] = (char)255;
		texture_pixels[i + 1] = 0;
		texture_pixels[i + 2] = 0;
		texture_pixels[i + 3] = (char)255;
	}
	RenderTextureUpload upload = {
		.width = 32,
		.height = 32,
		.pixels = texture_pixels.ptr,
		.row_stride = 128,
	};
	bool ok = render_texture_upload(texture, upload, error);
	alloc::free(mem, texture_pixels.ptr);
	if (!ok)
	{
		(void)render_texture_destroy(texture);
		return false;
	}
	RenderMaterial rounded = render_material_create(
		{
			.kind = RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 32.0f, .height = 32.0f },
				.radius = 12.0f,
			},
		},
		error
	);
	RenderMaterial shadow = render_material_create(
		{
			.kind = RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f },
				.radius = 6.0f,
				.color = { (char)0, (char)0, (char)0, (char)255 },
				.fade = 12.0f,
			},
		},
		error
	);
	if (rounded == 0 || shadow == 0)
	{
		if (rounded != 0) (void)render_material_destroy(rounded);
		if (shadow != 0) (void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		return false;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_end(&list);
	if (!render_begin_frame(
		{ 0, 0, 0, 0 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error))
	{
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		return false;
	}
	char[] pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, error))
	{
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		return false;
	}
	ok = pixels.len == 64 * 48 * 4 && render_smoke_window_pixel_matches(
		pixels,
		64,
		24,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		1
	) && render_smoke_window_pixel_matches(pixels, 64, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0);
	alloc::free(mem, pixels.ptr);
	if (!ok)
	{
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen rounded material pixel check failed");
		return false;
	}
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	if (!render_begin_frame(
		{ (char)255, (char)255, (char)255, (char)255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error))
	{
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		return false;
	}
	char[] shadow_pixels;
	if (!render_read_pixels(RenderPixelFormat.RGBA8, mem, &shadow_pixels, error))
	{
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		return false;
	}
	usz edge_index   = ((usz)39 * 64 + 32) * 4;
	usz center_index = ((usz)24 * 64 + 32) * 4;
	ok = shadow_pixels.len == 64 * 48 * 4 && (((int)shadow_pixels[edge_index]) & 0xFF) < 90
		&& (((int)shadow_pixels[center_index]) & 0xFF) == 255;
	alloc::free(mem, shadow_pixels.ptr);
	if (!ok) render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen inner shadow pixel check failed");
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	if (ok && (diagnostics.draws != 2 || diagnostics.created != 2 || diagnostics.active != 2))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen material diagnostics mismatch");
		ok = false;
	}
	if (!render_material_destroy(rounded) || !render_material_destroy(shadow) || !render_texture_destroy(texture))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen material teardown failed");
		return false;
	}
	return ok;
}