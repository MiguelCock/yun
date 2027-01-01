module yun::render;

import std::core::mem;
import std::core::mem::alloc;

const int RENDER_NULL_MAX_TEXTURES     = 64;
const int RENDER_NULL_MAX_BUFFERS      = 32;
const int RENDER_NULL_MAX_SAMPLERS     = 32;
const int RENDER_NULL_MAX_TARGETS      = 16;
const int RENDER_NULL_MAX_TEXTURE_SIZE = 4096;
const usz RENDER_NULL_MAX_BUFFER_SIZE  = 64 * 1024 * 1024;

struct RenderNullTextureSlot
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
	char[] pixels;
}

struct RenderNullBufferSlot
{
	uint generation;
	bool in_use;
	usz size;
	RenderBufferKind kind;
	RenderMemoryKind memory;
	ulong writes;
	char[] data;
}

struct RenderNullSamplerSlot
{
	uint generation;
	bool in_use;
	RenderSamplerDesc desc;
}

struct RenderNullTargetSlot
{
	uint generation;
	bool in_use;
	bool has_clear;
	RenderTargetDesc desc;
	RenderColor clear_color;
	ulong frames;
}

struct RenderNullMaterialSlot
{
	uint generation;
	bool in_use;
	RenderMaterialKind kind;
	RenderMaterialParams params;
}

struct RenderNullResources
{
	RenderNullTextureSlot[RENDER_NULL_MAX_TEXTURES] textures;
	RenderNullBufferSlot[RENDER_NULL_MAX_BUFFERS] buffers;
	RenderNullSamplerSlot[RENDER_NULL_MAX_SAMPLERS] samplers;
	RenderNullTargetSlot[RENDER_NULL_MAX_TARGETS] targets;
	RenderNullMaterialSlot[RENDER_MAX_MATERIALS] materials;
	ulong uploads;
	ulong buffer_writes;
	ulong texture_readbacks;
	ulong target_readbacks;
	ulong material_created;
	ulong material_destroyed;
	ulong material_updates;
	ulong material_draws;
}

fn void render_null_reset_resources(RenderNullResources* resources)
{
	for (int i = 0; i < RENDER_NULL_MAX_TEXTURES; i++)
	{
		if (resources.textures[i].pixels.ptr != null)
		{
			alloc::free(mem, resources.textures[i].pixels.ptr);
		}
	}
	for (int i = 0; i < RENDER_NULL_MAX_BUFFERS; i++)
	{
		if (resources.buffers[i].data.ptr != null)
		{
			alloc::free(mem, resources.buffers[i].data.ptr);
		}
	}
	*resources = { };
}

fn bool render_null_lookup_texture(RenderNullResources* resources, RenderTexture handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TEXTURE) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_NULL_MAX_TEXTURES) return false;
	RenderNullTextureSlot* slot = &resources.textures[index];
	if (!slot.in_use) return false;
	if (slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_null_lookup_buffer(RenderNullResources* resources, RenderBuffer handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_BUFFER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_NULL_MAX_BUFFERS) return false;
	RenderNullBufferSlot* slot = &resources.buffers[index];
	if (!slot.in_use) return false;
	if (slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_null_lookup_sampler(RenderNullResources* resources, RenderSampler handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_SAMPLER) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_NULL_MAX_SAMPLERS) return false;
	RenderNullSamplerSlot* slot = &resources.samplers[index];
	if (!slot.in_use) return false;
	if (slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn bool render_null_lookup_target(RenderNullResources* resources, RenderTarget handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TARGET) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)RENDER_NULL_MAX_TARGETS) return false;
	RenderNullTargetSlot* slot = &resources.targets[index];
	if (!slot.in_use) return false;
	if (slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn RenderTexture render_null_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint generation                = render_next_resource_generation();
	for (uint i = 0; i < (uint)RENDER_NULL_MAX_TEXTURES; i++)
	{
		if (resources.textures[i].in_use) continue;
		int bpp = render_pixel_format_bytes(desc.format);
		if (bpp <= 0 || desc.format == RenderPixelFormat.RGBA16F)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test texture format is unsupported");
			return 0;
		}
		usz bytes     = (usz)desc.width * (usz)desc.height * (usz)bpp;
		char[] pixels = alloc::alloc_array(mem, char, (sz)bytes);
		mem::set(pixels.ptr, 0, (sz)bytes);
		resources.textures[i] = {
			.generation = generation,
			.in_use = true,
			.width = desc.width,
			.height = desc.height,
			.mip_levels = desc.mip_levels,
			.format = desc.format,
			.usage = desc.usage,
			.filter_linear = desc.filter_linear,
			.clamp_to_edge = desc.clamp_to_edge,
			.pixels = pixels,
		};
		return render_handle_make(RENDER_HANDLE_KIND_TEXTURE, RENDER_BACKEND_TAG_NULL, generation, i);
	}
	render_error_set(error, RenderErrorKind.LIMIT, "null-test texture table is full");
	return 0;
}

fn bool render_null_texture_destroy(void* ctx, RenderTexture texture)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_texture(resources, texture, &index)) return false;
	RenderNullTextureSlot* slot = &resources.textures[index];
	if (slot.pixels.ptr != null) alloc::free(mem, slot.pixels.ptr);
	*slot = { };
	return true;
}

fn bool render_null_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_texture(resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	RenderNullTextureSlot* slot = &resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_DST) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for uploads");
		return false;
	}
	if (slot.mip_levels > 1 && (slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture mip generation requires transfer source usage");
		return false;
	}
	if (upload.x > slot.width - upload.width || upload.y > slot.height - upload.height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload is out of bounds");
		return false;
	}
	int bpp       = render_pixel_format_bytes(slot.format);
	usz row_bytes = (usz)upload.width * (usz)bpp;
	usz stride    = upload.row_stride == 0 ? row_bytes : upload.row_stride;
	if (stride < row_bytes)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload row stride is too small");
		return false;
	}
	char* source = (char*)upload.pixels;
	for (int row = 0; row < upload.height; row++)
	{
		usz dst_offset = ((usz)(upload.y + row) * (usz)slot.width + (usz)upload.x) * (usz)bpp;
		mem::copy(slot.pixels.ptr + dst_offset, source + (usz)row * stride, (sz)row_bytes);
	}
	slot.uploads++;
	resources.uploads++;
	return true;
}

fn bool render_null_texture_readback(
	void* ctx,
	RenderTexture texture,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	if (!render_null_lookup_texture(resources, texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "null-test texture readback only supports RGBA8 output");
		return false;
	}
	RenderNullTextureSlot* slot = &resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for readback");
		return false;
	}
	usz pixels_count = (usz)slot.width * (usz)slot.height;
	char[] out       = alloc::alloc_array(allocator, char, (sz)(pixels_count * 4));
	int src_bpp      = render_pixel_format_bytes(slot.format);
	for (usz i = 0; i < pixels_count; i++)
	{
		char* src = slot.pixels.ptr + (i * (usz)src_bpp);
		char* dst = out.ptr + (i * 4);
		if (slot.format == RenderPixelFormat.BGRA8)
		{
			dst[0] = src[2];
			dst[1] = src[1];
			dst[2] = src[0];
			dst[3] = src[3];
		}
		else if (slot.format == RenderPixelFormat.R8)
		{
			dst[0] = src[0];
			dst[1] = src[0];
			dst[2] = src[0];
			dst[3] = (char)255;
		}
		else
		{
			mem::copy(dst, src, 4);
		}
	}
	resources.texture_readbacks++;
	*out_pixels = out;
	return true;
}
fn bool render_null_texture_live(void* ctx, RenderTexture texture)
{
	RenderNullResources* resources = &((RenderNullState*)ctx).resources;
	uint index;
	return render_null_lookup_texture(resources, texture, &index);
}