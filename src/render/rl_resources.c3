module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;

const int RENDER_RL_MAX_TEXTURES     = 256;
const int RENDER_RL_MAX_BUFFERS      = 32;
const int RENDER_RL_MAX_SAMPLERS     = 32;
const int RENDER_RL_MAX_TARGETS      = 16;
const int RENDER_RL_MAX_TEXTURE_SIZE = 8192;
const usz RENDER_RL_MAX_BUFFER_SIZE  = 64 * 1024 * 1024;

struct RenderRlTextureSlot
{
	uint generation;
	bool in_use;
	int width;
	int height;
	int mip_levels;
	RenderPixelFormat format;
	uint usage;
	bool filter_linear;
	bool clamp_to_edge;
	ulong uploads;
	RLTexture2D texture;
}

struct RenderRlBufferSlot
{
	uint generation;
	bool in_use;
	usz size;
	RenderBufferKind kind;
	RenderMemoryKind memory;
	uint vbo_id;
	char[] data;
	ulong writes;
}

struct RenderRlSamplerSlot
{
	uint generation;
	bool in_use;
	RenderSamplerDesc desc;
}

struct RenderRlTargetSlot
{
	uint generation;
	bool in_use;
	RenderTargetDesc desc;
	RLRenderTexture2D target;
	ulong frames;
}

struct RenderRlMaterialSlot
{
	uint generation;
	bool in_use;
	RenderMaterialKind kind;
	RenderMaterialParams params;
}

struct RenderRlResources
{
	RenderRlTextureSlot[RENDER_RL_MAX_TEXTURES] textures;
	RenderRlBufferSlot[RENDER_RL_MAX_BUFFERS] buffers;
	RenderRlSamplerSlot[RENDER_RL_MAX_SAMPLERS] samplers;
	RenderRlTargetSlot[RENDER_RL_MAX_TARGETS] targets;
	RenderRlMaterialSlot[RENDER_MAX_MATERIALS] materials;
	ulong uploads;
	ulong material_created;
	ulong material_destroyed;
	ulong material_updates;
	ulong material_draws;
}

fn bool render_rl_window_ready(RenderError* error)
{
	if (!rl::is_window_ready())
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"OpenGL compatibility resources require an initialized raylib window"
		);
		return false;
	}
	return true;
}

fn RLPixelFormat render_rl_pixel_format(RenderPixelFormat format)
{
	if (format == RenderPixelFormat.R8) return rl::RLPixelFormat.UNCOMPRESSED_GRAYSCALE;
	return rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8;
}

fn bool render_rl_texture_format_supported(RenderPixelFormat format)
{
	return format == RenderPixelFormat.RGBA8 || format == RenderPixelFormat.BGRA8 || format == RenderPixelFormat.R8;
}

fn bool render_rl_lookup_texture(RenderRlResources* resources, RenderTexture handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TEXTURE) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_OPENGL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_RL_MAX_TEXTURES) return false;
	RenderRlTextureSlot* slot = &resources.textures[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_rl_lookup_buffer(RenderRlResources* resources, RenderBuffer handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_BUFFER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_OPENGL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_RL_MAX_BUFFERS) return false;
	RenderRlBufferSlot* slot = &resources.buffers[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_rl_lookup_sampler(RenderRlResources* resources, RenderSampler handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_SAMPLER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_OPENGL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_RL_MAX_SAMPLERS) return false;
	RenderRlSamplerSlot* slot = &resources.samplers[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_rl_lookup_target(RenderRlResources* resources, RenderTarget handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TARGET) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_OPENGL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_RL_MAX_TARGETS) return false;
	RenderRlTargetSlot* slot = &resources.targets[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn void render_rl_resources_cleanup(RenderRlResources* resources)
{
	bool window = rl::is_window_ready();
	for (int i = 0; i < RENDER_RL_MAX_TEXTURES; i++)
	{
		if (resources.textures[i].in_use && window && resources.textures[i].texture.is_valid())
		{
			rl::unload_texture(resources.textures[i].texture);
		}
	}
	for (int i = 0; i < RENDER_RL_MAX_BUFFERS; i++)
	{
		if (!resources.buffers[i].in_use) continue;
		if (resources.buffers[i].vbo_id != 0 && window)
		{
			rl::gl_unload_vertex_buffer(resources.buffers[i].vbo_id);
		}
		if (resources.buffers[i].data.ptr != null)
		{
			alloc::free(mem, resources.buffers[i].data.ptr);
		}
	}
	for (int i = 0; i < RENDER_RL_MAX_TARGETS; i++)
	{
		if (resources.targets[i].in_use && window && resources.targets[i].target.is_valid())
		{
			rl::unload_render_texture(resources.targets[i].target);
		}
	}
	*resources = { };
}

fn void render_rl_apply_texture_sampler(RenderRlTextureSlot* slot)
{
	if (!slot.texture.is_valid()) return;
	slot.texture.set_filter(slot.filter_linear ? rl::RLTextureFilter.BILINEAR : rl::RLTextureFilter.POINT);
	slot.texture.set_wrap(slot.clamp_to_edge ? rl::RLTextureWrap.CLAMP : rl::RLTextureWrap.REPEAT);
}

fn RenderTexture render_rl_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return 0;
	if (!render_rl_texture_format_supported(desc.format))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL compatibility texture format is unsupported");
		return 0;
	}
	if (desc.mip_levels > 1)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"OpenGL compatibility textures do not support mip chains yet"
		);
		return 0;
	}
	int bpp = 0;
	if (desc.format == RenderPixelFormat.RGBA8 || desc.format == RenderPixelFormat.BGRA8)
	{
		bpp = 4;
	}
	else
	{
		bpp = 1;
	}
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_RL_MAX_TEXTURES; i++)
	{
		if (resources.textures[i].in_use) continue;
		usz bytes   = (usz)desc.width * (usz)desc.height * (usz)bpp;
		char[] data = alloc::alloc_array(mem, char, (sz)bytes);
		mem::set(data.ptr, 0, (sz)bytes);
		RLImage image = {
			.data = data.ptr,
			.width = desc.width,
			.height = desc.height,
			.mipmaps = 1,
			.format = render_rl_pixel_format(desc.format),
		};
		RLTexture2D texture = rl::load_texture_from_image(image);
		alloc::free(mem, data.ptr);
		if (!texture.is_valid())
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL texture creation failed");
			return 0;
		}
		RenderRlTextureSlot slot = {
			.generation = generation,
			.in_use = true,
			.width = desc.width,
			.height = desc.height,
			.mip_levels = desc.mip_levels,
			.format = desc.format,
			.usage = desc.usage,
			.filter_linear = desc.filter_linear,
			.clamp_to_edge = desc.clamp_to_edge,
			.texture = texture,
		};
		resources.textures[i] = slot;
		render_rl_apply_texture_sampler(&resources.textures[i]);
		return render_handle_make(RENDER_HANDLE_KIND_TEXTURE, RENDER_BACKEND_TAG_OPENGL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "OpenGL compatibility texture table is full");
	return 0;
}

fn bool render_rl_texture_destroy(void* ctx, RenderTexture texture)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_texture(resources, texture, &index)) return false;
	RenderRlTextureSlot* slot = &resources.textures[index];
	if (rl::is_window_ready() && slot.texture.is_valid()) rl::unload_texture(slot.texture);
	*slot = { };
	return true;
}

fn void render_rl_pack_upload_rows(RenderRlTextureSlot* slot, RenderTextureUpload upload, char[] out, usz row_bytes)
{
	char* source = (char*)upload.pixels;
	usz stride   = upload.row_stride == 0 ? row_bytes : upload.row_stride;
	for (int row = 0; row < upload.height; row++)
	{
		char* src = source + (usz)row * stride;
		char* dst = out.ptr + (usz)row * row_bytes;
		if (slot.format == RenderPixelFormat.BGRA8)
		{
			for (int x = 0; x < upload.width; x++)
			{
				dst[x * 4] = src[x * 4 + 2];
				dst[x * 4 + 1] = src[x * 4 + 1];
				dst[x * 4 + 2] = src[x * 4];
				dst[x * 4 + 3] = src[x * 4 + 3];
			}
		}
		else
		{
			mem::copy(dst, src, (sz)row_bytes);
		}
	}
}

fn bool render_rl_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_texture(resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	RenderRlTextureSlot* slot = &resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_DST) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for uploads");
		return false;
	}
	if (upload.x > slot.width - upload.width || upload.y > slot.height - upload.height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload is out of bounds");
		return false;
	}
	int bpp       = (slot.format == RenderPixelFormat.R8) ? 1 : 4;
	usz row_bytes = (usz)upload.width * (usz)bpp;
	usz stride    = upload.row_stride == 0 ? row_bytes : upload.row_stride;
	if (stride < row_bytes)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload row stride is too small");
		return false;
	}
	char[] packed = alloc::alloc_array(mem, char, (sz)(row_bytes * (usz)upload.height));
	defer alloc::free(mem, packed.ptr);
	render_rl_pack_upload_rows(slot, upload, packed, row_bytes);
	slot.texture.update_rec(
		{ .x = (float)upload.x, .y = (float)upload.y, .width = (float)upload.width, .height = (float)upload.height },
		packed.ptr
	);
	slot.uploads++;
	resources.uploads++;
	return true;
}

fn bool render_rl_texture_readback(
	void* ctx,
	RenderTexture texture,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return false;
	uint index;
	if (!render_rl_lookup_texture(resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL texture readback only supports RGBA8 output");
		return false;
	}
	RenderRlTextureSlot* slot = &resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for readback");
		return false;
	}
	RLImage image = rl::load_image_from_texture(slot.texture);
	if (!image.is_valid())
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "OpenGL texture readback failed");
		return false;
	}
	if (image.format != rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8)
	{
		rl::image_format(&image, rl::RLPixelFormat.UNCOMPRESSED_R8G8B8A8);
	}
	usz count  = (usz)image.width * (usz)image.height * 4;
	char[] out = alloc::alloc_array(allocator, char, (sz)count);
	mem::copy(out.ptr, image.data, (sz)count);
	rl::unload_image(image);
	*out_pixels = out;
	return true;
}

fn RenderSampler render_rl_sampler_create(void* ctx, RenderSamplerDesc desc, RenderError* error)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	if (!render_rl_window_ready(error)) return 0;
	uint generation = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_RL_MAX_SAMPLERS; i++)
	{
		if (resources.samplers[i].in_use) continue;
		resources.samplers[i] = { .generation = generation, .in_use = true, .desc = desc };
		return render_handle_make(RENDER_HANDLE_KIND_SAMPLER, RENDER_BACKEND_TAG_OPENGL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "OpenGL compatibility sampler table is full");
	return 0;
}

fn bool render_rl_sampler_destroy(void* ctx, RenderSampler sampler)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	if (!render_rl_lookup_sampler(resources, sampler, &index)) return false;
	resources.samplers[index] = { };
	return true;
}
fn bool render_rl_texture_live(void* ctx, RenderTexture texture)
{
	RenderRlResources* resources = &((RenderRlState*)ctx).resources;
	uint index;
	return render_rl_lookup_texture(resources, texture, &index);
}