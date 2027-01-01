module yun::render;

import std::collections::list;
import std::math::geometry;
import std::math::vector;

struct WgpuScissor
{
	uint x;
	uint y;
	uint width;
	uint height;
	bool valid;
}

fn float wgpu_ndc_x(float x, int width)
{
	return (x / (float)width) * 2.0f - 1.0f;
}

fn float wgpu_ndc_y(float y, int height)
{
	return 1.0f - (y / (float)height) * 2.0f;
}

fn void wgpu_color_floats(RenderColor color, float* r, float* g, float* b, float* a)
{
	*r = (float)((int)color[0] & 0xFF) / 255.0f;
	*g = (float)((int)color[1] & 0xFF) / 255.0f;
	*b = (float)((int)color[2] & 0xFF) / 255.0f;
	*a = (float)((int)color[3] & 0xFF) / 255.0f;
}

fn WgpuScissor wgpu_make_scissor(Rect clip, int width, int height)
{
	float left   = clip.x > 0.0f ? clip.x : 0.0f;
	float top    = clip.y > 0.0f ? clip.y : 0.0f;
	float right  = clip.x + clip.width;
	float bottom = clip.y + clip.height;
	if (right > (float)width) right = (float)width;
	if (bottom > (float)height) bottom = (float)height;
	if (right <= left || bottom <= top) return { .valid = false };
	int ix0 = (int)left;
	int iy0 = (int)top;
	int ix1 = (int)right;
	int iy1 = (int)bottom;
	if (ix1 <= ix0 || iy1 <= iy0) return { .valid = false };
	return {
		.x = (uint)ix0,
		.y = (uint)iy0,
		.width = (uint)(ix1 - ix0),
		.height = (uint)(iy1 - iy0),
		.valid = true,
	};
}

fn void wgpu_push_color_vertex(
	List{WgpuColorVertex}* vertices,
	float x,
	float y,
	float r,
	float g,
	float b,
	float a,
	int width,
	int height
)
{
	vertices.push(
		{
			.x = wgpu_ndc_x(x, width),
			.y = wgpu_ndc_y(y, height),
			.r = r,
			.g = g,
			.b = b,
			.a = a,
		}
	);
}

fn void wgpu_push_colored_rect(List{WgpuColorVertex}* vertices, Rect rect, RenderColor color, int width, int height)
{
	float r;
	float g;
	float b;
	float a;
	wgpu_color_floats(color, &r, &g, &b, &a);
	float x0 = rect.x;
	float y0 = rect.y;
	float x1 = rect.x + rect.width;
	float y1 = rect.y + rect.height;
	wgpu_push_color_vertex(vertices, x0, y0, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, x1, y0, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, x0, y1, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, x0, y1, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, x1, y0, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, x1, y1, r, g, b, a, width, height);
}

fn void wgpu_push_colored_line(
	List{WgpuColorVertex}* vertices,
	Vec2 start,
	Vec2 end,
	float thickness,
	RenderColor color,
	int width,
	int height
)
{
	if (thickness <= 0.0f) return;
	float dx     = end[0] - start[0];
	float dy     = end[1] - start[1];
	float length = (float)std::math::sqrt(dx * dx + dy * dy);
	if (length <= 0.0001f) return;
	float half =  thickness * 0.5f;
	float nx   = -dy / length * half;
	float ny   =  dx / length * half;
	float r;
	float g;
	float b;
	float a;
	wgpu_color_floats(color, &r, &g, &b, &a);
	float ax = start[0] + nx;
	float ay = start[1] + ny;
	float bx = end[0] + nx;
	float by = end[1] + ny;
	float cx = end[0] - nx;
	float cy = end[1] - ny;
	float ex = start[0] - nx;
	float ey = start[1] - ny;
	wgpu_push_color_vertex(vertices, ax, ay, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, bx, by, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, ex, ey, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, ex, ey, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, bx, by, r, g, b, a, width, height);
	wgpu_push_color_vertex(vertices, cx, cy, r, g, b, a, width, height);
}

fn void wgpu_push_textured_quad(
	List{WgpuTexVertex}* vertices,
	Rect rect,
	float u0,
	float v0,
	float u1,
	float v1,
	RenderColor tint,
	int width,
	int height
)
{
	float r;
	float g;
	float b;
	float a;
	wgpu_color_floats(tint, &r, &g, &b, &a);
	float x0  = rect.x;
	float y0  = rect.y;
	float x1  = rect.x + rect.width;
	float y1  = rect.y + rect.height;
	float nx0 = wgpu_ndc_x(x0, width);
	float ny0 = wgpu_ndc_y(y0, height);
	float nx1 = wgpu_ndc_x(x1, width);
	float ny1 = wgpu_ndc_y(y1, height);
	vertices.push({ .x = nx0, .y = ny0, .u = u0, .v = v0, .r = r, .g = g, .b = b, .a = a });
	vertices.push({ .x = nx1, .y = ny0, .u = u1, .v = v0, .r = r, .g = g, .b = b, .a = a });
	vertices.push({ .x = nx0, .y = ny1, .u = u0, .v = v1, .r = r, .g = g, .b = b, .a = a });
	vertices.push({ .x = nx0, .y = ny1, .u = u0, .v = v1, .r = r, .g = g, .b = b, .a = a });
	vertices.push({ .x = nx1, .y = ny0, .u = u1, .v = v0, .r = r, .g = g, .b = b, .a = a });
	vertices.push({ .x = nx1, .y = ny1, .u = u1, .v = v1, .r = r, .g = g, .b = b, .a = a });
}

fn void wgpu_apply_scissor(WgpuRenderPassEncoder* pass, WgpuScissor scissor)
{
	wgpu_render_pass_encoder_set_scissor_rect(pass, scissor.x, scissor.y, scissor.width, scissor.height);
}

fn bool wgpu_draw_colored_vertices(List{WgpuColorVertex}* vertices, WgpuScissor scissor, RenderError* error)
{
	if (vertices.len() == 0) return true;
	usz bytes          = (usz)vertices.len() * WgpuColorVertex::size;
	WgpuBuffer* buffer = wgpu_make_vertex_buffer(vertices.array_view().ptr, bytes, error);
	if (buffer == null) return false;
	wgpu_apply_scissor(g_wgpu.frame_pass, scissor);
	wgpu_render_pass_encoder_set_pipeline(g_wgpu.frame_pass, g_wgpu.color_pipeline);
	wgpu_render_pass_encoder_set_vertex_buffer(g_wgpu.frame_pass, 0, buffer, 0, ~(ulong)0);
	wgpu_render_pass_encoder_draw(g_wgpu.frame_pass, (uint)vertices.len(), 1, 0, 0);
	g_wgpu.draw_calls++;
	return true;
}

fn bool wgpu_draw_textured_vertices(
	List{WgpuTexVertex}* vertices,
	RenderTexture texture,
	WgpuScissor scissor,
	bool glyph,
	RenderError* error
)
{
	if (vertices.len() == 0) return true;
	uint index;
	if (!wgpu_lookup_texture(texture, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in draw list");
		return false;
	}
	WgpuTextureSlot* slot = &g_wgpu.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0 || slot.bind_group == null)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
		return false;
	}
	usz bytes          = (usz)vertices.len() * WgpuTexVertex::size;
	WgpuBuffer* buffer = wgpu_make_vertex_buffer(vertices.array_view().ptr, bytes, error);
	if (buffer == null) return false;
	wgpu_apply_scissor(g_wgpu.frame_pass, scissor);
	wgpu_render_pass_encoder_set_pipeline(g_wgpu.frame_pass, glyph ? g_wgpu.glyph_pipeline : g_wgpu.tex_pipeline);
	wgpu_render_pass_encoder_set_bind_group(g_wgpu.frame_pass, 0, slot.bind_group, 0, null);
	wgpu_render_pass_encoder_set_vertex_buffer(g_wgpu.frame_pass, 0, buffer, 0, ~(ulong)0);
	wgpu_render_pass_encoder_draw(g_wgpu.frame_pass, (uint)vertices.len(), 1, 0, 0);
	g_wgpu.draw_calls++;
	return true;
}

fn bool wgpu_submit_draw_list_impl(RenderDrawList* list, RenderError* error)
{
	if (!g_wgpu.frame_active || g_wgpu.frame_pass == null)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU frame pass is not active");
		return false;
	}
	int width  = g_wgpu.frame_width;
	int height = g_wgpu.frame_height;
	if (width <= 0 || height <= 0)
	{
		render_error_set(error, RenderErrorKind.BACKEND_FAILURE, "WebGPU frame target is empty");
		return false;
	}
	Rect base_clip    = { .x = 0.0f, .y = 0.0f, .width = (float)width, .height = (float)height };
	Rect[RENDER_MAX_CLIPS] clips;
	int clip_count    = 0;
	Rect current_clip = base_clip;
	List{WgpuColorVertex} colors;
	colors.init(mem);
	defer colors.free();
	List{WgpuTexVertex} tex_vertices;
	tex_vertices.init(mem);
	defer tex_vertices.free();
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.CLIP_PUSH)
		{
			if (clip_count < RENDER_MAX_CLIPS)
			{
				Rect effective = clip_count == 0
					? command.rect
					: render_clip_intersection(clips[clip_count - 1], command.rect);
				clips[clip_count] = effective;
				clip_count++;
				current_clip = effective;
			}
			continue;
		}
		if (command.kind == RenderDrawCommandKind.CLIP_POP)
		{
			if (clip_count > 0) clip_count--;
			current_clip = clip_count == 0 ? base_clip : clips[clip_count - 1];
			continue;
		}
		WgpuScissor scissor = wgpu_make_scissor(current_clip, width, height);
		if (!scissor.valid) continue;
		if (command.kind == RenderDrawCommandKind.TEXTURE)
		{
			tex_vertices.clear();
			wgpu_push_textured_quad(&tex_vertices, command.rect, 0.0f, 0.0f, 1.0f, 1.0f, command.color, width, height);
			if (!wgpu_draw_textured_vertices(&tex_vertices, command.texture, scissor, false, error)) return false;
			continue;
		}
		colors.clear();
		if (command.kind == RenderDrawCommandKind.RECT || command.kind == RenderDrawCommandKind.ROUNDED_RECT)
		{
			wgpu_push_colored_rect(&colors, command.rect, command.color, width, height);
		}
		else if (command.kind == RenderDrawCommandKind.RECT_LINES)
		{
			if (command.rect.width <= 0.0f || command.rect.height <= 0.0f || command.thickness <= 0.0f) continue;
			float max_thickness = command.rect.width < command.rect.height ? command.rect.width : command.rect.height;
			float t             = command.thickness < max_thickness * 0.5f ? command.thickness : max_thickness * 0.5f;
			if (t <= 0.0f) continue;
			Rect top = { .x = command.rect.x, .y = command.rect.y, .width = command.rect.width, .height = t };
			Rect bottom = {
				.x = command.rect.x,
				.y = command.rect.y + command.rect.height - t,
				.width = command.rect.width,
				.height = t,
			};
			Rect left = {
				.x = command.rect.x,
				.y = command.rect.y + t,
				.width = t,
				.height = command.rect.height - t * 2.0f,
			};
			Rect right = {
				.x = command.rect.x + command.rect.width - t,
				.y = command.rect.y + t,
				.width = t,
				.height = command.rect.height - t * 2.0f,
			};
			wgpu_push_colored_rect(&colors, top, command.color, width, height);
			wgpu_push_colored_rect(&colors, bottom, command.color, width, height);
			wgpu_push_colored_rect(&colors, left, command.color, width, height);
			wgpu_push_colored_rect(&colors, right, command.color, width, height);
		}
		else if (command.kind == RenderDrawCommandKind.LINE)
		{
			wgpu_push_colored_line(&colors, command.a, command.b, command.thickness, command.color, width, height);
		}
		if (!wgpu_draw_colored_vertices(&colors, scissor, error)) return false;
	}
	return true;
}

fn bool render_spike_wgpu_add_triangle(Vec2 a, Vec2 b, Vec2 c, RenderColor color, RenderError* error)
{
	if (!g_wgpu.frame_active || g_wgpu.frame_pass == null)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "WebGPU triangle requires an active frame");
		return false;
	}
	int width  = g_wgpu.frame_width;
	int height = g_wgpu.frame_height;
	float fr;
	float fg;
	float fb;
	float fa;
	wgpu_color_floats(color, &fr, &fg, &fb, &fa);
	List{WgpuColorVertex} vertices;
	vertices.init(mem);
	defer vertices.free();
	wgpu_push_color_vertex(&vertices, a[0], a[1], fr, fg, fb, fa, width, height);
	wgpu_push_color_vertex(&vertices, b[0], b[1], fr, fg, fb, fa, width, height);
	wgpu_push_color_vertex(&vertices, c[0], c[1], fr, fg, fb, fa, width, height);
	WgpuScissor scissor = { .x = 0, .y = 0, .width = (uint)width, .height = (uint)height, .valid = true };
	return wgpu_draw_colored_vertices(&vertices, scissor, error);
}

fn bool render_spike_wgpu_add_atlas_glyph(
	RenderTexture atlas,
	Rect rect,
	float u0,
	float v0,
	float u1,
	float v1,
	RenderColor tint,
	RenderError* error
)
{
	if (!g_wgpu.frame_active || g_wgpu.frame_pass == null)
	{
		render_error_set(error, RenderErrorKind.NOT_IN_FRAME, "WebGPU glyph requires an active frame");
		return false;
	}
	int width  = g_wgpu.frame_width;
	int height = g_wgpu.frame_height;
	List{WgpuTexVertex} vertices;
	vertices.init(mem);
	defer vertices.free();
	wgpu_push_textured_quad(&vertices, rect, u0, v0, u1, v1, tint, width, height);
	WgpuScissor scissor = { .x = 0, .y = 0, .width = (uint)width, .height = (uint)height, .valid = true };
	return wgpu_draw_textured_vertices(&vertices, atlas, scissor, true, error);
}