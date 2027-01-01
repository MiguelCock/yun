module yun::render;

import raylib6::rl;
import std::math::geometry;

bool g_workspace_compat_scissor;

fn void render_workspace_compat_push(RenderClipStack* clips, RenderTransformStack* transforms)
{
	g_workspace_compat_scissor = false;
	if (!rl::is_window_ready()) return;
	rl::end_scissor_mode();
	if (clips != null && render_clip_stack_depth(clips) > 0)
	{
		Rect clip    = render_clip_stack_current(clips);
		int screen_w = rl::get_screen_width();
		int screen_h = rl::get_screen_height();
		RenderClipScissor scissor;
		if (!render_clip_stack_empty(clips) && render_clip_to_scissor(clip, screen_w, screen_h, &scissor))
		{
			rl::begin_scissor_mode(scissor.x, scissor.y, scissor.width, scissor.height);
		}
		else
		{
			rl::begin_scissor_mode(0, 0, 0, 0);
		}
		g_workspace_compat_scissor = true;
	}
	rl::gl_draw_render_batch_active();
	rl::gl_load_identity();
	if (transforms != null && render_transform_stack_depth(transforms) > 0)
	{
		for (int i = 0; i < transforms.count; i++)
		{
			float[16] matrix;
			render_rl_transform_matrix(transforms.stack[i], &matrix);
			rl::gl_mult_matrixf(&matrix[0]);
		}
	}
}

fn void render_workspace_compat_pop()
{
	if (!rl::is_window_ready())
	{
		g_workspace_compat_scissor = false;
		return;
	}
	rl::gl_draw_render_batch_active();
	rl::gl_load_identity();
	if (g_workspace_compat_scissor)
	{
		rl::end_scissor_mode();
		g_workspace_compat_scissor = false;
	}
}
fn void render_workspace_rect_compat(Rect rect, RenderColor color)
{
	if (render_workspace_recording())
	{
		render_workspace_rect(rect, color);
		return;
	}
	if (rl::is_window_ready()) rl::draw_rectangle_rec(rect, color);
}