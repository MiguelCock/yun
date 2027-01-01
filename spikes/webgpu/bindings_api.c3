// Hand-written subset of the WebGPU native C ABI (webgpu.h, BSD-3-Clause,
// Copyright 2019-2023 WebGPU-Native developers; wgpu-native 29.0.1.1).
// See spikes/webgpu/README.md for provenance and license notes.
module yun::render;

const int WGPU_CALLBACK_MODE_WAIT_ANY_ONLY        = 1;
const int WGPU_CALLBACK_MODE_ALLOW_PROCESS_EVENTS = 2;
const int WGPU_CALLBACK_MODE_ALLOW_SPONTANEOUS    = 3;

const int WGPU_INSTANCE_FEATURE_TIMED_WAIT_ANY      = 1;
const int WGPU_INSTANCE_FEATURE_SHADER_SOURCE_SPIRV = 2;

const int WGPU_STYPE_SHADER_SOURCE_SPIRV = 1;
const int WGPU_STYPE_SHADER_SOURCE_WGSL  = 2;

const int WGPU_REQUEST_ADAPTER_STATUS_SUCCESS     = 1;
const int WGPU_REQUEST_ADAPTER_STATUS_UNAVAILABLE = 3;
const int WGPU_REQUEST_DEVICE_STATUS_SUCCESS      = 1;
const int WGPU_MAP_ASYNC_STATUS_SUCCESS           = 1;
const int WGPU_WAIT_STATUS_SUCCESS                = 1;
const int WGPU_STATUS_SUCCESS                     = 1;

const int WGPU_BACKEND_TYPE_UNDEFINED = 0;
const int WGPU_BACKEND_TYPE_NULL      = 1;
const int WGPU_BACKEND_TYPE_WEBGPU    = 2;
const int WGPU_BACKEND_TYPE_D3D11     = 3;
const int WGPU_BACKEND_TYPE_D3D12     = 4;
const int WGPU_BACKEND_TYPE_METAL     = 5;
const int WGPU_BACKEND_TYPE_VULKAN    = 6;
const int WGPU_BACKEND_TYPE_OPENGL    = 7;
const int WGPU_BACKEND_TYPE_OPENGLES  = 8;

const int WGPU_ADAPTER_TYPE_DISCRETE_GPU   = 1;
const int WGPU_ADAPTER_TYPE_INTEGRATED_GPU = 2;
const int WGPU_ADAPTER_TYPE_CPU            = 3;

const int WGPU_FEATURE_LEVEL_CORE = 2;

const int WGPU_TEXTURE_FORMAT_R8_UNORM         = 1;
const int WGPU_TEXTURE_FORMAT_RGBA8_UNORM      = 0x16;
const int WGPU_TEXTURE_FORMAT_RGBA8_UNORM_SRGB = 0x17;
const int WGPU_TEXTURE_FORMAT_BGRA8_UNORM      = 0x1B;
const int WGPU_TEXTURE_FORMAT_BGRA8_UNORM_SRGB = 0x1C;

const int WGPU_TEXTURE_DIMENSION_2D      = 2;
const int WGPU_TEXTURE_VIEW_DIMENSION_2D = 2;
const int WGPU_TEXTURE_ASPECT_ALL        = 1;
const int WGPU_TEXTURE_SAMPLE_TYPE_FLOAT = 2;

const ulong WGPU_TEXTURE_USAGE_COPY_SRC          = 1;
const ulong WGPU_TEXTURE_USAGE_COPY_DST          = 2;
const ulong WGPU_TEXTURE_USAGE_TEXTURE_BINDING   = 4;
const ulong WGPU_TEXTURE_USAGE_STORAGE_BINDING   = 8;
const ulong WGPU_TEXTURE_USAGE_RENDER_ATTACHMENT = 16;

const ulong WGPU_BUFFER_USAGE_MAP_READ  = 1;
const ulong WGPU_BUFFER_USAGE_MAP_WRITE = 2;
const ulong WGPU_BUFFER_USAGE_COPY_SRC  = 4;
const ulong WGPU_BUFFER_USAGE_COPY_DST  = 8;
const ulong WGPU_BUFFER_USAGE_INDEX     = 16;
const ulong WGPU_BUFFER_USAGE_VERTEX    = 32;

const ulong WGPU_MAP_MODE_READ         = 1;
const ulong WGPU_SHADER_STAGE_VERTEX   = 1;
const ulong WGPU_SHADER_STAGE_FRAGMENT = 2;
const ulong WGPU_COLOR_WRITE_MASK_ALL  = 15;

const int WGPU_SAMPLER_BINDING_TYPE_FILTERING = 2;
const int WGPU_FILTER_MODE_NEAREST            = 1;
const int WGPU_FILTER_MODE_LINEAR             = 2;
const int WGPU_MIPMAP_FILTER_MODE_NEAREST     = 1;
const int WGPU_ADDRESS_MODE_CLAMP_TO_EDGE     = 1;
const int WGPU_ADDRESS_MODE_REPEAT            = 2;

const int WGPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST = 4;
const int WGPU_FRONT_FACE_CCW                   = 1;
const int WGPU_CULL_MODE_NONE                   = 1;
const int WGPU_VERTEX_STEP_MODE_VERTEX          = 1;
const int WGPU_VERTEX_FORMAT_FLOAT32            = 0x1C;
const int WGPU_VERTEX_FORMAT_FLOAT32X2          = 0x1D;
const int WGPU_VERTEX_FORMAT_FLOAT32X4          = 0x1F;

const int WGPU_LOAD_OP_CLEAR                    = 2;
const int WGPU_STORE_OP_STORE                   = 1;
const int WGPU_BLEND_OPERATION_ADD              = 1;
const int WGPU_BLEND_FACTOR_ZERO                = 1;
const int WGPU_BLEND_FACTOR_ONE                 = 2;
const int WGPU_BLEND_FACTOR_SRC_ALPHA           = 5;
const int WGPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA = 6;

extern fn WgpuInstance* wgpu_create_instance(WgpuInstanceDescriptor* descriptor) @cname("wgpuCreateInstance");
extern fn void wgpu_instance_release(WgpuInstance* instance) @cname("wgpuInstanceRelease");
extern fn void wgpu_instance_process_events(WgpuInstance* instance) @cname("wgpuInstanceProcessEvents");
extern fn int wgpu_instance_wait_any(
	WgpuInstance* instance,
	usz future_count,
	WgpuFutureWaitInfo* futures,
	ulong timeout_ns
) @cname("wgpuInstanceWaitAny");
extern fn WgpuFuture wgpu_instance_request_adapter(
	WgpuInstance* instance,
	WgpuRequestAdapterOptions* options,
	WgpuRequestAdapterCallbackInfo callback_info
) @cname("wgpuInstanceRequestAdapter");
extern fn WgpuFuture wgpu_adapter_request_device(
	WgpuAdapter* adapter,
	WgpuDeviceDescriptor* descriptor,
	WgpuRequestDeviceCallbackInfo callback_info
) @cname("wgpuAdapterRequestDevice");
extern fn int wgpu_adapter_get_info(WgpuAdapter* adapter, WgpuAdapterInfo* info) @cname("wgpuAdapterGetInfo");
extern fn void wgpu_adapter_info_free_members(WgpuAdapterInfo info) @cname("wgpuAdapterInfoFreeMembers");
extern fn void wgpu_adapter_release(WgpuAdapter* adapter) @cname("wgpuAdapterRelease");
extern fn WgpuQueue* wgpu_device_get_queue(WgpuDevice* device) @cname("wgpuDeviceGetQueue");
extern fn int wgpu_device_get_limits(WgpuDevice* device, WgpuLimits* limits) @cname("wgpuDeviceGetLimits");
extern fn void wgpu_device_release(WgpuDevice* device) @cname("wgpuDeviceRelease");
extern fn void wgpu_queue_release(WgpuQueue* queue) @cname("wgpuQueueRelease");
extern fn void wgpu_queue_submit(
	WgpuQueue* queue,
	usz command_count,
	WgpuCommandBuffer** commands
) @cname("wgpuQueueSubmit");
extern fn void wgpu_queue_write_buffer(
	WgpuQueue* queue,
	WgpuBuffer* buffer,
	ulong buffer_offset,
	void* data,
	usz size
) @cname("wgpuQueueWriteBuffer");
extern fn void wgpu_queue_write_texture(
	WgpuQueue* queue,
	WgpuTexelCopyTextureInfo* destination,
	void* data,
	usz data_size,
	WgpuTexelCopyBufferLayout* data_layout,
	WgpuExtent3D* write_size
) @cname("wgpuQueueWriteTexture");
extern fn WgpuShaderModule* wgpu_device_create_shader_module(
	WgpuDevice* device,
	WgpuShaderModuleDescriptor* descriptor
) @cname("wgpuDeviceCreateShaderModule");
extern fn void wgpu_shader_module_release(WgpuShaderModule* shader_module) @cname("wgpuShaderModuleRelease");
extern fn WgpuRenderPipeline* wgpu_device_create_render_pipeline(
	WgpuDevice* device,
	WgpuRenderPipelineDescriptor* descriptor
) @cname("wgpuDeviceCreateRenderPipeline");
extern fn void wgpu_render_pipeline_release(WgpuRenderPipeline* pipeline) @cname("wgpuRenderPipelineRelease");
extern fn WgpuBindGroupLayout* wgpu_device_create_bind_group_layout(
	WgpuDevice* device,
	WgpuBindGroupLayoutDescriptor* descriptor
) @cname("wgpuDeviceCreateBindGroupLayout");
extern fn void wgpu_bind_group_layout_release(WgpuBindGroupLayout* layout) @cname("wgpuBindGroupLayoutRelease");
extern fn WgpuPipelineLayout* wgpu_device_create_pipeline_layout(
	WgpuDevice* device,
	WgpuPipelineLayoutDescriptor* descriptor
) @cname("wgpuDeviceCreatePipelineLayout");
extern fn void wgpu_pipeline_layout_release(WgpuPipelineLayout* layout) @cname("wgpuPipelineLayoutRelease");
extern fn WgpuBindGroup* wgpu_device_create_bind_group(
	WgpuDevice* device,
	WgpuBindGroupDescriptor* descriptor
) @cname("wgpuDeviceCreateBindGroup");
extern fn void wgpu_bind_group_release(WgpuBindGroup* group) @cname("wgpuBindGroupRelease");
extern fn WgpuTexture* wgpu_device_create_texture(
	WgpuDevice* device,
	WgpuTextureDescriptor* descriptor
) @cname("wgpuDeviceCreateTexture");
extern fn WgpuTextureView* wgpu_texture_create_view(
	WgpuTexture* texture,
	WgpuTextureViewDescriptor* descriptor
) @cname("wgpuTextureCreateView");
extern fn void wgpu_texture_destroy(WgpuTexture* texture) @cname("wgpuTextureDestroy");
extern fn void wgpu_texture_release(WgpuTexture* texture) @cname("wgpuTextureRelease");
extern fn void wgpu_texture_view_release(WgpuTextureView* view) @cname("wgpuTextureViewRelease");
extern fn WgpuSampler* wgpu_device_create_sampler(
	WgpuDevice* device,
	WgpuSamplerDescriptor* descriptor
) @cname("wgpuDeviceCreateSampler");
extern fn void wgpu_sampler_release(WgpuSampler* sampler) @cname("wgpuSamplerRelease");
extern fn WgpuBuffer* wgpu_device_create_buffer(
	WgpuDevice* device,
	WgpuBufferDescriptor* descriptor
) @cname("wgpuDeviceCreateBuffer");
extern fn void wgpu_buffer_destroy(WgpuBuffer* buffer) @cname("wgpuBufferDestroy");
extern fn void wgpu_buffer_release(WgpuBuffer* buffer) @cname("wgpuBufferRelease");
extern fn WgpuFuture wgpu_buffer_map_async(
	WgpuBuffer* buffer,
	ulong mode,
	usz offset,
	usz size,
	WgpuBufferMapCallbackInfo callback_info
) @cname("wgpuBufferMapAsync");
extern fn void* wgpu_buffer_get_mapped_range(
	WgpuBuffer* buffer,
	usz offset,
	usz size
) @cname("wgpuBufferGetMappedRange");
extern fn void wgpu_buffer_unmap(WgpuBuffer* buffer) @cname("wgpuBufferUnmap");
extern fn WgpuCommandEncoder* wgpu_device_create_command_encoder(
	WgpuDevice* device,
	WgpuCommandEncoderDescriptor* descriptor
) @cname("wgpuDeviceCreateCommandEncoder");
extern fn WgpuRenderPassEncoder* wgpu_command_encoder_begin_render_pass(
	WgpuCommandEncoder* encoder,
	WgpuRenderPassDescriptor* descriptor
) @cname("wgpuCommandEncoderBeginRenderPass");
extern fn void wgpu_command_encoder_copy_texture_to_buffer(
	WgpuCommandEncoder* encoder,
	WgpuTexelCopyTextureInfo* source,
	WgpuTexelCopyBufferInfo* destination,
	WgpuExtent3D* copy_size
) @cname("wgpuCommandEncoderCopyTextureToBuffer");
extern fn WgpuCommandBuffer* wgpu_command_encoder_finish(
	WgpuCommandEncoder* encoder,
	WgpuCommandBufferDescriptor* descriptor
) @cname("wgpuCommandEncoderFinish");
extern fn void wgpu_command_encoder_release(WgpuCommandEncoder* encoder) @cname("wgpuCommandEncoderRelease");
extern fn void wgpu_command_buffer_release(WgpuCommandBuffer* buffer) @cname("wgpuCommandBufferRelease");
extern fn void wgpu_render_pass_encoder_set_pipeline(
	WgpuRenderPassEncoder* pass,
	WgpuRenderPipeline* pipeline
) @cname("wgpuRenderPassEncoderSetPipeline");
extern fn void wgpu_render_pass_encoder_set_vertex_buffer(
	WgpuRenderPassEncoder* pass,
	uint slot,
	WgpuBuffer* buffer,
	ulong offset,
	ulong size
) @cname("wgpuRenderPassEncoderSetVertexBuffer");
extern fn void wgpu_render_pass_encoder_set_bind_group(
	WgpuRenderPassEncoder* pass,
	uint group,
	WgpuBindGroup* group_ptr,
	usz dynamic_offset_count,
	uint* dynamic_offsets
) @cname("wgpuRenderPassEncoderSetBindGroup");
extern fn void wgpu_render_pass_encoder_set_scissor_rect(
	WgpuRenderPassEncoder* pass,
	uint x,
	uint y,
	uint width,
	uint height
) @cname("wgpuRenderPassEncoderSetScissorRect");
extern fn void wgpu_render_pass_encoder_draw(
	WgpuRenderPassEncoder* pass,
	uint vertex_count,
	uint instance_count,
	uint first_vertex,
	uint first_instance
) @cname("wgpuRenderPassEncoderDraw");
extern fn void wgpu_render_pass_encoder_end(WgpuRenderPassEncoder* pass) @cname("wgpuRenderPassEncoderEnd");
extern fn void wgpu_render_pass_encoder_release(WgpuRenderPassEncoder* pass) @cname("wgpuRenderPassEncoderRelease");
extern fn void wgpu_device_push_error_scope(WgpuDevice* device, int filter) @cname("wgpuDevicePushErrorScope");
extern fn void wgpu_set_log_level(int level) @cname("wgpuSetLogLevel");