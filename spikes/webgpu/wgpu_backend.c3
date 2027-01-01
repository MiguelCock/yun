module yun::render;

fn WgpuColor wgpu_clear_color_value(RenderColor color)
{
	return {
		.r = (double)((int)color[0] & 0xFF) / 255.0,
		.g = (double)((int)color[1] & 0xFF) / 255.0,
		.b = (double)((int)color[2] & 0xFF) / 255.0,
		.a = (double)((int)color[3] & 0xFF) / 255.0,
	};
}

fn bool wgpu_begin_frame_pass(WgpuTextureView* view, int width, int height, RenderColor clear, RenderError* error)
{
	WgpuCommandEncoder* encoder = wgpu_device_create_command_encoder(g_wgpu.device, null);
	if (encoder == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU command encoder creation failed");
		return false;
	}
	WgpuRenderPassColorAttachment attachment = {
		.view = view,
		.depthSlice = ~(uint)0,
		.loadOp = WGPU_LOAD_OP_CLEAR,
		.storeOp = WGPU_STORE_OP_STORE,
		.clearValue = wgpu_clear_color_value(clear),
	};
	WgpuRenderPassDescriptor pass_desc = {
		.label = wgpu_label("spike_frame"),
		.colorAttachmentCount = 1,
		.colorAttachments = &attachment,
	};
	wgpu_clear_error();
	WgpuRenderPassEncoder* pass = wgpu_command_encoder_begin_render_pass(encoder, &pass_desc);
	if (pass == null || g_wgpu.had_error)
	{
		if (pass != null) wgpu_render_pass_encoder_release(pass);
		wgpu_command_encoder_release(encoder);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU render pass creation failed");
		return false;
	}
	g_wgpu.frame_encoder = encoder;
	g_wgpu.frame_pass = pass;
	g_wgpu.frame_width = width;
	g_wgpu.frame_height = height;
	g_wgpu.frame_active = true;
	return true;
}

fn bool wgpu_backend_init(void* ctx, RenderError* error)
{
	(void)ctx;
	return wgpu_state_init(error);
}

fn bool wgpu_backend_init_windowed(void* ctx, void* window, RenderError* error)
{
	(void)ctx;
	(void)window;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype is offscreen-only");
	return false;
}

fn void wgpu_backend_shutdown(void* ctx)
{
	(void)ctx;
	wgpu_state_shutdown();
}

fn RenderDeviceInfo wgpu_backend_device_info(void* ctx)
{
	(void)ctx;
	return {
		.kind = RenderBackendKind.NULL_TEST,
		.name = render_spike_wgpu_adapter_name(),
		.api_version = "WebGPU via wgpu-native 29.0.1.1 (runtime WGSL)",
		.capabilities = {
			.mask = RENDER_CAPABILITY_TEXTURES | RENDER_CAPABILITY_RENDER_TARGETS
				| RENDER_CAPABILITY_OFFSCREEN_CAPTURE,
			.max_texture_size = g_wgpu.max_texture_size,
			.max_render_targets = WGPU_SPIKE_MAX_TARGETS,
			.max_buffer_size = (usz)g_wgpu.limits.maxBufferSize,
			.prefers_fallback = false,
		},
		.software = g_wgpu.software,
	};
}

fn bool wgpu_backend_begin_frame(void* ctx, RenderColor clear, RenderError* error)
{
	(void)ctx;
	if (!g_wgpu.initialized || g_wgpu.device == null)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "WebGPU backend is not initialized");
		return false;
	}
	if (!g_wgpu.default_configured)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU default target is not configured");
		return false;
	}
	if (g_wgpu.frame_active)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "WebGPU frame is already active");
		return false;
	}
	if (!wgpu_begin_frame_pass(g_wgpu.default_view, g_wgpu.default_width, g_wgpu.default_height, clear, error))
	{
		return false;
	}
	g_wgpu.frame_on_target = false;
	g_wgpu.frame_target = 0;
	return true;
}

fn bool wgpu_backend_begin_frame_target(void* ctx, RenderTarget target, RenderColor clear, RenderError* error)
{
	(void)ctx;
	if (!g_wgpu.initialized || g_wgpu.device == null)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "WebGPU backend is not initialized");
		return false;
	}
	if (g_wgpu.frame_active)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "WebGPU frame is already active");
		return false;
	}
	uint index;
	if (!wgpu_lookup_target(target, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid WebGPU target handle");
		return false;
	}
	WgpuTargetSlot* slot = &g_wgpu.targets[index];
	if (!wgpu_begin_frame_pass(slot.view, slot.desc.width, slot.desc.height, clear, error)) return false;
	g_wgpu.frame_on_target = true;
	g_wgpu.frame_target = target;
	slot.has_clear = true;
	slot.clear_color = clear;
	return true;
}

fn bool wgpu_backend_submit(void* ctx, RenderDrawList* list, RenderError* error)
{
	(void)ctx;
	if (!g_wgpu.frame_active)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "WebGPU frame is not active");
		return false;
	}
	return wgpu_submit_draw_list_impl(list, error);
}

fn bool wgpu_backend_end_frame(void* ctx, RenderError* error)
{
	(void)ctx;
	if (!g_wgpu.frame_active || g_wgpu.frame_pass == null || g_wgpu.frame_encoder == null)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "WebGPU frame is not active");
		return false;
	}
	wgpu_render_pass_encoder_end(g_wgpu.frame_pass);
	wgpu_render_pass_encoder_release(g_wgpu.frame_pass);
	g_wgpu.frame_pass = null;
	WgpuCommandBuffer* commands = wgpu_command_encoder_finish(g_wgpu.frame_encoder, null);
	wgpu_command_encoder_release(g_wgpu.frame_encoder);
	g_wgpu.frame_encoder = null;
	if (commands == null)
	{
		g_wgpu.frame_active = false;
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU command encoding failed");
		return false;
	}
	WgpuCommandBuffer*[1] submit_list = { commands };
	wgpu_queue_submit(g_wgpu.queue, 1, &submit_list[0]);
	wgpu_instance_process_events(g_wgpu.instance);
	wgpu_command_buffer_release(commands);
	wgpu_release_temp_buffers();
	if (g_wgpu.frame_on_target)
	{
		uint index;
		if (wgpu_lookup_target(g_wgpu.frame_target, &index))
		{
			g_wgpu.targets[index].frames++;
		}
	}
	g_wgpu.frames_presented++;
	g_wgpu.frame_active = false;
	g_wgpu.frame_on_target = false;
	g_wgpu.frame_target = 0;
	g_wgpu.frame_width = 0;
	g_wgpu.frame_height = 0;
	if (g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU frame submission reported a validation error");
		wgpu_clear_error();
		return false;
	}
	return true;
}

fn bool wgpu_backend_configure_target(void* ctx, int width, int height, RenderError* error)
{
	(void)ctx;
	if (g_wgpu.frame_active)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot configure WebGPU target while a frame is active");
		return false;
	}
	return wgpu_configure_default_target(width, height, error);
}

fn bool wgpu_backend_configure_surface(void* ctx, RenderSurfaceInfo info, RenderError* error)
{
	(void)ctx;
	(void)info;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype does not implement window presentation");
	return false;
}

fn RenderPresentationInfo wgpu_backend_presentation_info(void* ctx)
{
	(void)ctx;
	return { .frames_presented = g_wgpu.frames_presented };
}

fn bool wgpu_backend_readback(
	void* ctx,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	(void)ctx;
	if (!g_wgpu.default_configured || g_wgpu.default_texture == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU default target is not configured");
		return false;
	}
	if (format != RenderPixelFormat.RGBA8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU readback only supports RGBA8 output");
		return false;
	}
	return wgpu_read_texture_to_rgba8(
		g_wgpu.default_texture,
		g_wgpu.default_width,
		g_wgpu.default_height,
		RenderPixelFormat.RGBA8,
		allocator,
		out_pixels,
		error
	);
}

fn RenderBuffer wgpu_buffer_create_stub(void* ctx, RenderBufferDesc desc, RenderError* error)
{
	(void)ctx;
	(void)desc;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype does not implement public buffer resources");
	return 0;
}

fn bool wgpu_buffer_destroy_stub(void* ctx, RenderBuffer buffer)
{
	(void)ctx;
	(void)buffer;
	return false;
}

fn bool wgpu_buffer_write_stub(void* ctx, RenderBuffer buffer, usz offset, void* data, usz size, RenderError* error)
{
	(void)ctx;
	(void)buffer;
	(void)offset;
	(void)data;
	(void)size;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype does not implement public buffer resources");
	return false;
}

fn bool wgpu_buffer_read_stub(void* ctx, RenderBuffer buffer, Allocator allocator, char[]* out_data, RenderError* error)
{
	(void)ctx;
	(void)buffer;
	(void)allocator;
	(void)out_data;
	render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU prototype does not implement public buffer resources");
	return false;
}

fn RenderSampler wgpu_sampler_create_stub(void* ctx, RenderSamplerDesc desc, RenderError* error)
{
	(void)ctx;
	(void)desc;
	render_error_set(
		error,
		RenderErrorKind.UNSUPPORTED,
		"WebGPU prototype does not implement public sampler resources"
	);
	return 0;
}

fn bool wgpu_sampler_destroy_stub(void* ctx, RenderSampler sampler)
{
	(void)ctx;
	(void)sampler;
	return false;
}

fn RenderBackendTable render_spike_wgpu_backend_table()
{
	return {
		.ctx = &g_wgpu,
		.init = &wgpu_backend_init,
		.init_windowed = &wgpu_backend_init_windowed,
		.shutdown = &wgpu_backend_shutdown,
		.device_info = &wgpu_backend_device_info,
		.begin_frame = &wgpu_backend_begin_frame,
		.begin_frame_target = &wgpu_backend_begin_frame_target,
		.submit = &wgpu_backend_submit,
		.end_frame = &wgpu_backend_end_frame,
		.configure_target = &wgpu_backend_configure_target,
		.configure_surface = &wgpu_backend_configure_surface,
		.presentation_info = &wgpu_backend_presentation_info,
		.readback = &wgpu_backend_readback,
		.texture_create = &wgpu_backend_texture_create,
		.texture_destroy = &wgpu_backend_texture_destroy,
		.texture_upload = &wgpu_backend_texture_upload,
		.texture_readback = &wgpu_backend_texture_readback,
		.texture_live = &wgpu_backend_texture_live,
		.buffer_create = &wgpu_buffer_create_stub,
		.buffer_destroy = &wgpu_buffer_destroy_stub,
		.buffer_write = &wgpu_buffer_write_stub,
		.buffer_read = &wgpu_buffer_read_stub,
		.sampler_create = &wgpu_sampler_create_stub,
		.sampler_destroy = &wgpu_sampler_destroy_stub,
		.target_create = &wgpu_backend_target_create,
		.target_destroy = &wgpu_backend_target_destroy,
		.target_reconfigure = &wgpu_backend_target_reconfigure,
		.target_resize = &wgpu_backend_target_resize,
		.target_readback = &wgpu_backend_target_readback,
	};
}

fn RenderBackendTable render_null_backend_table()
{
	return render_spike_wgpu_backend_table();
}

fn RenderBackendTable render_rl_backend_table()
{
	return { };
}

fn RenderBackendTable render_vulkan_backend_table()
{
	return { };
}