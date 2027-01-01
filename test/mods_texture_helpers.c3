module yun::mods_texture_helpers;

import std::core::mem;
import std::core::mem::alloc;
import std::io::file;
import std::io::path;
import yun::test_support;

fn void put_u16(char* dst, int value)
{
	dst[0] = (char)(value & 0xFF);
	dst[1] = (char)((value >> 8) & 0xFF);
}

fn void put_u32(char* dst, int value)
{
	dst[0] = (char)(value & 0xFF);
	dst[1] = (char)((value >> 8) & 0xFF);
	dst[2] = (char)((value >> 16) & 0xFF);
	dst[3] = (char)((value >> 24) & 0xFF);
}

fn void write_two_tone_bmp(TempDir* dir, String relative, int width, int height, char[3] left, char[3] right)
{
	int row_bytes  = (width * 3 + 3) & ~3;
	int data_bytes = row_bytes * height;
	usz size       = (usz)(54 + data_bytes);
	char[] data    = alloc::new_array(mem, char, (sz)size);
	data[0] = 'B';
	data[1] = 'M';
	put_u32(&data[2], (int)size);
	put_u32(&data[10], 54);
	put_u32(&data[14], 40);
	put_u32(&data[18], width);
	put_u32(&data[22], height);
	put_u16(&data[26], 1);
	put_u16(&data[28], 24);
	put_u32(&data[34], data_bytes);
	for (int y = 0; y < height; y++)
	{
		int row = 54 + y * row_bytes;
		for (int x = 0; x < width; x++)
		{
			char[3] color = x < width / 2 ? left : right;
			int offset    = row + x * 3;
			data[offset] = color[2];
			data[offset + 1] = color[1];
			data[offset + 2] = color[0];
		}
	}
	@pool()
	{
		(void)dir.write_bytes(tmem, relative, data);
	};
	alloc::free(mem, data.ptr);
}

fn void write_image_mod(TempDir* dir, String image_name, String overlay)
{
	String script = string::format(
		tmem,
		"yun.set_overlay('%s')\n"
			"yun.on_draw(function()\n"
			"  local ok = pcall(function() yun.draw.image('%s', 20, 20, 24, 24, 0xFFFFFFFF) end)\n"
			"  if ok then yun.notify('draw ok') else yun.notify('image error') end\n"
			"end)\n",
		overlay,
		image_name
	);
	test_support::write_mod(dir, "draw.lua", script);
}
fn void write_plain_image_mod(TempDir* dir, String image_name, int x, int y, int width, int height)
{
	String script = string::format(
		tmem,
		"yun.set_overlay('above')\n" "yun.on_draw(function() yun.draw.image('%s', %d, %d, %d, %d, 0xFFFFFFFF) end)\n",
		image_name,
		(long)x,
		(long)y,
		(long)width,
		(long)height
	);
	test_support::write_mod(dir, "draw.lua", script);
}
fn void write_many_image_mod(TempDir* dir, int count)
{
	String script = string::format(
		tmem,
		"yun.set_overlay('above')\n"
			"yun.on_draw(function()\n"
			"  for i = 0, %d do\n"
			"    local ok = pcall(function() yun.draw.image('pic' .. i .. '.bmp', 10, 10, 4, 4, 0xFFFFFFFF) end)\n"
			"    if not ok then yun.notify('image error') end\n"
			"  end\n"
			"  yun.notify('draw ok')\n"
			"end)\n",
		(long)(count - 1)
	);
	test_support::write_mod(dir, "draw.lua", script);
}