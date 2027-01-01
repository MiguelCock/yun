module yun::render_primitives_helpers;

import std::core::mem;
import std::core::mem::alloc;
import yun::render;

fn RenderPrimitiveGeometry geometry_for(
	RenderDrawList* list,
	RenderDrawCommand command,
	RenderTransformStack* transforms
)
{
	return geometry_for_texture(list, command, transforms, 4, 4);
}

fn RenderPrimitiveGeometry geometry_for_texture(
	RenderDrawList* list,
	RenderDrawCommand command,
	RenderTransformStack* transforms,
	int texture_width,
	int texture_height
)
{
	RenderPrimitiveGeometry geometry;
	render::render_primitive_geometry_init(&geometry, mem);
	(void)render::render_primitive_tessellate(
		&geometry,
		&list.quads,
		command,
		transforms,
		texture_width,
		texture_height
	);
	return geometry;
}
fn int count_pixels_matching(
	char[] pixels,
	int width,
	int height,
	int x0,
	int y0,
	int x1,
	int y1,
	RenderColor expected,
	int tolerance
)
{
	if (x0 < 0) x0 = 0;
	if (y0 < 0) y0 = 0;
	if (x1 > width) x1 = width;
	if (y1 > height) y1 = height;
	int count = 0;
	for (int y = y0; y < y1; y++)
	{
		for (int x = x0; x < x1; x++)
		{
			usz index = ((usz)y * (usz)width + (usz)x) * 4;
			if (index + 3 >= pixels.len) continue;
			bool match = true;
			for (int channel = 0; channel < 4; channel++)
			{
				int actual = (int)pixels[index + (usz)channel] & 0xFF;
				int wanted = (int)expected[channel] & 0xFF;
				int diff   = actual - wanted;
				if (diff < 0) diff = -diff;
				if (diff > tolerance)
				{
					match = false;
					break;
				}
			}
			if (match) count++;
		}
	}
	return count;
}
fn RenderTexture create_two_tone_texture(int width, int height, RenderColor left, RenderColor right, RenderError* error)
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
	int split = width / 2;
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz offset    = ((usz)y * (usz)width + (usz)x) * 4;
			RenderColor c = x < split ? left : right;
			pixels[offset] = c[0];
			pixels[offset + 1] = c[1];
			pixels[offset + 2] = c[2];
			pixels[offset + 3] = c[3];
		}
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

fn RenderTexture create_vertical_two_tone_texture(
	int width,
	int height,
	RenderColor top,
	RenderColor bottom,
	RenderError* error
)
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
	int split = height / 2;
	for (int y = 0; y < height; y++)
	{
		for (int x = 0; x < width; x++)
		{
			usz offset    = ((usz)y * (usz)width + (usz)x) * 4;
			RenderColor c = y < split ? top : bottom;
			pixels[offset] = c[0];
			pixels[offset + 1] = c[1];
			pixels[offset + 2] = c[2];
			pixels[offset + 3] = c[3];
		}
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