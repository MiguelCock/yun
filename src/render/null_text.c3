module yun::render;

import std::collections::list;

fn bool render_null_validate_text(RenderNullState* state, RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.TEXT) continue;
		if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)list.text_glyphs.len()
			|| command.text_count > (int)list.text_glyphs.len() - command.text_start)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "null-test text glyph range is invalid");
			return false;
		}
		for (int g = 0; g < command.text_count; g++)
		{
			RenderTextGlyph glyph = list.text_glyphs.get((sz)(command.text_start + g));
			uint index;
			if (!render_null_lookup_texture(&state.resources, glyph.texture, &index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "null-test invalid text glyph texture handle");
				return false;
			}
			if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
			{
				render_error_set(
					error,
					RenderErrorKind.UNSUPPORTED,
					"null-test text glyph texture was not created for sampling"
				);
				return false;
			}
		}
	}
	return true;
}