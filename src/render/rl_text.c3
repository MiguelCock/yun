module yun::render;

import raylib6::rl;
import std::collections::list;
import std::math;
import std::math::geometry;

fn bool render_rl_texture_for_glyph(
	RenderRlState* state,
	RenderTexture handle,
	RLTexture2D* out_texture,
	RenderError* error
)
{
	uint index;
	if (!render_rl_lookup_texture(&state.resources, handle, &index))
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in text glyph");
		return false;
	}
	RenderRlTextureSlot* slot = &state.resources.textures[index];
	if ((slot.usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
	{
		render_error_set(error, RenderErrorKind.UNSUPPORTED, "OpenGL text glyph texture was not created for sampling");
		return false;
	}
	if (!slot.texture.is_valid())
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "OpenGL text glyph texture is not valid");
		return false;
	}
	*out_texture = slot.texture;
	return true;
}

fn bool render_rl_validate_text(RenderRlState* state, RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.TEXT) continue;
		if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)list.text_glyphs.len()
			|| command.text_count > (int)list.text_glyphs.len() - command.text_start)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL text glyph range is invalid");
			return false;
		}
		for (int g = 0; g < command.text_count; g++)
		{
			RenderTextGlyph glyph = list.text_glyphs.get((sz)(command.text_start + g));
			RLTexture2D texture;
			if (!render_rl_texture_for_glyph(state, glyph.texture, &texture, error)) return false;
		}
	}
	return true;
}

fn bool render_rl_draw_text(RenderRlState* state, RenderDrawList* list, RenderDrawCommand command, RenderError* error)
{
	if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)list.text_glyphs.len()
		|| command.text_count > (int)list.text_glyphs.len() - command.text_start)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "OpenGL text glyph range is invalid");
		return false;
	}
	for (int g = 0; g < command.text_count; g++)
	{
		RenderTextGlyph glyph = list.text_glyphs.get((sz)(command.text_start + g));
		if (glyph.width <= 0.0f || glyph.height <= 0.0f) continue;
		RLTexture2D texture;
		if (!render_rl_texture_for_glyph(state, glyph.texture, &texture, error)) return false;
		RenderFontSlot* slot = render_font_lookup_slot(glyph.font);
		bool padded          = slot != null && slot.atlas_padding > RENDER_TEXT_ATLAS_PADDING;
		Rect dest;
		Rect src;
		if (padded)
		{
			dest = {
				.x = glyph.draw_corners[0][0],
				.y = glyph.draw_corners[0][1],
				.width = glyph.draw_width,
				.height = glyph.draw_height,
			};
			src = glyph.draw_src;
		}
		else
		{
			dest = {
				.x = glyph.corners[0][0],
				.y = glyph.corners[0][1],
				.width = glyph.width,
				.height = glyph.height,
			};
			src = glyph.src;
		}
		float rotation   = math::rad_to_deg(glyph.rotation);
		RenderColor tint = render_color_with_opacity(command.color, command.opacity);
		rl::draw_texture_pro(texture, src, dest, { 0.0f, 0.0f }, rotation, tint);
	}
	return true;
}