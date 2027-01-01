module yun::render;

import std::core::mem;
import std::core::mem::alloc;
import std::io;

fn bool render_smoke_opengl_policy_checks(
	RenderTextureUpload upload,
	RenderBuffer buffer,
	RenderTarget target,
	RenderDrawList* list,
	RenderError* error
)
{
	RenderTexture mip_rejected = render_texture_create(
		{ .width = 4, .height = 4, .format = RenderPixelFormat.RGBA8, .mip_levels = 2 },
		error
	);
	if (mip_rejected != 0 || error.kind != RenderErrorKind.UNSUPPORTED)
	{
		io::printn("render smoke: error: OpenGL mipmapped texture was not rejected");
		return false;
	}
	RenderTexture sampled_only = render_texture_create(
		{ .width = 2, .height = 2, .format = RenderPixelFormat.RGBA8, .usage = RENDER_TEXTURE_USAGE_SAMPLED },
		error
	);
	if (sampled_only == 0)
	{
		io::printfn("render smoke: error: %s", error.message);
		return false;
	}
	if (render_texture_upload(sampled_only, upload, error) || error.kind != RenderErrorKind.UNSUPPORTED)
	{
		io::printn("render smoke: error: OpenGL sampled-only texture accepted an upload");
		return false;
	}
	if (!render_texture_destroy(sampled_only))
	{
		io::printn("render smoke: error: OpenGL sampled-only texture destroy failed");
		return false;
	}
	if (!render_buffer_write(buffer, 16, null, 0, error))
	{
		io::printn("render smoke: error: OpenGL zero-size buffer write at buffer end failed");
		return false;
	}
	if (render_buffer_write(buffer, 17, null, 0, error) || error.kind != RenderErrorKind.INVALID_ARGUMENT)
	{
		io::printn("render smoke: error: OpenGL zero-size buffer write out of bounds was accepted");
		return false;
	}
	char[] unrendered_pixels;
	if (!render_target_readback(target, RenderPixelFormat.RGBA8, mem, &unrendered_pixels, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return false;
	}
	bool ok = unrendered_pixels.len == 32 * 24 * 4;
	for (usz i = 0; ok && i < unrendered_pixels.len; i++) ok = unrendered_pixels[i] == 0;
	alloc::free(mem, unrendered_pixels.ptr);
	if (!ok)
	{
		io::printn("render smoke: error: OpenGL unrendered target readback was not zeroed");
		return false;
	}
	RenderTarget bgra_target = render_target_create(
		{
			.width = 4,
			.height = 4,
			.color_format = RenderPixelFormat.BGRA8,
			.depth_format = RenderPixelFormat.NONE,
			.samples = 1,
		},
		error
	);
	if (bgra_target != 0 || error.kind != RenderErrorKind.UNSUPPORTED)
	{
		io::printn("render smoke: error: OpenGL BGRA8 render target was not rejected");
		return false;
	}
	RenderTexture transfer_only = render_texture_create(
		{
			.width = 2,
			.height = 2,
			.format = RenderPixelFormat.RGBA8,
			.usage = RENDER_TEXTURE_USAGE_TRANSFER_DST | RENDER_TEXTURE_USAGE_TRANSFER_SRC,
		},
		error
	);
	if (transfer_only == 0 || !render_texture_upload(transfer_only, upload, error))
	{
		io::printfn("render smoke: error: %s", error.message);
		return false;
	}
	render_draw_list_begin(list, 0, 0);
	render_draw_list_texture(
		list,
		transfer_only,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ 255, 255, 255, 255 }
	);
	render_draw_list_end(list);
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 255 },
		error
	) || render_submit_draw_list(list, error) || error.kind != RenderErrorKind.UNSUPPORTED)
	{
		io::printn("render smoke: error: OpenGL non-sampled texture draw was not rejected at submit");
		return false;
	}
	if (!render_end_frame(error) || !render_texture_destroy(transfer_only))
	{
		io::printn("render smoke: error: OpenGL transfer-only texture teardown failed");
		return false;
	}
	render_draw_list_begin(list, 0, 0);
	render_draw_list_texture(list, 0, { .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f }, { 255, 255, 255, 255 });
	render_draw_list_end(list);
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 255 },
		error
	) || render_submit_draw_list(list, error) || error.kind != RenderErrorKind.INVALID_HANDLE)
	{
		io::printn("render smoke: error: OpenGL zero texture draw handle was not rejected at submit");
		return false;
	}
	if (!render_end_frame(error))
	{
		io::printn("render smoke: error: OpenGL frame end failed after invalid draw list");
		return false;
	}
	render_draw_list_begin(list, 0, 0);
	render_draw_list_texture(
		list,
		(RenderTexture)buffer,
		{ .x = 0.0f, .y = 0.0f, .width = 4.0f, .height = 4.0f },
		{ 255, 255, 255, 255 }
	);
	render_draw_list_end(list);
	if (!render_begin_frame_target(
		target,
		{ 0, 0, 0, 255 },
		error
	) || render_submit_draw_list(
		list,
		error
	) || error.kind != RenderErrorKind.INVALID_HANDLE || !render_end_frame(error))
	{
		io::printn("render smoke: error: OpenGL wrong-kind texture draw handle was not rejected at submit");
		return false;
	}
	return true;
}