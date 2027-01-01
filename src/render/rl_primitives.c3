module yun::render;

import raylib6::rl;
import std::math;

fn void render_rl_transform_matrix(RenderTransform transform, float[16]* out)
{
	Vec2 scale = render_transform_scale(transform);
	float c    = math::cos(transform.rotation_radians);
	float s    = math::sin(transform.rotation_radians);
	float[16] mat = {
		c * scale[0],
		s * scale[0],
		0.0f,
		0.0f,
		-s * scale[1],
		c * scale[1],
		0.0f,
		0.0f,
		0.0f,
		0.0f,
		1.0f,
		0.0f,
		transform.translation[0],
		transform.translation[1],
		0.0f,
		1.0f,
	};
	*out = mat;
}

fn void render_rl_apply_transform_stack(RenderRlState* state)
{
	rl::gl_draw_render_batch_active();
	rl::gl_load_identity();
	for (int i = 0; i < state.transform_stack.count; i++)
	{
		float[16] matrix;
		render_rl_transform_matrix(state.transform_stack.stack[i], &matrix);
		rl::gl_mult_matrixf(&matrix[0]);
	}
}

fn bool render_rl_push_transform(RenderRlState* state, RenderTransform transform)
{
	if (!render_transform_stack_push(&state.transform_stack, transform)) return false;
	render_rl_apply_transform_stack(state);
	return true;
}

fn bool render_rl_pop_transform(RenderRlState* state)
{
	if (!render_transform_stack_pop(&state.transform_stack)) return false;
	render_rl_apply_transform_stack(state);
	return true;
}

fn void render_rl_release_transforms(RenderRlState* state)
{
	render_transform_stack_reset(&state.transform_stack);
	rl::gl_draw_render_batch_active();
	rl::gl_load_identity();
}

fn bool render_rl_validate_primitives(RenderDrawList* list, RenderError* error)
{
	if (!render_validate_transform_commands(&list.commands, error)) return false;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.QUADS)
		{
			if (command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)list.quads.len()
				|| command.quad_count > (int)list.quads.len() - command.quad_start)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL quad range is invalid");
				return false;
			}
		}
	}
	return true;
}

fn void render_rl_draw_quads(RenderDrawList* list, RenderDrawCommand command)
{
	if (command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)list.quads.len()
		|| command.quad_count > (int)list.quads.len() - command.quad_start) return;
	rl::gl_set_texture(rl::gl_get_texture_id_default());
	rl::gl_begin(rl::RL_QUADS);
	rl::gl_tex_coord2f(0.5f, 0.5f);
	for (int q = 0; q < command.quad_count; q++)
	{
		RenderQuad quad = list.quads.get((sz)(command.quad_start + q));
		for (int i = 0; i < 4; i++)
		{
			RenderColor color = render_color_with_opacity(quad.colors[i], command.opacity);
			rl::gl_color4ub(color[0], color[1], color[2], color[3]);
			rl::gl_vertex2f(quad.positions[i][0], quad.positions[i][1]);
		}
	}
	rl::gl_end();
}

fn bool render_rl_draw_primitive(
	RenderRlState* state,
	RenderDrawList* list,
	RenderDrawCommand command,
	RenderError* error
)
{
	RenderColor color = render_color_with_opacity(command.color, command.opacity);
	switch (command.kind)
	{
		case RenderDrawCommandKind.HAIRLINE:
			rl::draw_line_v(command.a, command.b, color);
		case RenderDrawCommandKind.CIRCLE:
			rl::draw_circle_v(command.a, command.radius, color);
		case RenderDrawCommandKind.CIRCLE_SECTOR:
			rl::draw_circle_sector(
				command.a,
				command.radius,
				math::rad_to_deg(command.start_angle),
				math::rad_to_deg(command.end_angle),
				command.segments,
				color
			);
		case RenderDrawCommandKind.CIRCLE_LINES:
			rl::draw_circle_lines_v(command.a, command.radius, color);
		case RenderDrawCommandKind.RING:
			rl::draw_ring(
				command.a,
				command.inner_radius,
				command.radius,
				math::rad_to_deg(command.start_angle),
				math::rad_to_deg(command.end_angle),
				command.segments,
				color
			);
		case RenderDrawCommandKind.RING_LINES:
			rl::draw_ring_lines(
				command.a,
				command.inner_radius,
				command.radius,
				math::rad_to_deg(command.start_angle),
				math::rad_to_deg(command.end_angle),
				command.segments,
				color
			);
		case RenderDrawCommandKind.TRIANGLE:
			Vec2 a = command.a;
			Vec2 b = command.b;
			Vec2 c = command.c;
			if (state != null)
			{
				a = render_transform_stack_point(&state.transform_stack, a);
				b = render_transform_stack_point(&state.transform_stack, b);
				c = render_transform_stack_point(&state.transform_stack, c);
			}
			float area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
			if (area <= 0.0f) rl::draw_triangle(command.a, command.b, command.c, color);
		case RenderDrawCommandKind.QUADS:
			render_rl_draw_quads(list, command);
		default:
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL primitive is unsupported");
			return false;
	}
	return true;
}