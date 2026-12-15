module yun::skin;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::image;

struct Asset
{
	String path;
	List{RLTexture2D} frames;
	bool ok;
}

List{Asset} g_assets;

fn void clear_assets()
{
	if (!g_state_ready) return;
	for (sz i = 0; i < g_assets.len(); i++)
	{
		Asset* entry = &g_assets[i];
		for (sz f = 0; f < entry.frames.len(); f++)
		{
			RLTexture2D tex = entry.frames[f];
			if (g_graphics_ready && tex.is_valid()) rl::unload_texture(tex);
		}
		entry.frames.free();
		if (entry.path.len) entry.path.free(g_allocator);
	}
	g_assets.clear();
}

fn RLImage frame_view(RLImage image, int index)
{
	int frame_bytes = rl::get_pixel_data_size(image.width, image.height, image.format);
	return {
		.data = (char*)image.data + (usz)index * (usz)frame_bytes,
		.width = image.width,
		.height = image.height,
		.mipmaps = 1,
		.format = image.format,
	};
}

fn Asset*? asset_for(String path)
{
	for (sz i = 0; i < g_assets.len(); i++)
	{
		if (g_assets[i].path.compare_to(path) == 0) return &g_assets[i];
	}
	Asset entry = { .path = path.copy(g_allocator), .frames = { }, .ok = false };
	entry.frames.init(g_allocator);
	int frames    = 0;
	bool fallback = false;
	RLImage image = { };
	if (image::is_jpeg(path))
	{
		if (try decoded = image::load_jpeg(path))
		{
			image = decoded.image;
			frames = 1;
			fallback = true;
		}
	}
	else
	{
		image = rl::load_image_anim(path.zstr_tcopy(), &frames);
		if (!image.is_valid())
		{
			image = rl::load_image(path.zstr_tcopy());
			frames = 1;
		}
	}
	if (image.is_valid())
	{
		if (frames < 1) frames = 1;
		if (frames > MAX_GIF_FRAMES) frames = MAX_GIF_FRAMES;
		for (int f = 0; f < frames; f++)
		{
			RLImage frame = frame_view(image, f);
			bool copied   = false;
			if (frame.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
			{
				frame = rl::image_copy(frame);
				copied = true;
				rl::image_format(&frame, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
			}
			if (frame.width > MAX_GIF_DIM || frame.height > MAX_GIF_DIM)
			{
				if (!copied)
				{
					frame = rl::image_copy(frame);
					copied = true;
				}
				float scale = math::min(
					(float)MAX_GIF_DIM / (float)frame.width,
					(float)MAX_GIF_DIM / (float)frame.height
				);
				rl::image_resize(&frame, (int)((float)frame.width * scale), (int)((float)frame.height * scale));
			}
			RLTexture2D texture = rl::load_texture_from_image(frame);
			if (texture.is_valid())
			{
				texture.set_filter(rl::RLTextureFilter.BILINEAR);
				entry.frames.push(texture);
			}
			if (copied) rl::unload_image(frame);
		}
		if (fallback)
		{
			image::free_stbi_data(image);
		}
		else
		{
			rl::unload_image(image);
		}
	}
	entry.ok = entry.frames.len() > 0;
	g_assets.push(entry);
	return &g_assets[g_assets.len() - 1];
}