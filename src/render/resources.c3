module yun::render;

const uint RENDER_HANDLE_KIND_TEXTURE  = 1;
const uint RENDER_HANDLE_KIND_BUFFER   = 2;
const uint RENDER_HANDLE_KIND_SAMPLER  = 3;
const uint RENDER_HANDLE_KIND_TARGET   = 4;
const uint RENDER_HANDLE_KIND_FONT     = 5;
const uint RENDER_HANDLE_KIND_MATERIAL = 6;

const uint RENDER_BACKEND_TAG_NULL   = 1;
const uint RENDER_BACKEND_TAG_OPENGL = 2;
const uint RENDER_BACKEND_TAG_VULKAN = 3;

const uint RENDER_HANDLE_INDEX_MASK      = (1 << 20) - 1;
const uint RENDER_HANDLE_GENERATION_MASK = (1 << 24) - 1;

alias RenderBackendBeginFrameTargetFn = fn bool(void* ctx, RenderTarget target, RenderColor clear, RenderError* error);
alias RenderBackendTextureReadbackFn = fn bool(
	void* ctx,
	RenderTexture texture,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
);
alias RenderBackendTextureLiveFn = fn bool(void* ctx, RenderTexture texture);
alias RenderBackendBufferCreateFn = fn RenderBuffer(void* ctx, RenderBufferDesc desc, RenderError* error);
alias RenderBackendBufferDestroyFn = fn bool(void* ctx, RenderBuffer buffer);
alias RenderBackendBufferWriteFn = fn bool(
	void* ctx,
	RenderBuffer buffer,
	usz offset,
	void* data,
	usz size,
	RenderError* error
);
alias RenderBackendBufferReadFn = fn bool(
	void* ctx,
	RenderBuffer buffer,
	Allocator allocator,
	char[]* out_data,
	RenderError* error
);
alias RenderBackendSamplerCreateFn = fn RenderSampler(void* ctx, RenderSamplerDesc desc, RenderError* error);
alias RenderBackendSamplerDestroyFn = fn bool(void* ctx, RenderSampler sampler);
alias RenderBackendTargetCreateFn = fn RenderTarget(void* ctx, RenderTargetDesc desc, RenderError* error);
alias RenderBackendTargetDestroyFn = fn bool(void* ctx, RenderTarget target);
alias RenderBackendTargetReconfigureFn = fn bool(
	void* ctx,
	RenderTarget target,
	RenderTargetDesc desc,
	RenderError* error
);
alias RenderBackendTargetResizeFn = fn bool(void* ctx, RenderTarget target, int width, int height, RenderError* error);
alias RenderBackendTargetReadbackFn = fn bool(
	void* ctx,
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
);

uint g_render_resource_generation;

fn uint render_next_resource_generation()
{
	g_render_resource_generation++;
	g_render_resource_generation &= RENDER_HANDLE_GENERATION_MASK;
	if (g_render_resource_generation == 0) g_render_resource_generation = 1;
	return g_render_resource_generation;
}

fn uint render_backend_tag(RenderBackendKind kind)
{
	if (kind == RenderBackendKind.NULL_TEST) return RENDER_BACKEND_TAG_NULL;
	if (kind == RenderBackendKind.OPENGL) return RENDER_BACKEND_TAG_OPENGL;
	if (kind == RenderBackendKind.VULKAN) return RENDER_BACKEND_TAG_VULKAN;
	return 0;
}

fn RenderHandle render_handle_make(uint kind, uint backend, uint generation, uint index)
{
	return ((RenderHandle)kind << 44) | ((RenderHandle)backend << 48)
		| ((RenderHandle)(generation & RENDER_HANDLE_GENERATION_MASK) << 20)
		| (RenderHandle)(index + 1);
}

fn uint render_handle_index(RenderHandle handle)
{
	uint low = (uint)(handle & (RenderHandle)RENDER_HANDLE_INDEX_MASK);
	return low == 0 ? 0xFFFFFFFF : low - 1;
}

fn uint render_handle_generation(RenderHandle handle)
{
	return (uint)((handle >> 20) & RENDER_HANDLE_GENERATION_MASK);
}

fn uint render_handle_kind(RenderHandle handle)
{
	return (uint)((handle >> 44) & 0xF);
}

fn uint render_handle_backend(RenderHandle handle)
{
	return (uint)((handle >> 48) & 0xF);
}

fn bool render_resource_handle_valid(RenderHandle handle, uint kind)
{
	if (handle == 0) return false;
	if (render_handle_kind(handle) != kind) return false;
	uint backend = render_backend_tag(g_render.kind);
	if (backend == 0 || render_handle_backend(handle) != backend) return false;
	if (render_handle_generation(handle) == 0) return false;
	return render_handle_index(handle) != 0xFFFFFFFF;
}

fn int render_pixel_format_bytes(RenderPixelFormat format)
{
	if (format == RenderPixelFormat.RGBA8 || format == RenderPixelFormat.BGRA8) return 4;
	if (format == RenderPixelFormat.R8) return 1;
	if (format == RenderPixelFormat.RGBA16F) return 8;
	if (format == RenderPixelFormat.DEPTH24_STENCIL8) return 4;
	return 0;
}

fn bool render_pixel_format_is_texture(RenderPixelFormat format)
{
	return format == RenderPixelFormat.RGBA8 || format == RenderPixelFormat.BGRA8 || format == RenderPixelFormat.R8
		|| format == RenderPixelFormat.RGBA16F;
}

fn bool render_texture_usage_valid(uint usage)
{
	uint allowed = RENDER_TEXTURE_USAGE_SAMPLED | RENDER_TEXTURE_USAGE_TRANSFER_SRC | RENDER_TEXTURE_USAGE_TRANSFER_DST
		| RENDER_TEXTURE_USAGE_RENDER_TARGET;
	return (usage & ~allowed) == 0;
}

fn bool render_normalize_texture_desc(RenderTextureDesc* desc, RenderError* error)
{
	if (desc.width <= 0 || desc.height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture dimensions must be positive");
		return false;
	}
	if (!render_pixel_format_is_texture(desc.format))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture pixel format is invalid");
		return false;
	}
	if (desc.mip_levels <= 0) desc.mip_levels = 1;
	if (desc.mip_levels > 32)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture mip level count is out of range");
		return false;
	}
	int largest    = desc.width > desc.height ? desc.width : desc.height;
	int max_levels = 1;
	while (largest > 1)
	{
		largest >>= 1;
		max_levels++;
	}
	if (desc.mip_levels > max_levels)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture mip level count exceeds dimensions");
		return false;
	}
	if (desc.usage == 0) desc.usage = RENDER_TEXTURE_USAGE_DEFAULT;
	if (!render_texture_usage_valid(desc.usage))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture usage flags are invalid");
		return false;
	}
	return true;
}

fn bool render_check_texture_size(RenderTextureDesc desc, RenderError* error)
{
	RenderCapabilities caps = render_device_info().capabilities;
	if ((caps.mask & RENDER_CAPABILITY_TEXTURES) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "textures are not supported by this backend");
		return false;
	}
	if (caps.max_texture_size > 0 && (desc.width > caps.max_texture_size || desc.height > caps.max_texture_size))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "texture dimensions exceed the device limit");
		return false;
	}
	if ((desc.usage & RENDER_TEXTURE_USAGE_RENDER_TARGET) != 0 && (caps.mask & RENDER_CAPABILITY_RENDER_TARGETS) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "render targets are not supported by this backend");
		return false;
	}
	return true;
}

fn bool render_resource_ready(RenderError* error)
{
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	return true;
}

fn bool render_texture_handle_ready(RenderTexture texture, RenderError* error)
{
	if (!render_resource_ready(error)) return false;
	if (!render_resource_handle_valid(texture, RENDER_HANDLE_KIND_TEXTURE))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign texture handle");
		return false;
	}
	return true;
}

fn bool render_buffer_handle_ready(RenderBuffer buffer, RenderError* error)
{
	if (!render_resource_ready(error)) return false;
	if (!render_resource_handle_valid(buffer, RENDER_HANDLE_KIND_BUFFER))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign buffer handle");
		return false;
	}
	return true;
}

fn bool render_texture_live(RenderTexture texture)
{
	if (!g_render.initialized || texture == 0) return false;
	if (!render_resource_handle_valid(texture, RENDER_HANDLE_KIND_TEXTURE)) return false;
	return g_render.backend.texture_live(g_render.backend.ctx, texture);
}

fn RenderTexture render_texture_create(RenderTextureDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return 0;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a texture while a frame is active");
		return 0;
	}
	if (!render_normalize_texture_desc(&desc, error)) return 0;
	if (!render_check_texture_size(desc, error)) return 0;
	return g_render.backend.texture_create(g_render.backend.ctx, desc, error);
}

fn bool render_texture_destroy(RenderTexture texture)
{
	if (!g_render.initialized || texture == 0) return false;
	if (g_render.in_frame) return false;
	if (!render_resource_handle_valid(texture, RENDER_HANDLE_KIND_TEXTURE)) return false;
	return g_render.backend.texture_destroy(g_render.backend.ctx, texture);
}

fn bool render_texture_upload(RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	render_error_clear(error);
	if (!render_texture_handle_ready(texture, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot upload a texture while a frame is active");
		return false;
	}
	if (upload.x < 0 || upload.y < 0 || upload.width <= 0 || upload.height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload rectangle is invalid");
		return false;
	}
	if (upload.x > 0x7FFFFFFF - upload.width || upload.y > 0x7FFFFFFF - upload.height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload rectangle overflows");
		return false;
	}
	if (upload.pixels == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload pixel data is required");
		return false;
	}
	return g_render.backend.texture_upload(g_render.backend.ctx, texture, upload, error);
}

fn bool render_texture_readback(
	RenderTexture texture,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	render_error_clear(error);
	if (out_pixels == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "output pixel slice is required");
		return false;
	}
	*out_pixels = { };
	if (!render_texture_handle_ready(texture, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot read pixels while a frame is active");
		return false;
	}
	return g_render.backend.texture_readback(g_render.backend.ctx, texture, format, allocator, out_pixels, error);
}

fn RenderSampler render_sampler_create(RenderSamplerDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return 0;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a sampler while a frame is active");
		return 0;
	}
	RenderDeviceInfo info = render_device_info();
	if ((info.capabilities.mask & RENDER_CAPABILITY_SAMPLERS) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "samplers are not supported by this backend");
		return 0;
	}
	return g_render.backend.sampler_create(g_render.backend.ctx, desc, error);
}

fn bool render_sampler_destroy(RenderSampler sampler)
{
	if (!g_render.initialized || sampler == 0) return false;
	if (g_render.in_frame) return false;
	if (!render_resource_handle_valid(sampler, RENDER_HANDLE_KIND_SAMPLER)) return false;
	return g_render.backend.sampler_destroy(g_render.backend.ctx, sampler);
}

fn RenderBuffer render_buffer_create(RenderBufferDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!render_resource_ready(error)) return 0;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a buffer while a frame is active");
		return 0;
	}
	RenderDeviceInfo info = render_device_info();
	if ((info.capabilities.mask & RENDER_CAPABILITY_BUFFERS) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "buffers are not supported by this backend");
		return 0;
	}
	if (desc.size == 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer size must be positive");
		return 0;
	}
	if (desc.size > info.capabilities.max_buffer_size)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "buffer size exceeds the device limit");
		return 0;
	}
	if ((int)desc.kind < (int)RenderBufferKind.VERTEX || (int)desc.kind > (int)RenderBufferKind.INSTANCE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer kind is invalid");
		return 0;
	}
	if ((int)desc.memory < (int)RenderMemoryKind.DEVICE || (int)desc.memory > (int)RenderMemoryKind.HOST_READBACK)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer memory kind is invalid");
		return 0;
	}
	return g_render.backend.buffer_create(g_render.backend.ctx, desc, error);
}

fn bool render_buffer_destroy(RenderBuffer buffer)
{
	if (!g_render.initialized || buffer == 0) return false;
	if (g_render.in_frame) return false;
	if (!render_resource_handle_valid(buffer, RENDER_HANDLE_KIND_BUFFER)) return false;
	return g_render.backend.buffer_destroy(g_render.backend.ctx, buffer);
}

fn bool render_buffer_write(RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error)
{
	render_error_clear(error);
	if (!render_buffer_handle_ready(buffer, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot write a buffer while a frame is active");
		return false;
	}
	if (data == null && size > 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer write data is required");
		return false;
	}
	if (offset > (~(usz)0) - size)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "buffer write range overflows");
		return false;
	}
	return g_render.backend.buffer_write(g_render.backend.ctx, buffer, offset, data, size, error);
}

fn bool render_buffer_read(RenderBuffer buffer, Allocator allocator, char[]* out_data, RenderError* error)
{
	render_error_clear(error);
	if (out_data == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "output buffer slice is required");
		return false;
	}
	*out_data = { };
	if (!render_buffer_handle_ready(buffer, error)) return false;
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot read a buffer while a frame is active");
		return false;
	}
	return g_render.backend.buffer_read(g_render.backend.ctx, buffer, allocator, out_data, error);
}