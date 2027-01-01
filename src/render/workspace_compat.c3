module yun::render;

import raylib6::rl;
import std::math::geometry;

int g_workspace_compat_transforms;
bool g_workspace_compat_scissor;
bool g_workspace_compat_culling;

fn void render_workspace_compat_push(RenderClipStack* clips, RenderTransformStack* transforms)
{
	g_workspace_compat_transforms = 0;
	g_workspace_compat_scissor = false;
	g_workspace_compat_culling = false;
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
			g_workspace_compat_transforms++;
		}
	}
}

fn void render_workspace_compat_pop()
{
	if (!rl::is_window_ready())
	{
		g_workspace_compat_transforms = 0;
		g_workspace_compat_scissor = false;
		g_workspace_compat_culling = false;
		return;
	}
	rl::gl_draw_render_batch_active();
	rl::gl_load_identity();
	g_workspace_compat_transforms = 0;
	if (g_workspace_compat_scissor)
	{
		rl::end_scissor_mode();
		g_workspace_compat_scissor = false;
	}
}