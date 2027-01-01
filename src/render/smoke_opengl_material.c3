module yun::render;

import std::core::mem;
import std::core::mem::alloc;
import std::io;

fn bool render_smoke_opengl_material_checks(RenderError* error)
{
	RenderTarget target = render_target_create(
		{
			.width = 64,
			.height = 48,
			.color_format = RenderPixelFormat.RGBA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		error
	);
	if (target == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return false;
	}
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
	if (texture == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_target_destroy(target);
		return false;
	}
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
		io::printfn("render smoke: error: %s", error.message);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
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
		io::printfn("render smoke: error: %s", error.message);
		if (rounded != 0) (void)render_material_destroy(rounded);
		if (shadow != 0) (void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	RenderDrawList list;
	render_draw_list_init(&list, mem);
	defer render_draw_list_destroy(&list);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_texture(&list, rounded, texture, white);
	render_draw_list_end(&list);
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 0 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	char[] pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &pixels, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	ok = pixels.len == 64 * 48 * 4 && render_smoke_opengl_pixel_matches(
		pixels,
		64,
		48,
		24,
		24,
		{ (char)255, (char)0, (char)0, (char)255 },
		2
	) && render_smoke_opengl_pixel_matches(pixels, 64, 48, 9, 9, { (char)0, (char)0, (char)0, (char)0 }, 0);
	alloc::free(mem, pixels.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL rounded material pixel check failed");
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	render_draw_list_begin(&list, 0, 0);
	render_draw_list_material_rect(&list, shadow, white);
	render_draw_list_end(&list);
	if (!render_begin_frame_target(
		target,
		{ (char)255, (char)255, (char)255, (char)255 },
		error
	) || !render_submit_draw_list(&list, error) || !render_end_frame(error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	char[] shadow_pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &shadow_pixels, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		(void)render_material_destroy(rounded);
		(void)render_material_destroy(shadow);
		(void)render_texture_destroy(texture);
		(void)render_target_destroy(target);
		return false;
	}
	usz edge_index   = ((usz)39 * 64 + 32) * 4;
	usz center_index = ((usz)24 * 64 + 32) * 4;
	ok = shadow_pixels.len == 64 * 48 * 4 && (((int)shadow_pixels[edge_index]) & 0xFF) < 90
		&& (((int)shadow_pixels[center_index]) & 0xFF) == 255;
	alloc::free(mem, shadow_pixels.ptr);
	if (!ok) io::printn("render smoke: error: OpenGL inner shadow pixel check failed");
	RenderTexture split  = 0;
	RenderMaterial glass = 0;
	if (ok)
	{
		split = render_smoke_create_split_texture(error);
		if (split == 0) ok = false;
	}
	if (ok)
	{
		glass = render_material_create(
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
		if (glass == 0) ok = false;
	}
	if (ok)
	{
		render_draw_list_begin(&list, 0, 0);
		render_draw_list_material_texture(&list, glass, split, white);
		render_draw_list_end(&list);
		ok = render_begin_frame_target(
			target,
			{ 0, 0, 0, 255 },
			error
		) && render_submit_draw_list(&list, error) && render_end_frame(error);
	}
	if (ok)
	{
		char[] glass_pixels;
		ok = render_target_readback(target, RenderPixelFormat.RGBA8, mem, &glass_pixels, error);
		if (ok)
		{
			int left    = (int)glass_pixels[((usz)24 * 64 + 30) * 4] & 0xFF;
			int right   = (int)glass_pixels[((usz)24 * 64 + 34) * 4 + 2] & 0xFF;
			int left_b  = (int)glass_pixels[((usz)24 * 64 + 30) * 4 + 2] & 0xFF;
			int right_r = (int)glass_pixels[((usz)24 * 64 + 34) * 4] & 0xFF;
			ok = left > left_b + 20 && right > right_r + 20;
			alloc::free(mem, glass_pixels.ptr);
		}
	}
	if (!ok) io::printn("render smoke: error: OpenGL glass pixel check failed");
	RenderMaterialDiagnostics diagnostics = render_material_diagnostics();
	if (ok && (diagnostics.draws != 3 || diagnostics.shader_loads != 1 || diagnostics.shader_failures != 0))
	{
		io::printn("render smoke: error: OpenGL material diagnostics mismatch");
		ok = false;
	}
	if (glass != 0) (void)render_material_destroy(glass);
	if (split != 0) (void)render_texture_destroy(split);
	if (!render_material_destroy(
		rounded
	) || !render_material_destroy(shadow) || !render_texture_destroy(texture) || !render_target_destroy(target))
	{
		io::printn("render smoke: error: OpenGL material teardown failed");
		return false;
	}
	return ok;
}