module yun::render;

import std::collections::list;

fn bool render_text_validate_draw_list(RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.TEXT) continue;
		RenderFontSlot* slot = render_font_lookup_slot(command.font);
		if (slot == null)
		{
			render_error_set(
				error,
				RenderErrorKind.INVALID_HANDLE,
				"invalid, stale, or foreign font handle in draw list"
			);
			return false;
		}
		if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)list.text_glyphs.len()
			|| command.text_count > (int)list.text_glyphs.len() - command.text_start)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "text glyph range in draw list is invalid");
			return false;
		}
		for (int g = 0; g < command.text_count; g++)
		{
			RenderTextGlyph glyph = list.text_glyphs.get((sz)(command.text_start + g));
			if (glyph.font != command.font || render_font_lookup_slot(glyph.font) == null)
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign font handle in text glyph"
				);
				return false;
			}
			if (!render_resource_handle_valid(glyph.texture, RENDER_HANDLE_KIND_TEXTURE))
			{
				render_error_set(
					error,
					RenderErrorKind.INVALID_HANDLE,
					"invalid, stale, or foreign texture handle in text glyph"
				);
				return false;
			}
			if (glyph.font_page >= 0)
			{
				if (glyph.font_page >= (int)slot.pages.len())
				{
					render_error_set(error, RenderErrorKind.INVALID_HANDLE, "text glyph atlas page is unavailable");
					return false;
				}
				RenderFontPage* page = slot.pages.get_ref(glyph.font_page);
				if ((uint)page.generation != glyph.page_generation || page.texture != glyph.texture)
				{
					render_error_set(
						error,
						RenderErrorKind.INVALID_HANDLE,
						"text glyph atlas page was evicted after recording"
					);
					return false;
				}
			}
		}
	}
	return true;
}