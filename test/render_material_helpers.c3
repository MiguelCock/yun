module yun::render_material_helpers;

import std::core::mem;
import std::core::mem::alloc;
import yun::render;

fn RenderTexture create_solid_texture(int width, int height, RenderColor color, RenderError* error)
{
	RenderTexture texture = render::render_texture_create(
		{
			.width = width,
			.height = height,
			.format = render::RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
		},
		error
	);
	if (texture == 0) return 0;
	usz bytes     = (usz)width * (usz)height * 4;
	char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
	defer alloc::free(mem, pixels.ptr);
	for (usz i = 0; i < bytes; i += 4)
	{
		pixels[i] = color[0];
		pixels[i + 1] = color[1];
		pixels[i + 2] = color[2];
		pixels[i + 3] = color[3];
	}
	render::RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = width,
		.height = height,
		.pixels = pixels.ptr,
		.row_stride = (usz)width * 4,
	};
	if (!render::render_texture_upload(texture, upload, error))
	{
		(void)render::render_texture_destroy(texture);
		return 0;
	}
	return texture;
}

fn bool pixel_matches(char[] pixels, int width, int height, int x, int y, RenderColor expected, int tolerance)
{
	if (width <= 0 || height <= 0 || x < 0 || y < 0 || x >= width || y >= height) return false;
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	for (int channel = 0; channel < 4; channel++)
	{
		int actual = (int)pixels[index + (usz)channel] & 0xFF;
		int wanted = (int)expected[channel] & 0xFF;
		int diff   = actual - wanted;
		if (diff < 0) diff = -diff;
		if (diff > tolerance) return false;
	}
	return true;
}

fn int pixel_red(char[] pixels, int width, int x, int y)
{
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	return (int)pixels[index] & 0xFF;
}

fn int pixel_alpha(char[] pixels, int width, int x, int y)
{
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	return (int)pixels[index + 3] & 0xFF;
}
fn void material_diagnostics_begin(bool use_target, render::RenderTarget target, RenderColor clear)
{
	render::RenderError error;
	if (use_target)
	{
		assert(render::render_begin_frame_target(target, clear, &error));
	}
	else
	{
		assert(render::render_begin_frame(clear, &error));
	}
}

fn void material_diagnostics_end()
{
	render::RenderError error;
	assert(render::render_end_frame(&error));
}

fn void material_diagnostics_scenario(bool use_target, render::RenderTarget target)
{
	RenderError error;
	RenderTexture texture = create_solid_texture(4, 4, { (char)255, (char)0, (char)0, (char)255 }, &error);
	assert(texture != 0);
	RenderColor white = { (char)255, (char)255, (char)255, (char)255 };
	RenderColor clear = { 0, 0, 0, (char)255 };
	RenderMaterial rounded = render::render_material_create(
		{
			.kind = render::RenderMaterialKind.ROUNDED_SURFACE_CLIP,
			.params = {
				.rect = { .x = 4.0f, .y = 4.0f, .width = 4.0f, .height = 4.0f },
				.radius = 0.0f,
			},
		},
		&error
	);
	RenderMaterial shadow = render::render_material_create(
		{
			.kind = render::RenderMaterialKind.INNER_SHADOW,
			.params = {
				.rect = { .x = 4.0f, .y = 4.0f, .width = 4.0f, .height = 4.0f },
				.radius = 0.0f,
				.color = { 0, 0, 0, (char)255 },
				.fade = 4.0f,
			},
		},
		&error
	);
	assert(rounded != 0 && shadow != 0);
	RenderDrawList list;
	render::render_draw_list_init(&list, mem);
	defer render::render_draw_list_destroy(&list);
	RenderDrawList second;
	render::render_draw_list_init(&second, mem);
	defer render::render_draw_list_destroy(&second);
	assert(render::render_material_diagnostics().draws == 0);

	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_texture(&list, rounded, texture, white);
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 1);

	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	assert(render::render_draw_list_push_clip(&list, { .x = 100.0f, .y = 100.0f, .width = 10.0f, .height = 10.0f }));
	render::render_draw_list_material_texture(&list, rounded, texture, white);
	assert(render::render_draw_list_pop_clip(&list));
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 1);

	assert(render::render_material_set_params(
		shadow,
		{
			.rect = { .x = 4.0f, .y = 4.0f, .width = 0.0f, .height = 4.0f },
			.radius = 0.0f,
			.color = { 0, 0, 0, (char)255 },
			.fade = 4.0f,
		},
		&error
	));
	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_rect(&list, shadow, white);
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 1);

	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_rect(&list, rounded, white);
	render::render_draw_list_end(&list);
	assert(!render::render_submit_draw_list(&list, &error));
	assert(error.kind == render::RenderErrorKind.INVALID_ARGUMENT);
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 1);

	assert(render::render_material_set_params(
		shadow,
		{
			.rect = { .x = 4.0f, .y = 4.0f, .width = 4.0f, .height = 4.0f },
			.radius = 0.0f,
			.color = { 0, 0, 0, (char)255 },
			.fade = 4.0f,
		},
		&error
	));
	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_rect(&list, shadow, white);
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 2);

	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_rect(&list, shadow, white);
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	render::render_draw_list_begin(&second, 0, 0);
	render::render_draw_list_material_rect(&second, rounded, white);
	render::render_draw_list_end(&second);
	assert(!render::render_submit_draw_list(&second, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 3);

	material_diagnostics_begin(use_target, target, clear);
	render::render_draw_list_begin(&second, 0, 0);
	render::render_draw_list_material_rect(&second, rounded, white);
	render::render_draw_list_end(&second);
	assert(!render::render_submit_draw_list(&second, &error));
	render::render_draw_list_begin(&list, 0, 0);
	render::render_draw_list_material_rect(&list, shadow, white);
	render::render_draw_list_end(&list);
	assert(render::render_submit_draw_list(&list, &error));
	material_diagnostics_end();
	assert(render::render_material_diagnostics().draws == 4);

	assert(render::render_material_destroy(rounded));
	assert(render::render_material_destroy(shadow));
	assert(render::render_texture_destroy(texture));
}