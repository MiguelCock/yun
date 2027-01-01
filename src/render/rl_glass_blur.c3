module yun::render;

import std::core::mem;
import std::core::mem::alloc;

fn void render_rl_glass_blur_buffer(char[] buffer, int width, int height, int radius)
{
	if (buffer.ptr == null || width <= 0 || height <= 0 || radius <= 0) return;
	int clamped_radius = radius > 3 ? 3 : radius;
	usz bytes          = (usz)width * (usz)height * 4;
	if (g_rl_glass.blur_temp.ptr == null || g_rl_glass.blur_temp.len != bytes)
	{
		if (g_rl_glass.blur_temp.ptr != null) alloc::free(mem, g_rl_glass.blur_temp.ptr);
		g_rl_glass.blur_temp = alloc::alloc_array(mem, char, (sz)bytes);
	}
	char* src = buffer.ptr;
	char* tmp = g_rl_glass.blur_temp.ptr;
	int count = clamped_radius * 2 + 1;
	for (int y = 0; y < height; y++)
	{
		char* row = src + (usz)y * (usz)width * 4;
		char* out = tmp + (usz)y * (usz)width * 4;
		for (int x = 0; x < width; x++)
		{
			int[4] sum = { 0, 0, 0, 0 };
			for (int k = -clamped_radius; k <= clamped_radius; k++)
			{
				int sx = x + k;
				if (sx < 0) sx = 0;
				if (sx >= width) sx = width - 1;
				char* pixel = row + (usz)sx * 4;
				sum[0] += (int)pixel[0] & 0xFF;
				sum[1] += (int)pixel[1] & 0xFF;
				sum[2] += (int)pixel[2] & 0xFF;
				sum[3] += (int)pixel[3] & 0xFF;
			}
			usz offset = (usz)x * 4;
			out[offset] = (char)(sum[0] / count);
			out[offset + 1] = (char)(sum[1] / count);
			out[offset + 2] = (char)(sum[2] / count);
			out[offset + 3] = (char)(sum[3] / count);
		}
	}
	for (int y = 0; y < height; y++)
	{
		char* out = src + (usz)y * (usz)width * 4;
		for (int x = 0; x < width; x++)
		{
			int[4] sum = { 0, 0, 0, 0 };
			for (int k = -clamped_radius; k <= clamped_radius; k++)
			{
				int sy = y + k;
				if (sy < 0) sy = 0;
				if (sy >= height) sy = height - 1;
				char* pixel = tmp + ((usz)sy * (usz)width + (usz)x) * 4;
				sum[0] += (int)pixel[0] & 0xFF;
				sum[1] += (int)pixel[1] & 0xFF;
				sum[2] += (int)pixel[2] & 0xFF;
				sum[3] += (int)pixel[3] & 0xFF;
			}
			usz offset = (usz)x * 4;
			out[offset] = (char)(sum[0] / count);
			out[offset + 1] = (char)(sum[1] / count);
			out[offset + 2] = (char)(sum[2] / count);
			out[offset + 3] = (char)(sum[3] / count);
		}
	}
}