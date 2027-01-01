module yun::render;

import std::core::mem;
import std::core::mem::alloc;
import std::math;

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
	if (!ok) return false;
	return render_smoke_vulkan_glass_checks(error);
}

fn RenderMaterial render_smoke_create_glass_material(RenderError* error)
{
	return render_material_create(
		{
			.kind = RenderMaterialKind.GLASS_BACKDROP,
			.params = {
				.rect = { .x = 8.0f, .y = 8.0f, .width = 48.0f, .height = 32.0f },
				.radius = 0.0f,
				.color = { (char)20, (char)20, (char)28, (char)32 },
				.edge_color = { (char)220, (char)230, (char)255, (char)255 },
				.blur_radius = 8.0f,
				.refraction = 2.0f,
				.edge_highlight = 0.5f,
			},
		},
		error
	);
}

fn RenderTexture render_smoke_create_split_texture(RenderError* error)
{
	RenderTexture texture = render_texture_create(
		{
			.width = 16,
			.height = 16,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return 0;
	usz bytes     = 16 * 16 * 4;
	char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
	for (int y = 0; y < 16; y++)
	{
		for (int x = 0; x < 16; x++)
		{
			usz offset = ((usz)y * 16 + (usz)x) * 4;
			bool left  = x < 8;
			pixels[offset] = (char)(left ? 255 : 0);
			pixels[offset + 1] = 0;
			pixels[offset + 2] = (char)(left ? 0 : 255);
			pixels[offset + 3] = (char)255;
		}
	}
	bool ok = render_texture_upload(
		texture,
		{ .width = 16, .height = 16, .pixels = pixels.ptr, .row_stride = 64 },
		error
	);
	alloc::free(mem, pixels.ptr);
	if (!ok)
	{
		(void)render_texture_destroy(texture);
		return 0;
	}
	return texture;
}

fn bool render_smoke_vulkan_glass_checks(RenderError* error)
{
	RenderTexture split = render_smoke_create_split_texture(error);
	if (split == 0) return false;
	RenderMaterial glass = render_smoke_create_glass_material(error);
	if (glass == 0)
	{
		(void)render_texture_destroy(split);
		return false;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, glass, split, white);
	render_draw_list_end(&list);
	bool ok = render_begin_frame(
		{ 0, 0, 0, 255 },
		error
	) && render_submit_draw_list(&list, error) && render_end_frame(error);
	char[] pixels;
	if (ok) ok = render_read_pixels(RenderPixelFormat.RGBA8, mem, &pixels, error);
	if (ok)
	{
		int left    = (int)pixels[((usz)24 * 64 + 30) * 4] & 0xFF;
		int right   = (int)pixels[((usz)24 * 64 + 34) * 4 + 2] & 0xFF;
		int left_b  = (int)pixels[((usz)24 * 64 + 30) * 4 + 2] & 0xFF;
		int right_r = (int)pixels[((usz)24 * 64 + 34) * 4] & 0xFF;
		ok = left > left_b + 20 && right > right_r + 20;
		alloc::free(mem, pixels.ptr);
	}
	if (!ok) render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen glass material pixel check failed");
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	if (ok && (diagnostics.draws != 3 || diagnostics.created != 3 || diagnostics.active != 1))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen glass diagnostics mismatch");
		ok = false;
	}
	if (!render_material_destroy(glass) || !render_texture_destroy(split))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "offscreen glass teardown failed");
		return false;
	}
	return ok;
}

fn void render_smoke_window_scene(
	RenderDrawList* list,
	RenderFont font,
	RenderMaterial shadow_material,
	RenderMaterial glass_material,
	RenderTexture glass_texture,
	int width,
	int height
)
{
	float w              = (float)width;
	float h              = (float)height;
	float line_thickness = math::max(1.0f, h * 0.03f);
	float shadow_x       = w * 0.62f;
	float shadow_y       = h * 0.04f;
	float shadow_w       = w * 0.25f;
	float shadow_h       = h * 0.18f;
	float glass_x        = w * 0.62f;
	float glass_y        = h * 0.28f;
	float glass_w        = w * 0.25f;
	float glass_h        = h * 0.16f;
	RenderError material_error;
	(void)render_material_set_params(
		shadow_material,
		{
			.rect = { .x = shadow_x, .y = shadow_y, .width = shadow_w, .height = shadow_h },
			.radius = math::max(1.0f, math::min(shadow_w, shadow_h) * 0.2f),
			.color = { 0, 0, 0, (char)200 },
			.fade = math::max(4.0f, shadow_h * 0.4f),
		},
		&material_error
	);
	(void)render_material_set_params(
		glass_material,
		{
			.rect = { .x = glass_x, .y = glass_y, .width = glass_w, .height = glass_h },
			.radius = math::max(1.0f, math::min(glass_w, glass_h) * 0.18f),
			.color = { (char)20, (char)20, (char)28, (char)32 },
			.edge_color = { (char)220, (char)230, (char)255, (char)255 },
			.blur_radius = math::max(2.0f, math::min(16.0f, glass_w * 0.16f)),
			.refraction = 2.0f,
			.edge_highlight = 0.5f,
		},
		&material_error
	);
	render_draw_list_begin(list, 0, 0);
	render_draw_list_rect(list, { .x = 0.0f, .y = 0.0f, .width = w * 0.25f, .height = h * 0.25f }, { 255, 0, 0, 255 });
	render_draw_list_push_clip(list, { .x = w * 0.25f, .y = h * 0.125f, .width = w * 0.25f, .height = h * 0.25f });
	render_draw_list_rect(
		list,
		{ .x = w * 0.375f, .y = h * 0.125f, .width = w * 0.25f, .height = h * 0.25f },
		{ 0, 255, 0, 255 }
	);
	render_draw_list_pop_clip(list);
	render_draw_list_line(list, { w * 0.5f, h * 0.75f }, { w * 0.75f, h * 0.75f }, line_thickness, { 0, 0, 255, 255 });
	render_draw_list_rect_lines(
		list,
		{ .x = w * 0.125f, .y = h * 0.625f, .width = w * 0.25f, .height = h * 0.25f },
		3.0f,
		{ 255, 255, 0, 255 }
	);
	render_draw_text(list, font, 16, "yun", w * 0.5f, h * 0.4f, { 255, 255, 255, 255 });
	render_draw_list_material_rect(list, shadow_material, { 255, 255, 255, 255 });
	render_draw_list_material_texture(list, glass_material, glass_texture, { 255, 255, 255, 255 });
	render_smoke_window_primitives(list, width, height);
	render_draw_list_end(list);
}