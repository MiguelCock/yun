module yun::render;

const String WGSL_COLORED = `struct VsOut {
	@builtin(position) position: vec4f,
	@location(0) color: vec4f,
}
@vertex fn vs_main(@location(0) pos: vec2f, @location(1) color: vec4f) -> VsOut {
	var out: VsOut;
	out.position = vec4f(pos, 0.0, 1.0);
	out.color = color;
	return out;
}
@fragment fn fs_main(in: VsOut) -> @location(0) vec4f {
	return in.color;
}
`;

const String WGSL_TEXTURED = `struct VsOut {
	@builtin(position) position: vec4f,
	@location(0) uv: vec2f,
	@location(1) color: vec4f,
}
@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var tex: texture_2d<f32>;
@vertex fn vs_main(@location(0) pos: vec2f, @location(1) uv: vec2f, @location(2) color: vec4f) -> VsOut {
	var out: VsOut;
	out.position = vec4f(pos, 0.0, 1.0);
	out.uv = uv;
	out.color = color;
	return out;
}
@fragment fn fs_main(in: VsOut) -> @location(0) vec4f {
	return textureSample(tex, samp, in.uv) * in.color;
}
`;

const String WGSL_GLYPH = `struct VsOut {
	@builtin(position) position: vec4f,
	@location(0) uv: vec2f,
	@location(1) color: vec4f,
}
@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var tex: texture_2d<f32>;
@vertex fn vs_main(@location(0) pos: vec2f, @location(1) uv: vec2f, @location(2) color: vec4f) -> VsOut {
	var out: VsOut;
	out.position = vec4f(pos, 0.0, 1.0);
	out.uv = uv;
	out.color = color;
	return out;
}
@fragment fn fs_main(in: VsOut) -> @location(0) vec4f {
	let coverage = textureSample(tex, samp, in.uv).r;
	return vec4f(in.color.rgb, in.color.a * coverage);
}
`;

struct WgpuColorVertex
{
	float x;
	float y;
	float r;
	float g;
	float b;
	float a;
}

struct WgpuTexVertex
{
	float x;
	float y;
	float u;
	float v;
	float r;
	float g;
	float b;
	float a;
}

fn WgpuShaderModule* wgpu_create_shader(String source, RenderError* error)
{
	WgpuShaderSourceWgsl wgsl = {
		.chain = {
			.next = null,
			.sType = WGPU_STYPE_SHADER_SOURCE_WGSL,
		},
		.code = wgpu_sv(source),
	};
	WgpuShaderModuleDescriptor desc = {
		.nextInChain = (WgpuChainedStruct*)&wgsl,
		.label = wgpu_label("spike_shader"),
	};
	wgpu_clear_error();
	WgpuShaderModule* shader = wgpu_device_create_shader_module(g_wgpu.device, &desc);
	if (shader == null || g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU shader module creation failed");
		return null;
	}
	return shader;
}

fn bool wgpu_make_texture_layouts(RenderError* error)
{
	WgpuBindGroupLayoutEntry[2] entries;
	entries[0] = {
		.binding = 0,
		.visibility = WGPU_SHADER_STAGE_FRAGMENT,
		.sampler = { .type = WGPU_SAMPLER_BINDING_TYPE_FILTERING },
	};
	entries[1] = {
		.binding = 1,
		.visibility = WGPU_SHADER_STAGE_FRAGMENT,
		.texture = {
			.sampleType = WGPU_TEXTURE_SAMPLE_TYPE_FLOAT,
			.viewDimension = WGPU_TEXTURE_VIEW_DIMENSION_2D,
			.multisampled = 0,
		},
	};
	WgpuBindGroupLayoutDescriptor layout_desc = {
		.label = wgpu_label("spike_tex_layout"),
		.entryCount = 2,
		.entries = &entries[0],
	};
	WgpuBindGroupLayout* bind_layout = wgpu_device_create_bind_group_layout(g_wgpu.device, &layout_desc);
	if (bind_layout == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU bind group layout creation failed");
		return false;
	}
	g_wgpu.tex_bind_layout = bind_layout;
	WgpuPipelineLayoutDescriptor empty_layout_desc = {
		.label = wgpu_label("spike_color_layout"),
	};
	WgpuPipelineLayout* color_layout = wgpu_device_create_pipeline_layout(g_wgpu.device, &empty_layout_desc);
	if (color_layout == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU color pipeline layout creation failed");
		return false;
	}
	g_wgpu.color_layout = color_layout;
	WgpuBindGroupLayout*[1] layouts = { bind_layout };
	WgpuPipelineLayoutDescriptor tex_layout_desc = {
		.label = wgpu_label("spike_tex_pipeline_layout"),
		.bindGroupLayoutCount = 1,
		.bindGroupLayouts = &layouts[0],
	};
	WgpuPipelineLayout* tex_layout = wgpu_device_create_pipeline_layout(g_wgpu.device, &tex_layout_desc);
	if (tex_layout == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU texture pipeline layout creation failed");
		return false;
	}
	g_wgpu.tex_layout = tex_layout;
	return true;
}

fn WgpuRenderPipeline* wgpu_create_pipeline(
	WgpuShaderModule* shader,
	WgpuPipelineLayout* layout,
	ulong vertex_stride,
	WgpuVertexAttribute* attributes,
	usz attribute_count,
	RenderError* error
)
{
	WgpuVertexBufferLayout buffer_layout = {
		.stepMode = WGPU_VERTEX_STEP_MODE_VERTEX,
		.arrayStride = vertex_stride,
		.attributeCount = attribute_count,
		.attributes = attributes,
	};
	WgpuVertexState vertex_state = {
		.shader_module = shader,
		.entryPoint = wgpu_sv((String)"vs_main"),
		.bufferCount = 1,
		.buffers = &buffer_layout,
	};
	WgpuPrimitiveState primitive = {
		.topology = WGPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
		.frontFace = WGPU_FRONT_FACE_CCW,
		.cullMode = WGPU_CULL_MODE_NONE,
	};
	WgpuBlendComponent component = {
		.operation = WGPU_BLEND_OPERATION_ADD,
		.srcFactor = WGPU_BLEND_FACTOR_SRC_ALPHA,
		.dstFactor = WGPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
	};
	WgpuBlendComponent alpha_component = {
		.operation = WGPU_BLEND_OPERATION_ADD,
		.srcFactor = WGPU_BLEND_FACTOR_ONE,
		.dstFactor = WGPU_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
	};
	WgpuBlendState blend = {
		.color = component,
		.alpha = alpha_component,
	};
	WgpuColorTargetState target = {
		.format = WGPU_TEXTURE_FORMAT_RGBA8_UNORM,
		.blend = &blend,
		.writeMask = WGPU_COLOR_WRITE_MASK_ALL,
	};
	WgpuFragmentState fragment = {
		.shader_module = shader,
		.entryPoint = wgpu_sv((String)"fs_main"),
		.targetCount = 1,
		.targets = &target,
	};
	WgpuMultisampleState multisample = {
		.count = 1,
		.mask = 0xFFFFFFFF,
	};
	WgpuRenderPipelineDescriptor desc = {
		.label = wgpu_label("spike_pipeline"),
		.layout = layout,
		.vertex = vertex_state,
		.primitive = primitive,
		.multisample = multisample,
		.fragment = &fragment,
	};
	wgpu_clear_error();
	WgpuRenderPipeline* pipeline = wgpu_device_create_render_pipeline(g_wgpu.device, &desc);
	if (pipeline == null || g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU render pipeline creation failed");
		return null;
	}
	return pipeline;
}

fn bool wgpu_create_pipelines(RenderError* error)
{
	g_wgpu.color_shader = wgpu_create_shader(WGSL_COLORED, error);
	if (g_wgpu.color_shader == null) return false;
	g_wgpu.tex_shader = wgpu_create_shader(WGSL_TEXTURED, error);
	if (g_wgpu.tex_shader == null) return false;
	g_wgpu.glyph_shader = wgpu_create_shader(WGSL_GLYPH, error);
	if (g_wgpu.glyph_shader == null) return false;
	if (!wgpu_make_texture_layouts(error)) return false;
	WgpuVertexAttribute[2] color_attrs = {
		{ .format = WGPU_VERTEX_FORMAT_FLOAT32X2, .offset = 0, .shaderLocation = 0 },
		{ .format = WGPU_VERTEX_FORMAT_FLOAT32X4, .offset = 8, .shaderLocation = 1 },
	};
	g_wgpu.color_pipeline = wgpu_create_pipeline(
		g_wgpu.color_shader,
		g_wgpu.color_layout,
		WgpuColorVertex::size,
		&color_attrs[0],
		2,
		error
	);
	if (g_wgpu.color_pipeline == null) return false;
	WgpuVertexAttribute[3] tex_attrs = {
		{ .format = WGPU_VERTEX_FORMAT_FLOAT32X2, .offset = 0, .shaderLocation = 0 },
		{ .format = WGPU_VERTEX_FORMAT_FLOAT32X2, .offset = 8, .shaderLocation = 1 },
		{ .format = WGPU_VERTEX_FORMAT_FLOAT32X4, .offset = 16, .shaderLocation = 2 },
	};
	g_wgpu.tex_pipeline = wgpu_create_pipeline(
		g_wgpu.tex_shader,
		g_wgpu.tex_layout,
		WgpuTexVertex::size,
		&tex_attrs[0],
		3,
		error
	);
	if (g_wgpu.tex_pipeline == null) return false;
	g_wgpu.glyph_pipeline = wgpu_create_pipeline(
		g_wgpu.glyph_shader,
		g_wgpu.tex_layout,
		WgpuTexVertex::size,
		&tex_attrs[0],
		3,
		error
	);
	if (g_wgpu.glyph_pipeline == null) return false;
	g_wgpu.pipelines_ready = true;
	return true;
}

fn WgpuBuffer* wgpu_make_vertex_buffer(void* data, usz byte_size, RenderError* error)
{
	usz aligned_size = byte_size < 4 ? 4 : byte_size;
	WgpuBufferDescriptor desc = {
		.label = wgpu_label("spike_vertices"),
		.usage = WGPU_BUFFER_USAGE_VERTEX | WGPU_BUFFER_USAGE_COPY_DST,
		.size = aligned_size,
	};
	wgpu_clear_error();
	WgpuBuffer* buffer = wgpu_device_create_buffer(g_wgpu.device, &desc);
	if (buffer == null || g_wgpu.had_error)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU vertex buffer creation failed");
		return null;
	}
	wgpu_queue_write_buffer(g_wgpu.queue, buffer, 0, data, byte_size);
	if (!wgpu_track_temp_buffer(buffer, error)) return null;
	g_wgpu.vertex_buffers_created++;
	return buffer;
}