module yun::render;

fn bool wgpu_pixel_format(RenderPixelFormat format, int* out_wgpu_format, int* out_bpp)
{
	if (format == RenderPixelFormat.RGBA8)
	{
		if (out_wgpu_format != null) *out_wgpu_format = WGPU_TEXTURE_FORMAT_RGBA8_UNORM;
		if (out_bpp != null) *out_bpp = 4;
		return true;
	}
	if (format == RenderPixelFormat.BGRA8)
	{
		if (out_wgpu_format != null) *out_wgpu_format = WGPU_TEXTURE_FORMAT_BGRA8_UNORM;
		if (out_bpp != null) *out_bpp = 4;
		return true;
	}
	if (format == RenderPixelFormat.R8)
	{
		if (out_wgpu_format != null) *out_wgpu_format = WGPU_TEXTURE_FORMAT_R8_UNORM;
		if (out_bpp != null) *out_bpp = 1;
		return true;
	}
	return false;
}

fn bool wgpu_create_texture_resource(
	int width,
	int height,
	RenderPixelFormat format,
	ulong wgpu_usage,
	WgpuTexture** out_texture,
	WgpuTextureView** out_view,
	RenderError* error
)
{
	int wgpu_format = 0;
	if (!wgpu_pixel_format(format, &wgpu_format, null))
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU texture format is unsupported");
		return false;
	}
	WgpuTextureDescriptor desc = {
		.label = wgpu_label("spike_texture"),
		.usage = wgpu_usage,
		.dimension = WGPU_TEXTURE_DIMENSION_2D,
		.size = { .width = (uint)width, .height = (uint)height, .depthOrArrayLayers = 1 },
		.format = wgpu_format,
		.mipLevelCount = 1,
		.sampleCount = 1,
	};
	wgpu_clear_error();
	WgpuTexture* texture = wgpu_device_create_texture(g_wgpu.device, &desc);
	if (texture == null || g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU texture creation failed");
		return false;
	}
	WgpuTextureView* view = wgpu_texture_create_view(texture, null);
	if (view == null)
	{
		wgpu_texture_destroy(texture);
		wgpu_texture_release(texture);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU texture view creation failed");
		return false;
	}
	*out_texture = texture;
	*out_view = view;
	return true;
}

fn bool wgpu_usage_for_texture(uint usage, ulong* out_usage)
{
	ulong wgpu_usage = 0;
	if ((usage & RENDER_TEXTURE_USAGE_SAMPLED) != 0) wgpu_usage |= WGPU_TEXTURE_USAGE_TEXTURE_BINDING;
	if ((usage & RENDER_TEXTURE_USAGE_TRANSFER_SRC) != 0) wgpu_usage |= WGPU_TEXTURE_USAGE_COPY_SRC;
	if ((usage & RENDER_TEXTURE_USAGE_TRANSFER_DST) != 0) wgpu_usage |= WGPU_TEXTURE_USAGE_COPY_DST;
	if ((usage & RENDER_TEXTURE_USAGE_RENDER_TARGET) != 0) wgpu_usage |= WGPU_TEXTURE_USAGE_RENDER_ATTACHMENT;
	*out_usage = wgpu_usage;
	return wgpu_usage != 0;
}

fn WgpuSampler* wgpu_create_sampler(bool filter_linear, bool clamp_to_edge)
{
	WgpuSamplerDescriptor desc = {
		.label = wgpu_label("spike_sampler"),
		.addressModeU = clamp_to_edge ? WGPU_ADDRESS_MODE_CLAMP_TO_EDGE : WGPU_ADDRESS_MODE_REPEAT,
		.addressModeV = clamp_to_edge ? WGPU_ADDRESS_MODE_CLAMP_TO_EDGE : WGPU_ADDRESS_MODE_REPEAT,
		.addressModeW = clamp_to_edge ? WGPU_ADDRESS_MODE_CLAMP_TO_EDGE : WGPU_ADDRESS_MODE_REPEAT,
		.magFilter = filter_linear ? WGPU_FILTER_MODE_LINEAR : WGPU_FILTER_MODE_NEAREST,
		.minFilter = filter_linear ? WGPU_FILTER_MODE_LINEAR : WGPU_FILTER_MODE_NEAREST,
		.mipmapFilter = WGPU_MIPMAP_FILTER_MODE_NEAREST,
		.lodMinClamp = 0.0f,
		.lodMaxClamp = 32.0f,
		.maxAnisotropy = 1,
	};
	return wgpu_device_create_sampler(g_wgpu.device, &desc);
}

fn WgpuBindGroup* wgpu_create_texture_bind_group(WgpuTextureView* view, WgpuSampler* sampler)
{
	WgpuBindGroupEntry[2] entries = {
		{ .binding = 0, .sampler = sampler },
		{ .binding = 1, .textureView = view },
	};
	WgpuBindGroupDescriptor desc = {
		.label = wgpu_label("spike_texture_bind_group"),
		.layout = g_wgpu.tex_bind_layout,
		.entryCount = 2,
		.entries = &entries[0],
	};
	return wgpu_device_create_bind_group(g_wgpu.device, &desc);
}

fn bool wgpu_lookup_texture(RenderTexture handle, uint* out_index)
{
	if (handle == 0 || render_handle_kind(handle) != RENDER_HANDLE_KIND_TEXTURE) return false;
	if (render_handle_backend(handle) != RENDER_BACKEND_TAG_NULL) return false;
	uint index = render_handle_index(handle);
	if (index >= (uint)WGPU_SPIKE_MAX_TEXTURES) return false;
	WgpuTextureSlot* slot = &g_wgpu.textures[index];
	if (!slot.in_use || slot.generation != render_handle_generation(handle)) return false;
	if (out_index != null) *out_index = index;
	return true;
}