module yun::render;

fn bool render_validate_draw_list_commands(RenderDrawList* list, RenderError* error)
{
	if (render_clip_stack_depth(&list.clip_stack) != 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list has unbalanced clips");
		return false;
	}
	if (render_transform_stack_depth(&list.transform_stack) != 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list has unbalanced transforms");
		return false;
	}
	int transform_depth = 0;
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind == RenderDrawCommandKind.TRANSFORM_PUSH)
		{
			transform_depth++;
			continue;
		}
		if (command.kind == RenderDrawCommandKind.TRANSFORM_POP)
		{
			transform_depth--;
			if (transform_depth < 0)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list has unbalanced transforms");
				return false;
			}
			continue;
		}
		if (command.kind == RenderDrawCommandKind.QUADS)
		{
			if (command.quad_start < 0 || command.quad_count < 0 || command.quad_start > (int)list.quads.len()
				|| command.quad_count > (int)list.quads.len() - command.quad_start)
			{
				render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "quad range in draw list is invalid");
				return false;
			}
			continue;
		}
		if (command.kind == RenderDrawCommandKind.TEXTURE && !render_resource_handle_valid(
			command.texture,
			RENDER_HANDLE_KIND_TEXTURE
		))
		{
			render_error_set(
				error,
				RenderErrorKind.INVALID_HANDLE,
				"invalid, stale, or foreign texture handle in draw list"
			);
			return false;
		}
		if (command.kind == RenderDrawCommandKind.MATERIAL)
		{
			if (transform_depth > 0)
			{
				render_error_set(
					error,
					RenderErrorKind.UNSUPPORTED,
					"material draws do not support draw-list transforms"
				);
				return false;
			}
			if (!render_resource_handle_valid(command.material, RENDER_HANDLE_KIND_MATERIAL))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign material handle in draw list"
				);
				return false;
			}
			if (command.texture != 0 && !render_resource_handle_valid(command.texture, RENDER_HANDLE_KIND_TEXTURE))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign texture handle in material draw"
				);
				return false;
			}
		}
	}
	if (transform_depth != 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list has unbalanced transforms");
		return false;
	}
	return true;
}