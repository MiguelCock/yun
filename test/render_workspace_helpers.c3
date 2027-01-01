module yun::render_workspace_helpers;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import yun::render;

fn bool workspace_pixel_near(char[] pixels, int width, int height, int x, int y, RenderColor expected, int tolerance)
{
	if (x < 0 || y < 0 || x >= width || y >= height) return false;
	usz index = ((usz)y * (usz)width + (usz)x) * 4;
	if (index + 3 >= pixels.len) return false;
	for (int c = 0; c < 4; c++)
	{
		int actual = (int)pixels[index + (usz)c] & 0xFF;
		int wanted = (int)expected[c] & 0xFF;
		int diff   = actual - wanted;
		if (diff < 0) diff = -diff;
		if (diff > tolerance) return false;
	}
	return true;
}

fn bool workspace_capture_screen(char[]* out_pixels, int* out_width, int* out_height)
{
	RLImage image = rl::load_image_from_screen();
	if (image.width <= 0 || image.height <= 0 || image.data == null) return false;
	if (image.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		rl::image_format(&image, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	*out_width = image.width;
	*out_height = image.height;
	usz bytes   = (usz)image.width * (usz)image.height * 4;
	char[] copy = alloc::alloc_array(mem, char, (sz)bytes);
	mem::copy(copy.ptr, image.data, (sz)bytes);
	rl::unload_image(image);
	*out_pixels = copy;
	return true;
}

fn bool workspace_source_has_direct_raylib_draw(String text)
{
	String[] forbidden = {
		"rl::draw_",
		"rl::gl_",
		"rl::begin_scissor",
		"rl::end_scissor",
		"rl::begin_mode2d",
		"rl::end_mode2d",
		"rl::begin_mode3d",
		"rl::end_mode3d",
		"rl::begin_texture_mode",
		"rl::end_texture_mode",
		"rl::begin_blend_mode",
		"rl::end_blend_mode",
		"rl::@mode2d",
		"rl::@drawing",
		"rl::clear_background",
		"rl::begin_drawing",
		"rl::end_drawing",
		"rl::rlgl",
		"rlgl::",
	};
	for (usz i = 0; i < forbidden.len; i++)
	{
		if (text.contains(forbidden[i])) return true;
	}
	return false;
}
fn int workspace_pixel_difference_count(char[] a, char[] b)
{
	if (a.len != b.len) return -1;
	int differing = 0;
	for (usz i = 0; i < a.len; i++)
	{
		if (a[i] != b[i]) differing++;
	}
	return differing;
}

fn int workspace_nonzero_pixel_count(char[] pixels)
{
	int count = 0;
	for (usz i = 0; i + 3 < pixels.len; i += 4)
	{
		if (pixels[i] != 0 || pixels[i + 1] != 0 || pixels[i + 2] != 0) count++;
	}
	return count;
}