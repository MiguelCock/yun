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