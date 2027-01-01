module yun::render;

import std::collections::list;
import std::math::geometry;
import std::math::vector;

alias RenderHandle = ulong;
alias RenderBuffer = RenderHandle;
alias RenderTexture = RenderHandle;
alias RenderSampler = RenderHandle;
alias RenderTarget = RenderHandle;
alias RenderFont = RenderHandle;
alias RenderShader = RenderHandle;
alias RenderPipeline = RenderHandle;
alias RenderMaterial = RenderHandle;
alias RenderColor = char[<4>];

const int RENDER_MAX_CLIPS                = 16;
const int RENDER_MAX_MATERIALS            = 16;
const int RENDER_MAX_TRANSFORMS           = 16;
const int RENDER_MAX_CURVE_SEGMENTS       = 1024;
const int RENDER_DEFAULT_ROUNDED_SEGMENTS = 4;
const int RENDER_CIRCLE_SEGMENTS          = 36;
const int RENDER_CIRCLE_LINE_SEGMENTS     = 36;
const float RENDER_GLASS_MAX_BLUR_RADIUS  = 16.0f;
const float RENDER_GLASS_MAX_REFRACTION   = 8.0f;
const int RENDER_GLASS_BLUR_TAPS          = 5;

enum RenderBackendKind : int
{
	AUTO,
	VULKAN,
	OPENGL,
	NULL_TEST,
}

enum RenderPixelFormat : int
{
	NONE,
	RGBA8,
	BGRA8,
	R8,
	RGBA16F,
	DEPTH24_STENCIL8,
}

const uint RENDER_CAPABILITY_TEXTURES          = 1 << 0;
const uint RENDER_CAPABILITY_RENDER_TARGETS    = 1 << 1;
const uint RENDER_CAPABILITY_OFFSCREEN_CAPTURE = 1 << 2;
const uint RENDER_CAPABILITY_INSTANCED_RECTS   = 1 << 3;
const uint RENDER_CAPABILITY_INSTANCED_TEXT    = 1 << 4;
const uint RENDER_CAPABILITY_OFFLINE_SPIRV     = 1 << 5;
const uint RENDER_CAPABILITY_COMPUTE           = 1 << 6;
const uint RENDER_CAPABILITY_PRESENTATION      = 1 << 7;
const uint RENDER_CAPABILITY_BUFFERS           = 1 << 8;
const uint RENDER_CAPABILITY_SAMPLERS          = 1 << 9;
const uint RENDER_CAPABILITY_MATERIALS         = 1 << 10;
const uint RENDER_CAPABILITY_PRIMITIVES        = 1 << 11;
const uint RENDER_CAPABILITY_GLASS             = 1 << 12;

const uint RENDER_TEXTURE_USAGE_SAMPLED       = 1 << 0;
const uint RENDER_TEXTURE_USAGE_TRANSFER_SRC  = 1 << 1;
const uint RENDER_TEXTURE_USAGE_TRANSFER_DST  = 1 << 2;
const uint RENDER_TEXTURE_USAGE_RENDER_TARGET = 1 << 3;
const uint RENDER_TEXTURE_USAGE_DEFAULT       = RENDER_TEXTURE_USAGE_SAMPLED | RENDER_TEXTURE_USAGE_TRANSFER_SRC
	| RENDER_TEXTURE_USAGE_TRANSFER_DST;

struct RenderCapabilities
{
	uint mask;
	int max_texture_size;
	int max_render_targets;
	usz max_buffer_size;
	bool prefers_fallback;
}

struct RenderDeviceInfo
{
	RenderBackendKind kind;
	String name;
	String api_version;
	RenderCapabilities capabilities;
	bool software;
}

struct RenderSurfaceInfo
{
	int width;
	int height;
	int logical_width;
	int logical_height;
	float scale;
}

struct RenderPresentationInfo
{
	bool windowed;
	int width;
	int height;
	int logical_width;
	int logical_height;
	float scale;
	uint swapchain_images;
	ulong frames_presented;
	ulong swapchain_recreations;
	ulong out_of_date_count;
	ulong suboptimal_count;
	bool readback_available;
}

enum RenderErrorKind : int
{
	NONE,
	INVALID_ARGUMENT,
	INVALID_BACKEND,
	UNSUPPORTED,
	NOT_INITIALIZED,
	FRAME_ACTIVE,
	NOT_IN_FRAME,
	INVALID_HANDLE,
	CLIP_OVERFLOW,
	LIMIT,
	BACKEND_FAILURE,
	DEFERRED,
}

struct RenderError
{
	RenderErrorKind kind;
	String message;
}

struct RenderSelection
{
	RenderBackendKind requested;
	RenderBackendKind resolved;
}

struct RenderTextureDesc
{
	int width;
	int height;
	RenderPixelFormat format;
	bool filter_linear;
	bool clamp_to_edge;
	int mip_levels;
	uint usage;
}

struct RenderTextureUpload
{
	int x;
	int y;
	int width;
	int height;
	void* pixels;
	usz row_stride;
}

enum RenderBufferKind : int
{
	VERTEX,
	INDEX,
	UNIFORM,
	STORAGE,
	INSTANCE,
}

enum RenderMemoryKind : int
{
	DEVICE,
	HOST_VISIBLE,
	HOST_READBACK,
}

struct RenderBufferDesc
{
	usz size;
	RenderBufferKind kind;
	RenderMemoryKind memory;
}

struct RenderSamplerDesc
{
	bool filter_linear;
	bool clamp_to_edge;
}

struct RenderTargetDesc
{
	int width;
	int height;
	RenderPixelFormat color_format;
	RenderPixelFormat depth_format;
	int samples;
}

struct RenderTransform
{
	Vec2 translation;
	Vec2 scale;
	float rotation_radians;
}

struct RenderCamera2D
{
	Vec2 offset;
	Vec2 target;
	float rotation_radians;
	float zoom;
}

struct RenderTransformStack
{
	RenderTransform[RENDER_MAX_TRANSFORMS] stack;
	int count;
}

struct RenderTransformDiagnostics
{
	int depth;
	RenderTransform current;
	ulong pushes;
	ulong pops;
	ulong overflows;
	ulong invalid;
}

struct RenderQuad
{
	Vec2[4] positions;
	RenderColor[4] colors;
}

struct RenderPrimitiveVertex
{
	Vec2 position;
	Vec2 uv;
	RenderColor color;
}

enum RenderPrimitiveTopology : int
{
	NONE,
	TRIANGLES,
	LINES,
}

struct RenderClipDiagnostics
{
	int depth;
	Rect current;
	bool empty;
	ulong pushes;
	ulong pops;
	ulong intersections;
	ulong empty_pushes;
}

enum RenderMaterialKind : int
{
	NONE,
	ROUNDED_SURFACE_CLIP,
	INNER_SHADOW,
	GLASS_BACKDROP,
}

enum RenderMaterialClipMode : int
{
	FULL,
	TOP_ONLY,
	BOTTOM_ONLY,
}

struct RenderMaterialParams
{
	Rect rect;
	float radius;
	RenderMaterialClipMode clip_mode;
	RenderColor color;
	RenderColor edge_color;
	float fade;
	RenderTransform transform;
	float blur_radius;
	float refraction;
	float edge_highlight;
}

struct RenderMaterialDesc
{
	RenderMaterialKind kind;
	RenderMaterialParams params;
}

struct RenderMaterialInfo
{
	RenderMaterialKind kind;
	RenderMaterialParams params;
	RenderBackendKind backend;
}

struct RenderMaterialDiagnostics
{
	int active;
	int capacity;
	ulong created;
	ulong destroyed;
	ulong updates;
	ulong draws;
	ulong shader_loads;
	ulong shader_failures;
}

enum RenderDrawCommandKind : int
{
	RECT,
	ROUNDED_RECT,
	RECT_LINES,
	LINE,
	CLIP_PUSH,
	CLIP_POP,
	TEXTURE,
	TEXT,
	MATERIAL,
	HAIRLINE,
	CIRCLE,
	CIRCLE_SECTOR,
	CIRCLE_LINES,
	RING,
	RING_LINES,
	TRIANGLE,
	QUADS,
	TRANSFORM_PUSH,
	TRANSFORM_POP,
}

struct RenderDrawCommand
{
	RenderDrawCommandKind kind;
	Rect rect;
	Rect source;
	Vec2 a;
	Vec2 b;
	Vec2 c;
	Vec2 origin;
	RenderColor color;
	float opacity;
	float radius;
	float inner_radius;
	float thickness;
	float rotation;
	float start_angle;
	float end_angle;
	int segments;
	RenderTexture texture;
	RenderMaterial material;
	RenderFont font;
	int pixel_size;
	int text_start;
	int text_count;
	float text_scale;
	float text_rotation;
	int quad_start;
	int quad_count;
	RenderTransform transform;
}

struct RenderDrawList
{
	List{RenderDrawCommand} commands;
	List{RenderTextGlyph} text_glyphs;
	List{RenderQuad} quads;
	RenderPipeline pipeline;
	RenderTexture texture;
	RenderClipStack clip_stack;
	RenderClipDiagnostics clip_diagnostics;
	RenderTransformStack transform_stack;
	RenderTransformDiagnostics transform_diagnostics;
	float opacity;
	bool initialized;
	bool recording;
}