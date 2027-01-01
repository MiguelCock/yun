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
		-s * scale[1],
		0.0f,
		0.0f,
		s * scale[0],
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

fn bool render_rl_push_transform(RenderRlState* state, RenderTransform transform)
{
	if (!render_transform_stack_push(&state.transform_stack, transform)) return false;
	float[16] matrix;
	render_rl_transform_matrix(transform, &matrix);
	rl::gl_push_matrix();
	rl::gl_mult_matrixf(&matrix[0]);
	return true;
}

fn bool render_rl_pop_transform(RenderRlState* state)
{
	if (!render_transform_stack_pop(&state.transform_stack)) return false;
	rl::gl_pop_matrix();
	return true;
}

fn void render_rl_release_transforms(RenderRlState* state)
{
	while (render_transform_stack_depth(&state.transform_stack) > 0)
	{
		(void)render_transform_stack_pop(&state.transform_stack);
		rl::gl_pop_matrix();
	}
	render_transform_stack_reset(&state.transform_stack);
}

fn bool render_rl_validate_primitives(RenderDrawList* list, RenderError* error)
{
	int transform_depth = 0;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.TRANSFORM_PUSH)
		{
			if (!render_transform_is_finite(command.transform) || transform_depth >= RENDER_MAX_TRANSFORMS)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL draw-list transform is invalid");
				return false;
			}
			transform_depth++;
		}
		else if (command.kind == RenderDrawCommandKind.TRANSFORM_POP)
		{
			transform_depth--;
			if (transform_depth < 0)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL draw-list transforms are unbalanced");
				return false;
			}
		}
		else if (command.kind == RenderDrawCommandKind.QUADS)
		{
			if (command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)list.quads.len()
				|| command.quad_count > (int)list.quads.len() - command.quad_start)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL quad range is invalid");
				return false;
			}
		}
	}
	if (transform_depth != 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL draw-list transforms are unbalanced");
		return false;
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
	(void)state;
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
			rl::draw_triangle(command.a, command.b, command.c, color);
		case RenderDrawCommandKind.QUADS:
			render_rl_draw_quads(list, command);
		default:
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL primitive is unsupported");
			return false;
	}
	return true;
}