module yun::render;

import std::os::env;

alias RenderBackendInitFn = fn bool(void* ctx, RenderError* error);
alias RenderBackendInitWindowedFn = fn bool(void* ctx, void* window, RenderError* error);
alias RenderBackendShutdownFn = fn void(void* ctx);
alias RenderBackendInfoFn = fn RenderDeviceInfo(void* ctx);
alias RenderBackendBeginFrameFn = fn bool(void* ctx, RenderColor clear, RenderError* error);
alias RenderBackendSubmitFn = fn bool(void* ctx, RenderDrawList* list, RenderError* error);
alias RenderBackendEndFrameFn = fn bool(void* ctx, RenderError* error);
alias RenderBackendConfigureTargetFn = fn bool(void* ctx, int width, int height, RenderError* error);
alias RenderBackendConfigureSurfaceFn = fn bool(void* ctx, RenderSurfaceInfo info, RenderError* error);
alias RenderBackendPresentationInfoFn = fn RenderPresentationInfo(void* ctx);
alias RenderBackendReadbackFn = fn bool(
	void* ctx,
	RenderPixelFormat format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
);
alias RenderBackendTextureCreateFn = fn RenderTexture(void* ctx, RenderTextureDesc desc, RenderError* error);
alias RenderBackendTextureDestroyFn = fn bool(void* ctx, RenderTexture texture);
alias RenderBackendTextureUploadFn = fn bool(
	void* ctx,
	RenderTexture texture,
	RenderTextureUpload upload,
	RenderError* error
);

struct RenderBackendTable
{
	void* ctx;
	RenderBackendInitFn init;
	RenderBackendInitWindowedFn init_windowed;
	RenderBackendShutdownFn shutdown;
	RenderBackendInfoFn device_info;
	RenderBackendBeginFrameFn begin_frame;
	RenderBackendBeginFrameTargetFn begin_frame_target;
	RenderBackendSubmitFn submit;
	RenderBackendEndFrameFn end_frame;
	RenderBackendConfigureTargetFn configure_target;
	RenderBackendConfigureSurfaceFn configure_surface;
	RenderBackendPresentationInfoFn presentation_info;
	RenderBackendReadbackFn readback;
	RenderBackendTextureCreateFn texture_create;
	RenderBackendTextureDestroyFn texture_destroy;
	RenderBackendTextureUploadFn texture_upload;
	RenderBackendTextureReadbackFn texture_readback;
	RenderBackendTextureLiveFn texture_live;
	RenderBackendBufferCreateFn buffer_create;
	RenderBackendBufferDestroyFn buffer_destroy;
	RenderBackendBufferWriteFn buffer_write;
	RenderBackendBufferReadFn buffer_read;
	RenderBackendSamplerCreateFn sampler_create;
	RenderBackendSamplerDestroyFn sampler_destroy;
	RenderBackendTargetCreateFn target_create;
	RenderBackendTargetDestroyFn target_destroy;
	RenderBackendTargetReconfigureFn target_reconfigure;
	RenderBackendTargetResizeFn target_resize;
	RenderBackendTargetReadbackFn target_readback;
	RenderBackendMaterialCreateFn material_create;
	RenderBackendMaterialDestroyFn material_destroy;
	RenderBackendMaterialSetParamsFn material_set_params;
	RenderBackendMaterialGetParamsFn material_get_params;
	RenderBackendMaterialInfoFn material_info;
	RenderBackendMaterialDiagnosticsFn material_diagnostics;
}

struct RenderState
{
	bool initialized;
	bool in_frame;
	RenderBackendKind requested;
	RenderBackendKind kind;
	RenderBackendTable backend;
	RenderDeviceInfo info;
	ulong frames_rendered;
}

RenderState g_render;

fn void render_error_clear(RenderError* error)
{
	if (error == null) return;
	error.kind = RenderErrorKind.NONE;
	error.message = "";
}

fn void render_error_set(RenderError* error, RenderErrorKind kind, String message)
{
	if (error == null) return;
	error.kind = kind;
	error.message = message;
}

fn String render_backend_kind_name(RenderBackendKind kind)
{
	if (kind == RenderBackendKind.AUTO) return "auto";
	if (kind == RenderBackendKind.VULKAN) return "vulkan";
	if (kind == RenderBackendKind.OPENGL) return "opengl";
	if (kind == RenderBackendKind.NULL_TEST) return "null-test";
	return "unknown";
}

fn bool render_backend_parse(String text, RenderBackendKind* out)
{
	if (out == null) return false;
	if (text.compare_to_ignore_case("auto") == 0)
	{
		*out = RenderBackendKind.AUTO;
		return true;
	}
	if (text.compare_to_ignore_case("vulkan") == 0)
	{
		*out = RenderBackendKind.VULKAN;
		return true;
	}
	if (text.compare_to_ignore_case("opengl") == 0)
	{
		*out = RenderBackendKind.OPENGL;
		return true;
	}
	if (text.compare_to_ignore_case("null-test") == 0)
	{
		*out = RenderBackendKind.NULL_TEST;
		return true;
	}
	return false;
}

fn bool render_resolve_selection(RenderBackendKind requested, RenderSelection* out, RenderError* error)
{
	render_error_clear(error);
	RenderBackendKind resolved = RenderBackendKind.OPENGL;
	if (requested == RenderBackendKind.VULKAN)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "Vulkan backend is not implemented yet");
		return false;
	}
	if (requested == RenderBackendKind.AUTO || requested == RenderBackendKind.OPENGL)
	{
		resolved = RenderBackendKind.OPENGL;
	}
	else if (requested == RenderBackendKind.NULL_TEST)
	{
		resolved = RenderBackendKind.NULL_TEST;
	}
	else
	{
		render_error_set(error, RenderErrorKind.INVALID_BACKEND, "invalid renderer backend");
		return false;
	}
	if (out != null)
	{
		out.requested = requested;
		out.resolved = resolved;
	}
	return true;
}

fn bool render_select(
	String cli_value,
	bool cli_set,
	String env_value,
	bool env_set,
	RenderSelection* out,
	RenderError* error
)
{
	render_error_clear(error);
	RenderBackendKind requested = RenderBackendKind.AUTO;
	if (cli_set)
	{
		if (!render_backend_parse(cli_value, &requested))
		{
			render_error_set(
				error,
				RenderErrorKind.INVALID_BACKEND,
				"invalid --renderer value (expected auto, vulkan, opengl, or null-test)"
			);
			return false;
		}
	}
	else if (env_set && env_value.len > 0)
	{
		if (!render_backend_parse(env_value, &requested))
		{
			render_error_set(
				error,
				RenderErrorKind.INVALID_BACKEND,
				"invalid YUN_RENDERER value (expected auto, vulkan, opengl, or null-test)"
			);
			return false;
		}
	}
	return render_resolve_selection(requested, out, error);
}

fn bool render_init_kind(RenderBackendKind kind, RenderError* error)
{
	render_error_clear(error);
	if (kind != RenderBackendKind.OPENGL && kind != RenderBackendKind.NULL_TEST && kind != RenderBackendKind.VULKAN)
	{
		render_error_set(error, RenderErrorKind.INVALID_BACKEND, "renderer backend is not available");
		return false;
	}
	if (g_render.initialized) render_shutdown();
	RenderBackendTable table;
	if (kind == RenderBackendKind.NULL_TEST)
	{
		table = render_null_backend_table();
	}
	else if (kind == RenderBackendKind.OPENGL)
	{
		table = render_rl_backend_table();
	}
	else
	{
		table = render_vulkan_backend_table();
	}
	g_render = { };
	g_render.requested = kind;
	g_render.kind = kind;
	g_render.backend = table;
	if (!g_render.backend.init(g_render.backend.ctx, error))
	{
		g_render = { };
		return false;
	}
	g_render.info = g_render.backend.device_info(g_render.backend.ctx);
	g_render.initialized = true;
	return true;
}

fn bool render_init(String cli_value, bool cli_set, String env_value, bool env_set, RenderError* error)
{
	RenderSelection selection;
	if (!render_select(cli_value, cli_set, env_value, env_set, &selection, error)) return false;
	if (!render_init_kind(selection.resolved, error)) return false;
	g_render.requested = selection.requested;
	return true;
}

fn bool render_init_from_args(String[] args, RenderError* error)
{
	String cli_value = "";
	bool cli_set     = false;
	for (usz i = 1; i < args.len; i++)
	{
		String arg = args[i];
		if (arg.starts_with("--renderer="))
		{
			cli_set = true;
			cli_value = arg[11..];
		}
		else if (arg.compare_to("--renderer") == 0)
		{
			cli_set = true;
			cli_value = "";
		}
	}
	@pool()
	{
		String env_value = "";
		bool env_set     = false;
		String? value    = env::get_var(tmem, "YUN_RENDERER");
		if (try text = value)
		{
			env_value = text;
			env_set = text.len > 0;
		}
		return render_init(cli_value, cli_set, env_value, env_set, error);
	};
}

fn void render_shutdown()
{
	render_fonts_shutdown();
	if (g_render.initialized && g_render.backend.shutdown != null)
	{
		g_render.backend.shutdown(g_render.backend.ctx);
	}
	g_render = { };
}

fn bool render_initialized()
{
	return g_render.initialized;
}

fn bool render_frame_active()
{
	return g_render.initialized && g_render.in_frame;
}

fn RenderBackendKind render_backend_kind()
{
	return g_render.kind;
}

fn RenderBackendKind render_requested_backend()
{
	return g_render.requested;
}

fn String render_backend_name()
{
	if (!g_render.initialized) return "none";
	return render_backend_kind_name(g_render.kind);
}

fn String render_requested_backend_name()
{
	return render_backend_kind_name(g_render.requested);
}

fn RenderDeviceInfo render_device_info()
{
	if (!g_render.initialized) return g_render.info;
	return g_render.backend.device_info(g_render.backend.ctx);
}

fn ulong render_frames_rendered()
{
	return g_render.frames_rendered;
}

fn bool render_begin_frame(RenderColor clear, RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "a render frame is already active");
		return false;
	}
	if (!g_render.backend.begin_frame(g_render.backend.ctx, clear, error)) return false;
	g_render.in_frame = true;
	return true;
}

fn bool render_submit_draw_list(RenderDrawList* list, RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (!g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "no render frame is active");
		return false;
	}
	if (list == null || !list.initialized)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list is not initialized");
		return false;
	}
	if (list.recording)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list is still recording");
		return false;
	}
	if (render_clip_stack_depth(&list.clip_stack) != 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list has unbalanced clips");
		return false;
	}
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.TEXTURE && !render_resource_handle_valid(
			command.texture,
			RENDER_HANDLE_KIND_TEXTURE
		))
		{
			render_error_set(
				error,
				RenderErrorKind.INVALID_HANDLE,
				"invalid, stale, or foreign texture handle in draw list"
			);
			return false;
		}
		if (command.kind == RenderDrawCommandKind.MATERIAL)
		{
			if (!render_resource_handle_valid(command.material, RENDER_HANDLE_KIND_MATERIAL))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign material handle in draw list"
				);
				return false;
			}
			if (command.texture != 0 && !render_resource_handle_valid(command.texture, RENDER_HANDLE_KIND_TEXTURE))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign texture handle in material draw"
				);
				return false;
			}
		}
	}
	if (!render_text_validate_draw_list(list, error)) return false;
	return g_render.backend.submit(g_render.backend.ctx, list, error);
}

fn bool render_end_frame(RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (!g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "no render frame is active");
		return false;
	}
	bool ok = g_render.backend.end_frame(g_render.backend.ctx, error);
	g_render.in_frame = false;
	if (!ok) return false;
	g_render.frames_rendered++;
	return true;
}

fn bool render_configure_target(int width, int height, RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (width <= 0 || height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "target dimensions must be positive");
		return false;
	}
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot configure target while a frame is active");
		return false;
	}
	return g_render.backend.configure_target(g_render.backend.ctx, width, height, error);
}

fn bool render_read_pixels(RenderPixelFormat format, Allocator allocator, char[]* out_pixels, RenderError* error)
{
	render_error_clear(error);
	if (out_pixels == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "output pixel slice is required");
		return false;
	}
	*out_pixels = { };
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return false;
	}
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot read pixels while a frame is active");
		return false;
	}
	return g_render.backend.readback(g_render.backend.ctx, format, allocator, out_pixels, error);
}