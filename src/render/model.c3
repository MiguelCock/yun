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

const int RENDER_MAX_CLIPS = 16;

enum RenderBackendKind : int
{
	AUTO,
	VULKAN,
	OPENGL,
	NULL_TEST,
}

enum RenderPixelFormat : int
{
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

struct RenderCapabilities
{
	uint mask;
	int max_texture_size;
	int max_render_targets;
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

enum RenderDrawCommandKind : int
{
	RECT,
	ROUNDED_RECT,
	RECT_LINES,
	LINE,
	CLIP_PUSH,
	CLIP_POP,
}

struct RenderDrawCommand
{
	RenderDrawCommandKind kind;
	Rect rect;
	Vec2 a;
	Vec2 b;
	RenderColor color;
	float radius;
	float thickness;
}

struct RenderDrawList
{
	List{RenderDrawCommand} commands;
	RenderPipeline pipeline;
	RenderTexture texture;
	Rect[RENDER_MAX_CLIPS] clips;
	int clip_count;
	bool initialized;
	bool recording;
}