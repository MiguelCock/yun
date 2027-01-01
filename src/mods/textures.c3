module yun::mods;

import lua54::lua;
import std::core::mem;
import std::core::mem::alloc;
import std::io::path;
import yun::image;
import yun::render;

fn ModTexture* texture_for(LuaState* l, ModRuntime* runtime, LuaMod* mod, int path_index)
{
	String requested = lua_string(l, path_index, "asset path must be a string");
	if (!valid_asset_path(requested))
	{
		(void)lua::l_error(l, "asset path must stay inside the mod folder");
		return null;
	}
	Path? resolved = ((Path)mod.dir).append(runtime.host.allocator, requested);
	if (catch err = resolved)
	{
		(void)lua::l_error(l, "invalid asset path");
		return null;
	}
	String full = (String)resolved;
	for (sz i = 0; i < mod.textures.len(); i++)
	{
		if (mod.textures[i].path.compare_to(full) != 0) continue;
		full.free(runtime.host.allocator);
		if (mod.textures[i].failed || (mod.textures[i].texture == 0 && mod.textures[i].pending_pixels.ptr == null))
		{
			if (mod.textures[i].texture != 0)
			{
				(void)render::render_texture_destroy(mod.textures[i].texture);
			}
			if (mod.textures[i].pending_pixels.ptr != null)
			{
				alloc::free(runtime.host.allocator, mod.textures[i].pending_pixels.ptr);
			}
			if (mod.textures[i].path.len > 0) mod.textures[i].path.free(runtime.host.allocator);
			mod.textures.remove_at(i);
			(void)lua::l_error(l, "could not load asset");
			return null;
		}
		return &mod.textures[i];
	}
	if (mod.textures.len() >= (sz)MOD_MAX_TEXTURES)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "too many mod textures");
		return null;
	}
	if (!path::is_file((Path)full))
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "asset not found");
		return null;
	}
	image::DecodedImage? decoded = image::load_still(full);
	if (catch err = decoded)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	image::DecodedImage source     = decoded;
	image::PreparedFrame? prepared = image::prepare_frame(source.image, 0);
	if (catch err2 = prepared)
	{
		source.free();
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	image::PreparedFrame frame = prepared;
	int width                  = frame.width;
	int height                 = frame.height;
	if (width <= 0 || height <= 0 || frame.row_stride < (usz)width * 4)
	{
		frame.free();
		source.free();
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	char[] pixels = alloc::alloc_array(runtime.host.allocator, char, (sz)((usz)width * (usz)height * 4));
	for (int row = 0; row < height; row++)
	{
		mem::copy(
			pixels.ptr + (usz)row * (usz)width * 4,
			frame.pixels + (usz)row * frame.row_stride,
			(sz)((usz)width * 4)
		);
	}
	frame.free();
	source.free();
	mod.textures.push(
		{
			.path = full,
			.texture = 0,
			.pending_pixels = pixels,
			.width = width,
			.height = height,
		}
	);
	return &mod.textures[mod.textures.len() - 1];
}

fn void Mods.prepare_draw(&self)
{
	if (!render::render_initialized() || render::render_frame_active()) return;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!mod) continue;
		for (sz i = 0; i < mod.textures.len(); i++)
		{
			ModTexture* entry = &mod.textures[i];
			if (entry.texture != 0) continue;
			if (entry.failed) continue;
			if (entry.pending_pixels.ptr == null || entry.width <= 0 || entry.height <= 0)
			{
				if (entry.pending_pixels.ptr != null)
				{
					alloc::free(self.allocator, entry.pending_pixels.ptr);
					entry.pending_pixels = { };
				}
				entry.failed = true;
				continue;
			}
			render::RenderError error;
			render::RenderTexture texture = render::render_texture_create(
				{
					.width = entry.width,
					.height = entry.height,
					.format = render::RenderPixelFormat.RGBA8,
					.filter_linear = true,
					.clamp_to_edge = false,
					.mip_levels = 1,
				},
				&error
			);
			bool uploaded = texture != 0;
			if (uploaded)
			{
				render::RenderTextureUpload upload = {
					.x = 0,
					.y = 0,
					.width = entry.width,
					.height = entry.height,
					.pixels = entry.pending_pixels.ptr,
					.row_stride = (usz)entry.width * 4,
				};
				if (self.test_fail_texture_upload)
				{
					self.test_fail_texture_upload = false;
					uploaded = false;
				}
				else
				{
					uploaded = render::render_texture_upload(texture, upload, &error);
				}
			}
			if (!uploaded)
			{
				if (texture != 0) (void)render::render_texture_destroy(texture);
				texture = 0;
			}
			alloc::free(self.allocator, entry.pending_pixels.ptr);
			entry.pending_pixels = { };
			entry.texture = texture;
			entry.failed = !uploaded;
		}
	}
}