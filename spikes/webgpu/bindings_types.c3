// Hand-written subset of the WebGPU native C ABI (webgpu.h, BSD-3-Clause,
// Copyright 2019-2023 WebGPU-Native developers; wgpu-native 29.0.1.1).
// See spikes/webgpu/README.md for provenance and license notes.
module yun::render;

typedef WgpuInstance = void;
typedef WgpuAdapter = void;
typedef WgpuDevice = void;
typedef WgpuQueue = void;
typedef WgpuCommandEncoder = void;
typedef WgpuCommandBuffer = void;
typedef WgpuRenderPassEncoder = void;
typedef WgpuShaderModule = void;
typedef WgpuRenderPipeline = void;
typedef WgpuPipelineLayout = void;
typedef WgpuBindGroupLayout = void;
typedef WgpuBindGroup = void;
typedef WgpuBuffer = void;
typedef WgpuTexture = void;
typedef WgpuTextureView = void;
typedef WgpuSampler = void;

struct WgpuStringView
{
	char* data;
	usz length;
}

struct WgpuChainedStruct
{
	WgpuChainedStruct* next;
	int sType;
}

struct WgpuFuture
{
	ulong id;
}

struct WgpuFutureWaitInfo
{
	WgpuFuture future;
	uint completed;
}

struct WgpuShaderSourceWgsl
{
	WgpuChainedStruct chain;
	WgpuStringView code;
}

struct WgpuInstanceLimits
{
	WgpuChainedStruct* nextInChain;
	usz timedWaitAnyMaxCount;
}

struct WgpuInstanceDescriptor
{
	WgpuChainedStruct* nextInChain;
	usz requiredFeatureCount;
	int* requiredFeatures;
	WgpuInstanceLimits* requiredLimits;
}

struct WgpuRequestAdapterOptions
{
	WgpuChainedStruct* nextInChain;
	int featureLevel;
	int powerPreference;
	uint forceFallbackAdapter;
	int backendType;
	void* compatibleSurface;
}

alias RequestAdapterCallbackFn = fn void(
	int status,
	WgpuAdapter* adapter,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
);
alias RequestDeviceCallbackFn = fn void(
	int status,
	WgpuDevice* device,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
);
alias BufferMapCallbackFn = fn void(int status, WgpuStringView message, void* userdata1, void* userdata2);
alias DeviceLostCallbackFn = fn void(
	WgpuDevice** device,
	int reason,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
);
alias UncapturedErrorCallbackFn = fn void(
	WgpuDevice** device,
	int type,
	WgpuStringView message,
	void* userdata1,
	void* userdata2
);

struct WgpuRequestAdapterCallbackInfo
{
	WgpuChainedStruct* nextInChain;
	int mode;
	RequestAdapterCallbackFn callback;
	void* userdata1;
	void* userdata2;
}

struct WgpuRequestDeviceCallbackInfo
{
	WgpuChainedStruct* nextInChain;
	int mode;
	RequestDeviceCallbackFn callback;
	void* userdata1;
	void* userdata2;
}

struct WgpuBufferMapCallbackInfo
{
	WgpuChainedStruct* nextInChain;
	int mode;
	BufferMapCallbackFn callback;
	void* userdata1;
	void* userdata2;
}

struct WgpuDeviceLostCallbackInfo
{
	WgpuChainedStruct* nextInChain;
	int mode;
	DeviceLostCallbackFn callback;
	void* userdata1;
	void* userdata2;
}

struct WgpuUncapturedErrorCallbackInfo
{
	WgpuChainedStruct* nextInChain;
	UncapturedErrorCallbackFn callback;
	void* userdata1;
	void* userdata2;
}

struct WgpuAdapterInfo
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView vendor;
	WgpuStringView architecture;
	WgpuStringView device;
	WgpuStringView description;
	int backendType;
	int adapterType;
	uint vendorID;
	uint deviceID;
	uint subgroupMinSize;
	uint subgroupMaxSize;
}

struct WgpuLimits
{
	WgpuChainedStruct* nextInChain;
	uint maxTextureDimension1D;
	uint maxTextureDimension2D;
	uint maxTextureDimension3D;
	uint maxTextureArrayLayers;
	uint maxBindGroups;
	uint maxBindGroupsPlusVertexBuffers;
	uint maxBindingsPerBindGroup;
	uint maxDynamicUniformBuffersPerPipelineLayout;
	uint maxDynamicStorageBuffersPerPipelineLayout;
	uint maxSampledTexturesPerShaderStage;
	uint maxSamplersPerShaderStage;
	uint maxStorageBuffersPerShaderStage;
	uint maxStorageTexturesPerShaderStage;
	uint maxUniformBuffersPerShaderStage;
	ulong maxUniformBufferBindingSize;
	ulong maxStorageBufferBindingSize;
	uint minUniformBufferOffsetAlignment;
	uint minStorageBufferOffsetAlignment;
	uint maxVertexBuffers;
	ulong maxBufferSize;
	uint maxVertexAttributes;
	uint maxVertexBufferArrayStride;
	uint maxInterStageShaderVariables;
	uint maxColorAttachments;
	uint maxColorAttachmentBytesPerSample;
	uint maxComputeWorkgroupStorageSize;
	uint maxComputeInvocationsPerWorkgroup;
	uint maxComputeWorkgroupSizeX;
	uint maxComputeWorkgroupSizeY;
	uint maxComputeWorkgroupSizeZ;
	uint maxComputeWorkgroupsPerDimension;
	uint maxImmediateSize;
}

struct WgpuQueueDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
}

struct WgpuDeviceDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	usz requiredFeatureCount;
	int* requiredFeatures;
	WgpuLimits* requiredLimits;
	WgpuQueueDescriptor defaultQueue;
	WgpuDeviceLostCallbackInfo deviceLostCallbackInfo;
	WgpuUncapturedErrorCallbackInfo uncapturedErrorCallbackInfo;
}

struct WgpuOrigin3D
{
	uint x;
	uint y;
	uint z;
}

struct WgpuExtent3D
{
	uint width;
	uint height;
	uint depthOrArrayLayers;
}

struct WgpuColor
{
	double r;
	double g;
	double b;
	double a;
}

struct WgpuTexelCopyTextureInfo
{
	WgpuTexture* texture;
	uint mipLevel;
	WgpuOrigin3D origin;
	int aspect;
}

struct WgpuTexelCopyBufferLayout
{
	ulong offset;
	uint bytesPerRow;
	uint rowsPerImage;
}

struct WgpuTexelCopyBufferInfo
{
	WgpuTexelCopyBufferLayout layout;
	WgpuBuffer* buffer;
}

struct WgpuRenderPassColorAttachment
{
	WgpuChainedStruct* nextInChain;
	WgpuTextureView* view;
	uint depthSlice;
	WgpuTextureView* resolveTarget;
	int loadOp;
	int storeOp;
	WgpuColor clearValue;
}

struct WgpuRenderPassDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	usz colorAttachmentCount;
	WgpuRenderPassColorAttachment* colorAttachments;
	void* depthStencilAttachment;
	void* occlusionQuerySet;
	void* timestampWrites;
}

struct WgpuShaderModuleDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
}