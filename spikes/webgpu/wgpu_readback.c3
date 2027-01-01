module yun::render;

import std::core::mem;
import std::core::mem::alloc;

struct WgpuMapWait
{
	bool done;
	int status;
	char[256] message;
	int message_len;
}

fn void wgpu_on_buffer_mapped(int status, WgpuStringView message, void* userdata1, void* userdata2)
{
	(void)userdata2;
	WgpuMapWait* wait = (WgpuMapWait*)userdata1;
	wait.status = status;
	wait.done = true;
	wait.message_len = wgpu_copy_string_view(message, &wait.message[0], 255);
}

fn usz wgpu_align_row(usz bytes)
{
	usz aligned = (bytes + 255) & ~(usz)255;
	return aligned == 0 ? 256 : aligned;
}

fn bool wgpu_write_texture_region(
	WgpuTexture* texture,
	int x,
	int y,
	int width,
	int height,
	int bytes_per_pixel,
	void* pixels,
	usz row_stride,
	RenderError* error
)
{
	usz row_bytes = (usz)width * (usz)bytes_per_pixel;
	usz stride    = row_stride == 0 ? row_bytes : row_stride;
	if (stride < row_bytes)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "texture upload row stride is too small");
		return false;
	}
	usz aligned_row = wgpu_align_row(row_bytes);
	usz total       = aligned_row * (usz)height;
	char[] staging  = alloc::alloc_array(mem, char, (sz)total);
	defer alloc::free(mem, staging.ptr);
	char* source = (char*)pixels;
	for (int row = 0; row < height; row++)
	{
		mem::copy(staging.ptr + (usz)row * aligned_row, source + (usz)row * stride, (sz)row_bytes);
	}
	WgpuTexelCopyTextureInfo destination = {
		.texture = texture,
		.mipLevel = 0,
		.origin = { .x = (uint)x, .y = (uint)y, .z = 0 },
		.aspect = WGPU_TEXTURE_ASPECT_ALL,
	};
	WgpuTexelCopyBufferLayout layout = {
		.offset = 0,
		.bytesPerRow = (uint)aligned_row,
		.rowsPerImage = (uint)height,
	};
	WgpuExtent3D extent = { .width = (uint)width, .height = (uint)height, .depthOrArrayLayers = 1 };
	wgpu_clear_error();
	wgpu_queue_write_texture(g_wgpu.queue, &destination, staging.ptr, total, &layout, &extent);
	if (g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU texture upload failed");
		return false;
	}
	return true;
}

fn bool wgpu_read_texture_to_rgba8(
	WgpuTexture* texture,
	int width,
	int height,
	RenderPixelFormat source_format,
	Allocator allocator,
	char[]* out_pixels,
	RenderError* error
)
{
	if (texture == null || width <= 0 || height <= 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "WebGPU readback texture is invalid");
		return false;
	}
	if (source_format != RenderPixelFormat.RGBA8 && source_format != RenderPixelFormat.BGRA8
		&& source_format != RenderPixelFormat.R8)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "WebGPU readback source format is unsupported");
		return false;
	}
	usz row_bytes   = (usz)width * 4;
	usz aligned_row = wgpu_align_row(row_bytes);
	usz total       = aligned_row * (usz)height;
	WgpuBufferDescriptor buffer_desc = {
		.label = wgpu_label("spike_readback"),
		.usage = WGPU_BUFFER_USAGE_COPY_DST | WGPU_BUFFER_USAGE_MAP_READ,
		.size = total,
	};
	wgpu_clear_error();
	WgpuBuffer* buffer = wgpu_device_create_buffer(g_wgpu.device, &buffer_desc);
	if (buffer == null || g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU readback buffer creation failed");
		return false;
	}
	defer
	{
		wgpu_buffer_destroy(buffer);
		wgpu_buffer_release(buffer);
	}
	WgpuCommandEncoder* encoder = wgpu_device_create_command_encoder(g_wgpu.device, null);
	if (encoder == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU readback encoder creation failed");
		return false;
	}
	defer wgpu_command_encoder_release(encoder);
	WgpuTexelCopyTextureInfo source = {
		.texture = texture,
		.mipLevel = 0,
		.origin = { .x = 0, .y = 0, .z = 0 },
		.aspect = WGPU_TEXTURE_ASPECT_ALL,
	};
	WgpuTexelCopyBufferInfo destination = {
		.layout = {
			.offset = 0,
			.bytesPerRow = (uint)aligned_row,
			.rowsPerImage = (uint)height,
		},
		.buffer = buffer,
	};
	WgpuExtent3D extent = { .width = (uint)width, .height = (uint)height, .depthOrArrayLayers = 1 };
	wgpu_command_encoder_copy_texture_to_buffer(encoder, &source, &destination, &extent);
	WgpuCommandBuffer* commands = wgpu_command_encoder_finish(encoder, null);
	if (commands == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU readback command finish failed");
		return false;
	}
	WgpuCommandBuffer*[1] submit_list = { commands };
	wgpu_queue_submit(g_wgpu.queue, 1, &submit_list[0]);
	WgpuMapWait wait = { };
	WgpuBufferMapCallbackInfo callback = {
		.mode = WGPU_CALLBACK_MODE_ALLOW_PROCESS_EVENTS,
		.callback = &wgpu_on_buffer_mapped,
		.userdata1 = &wait,
	};
	wgpu_buffer_map_async(buffer, WGPU_MAP_MODE_READ, 0, total, callback);
	bool mapped = wgpu_pump_until(&wait.done);
	wgpu_command_buffer_release(commands);
	if (!mapped || wait.status != WGPU_MAP_ASYNC_STATUS_SUCCESS)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU readback buffer mapping failed");
		return false;
	}
	void* mapped_ptr = wgpu_buffer_get_mapped_range(buffer, 0, total);
	if (mapped_ptr == null)
	{
		wgpu_buffer_unmap(buffer);
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU readback mapped range is null");
		return false;
	}
	char[] pixels = alloc::alloc_array(allocator, char, (sz)(row_bytes * (usz)height));
	char* src     = (char*)mapped_ptr;
	for (int row = 0; row < height; row++)
	{
		char* src_row = src + (usz)row * aligned_row;
		char* dst_row = pixels.ptr + (usz)row * row_bytes;
		if (source_format == RenderPixelFormat.BGRA8)
		{
			for (int x = 0; x < width; x++)
			{
				char* sp = src_row + x * 4;
				char* dp = dst_row + x * 4;
				dp[0] = sp[2];
				dp[1] = sp[1];
				dp[2] = sp[0];
				dp[3] = sp[3];
			}
		}
		else if (source_format == RenderPixelFormat.R8)
		{
			for (int x = 0; x < width; x++)
			{
				char value = src_row[x];
				char* dp   = dst_row + x * 4;
				dp[0] = value;
				dp[1] = value;
				dp[2] = value;
				dp[3] = (char)255;
			}
		}
		else
		{
			mem::copy(dst_row, src_row, (sz)row_bytes);
		}
	}
	wgpu_buffer_unmap(buffer);
	*out_pixels = pixels;
	return true;
}