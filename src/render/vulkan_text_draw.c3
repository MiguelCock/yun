module yun::render;

import vulkan;
import std::collections::list;
import std::math::geometry;
import std::math::vector;

fn bool render_vulkan_validate_text_draw_list(VulkanOffscreenState* state, RenderDrawList* list, RenderError* error)
{
	for (sz i = 0; i < list.commands.len(); i++)
	{
		RenderDrawCommand command = list.commands.get(i);
		if (command.kind != RenderDrawCommandKind.TEXT) continue;
		if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)list.text_glyphs.len()
			|| command.text_count > (int)list.text_glyphs.len() - command.text_start)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan text glyph range is invalid");
			return false;
		}
		for (int g = 0; g < command.text_count; g++)
		{
			RenderTextGlyph glyph = list.text_glyphs.get((sz)(command.text_start + g));
			uint index;
			if (!render_vulkan_lookup_texture(&state.resources, glyph.texture, &index))
			{
				render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in text glyph");
				return false;
			}
			if ((state.resources.textures[index].usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
			{
				render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
				return false;
			}
		}
	}
	return true;
}

fn bool render_vulkan_add_text_command(
	VulkanOffscreenState* state,
	List{VulkanVertex}* vertices,
	List{VulkanDrawRange}* ranges,
	List{RenderTextGlyph}* glyphs,
	RenderDrawCommand command,
	int width,
	int height,
	VkRect2D scissor,
	RenderTransformStack* transforms,
	RenderError* error
)
{
	if (glyphs == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan text glyph storage is unavailable");
		return false;
	}
	if (command.text_start < 0 || command.text_count < 0 || command.text_start > (int)glyphs.len()
		|| command.text_count > (int)glyphs.len() - command.text_start)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan text glyph range is invalid");
		return false;
	}
	sz active_range              = -1;
	RenderTexture active_texture =  0;
	if (ranges.len() > 0)
	{
		sz last_index        = ranges.len() - 1;
		VulkanDrawRange last = ranges.get(last_index);
		if (last.text && last.vertex_count > 0 && render_vulkan_scissor_equal(
			last.scissor,
			scissor
		) && last.first_vertex + last.vertex_count == (uint)vertices.len())
		{
			active_range = last_index;
			active_texture = last.texture;
		}
	}
	RenderColor tint = render_color_with_opacity(command.color, command.opacity);
	for (int g = 0; g < command.text_count; g++)
	{
		RenderTextGlyph glyph = glyphs.get((sz)(command.text_start + g));
		if (glyph.width <= 0.0f || glyph.height <= 0.0f) continue;
		if (glyph.texture_width <= 0 || glyph.texture_height <= 0)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "Vulkan text glyph atlas dimensions are invalid");
			return false;
		}
		uint index;
		if (!render_vulkan_lookup_texture(&state.resources, glyph.texture, &index))
		{
			render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid texture handle in text glyph");
			return false;
		}
		VulkanTextureSlot* slot = &state.resources.textures[index];
		if ((slot.usage & RENDER_TEXTURE_USAGE_SAMPLED) == 0)
		{
			render_error_set(error, RenderErrorKind.UNSUPPORTED, "texture was not created for sampling");
			return false;
		}
		if (!slot.has_upload || slot.layout != VkImageLayout.SHADER_READ_ONLY_OPTIMAL)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "text glyph atlas texture has no uploaded data");
			return false;
		}
		if (active_range < 0 || active_texture != glyph.texture)
		{
			ranges.push(
				{
					.first_vertex = (uint)vertices.len(),
					.vertex_count = 0,
					.scissor = scissor,
					.texture = glyph.texture,
					.text = true,
				}
			);
			active_range = ranges.len() - 1;
			active_texture = glyph.texture;
		}
		RenderFontSlot* font_slot = render_font_lookup_slot(glyph.font);
		bool padded               = font_slot != null && font_slot.atlas_padding > RENDER_TEXT_ATLAS_PADDING;
		Rect src_rect             = padded ? glyph.draw_src : glyph.src;
		float inv_w               = 1.0f / (float)glyph.texture_width;
		float inv_h               = 1.0f / (float)glyph.texture_height;
		float u0                  = src_rect.x * inv_w;
		float v0                  = src_rect.y * inv_h;
		float u1                  = (src_rect.x + src_rect.width) * inv_w;
		float v1                  = (src_rect.y + src_rect.height) * inv_h;
		Vec2 c0                   = padded ? glyph.draw_corners[0] : glyph.corners[0];
		Vec2 c1                   = padded ? glyph.draw_corners[1] : glyph.corners[1];
		Vec2 c2                   = padded ? glyph.draw_corners[2] : glyph.corners[2];
		Vec2 c3                   = padded ? glyph.draw_corners[3] : glyph.corners[3];
		if (transforms != null)
		{
			c0 = render_transform_stack_point(transforms, c0);
			c1 = render_transform_stack_point(transforms, c1);
			c2 = render_transform_stack_point(transforms, c2);
			c3 = render_transform_stack_point(transforms, c3);
		}
		VulkanVertex a = render_vulkan_textured_vertex(c0[0], c0[1], u0, v0, width, height, tint);
		VulkanVertex b = render_vulkan_textured_vertex(c1[0], c1[1], u1, v0, width, height, tint);
		VulkanVertex c = render_vulkan_textured_vertex(c2[0], c2[1], u1, v1, width, height, tint);
		VulkanVertex d = render_vulkan_textured_vertex(c3[0], c3[1], u0, v1, width, height, tint);
		uint first     = (uint)vertices.len();
		render_vulkan_add_triangle(vertices, a, b, c);
		render_vulkan_add_triangle(vertices, a, c, d);
		ranges.get_ref(active_range).vertex_count += (uint)vertices.len() - first;
	}
	return true;
}