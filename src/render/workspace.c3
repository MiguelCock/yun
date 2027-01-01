module yun::render;

import std::collections::list;
import std::math;
import std::math::geometry;
import std::math::vector;

struct RenderWorkspaceDiagnostics
{
	ulong frames;
	ulong flushes;
	ulong legacy_blocks;
	ulong submit_failures;
	ulong commands;
	ulong glyphs;
	RenderError last_error;
}

RenderDrawList g_workspace_list;
RenderWorkspaceDiagnostics g_workspace_diag;
bool g_workspace_initialized;
bool g_workspace_frame;
bool g_workspace_recording;
int g_workspace_suspend_depth;

fn bool render_workspace_begin_impl(bool clear_target, RenderColor clear, RenderError* error)
{
	if (g_workspace_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "workspace render frame is already active");
		return false;
	}
	if (!g_workspace_initialized)
	{
		render_draw_list_init(&g_workspace_list, mem);
		g_workspace_initialized = true;
	}
	bool ok = clear_target ? render_begin_frame(clear, error) : render_begin_frame_no_clear(error);
	if (!ok) return false;
	render_draw_list_begin(&g_workspace_list, 0, 0);
	g_workspace_frame = true;
	g_workspace_recording = true;
	g_workspace_suspend_depth = 0;
	return true;
}

fn bool render_workspace_begin(RenderColor clear, RenderError* error)
{
	return render_workspace_begin_impl(true, clear, error);
}

fn bool render_workspace_begin_no_clear(RenderError* error)
{
	return render_workspace_begin_impl(false, { 0, 0, 0, 0 }, error);
}

fn bool render_workspace_recording()
{
	return g_workspace_frame && g_workspace_recording && g_workspace_suspend_depth == 0;
}

fn bool render_workspace_scaled_transform()
{
	if (!g_workspace_frame) return false;
	RenderDrawList* list = &g_workspace_list;
	for (int i = 0; i < list.transform_stack.count; i++)
	{
		RenderTransform transform = list.transform_stack.stack[i];
		if (math::abs(
			transform.scale[0] - 1.0f
		) > 0.0001f || math::abs(
			transform.scale[1] - 1.0f
		) > 0.0001f || math::abs(transform.rotation_radians) > 0.0001f) return true;
	}
	return false;
}

fn bool render_workspace_frame_active()
{
	return g_workspace_frame;
}

fn bool render_workspace_flush_internal(bool reopen)
{
	if (!g_workspace_frame || !g_workspace_list.recording) return true;
	RenderDrawList* list                    = &g_workspace_list;
	RenderClipStack clip_snapshot           = list.clip_stack;
	RenderTransformStack transform_snapshot = list.transform_stack;
	while (render_clip_stack_depth(&list.clip_stack) > 0) (void)render_draw_list_pop_clip(list);
	while (render_transform_stack_depth(&list.transform_stack) > 0) (void)render_draw_list_pop_transform(list);
	g_workspace_diag.commands += (ulong)list.commands.len();
	g_workspace_diag.glyphs += (ulong)list.text_glyphs.len();
	render_draw_list_end(list);
	bool ok = true;
	if (list.commands.len() > 0)
	{
		RenderError error;
		ok = render_submit_draw_list(list, &error);
		if (!ok)
		{
			g_workspace_diag.submit_failures++;
			g_workspace_diag.last_error = error;
		}
	}
	g_workspace_diag.flushes++;
	if (!reopen) return ok;
	render_draw_list_begin(list, 0, 0);
	for (int i = 0; i < clip_snapshot.count; i++)
	{
		(void)render_draw_list_push_clip(list, clip_snapshot.rects[i]);
	}
	for (int i = 0; i < transform_snapshot.count; i++)
	{
		(void)render_draw_list_push_transform(list, transform_snapshot.stack[i]);
	}
	return ok;
}

fn bool render_workspace_flush()
{
	if (!render_workspace_recording()) return true;
	return render_workspace_flush_internal(true);
}

fn void render_workspace_legacy_begin()
{
	if (!g_workspace_frame || !g_workspace_recording) return;
	if (g_workspace_suspend_depth > 0)
	{
		g_workspace_suspend_depth++;
		return;
	}
	(void)render_workspace_flush_internal(true);
	render_workspace_compat_push(&g_workspace_list.clip_stack, &g_workspace_list.transform_stack);
	g_workspace_suspend_depth = 1;
	g_workspace_diag.legacy_blocks++;
}

fn void render_workspace_legacy_end()
{
	if (!g_workspace_frame || g_workspace_suspend_depth <= 0) return;
	g_workspace_suspend_depth--;
	if (g_workspace_suspend_depth == 0) render_workspace_compat_pop();
}

fn void render_workspace_end()
{
	if (!g_workspace_frame) return;
	if (g_workspace_suspend_depth > 0)
	{
		g_workspace_suspend_depth = 0;
		render_workspace_compat_pop();
	}
	if (g_workspace_list.recording) (void)render_workspace_flush_internal(false);
	RenderError error;
	if (!render_end_frame(&error))
	{
		g_workspace_diag.submit_failures++;
		g_workspace_diag.last_error = error;
	}
	g_workspace_frame = false;
	g_workspace_recording = false;
	g_workspace_diag.frames++;
}

fn void render_workspace_shutdown()
{
	if (g_workspace_frame) render_workspace_end();
	render_workspace_fonts_shutdown();
	if (g_workspace_initialized)
	{
		render_draw_list_destroy(&g_workspace_list);
		g_workspace_initialized = false;
	}
	g_workspace_diag = { };
	g_workspace_suspend_depth = 0;
}

fn RenderWorkspaceDiagnostics render_workspace_diagnostics()
{
	return g_workspace_diag;
}

fn RenderDrawList* render_workspace_current_list()
{
	if (!render_workspace_recording()) return null;
	return &g_workspace_list;
}

fn bool render_workspace_push_transform(RenderTransform transform)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	return render_draw_list_push_transform(list, transform);
}

fn bool render_workspace_pop_transform()
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	return render_draw_list_pop_transform(list);
}

fn bool render_workspace_push_camera(RenderCamera2D camera)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	return render_draw_list_push_camera(list, camera);
}

fn bool render_workspace_push_clip(Rect clip)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	return render_draw_list_push_clip(list, clip);
}

fn bool render_workspace_pop_clip()
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	return render_draw_list_pop_clip(list);
}

fn void render_workspace_rect(Rect rect, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_rect(list, rect, color);
}

fn void render_workspace_rounded_rect(Rect rect, float radius, RenderColor color)
{
	render_workspace_rounded_rect_ex(rect, radius, RENDER_DEFAULT_ROUNDED_SEGMENTS, color);
}

fn void render_workspace_rounded_rect_ex(Rect rect, float radius, int segments, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_rounded_rect_ex(list, rect, radius, segments, color);
}

fn void render_workspace_rounded_rect_lines_ex(
	Rect rect,
	float radius,
	float thickness,
	int segments,
	RenderColor color
)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_rounded_rect_lines_ex(list, rect, radius, thickness, segments, color);
}

fn void render_workspace_rect_lines(Rect rect, float thickness, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_rect_lines(list, rect, thickness, color);
}

fn void render_workspace_line(Vec2 start, Vec2 end, float thickness, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_line(list, start, end, thickness, color);
}

fn void render_workspace_circle(Vec2 center, float radius, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_circle(list, center, radius, color);
}

fn void render_workspace_circle_lines(Vec2 center, float radius, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_circle_lines(list, center, radius, color);
}

fn void render_workspace_circle_sector(
	Vec2 center,
	float radius,
	float start_angle,
	float end_angle,
	int segments,
	RenderColor color
)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_circle_sector(list, center, radius, start_angle, end_angle, segments, color);
}

fn void render_workspace_ring_lines(
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_angle,
	float end_angle,
	int segments,
	RenderColor color
)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_ring_lines(list, center, inner_radius, outer_radius, start_angle, end_angle, segments, color);
}

fn void render_workspace_triangle(Vec2 a, Vec2 b, Vec2 c, RenderColor color)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_triangle(list, a, b, c, color);
}

fn void render_workspace_quads(RenderQuad[] quads)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_quads(list, quads);
}

fn void render_workspace_texture_pro(
	RenderTexture texture,
	Rect source,
	Rect dest,
	Vec2 origin,
	float rotation_radians,
	RenderColor tint
)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return;
	render_draw_list_texture_pro(list, texture, source, dest, origin, rotation_radians, tint);
}

fn bool render_workspace_text(RenderTextDraw draw)
{
	RenderDrawList* list = render_workspace_current_list();
	if (list == null) return false;
	RenderError error;
	return render_draw_list_text_ex(list, draw, &error);
}