module yun::render;

import std::core::mem;
import std::core::mem::alloc;

fn bool wgpu_lookup_target(RenderTarget handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TARGET) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)WGPU_SPIKE_MAX_TARGETS) return false;
	WgpuTargetSlot* slot = &g_wgpu.targets[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}

fn RenderTexture wgpu_backend_texture_create(void* ctx, RenderTextureDesc desc, RenderError* error)
{
	(void)ctx;
	if (desc.mip_levels > 1)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype textures do not support mip levels");
		return 0;
	}
	int wgpu_format = 0;
	if (!wgpu_pixel_format(desc.format, &wgpu_format, null))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU texture format is unsupported");
		return 0;
	}
	ulong wgpu_usage = 0;
	if (!wgpu_usage_for_texture(desc.usage, &wgpu_usage))
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "WebGPU texture usage is empty");
		return 0;
	}
	uint index = (uint)WGPU_SPIKE_MAX_TEXTURES;
	for (uint i = 0; i < (uint)WGPU_SPIKE_MAX_TEXTURES; i++)
	{
		if (!g_wgpu.textures[i].in_use)
		{
			index = i;
			break;
		}
	}
	if (index == (uint)WGPU_SPIKE_MAX_TEXTURES)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "WebGPU texture table is full");
		return 0;
	}
	WgpuTexture* texture  = null;
	WgpuTextureView* view = null;
	if (!wgpu_create_texture_resource(desc.width, desc.height, desc.format, wgpu_usage, &texture, &view, error))
	{
		return 0;
	}
	WgpuSampler* sampler      = null;
	WgpuBindGroup* bind_group = null;
	if ((desc.usage & RENDER_TEXTURE_USAGE_SAMPLED) != 0)
	{
		sampler = wgpu_create_sampler(desc.filter_linear, desc.clamp_to_edge);
		if (sampler != null) bind_group = wgpu_create_texture_bind_group(view, sampler);
		if (sampler == null || bind_group == null)
		{
			if (bind_group != null) wgpu_bind_group_release(bind_group);
			if (sampler != null) wgpu_sampler_release(sampler);
			wgpu_texture_view_release(view);
			wgpu_texture_destroy(texture);
			wgpu_texture_release(texture);
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU texture bind group creation failed");
			return 0;
		}
	}
	uint generation = render_next_resource_generation();
	g_wgpu.textures[index] = {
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
		.view = view,
		.sampler = sampler,
		.bind_group = bind_group,
	};
	return render_handle_make(RENDER_HANDLE_KIND_TEXTURE, RENDER_BACKEND_TAG_NULL, generation, index);
}

fn void wgpu_release_texture_slot(WgpuTextureSlot* slot)
{
	if (slot.bind_group != null) wgpu_bind_group_release(slot.bind_group);
	if (slot.sampler != null) wgpu_sampler_release(slot.sampler);
	if (slot.view != null) wgpu_texture_view_release(slot.view);
	if (slot.texture != null)
	{
		wgpu_texture_destroy(slot.texture);
		wgpu_texture_release(slot.texture);
	}
	*slot = { };
}

fn bool wgpu_backend_texture_destroy(void* ctx, RenderTexture texture)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_texture(texture, &index)) return false;
	wgpu_release_texture_slot(&g_wgpu.textures[index]);
	return true;
}

fn bool wgpu_backend_texture_upload(void* ctx, RenderTexture texture, RenderTextureUpload upload, RenderError* error)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_texture(texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU texture handle");
		return false;
	}
	WgpuTextureSlot* slot = &g_wgpu.textures[index];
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
	int wgpu_format = 0;
	int bpp         = 0;
	if (!wgpu_pixel_format(slot.format, &wgpu_format, &bpp))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU texture format is unsupported");
		return false;
	}
	if (!wgpu_write_texture_region(
		slot.texture,
		upload.x,
		upload.y,
		upload.width,
		upload.height,
		bpp,
		upload.pixels,
		upload.row_stride,
		error
	)) return false;
	slot.uploads++;
	return true;
}

fn bool wgpu_backend_texture_readback(
	void* ctx,
	RenderTexture texture,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_texture(texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU texture handle");
		return false;
	}
	WgpuTextureSlot* slot = &g_wgpu.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for readback");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU texture readback only supports RGBA8 output");
		return false;
	}
	if (!wgpu_read_texture_to_rgba8(
		slot.texture,
		slot.width,
		slot.height,
		slot.format,
		allocator,
		out_pixels,
		error
	)) return false;
	slot.readbacks++;
	return true;
}

fn bool wgpu_backend_texture_live(void* ctx, RenderTexture texture)
{
	(void)ctx;
	uint index;
	return wgpu_lookup_texture(texture, &index);
}

fn bool wgpu_target_create_resources(
	RenderTargetDesc desc,
	WgpuTexture** out_texture,
	WgpuTextureView** out_view,
	RenderError* error
)
{
	if (desc.color_format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype targets only support RGBA8 color");
		return false;
	}
	if (desc.depth_format != RenderPixelFormat.NONE)
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"WebGPU prototype targets do not support depth attachments"
		);
		return false;
	}
	ulong usage = WGPU_TEXTURE_USAGE_RENDER_ATTACHMENT | WGPU_TEXTURE_USAGE_COPY_SRC;
	return wgpu_create_texture_resource(
		desc.width,
		desc.height,
		RenderPixelFormat.RGBA8,
		usage,
		out_texture,
		out_view,
		error
	);
}

fn RenderTarget wgpu_backend_target_create(void* ctx, RenderTargetDesc desc, RenderError* error)
{
	(void)ctx;
	uint index = (uint)WGPU_SPIKE_MAX_TARGETS;
	for (uint i = 0; i < (uint)WGPU_SPIKE_MAX_TARGETS; i++)
	{
		if (!g_wgpu.targets[i].in_use)
		{
			index = i;
			break;
		}
	}
	if (index == (uint)WGPU_SPIKE_MAX_TARGETS)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "WebGPU target table is full");
		return 0;
	}
	WgpuTexture* texture  = null;
	WgpuTextureView* view = null;
	if (!wgpu_target_create_resources(desc, &texture, &view, error)) return 0;
	uint generation = render_next_resource_generation();
	g_wgpu.targets[index] = {
		.generation = generation,
		.in_use = true,
		.desc = desc,
		.texture = texture,
		.view = view,
	};
	return render_handle_make(RENDER_HANDLE_KIND_TARGET, RENDER_BACKEND_TAG_NULL, generation, index);
}

fn void wgpu_release_target_resources(WgpuTexture** texture, WgpuTextureView** view)
{
	if (*view != null)
	{
		wgpu_texture_view_release(*view);
		*view = null;
	}
	if (*texture != null)
	{
		wgpu_texture_destroy(*texture);
		wgpu_texture_release(*texture);
		*texture = null;
	}
}

fn bool wgpu_backend_target_destroy(void* ctx, RenderTarget target)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_target(target, &index)) return false;
	WgpuTargetSlot* slot = &g_wgpu.targets[index];
	wgpu_release_target_resources(&slot.texture, &slot.view);
	*slot = { };
	return true;
}

fn bool wgpu_backend_target_reconfigure(void* ctx, RenderTarget target, RenderTargetDesc desc, RenderError* error)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_target(target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU target handle");
		return false;
	}
	WgpuTexture* texture  = null;
	WgpuTextureView* view = null;
	if (!wgpu_target_create_resources(desc, &texture, &view, error)) return false;
	WgpuTargetSlot* slot = &g_wgpu.targets[index];
	wgpu_release_target_resources(&slot.texture, &slot.view);
	slot.desc = desc;
	slot.texture = texture;
	slot.view = view;
	slot.frames = 0;
	slot.has_clear = false;
	return true;
}

fn bool wgpu_backend_target_resize(void* ctx, RenderTarget target, int width, int height, RenderError* error)
{
	uint index;
	if (!wgpu_lookup_target(target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU target handle");
		return false;
	}
	RenderTargetDesc desc = g_wgpu.targets[index].desc;
	desc.width = width;
	desc.height = height;
	return wgpu_backend_target_reconfigure(ctx, target, desc, error);
}

fn bool wgpu_backend_target_readback(
	void* ctx,
	RenderTarget target,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	(void)ctx;
	uint index;
	if (!wgpu_lookup_target(target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU target handle");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU target readback only supports RGBA8 output");
		return false;
	}
	WgpuTargetSlot* slot = &g_wgpu.targets[index];
	if (slot.frames == 0)
	{
		usz bytes    = (usz)slot.desc.width * (usz)slot.desc.height * 4;
		char[] zeros = alloc::alloc_array(allocator, char, (sz)bytes);
		mem::set(zeros.ptr, 0, (sz)bytes);
		*out_pixels = zeros;
		return true;
	}
	return wgpu_read_texture_to_rgba8(
		slot.texture,
		slot.desc.width,
		slot.desc.height,
		RenderPixelFormat.RGBA8,
		allocator,
		out_pixels,
		error
	);
}

fn void wgpu_destroy_all_resources()
{
	for (int i = 0; i < WGPU_SPIKE_MAX_TEXTURES; i++)
	{
		if (g_wgpu.textures[i].in_use) wgpu_release_texture_slot(&g_wgpu.textures[i]);
	}
	for (int i = 0; i < WGPU_SPIKE_MAX_TARGETS; i++)
	{
		if (g_wgpu.targets[i].in_use)
		{
			wgpu_release_target_resources(&g_wgpu.targets[i].texture, &g_wgpu.targets[i].view);
			g_wgpu.targets[i] = { };
		}
	}
}

fn bool wgpu_configure_default_target(int width, int height, RenderError* error)
{
	ulong usage           = WGPU_TEXTURE_USAGE_RENDER_ATTACHMENT | WGPU_TEXTURE_USAGE_COPY_SRC;
	WgpuTexture* texture  = null;
	WgpuTextureView* view = null;
	if (!wgpu_create_texture_resource(
		width,
		height,
		RenderPixelFormat.RGBA8,
		usage,
		&texture,
		&view,
		error
	)) return false;
	if (g_wgpu.default_view != null) wgpu_texture_view_release(g_wgpu.default_view);
	if (g_wgpu.default_texture != null)
	{
		wgpu_texture_destroy(g_wgpu.default_texture);
		wgpu_texture_release(g_wgpu.default_texture);
	}
	g_wgpu.default_texture = texture;
	g_wgpu.default_view = view;
	g_wgpu.default_width = width;
	g_wgpu.default_height = height;
	g_wgpu.default_configured = true;
	return true;
}