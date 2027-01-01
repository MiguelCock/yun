module yun::render;

import std::core::mem;
import std::math::geometry;
import std::os::env;

const int WGPU_SPIKE_MAX_TEXTURES     = 32;
const int WGPU_SPIKE_MAX_TARGETS      = 8;
const int WGPU_SPIKE_MAX_TEMP_BUFFERS = 512;

struct WgpuTextureSlot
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
	WgpuTexture* texture;
	WgpuTextureView* view;
	WgpuSampler* sampler;
	WgpuBindGroup* bind_group;
	ulong uploads;
	ulong readbacks;
}

struct WgpuTargetSlot
{
	uint generation;
	bool in_use;
	RenderTargetDesc desc;
	WgpuTexture* texture;
	WgpuTextureView* view;
	ulong frames;
	bool has_clear;
	RenderColor clear_color;
}

struct WgpuState
{
	bool initialized;
	WgpuInstance* instance;
	WgpuAdapter* adapter;
	WgpuDevice* device;
	WgpuQueue* queue;
	WgpuLimits limits;
	char[128] adapter_name;
	int adapter_name_len;
	char[128] backend_name;
	int backend_name_len;
	int adapter_type;
	int backend_type;
	bool software;
	int max_texture_size;
	char[256] last_error;
	int last_error_len;
	bool had_error;
	WgpuShaderModule* color_shader;
	WgpuShaderModule* tex_shader;
	WgpuShaderModule* glyph_shader;
	WgpuRenderPipeline* color_pipeline;
	WgpuRenderPipeline* tex_pipeline;
	WgpuRenderPipeline* glyph_pipeline;
	WgpuPipelineLayout* color_layout;
	WgpuPipelineLayout* tex_layout;
	WgpuBindGroupLayout* tex_bind_layout;
	bool pipelines_ready;
	WgpuTexture* default_texture;
	WgpuTextureView* default_view;
	int default_width;
	int default_height;
	bool default_configured;
	WgpuTextureSlot[WGPU_SPIKE_MAX_TEXTURES] textures;
	WgpuTargetSlot[WGPU_SPIKE_MAX_TARGETS] targets;
	bool frame_active;
	bool frame_on_target;
	RenderTarget frame_target;
	int frame_width;
	int frame_height;
	WgpuCommandEncoder* frame_encoder;
	WgpuRenderPassEncoder* frame_pass;
	WgpuBuffer*[WGPU_SPIKE_MAX_TEMP_BUFFERS] temp_buffers;
	int temp_buffer_count;
	ulong frames_presented;
	ulong draw_calls;
	ulong vertex_buffers_created;
}

WgpuState g_wgpu;
char[256] g_wgpu_error_message;
int g_wgpu_error_message_len;

struct WgpuAsyncRequest
{
	WgpuAdapter* adapter;
	WgpuDevice* device;
	int status;
	bool done;
	char[256] message;
	int message_len;
}

fn WgpuStringView wgpu_sv(String text)
{
	return { .data = text.ptr, .length = text.len };
}

fn WgpuStringView wgpu_label(String text)
{
	if (text.len == 0) return { .data = null, .length = ~(usz)0 };
	return { .data = text.ptr, .length = text.len };
}

fn int wgpu_copy_string_view(WgpuStringView view, char* out, int capacity)
{
	if (out == null || capacity <= 0) return 0;
	if (view.data == null || view.length == 0 || view.length == ~(usz)0) return 0;
	usz count = 0;
	while (count < view.length && count < (usz)capacity && view.data[count] != 0)
	{
		count++;
	}
	if (count > 0) mem::copy(out, view.data, (sz)count);
	return (int)count;
}

fn void wgpu_clear_error()
{
	g_wgpu.last_error_len = 0;
	g_wgpu.had_error = false;
	g_wgpu.last_error[0] = 0;
}

fn void wgpu_record_error(int error_type, WgpuStringView message)
{
	(void)error_type;
	if (g_wgpu.had_error) return;
	g_wgpu.had_error = true;
	g_wgpu.last_error_len = wgpu_copy_string_view(message, &g_wgpu.last_error[0], 255);
	g_wgpu.last_error[g_wgpu.last_error_len] = 0;
}

fn void wgpu_on_uncaptured_error(
	WgpuDevice** device,
	int error_type,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
)
{
	(void)device;
	(void)userdata1;
	(void)userdata2;
	wgpu_record_error(error_type, message);
}

fn String wgpu_chars_to_string(char* ptr, int len)
{
	return (String)ptr[:len];
}

fn String wgpu_last_error_string()
{
	if (!g_wgpu.had_error) return "";
	return wgpu_chars_to_string(&g_wgpu.last_error[0], g_wgpu.last_error_len);
}

fn String wgpu_store_error_message(char* data, int length)
{
	if (length <= 0) return "";
	if (length > 255) length = 255;
	mem::copy(&g_wgpu_error_message[0], data, (sz)length);
	g_wgpu_error_message_len = length;
	g_wgpu_error_message[length] = 0;
	return wgpu_chars_to_string(&g_wgpu_error_message[0], length);
}

fn void wgpu_on_adapter_requested(
	int status,
	WgpuAdapter* adapter,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
)
{
	(void)userdata2;
	WgpuAsyncRequest* request = (WgpuAsyncRequest*)userdata1;
	request.status = status;
	request.adapter = adapter;
	request.done = true;
	request.message_len = wgpu_copy_string_view(message, &request.message[0], 255);
}

fn void wgpu_on_device_requested(
	int status,
	WgpuDevice* device,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
)
{
	(void)userdata2;
	WgpuAsyncRequest* request = (WgpuAsyncRequest*)userdata1;
	request.status = status;
	request.device = device;
	request.done = true;
	request.message_len = wgpu_copy_string_view(message, &request.message[0], 255);
}

fn bool wgpu_pump_until(bool* done)
{
	if (g_wgpu.instance == null) return false;
	for (int i = 0; i < 1000000; i++)
	{
		wgpu_instance_process_events(g_wgpu.instance);
		if (*done) return true;
	}
	return *done;
}

fn String wgpu_backend_type_name(int backend_type)
{
	if (backend_type == WGPU_BACKEND_TYPE_VULKAN) return "vulkan";
	if (backend_type == WGPU_BACKEND_TYPE_METAL) return "metal";
	if (backend_type == WGPU_BACKEND_TYPE_D3D12) return "d3d12";
	if (backend_type == WGPU_BACKEND_TYPE_OPENGL) return "opengl";
	if (backend_type == WGPU_BACKEND_TYPE_OPENGLES) return "opengles";
	if (backend_type == WGPU_BACKEND_TYPE_WEBGPU) return "webgpu";
	if (backend_type == WGPU_BACKEND_TYPE_D3D11) return "d3d11";
	return "unknown";
}

fn bool wgpu_init_device(RenderError* error)
{
	wgpu_clear_error();
	WgpuInstance* instance = wgpu_create_instance(null);
	if (instance == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "wgpu-native instance creation failed");
		return false;
	}
	g_wgpu.instance = instance;
	WgpuRequestAdapterOptions options = {
		.featureLevel = WGPU_FEATURE_LEVEL_CORE,
		.powerPreference = 2,
		.backendType = WGPU_BACKEND_TYPE_UNDEFINED,
	};
	WgpuAsyncRequest adapter_request = { };
	WgpuRequestAdapterCallbackInfo adapter_callback = {
		.mode = WGPU_CALLBACK_MODE_ALLOW_PROCESS_EVENTS,
		.callback = &wgpu_on_adapter_requested,
		.userdata1 = &adapter_request,
	};
	wgpu_instance_request_adapter(instance, &options, adapter_callback);
	if (!wgpu_pump_until(&adapter_request.done))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU adapter request did not complete");
		return false;
	}
	if (adapter_request.status != WGPU_REQUEST_ADAPTER_STATUS_SUCCESS || adapter_request.adapter == null)
	{
		bool unavailable     = adapter_request.status == WGPU_REQUEST_ADAPTER_STATUS_UNAVAILABLE;
		RenderErrorKind kind = unavailable ? RenderErrorKind.UNSUPPORTED : RenderErrorKind.BACKEND_FAILURE;
		if (adapter_request.message_len > 0)
		{
			render_error_set(
				error,
				kind,
				wgpu_store_error_message(&adapter_request.message[0], adapter_request.message_len)
			);
		}
		else if (unavailable)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "no WebGPU adapter available");
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU adapter request failed");
		}
		return false;
	}
	g_wgpu.adapter = adapter_request.adapter;
	WgpuAdapterInfo info = { };
	int info_status      = wgpu_adapter_get_info(g_wgpu.adapter, &info);
	if (info_status == WGPU_STATUS_SUCCESS)
	{
		int device_len = wgpu_copy_string_view(info.device, &g_wgpu.adapter_name[0], 127);
		if (device_len == 0)
		{
			device_len = wgpu_copy_string_view(info.description, &g_wgpu.adapter_name[0], 127);
		}
		g_wgpu.adapter_name_len = device_len;
		g_wgpu.adapter_name[device_len] = 0;
		g_wgpu.backend_type = info.backendType;
		g_wgpu.adapter_type = info.adapterType;
		g_wgpu.software = info.adapterType == WGPU_ADAPTER_TYPE_CPU;
		String backend_text = wgpu_backend_type_name(info.backendType);
		int backend_len     = wgpu_copy_string_view(wgpu_sv(backend_text), &g_wgpu.backend_name[0], 127);
		g_wgpu.backend_name_len = backend_len;
		g_wgpu.backend_name[backend_len] = 0;
		wgpu_adapter_info_free_members(info);
	}
	else
	{
		g_wgpu.adapter_name_len = 0;
		g_wgpu.adapter_name[0] = 0;
		g_wgpu.backend_name_len = 0;
		g_wgpu.backend_name[0] = 0;
		wgpu_adapter_info_free_members(info);
	}
	WgpuDeviceDescriptor device_desc = {
		.uncapturedErrorCallbackInfo = {
			.callback = &wgpu_on_uncaptured_error,
		},
	};
	WgpuAsyncRequest device_request = { };
	WgpuRequestDeviceCallbackInfo device_callback = {
		.mode = WGPU_CALLBACK_MODE_ALLOW_PROCESS_EVENTS,
		.callback = &wgpu_on_device_requested,
		.userdata1 = &device_request,
	};
	wgpu_adapter_request_device(g_wgpu.adapter, &device_desc, device_callback);
	if (!wgpu_pump_until(&device_request.done))
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU device request did not complete");
		return false;
	}
	if (device_request.status != WGPU_REQUEST_DEVICE_STATUS_SUCCESS || device_request.device == null)
	{
		if (device_request.message_len > 0)
		{
			render_error_set(
				error,
				RenderErrorKind.BACKEND_FAILURE,
				wgpu_store_error_message(&device_request.message[0], device_request.message_len)
			);
		}
		else
		{
			render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU device request failed");
		}
		return false;
	}
	g_wgpu.device = device_request.device;
	g_wgpu.queue = wgpu_device_get_queue(g_wgpu.device);
	if (g_wgpu.queue == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU queue acquisition failed");
		return false;
	}
	WgpuLimits limits = { };
	if (wgpu_device_get_limits(g_wgpu.device, &limits) == WGPU_STATUS_SUCCESS)
	{
		g_wgpu.limits = limits;
		g_wgpu.max_texture_size = (int)limits.maxTextureDimension2D;
	}
	if (g_wgpu.max_texture_size <= 0) g_wgpu.max_texture_size = 8192;
	return true;
}

fn bool wgpu_env_flag(String name)
{
	bool enabled = false;
	@pool()
	{
		String? value = env::get_var(tmem, name);
		if (try text = value)
		{
			enabled = text.len > 0 && text[0] != '0';
		}
	};
	return enabled;
}

fn bool wgpu_state_init(RenderError* error)
{
	g_wgpu = { };
	if (wgpu_env_flag((String)"WGPU_SPIKE_FORCE_UNAVAILABLE"))
	{
		render_error_set(
			error,
			RenderErrorKind.UNSUPPORTED,
			"simulated unavailable WebGPU adapter (WGPU_SPIKE_FORCE_UNAVAILABLE)"
		);
		return false;
	}
	if (!wgpu_init_device(error))
	{
		wgpu_state_shutdown();
		return false;
	}
	if (wgpu_env_flag((String)"WGPU_SPIKE_FORCE_BACKEND_FAILURE"))
	{
		render_error_set(
			error,
			RenderErrorKind.BACKEND_FAILURE,
			"forced WebGPU backend failure (WGPU_SPIKE_FORCE_BACKEND_FAILURE)"
		);
		wgpu_state_shutdown();
		return false;
	}
	if (!wgpu_create_pipelines(error))
	{
		wgpu_state_shutdown();
		return false;
	}
	g_wgpu.initialized = true;
	return true;
}

fn void wgpu_state_shutdown()
{
	wgpu_destroy_all_resources();
	if (g_wgpu.default_view != null)
	{
		wgpu_texture_view_release(g_wgpu.default_view);
		g_wgpu.default_view = null;
	}
	if (g_wgpu.default_texture != null)
	{
		wgpu_texture_destroy(g_wgpu.default_texture);
		wgpu_texture_release(g_wgpu.default_texture);
		g_wgpu.default_texture = null;
	}
	if (g_wgpu.glyph_pipeline != null) wgpu_render_pipeline_release(g_wgpu.glyph_pipeline);
	if (g_wgpu.tex_pipeline != null) wgpu_render_pipeline_release(g_wgpu.tex_pipeline);
	if (g_wgpu.color_pipeline != null) wgpu_render_pipeline_release(g_wgpu.color_pipeline);
	if (g_wgpu.glyph_shader != null) wgpu_shader_module_release(g_wgpu.glyph_shader);
	if (g_wgpu.tex_shader != null) wgpu_shader_module_release(g_wgpu.tex_shader);
	if (g_wgpu.color_shader != null) wgpu_shader_module_release(g_wgpu.color_shader);
	if (g_wgpu.tex_layout != null) wgpu_pipeline_layout_release(g_wgpu.tex_layout);
	if (g_wgpu.color_layout != null) wgpu_pipeline_layout_release(g_wgpu.color_layout);
	if (g_wgpu.tex_bind_layout != null) wgpu_bind_group_layout_release(g_wgpu.tex_bind_layout);
	if (g_wgpu.queue != null) wgpu_queue_release(g_wgpu.queue);
	if (g_wgpu.device != null) wgpu_device_release(g_wgpu.device);
	if (g_wgpu.adapter != null) wgpu_adapter_release(g_wgpu.adapter);
	if (g_wgpu.instance != null) wgpu_instance_release(g_wgpu.instance);
	g_wgpu = { };
}

fn bool wgpu_track_temp_buffer(WgpuBuffer* buffer, RenderError* error)
{
	if (buffer == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU vertex buffer creation failed");
		return false;
	}
	if (g_wgpu.temp_buffer_count >= WGPU_SPIKE_MAX_TEMP_BUFFERS)
	{
		wgpu_buffer_release(buffer);
		render_error_set(error, RenderErrorKind.LIMIT, "WebGPU frame vertex buffer table is full");
		return false;
	}
	g_wgpu.temp_buffers[g_wgpu.temp_buffer_count] = buffer;
	g_wgpu.temp_buffer_count++;
	return true;
}

fn void wgpu_release_temp_buffers()
{
	for (int i = 0; i < g_wgpu.temp_buffer_count; i++)
	{
		if (g_wgpu.temp_buffers[i] != null) wgpu_buffer_release(g_wgpu.temp_buffers[i]);
		g_wgpu.temp_buffers[i] = null;
	}
	g_wgpu.temp_buffer_count = 0;
}

fn String render_spike_wgpu_adapter_name()
{
	return wgpu_chars_to_string(&g_wgpu.adapter_name[0], g_wgpu.adapter_name_len);
}

fn String render_spike_wgpu_backend_name()
{
	return wgpu_chars_to_string(&g_wgpu.backend_name[0], g_wgpu.backend_name_len);
}

fn bool render_spike_wgpu_software()
{
	return g_wgpu.software;
}

fn int render_spike_wgpu_max_texture_size()
{
	return g_wgpu.max_texture_size;
}

fn String render_spike_wgpu_last_error()
{
	return wgpu_last_error_string();
}