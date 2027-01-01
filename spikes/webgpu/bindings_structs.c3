// Hand-written subset of the WebGPU native C ABI (webgpu.h, BSD-3-Clause,
// Copyright 2019-2023 WebGPU-Native developers; wgpu-native 29.0.1.1).
// See spikes/webgpu/README.md for provenance and license notes.
module yun::render;

struct WgpuTextureDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	ulong usage;
	int dimension;
	WgpuExtent3D size;
	int format;
	uint mipLevelCount;
	uint sampleCount;
	usz viewFormatCount;
	int* viewFormats;
}

struct WgpuTextureViewDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	int format;
	int dimension;
	uint baseMipLevel;
	uint mipLevelCount;
	uint baseArrayLayer;
	uint arrayLayerCount;
	int aspect;
	ulong usage;
}

struct WgpuSamplerDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	int addressModeU;
	int addressModeV;
	int addressModeW;
	int magFilter;
	int minFilter;
	int mipmapFilter;
	float lodMinClamp;
	float lodMaxClamp;
	int compare;
	ushort maxAnisotropy;
}

struct WgpuBufferDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	ulong usage;
	ulong size;
	uint mappedAtCreation;
}

struct WgpuCommandEncoderDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
}

struct WgpuCommandBufferDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
}

struct WgpuVertexAttribute
{
	WgpuChainedStruct* nextInChain;
	int format;
	ulong offset;
	uint shaderLocation;
}

struct WgpuVertexBufferLayout
{
	WgpuChainedStruct* nextInChain;
	int stepMode;
	ulong arrayStride;
	usz attributeCount;
	WgpuVertexAttribute* attributes;
}

struct WgpuVertexState
{
	WgpuChainedStruct* nextInChain;
	WgpuShaderModule* shader_module;
	WgpuStringView entryPoint;
	usz constantCount;
	void* constants;
	usz bufferCount;
	WgpuVertexBufferLayout* buffers;
}

struct WgpuPrimitiveState
{
	WgpuChainedStruct* nextInChain;
	int topology;
	int stripIndexFormat;
	int frontFace;
	int cullMode;
	uint unclippedDepth;
}

struct WgpuMultisampleState
{
	WgpuChainedStruct* nextInChain;
	uint count;
	uint mask;
	uint alphaToCoverageEnabled;
}

struct WgpuBlendComponent
{
	int operation;
	int srcFactor;
	int dstFactor;
}

struct WgpuBlendState
{
	WgpuBlendComponent color;
	WgpuBlendComponent alpha;
}

struct WgpuColorTargetState
{
	WgpuChainedStruct* nextInChain;
	int format;
	WgpuBlendState* blend;
	ulong writeMask;
}

struct WgpuFragmentState
{
	WgpuChainedStruct* nextInChain;
	WgpuShaderModule* shader_module;
	WgpuStringView entryPoint;
	usz constantCount;
	void* constants;
	usz targetCount;
	WgpuColorTargetState* targets;
}

struct WgpuRenderPipelineDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	WgpuPipelineLayout* layout;
	WgpuVertexState vertex;
	WgpuPrimitiveState primitive;
	void* depthStencil;
	WgpuMultisampleState multisample;
	WgpuFragmentState* fragment;
}

struct WgpuBufferBindingLayout
{
	WgpuChainedStruct* nextInChain;
	int type;
	uint hasDynamicOffset;
	ulong minBindingSize;
}

struct WgpuSamplerBindingLayout
{
	WgpuChainedStruct* nextInChain;
	int type;
}

struct WgpuTextureBindingLayout
{
	WgpuChainedStruct* nextInChain;
	int sampleType;
	int viewDimension;
	uint multisampled;
}

struct WgpuStorageTextureBindingLayout
{
	WgpuChainedStruct* nextInChain;
	int access;
	int format;
	int viewDimension;
}

struct WgpuBindGroupLayoutEntry
{
	WgpuChainedStruct* nextInChain;
	uint binding;
	ulong visibility;
	uint bindingArraySize;
	WgpuBufferBindingLayout buffer;
	WgpuSamplerBindingLayout sampler;
	WgpuTextureBindingLayout texture;
	WgpuStorageTextureBindingLayout storageTexture;
}

struct WgpuBindGroupLayoutDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	usz entryCount;
	WgpuBindGroupLayoutEntry* entries;
}

struct WgpuBindGroupEntry
{
	WgpuChainedStruct* nextInChain;
	uint binding;
	WgpuBuffer* buffer;
	ulong offset;
	ulong size;
	WgpuSampler* sampler;
	WgpuTextureView* textureView;
}

struct WgpuBindGroupDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	WgpuBindGroupLayout* layout;
	usz entryCount;
	WgpuBindGroupEntry* entries;
}

struct WgpuPipelineLayoutDescriptor
{
	WgpuChainedStruct* nextInChain;
	WgpuStringView label;
	usz bindGroupLayoutCount;
	WgpuBindGroupLayout** bindGroupLayouts;
	uint immediateSize;
}