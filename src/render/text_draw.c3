module yun::render;

import std::collections::list;
import std::math;
import std::math::geometry;

fn Vec2 render_text_transform_point(float origin_x, float origin_y, float cos_r, float sin_r, float x, float y)
{
	float rx = x * cos_r - y * sin_r;
	float ry = x * sin_r + y * cos_r;
	return { origin_x + rx, origin_y + ry };
}

fn bool render_text_bbox_overlaps_clip(Vec2[4] corners, Rect clip)
{
	if (clip.width <= 0.0f || clip.height <= 0.0f) return false;
	float min_x = corners[0][0];
	float max_x = corners[0][0];
	float min_y = corners[0][1];
	float max_y = corners[0][1];
	for (int i = 1; i < 4; i++)
	{
		if (corners[i][0] < min_x) min_x = corners[i][0];
		if (corners[i][0] > max_x) max_x = corners[i][0];
		if (corners[i][1] < min_y) min_y = corners[i][1];
		if (corners[i][1] > max_y) max_y = corners[i][1];
	}
	if (max_x <= clip.x || min_x >= clip.x + clip.width) return false;
	if (max_y <= clip.y || min_y >= clip.y + clip.height) return false;
	return true;
}

fn bool render_draw_list_text_ex(RenderDrawList* list, RenderTextDraw draw, RenderError* error)
{
	render_error_clear(error);
	if (list == null || !list.initialized || !list.recording)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "draw list is not recording");
		return false;
	}
	RenderFontSlot* slot = render_font_handle_slot(draw.font, error);
	if (slot == null) return false;
	int pixel_size = render_font_resolve_pixel_size(slot, draw.pixel_size);
	if (pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font pixel size is out of range");
		return false;
	}
	float scale = draw.scale;
	if (scale == 0.0f) scale = 1.0f;
	if (scale < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "text scale must not be negative");
		return false;
	}
	if (draw.text.len == 0) return true;
	sz start_glyph   = list.text_glyphs.len();
	Rect clip        = render_draw_list_current_clip(list);
	float sin_r      = math::sin(draw.rotation_radians);
	float cos_r      = math::cos(draw.rotation_radians);
	float origin_x   = draw.position[0];
	float origin_y   = draw.position[1];
	float pen_x      = 0.0f;
	float line_width = 0.0f;
	float line_y     = 0.0f;
	float widest     = 0.0f;
	usz index        = 0;
	while (index < draw.text.len)
	{
		RenderUtf8Step step = render_utf8_next(draw.text, index);
		index += (usz)(step.bytes > 0 ? step.bytes : 1);
		int codepoint = step.codepoint;
		if (codepoint == '\n')
		{
			if (line_width > widest) widest = line_width;
			line_width = 0.0f;
			pen_x = 0.0f;
			line_y += render_text_line_step(pixel_size, scale);
			continue;
		}
		if (codepoint == 0) continue;
		RenderGlyph glyph;
		if (!render_font_resolve_glyph(slot, pixel_size, codepoint, &glyph, error))
		{
			while (list.text_glyphs.len() > start_glyph) list.text_glyphs.remove_at(list.text_glyphs.len() - 1);
			return false;
		}
		float contribution = glyph.advance > 0.0f ? glyph.advance : glyph.bearing_x + (float)glyph.width;
		line_width += contribution * scale;
		bool drawable = glyph.atlas_page >= 0 && glyph.width > 0 && glyph.height > 0
			&& glyph.atlas_page < (int)slot.pages.len();
		if (drawable && codepoint != ' ' && codepoint != '\t')
		{
			RenderFontPage* page = slot.pages.get_ref(glyph.atlas_page);
			float local_x        = pen_x + glyph.bearing_x * scale;
			float local_y        = line_y + glyph.bearing_y * scale;
			float width          = (float)glyph.width * scale;
			float height         = (float)glyph.height * scale;
			Vec2[4] corners;
			corners[0] = render_text_transform_point(origin_x, origin_y, cos_r, sin_r, local_x, local_y);
			corners[1] = render_text_transform_point(origin_x, origin_y, cos_r, sin_r, local_x + width, local_y);
			corners[2] = render_text_transform_point(
				origin_x,
				origin_y,
				cos_r,
				sin_r,
				local_x + width,
				local_y + height
			);
			corners[3] = render_text_transform_point(origin_x, origin_y, cos_r, sin_r, local_x, local_y + height);
			Vec2[4] clipped_corners = corners;
			for (int corner = 0; corner < 4; corner++)
			{
				clipped_corners[corner] = render_transform_stack_point(&list.transform_stack, corners[corner]);
			}
			if (render_text_bbox_overlaps_clip(clipped_corners, clip))
			{
				RenderTextGlyph record = {
					.font = draw.font,
					.texture = page.texture,
					.font_page = glyph.atlas_page,
					.page_generation = page.generation,
					.codepoint = codepoint,
					.pixel_size = pixel_size,
					.missing = glyph.missing,
					.src = {
						.x = (float)glyph.atlas_x,
						.y = (float)glyph.atlas_y,
						.width = (float)glyph.width,
						.height = (float)glyph.height,
					},
					.texture_width = page.width,
					.texture_height = page.height,
					.width = width,
					.height = height,
					.rotation = draw.rotation_radians,
				};
				record.corners[0] = corners[0];
				record.corners[1] = corners[1];
				record.corners[2] = corners[2];
				record.corners[3] = corners[3];
				int pad          = slot.atlas_padding;
				float pad_scaled = (float)pad * scale;
				float draw_w     = ((float)glyph.width + (float)pad * 2.0f) * scale;
				float draw_h     = ((float)glyph.height + (float)pad * 2.0f) * scale;
				record.draw_src = {
					.x = (float)glyph.atlas_x - (float)pad,
					.y = (float)glyph.atlas_y - (float)pad,
					.width = (float)glyph.width + (float)pad * 2.0f,
					.height = (float)glyph.height + (float)pad * 2.0f,
				};
				bool identity_rotation = sin_r == 0.0f && cos_r == 1.0f;
				if (identity_rotation)
				{
					float base_x = origin_x + pen_x;
					float base_y = origin_y + line_y;
					float draw_x = base_x + (float)glyph.bearing_x * scale - pad_scaled;
					float draw_y = base_y + (float)glyph.bearing_y * scale - pad_scaled;
					record.draw_corners[0] = { draw_x, draw_y };
					record.draw_corners[1] = { draw_x + draw_w, draw_y };
					record.draw_corners[2] = { draw_x + draw_w, draw_y + draw_h };
					record.draw_corners[3] = { draw_x, draw_y + draw_h };
				}
				else
				{
					float draw_local_x = local_x - pad_scaled;
					float draw_local_y = local_y - pad_scaled;
					record.draw_corners[0] = render_text_transform_point(
						origin_x,
						origin_y,
						cos_r,
						sin_r,
						draw_local_x,
						draw_local_y
					);
					record.draw_corners[1] = render_text_transform_point(
						origin_x,
						origin_y,
						cos_r,
						sin_r,
						draw_local_x + draw_w,
						draw_local_y
					);
					record.draw_corners[2] = render_text_transform_point(
						origin_x,
						origin_y,
						cos_r,
						sin_r,
						draw_local_x + draw_w,
						draw_local_y + draw_h
					);
					record.draw_corners[3] = render_text_transform_point(
						origin_x,
						origin_y,
						cos_r,
						sin_r,
						draw_local_x,
						draw_local_y + draw_h
					);
				}
				record.draw_width = draw_w;
				record.draw_height = draw_h;
				list.text_glyphs.push(record);
				slot.diagnostics.text_glyphs++;
			}
		}
		pen_x += contribution * scale;
	}
	if (line_width > widest) widest = line_width;
	float bounds_height = line_y + (float)pixel_size * scale;
	RenderDrawCommand command = {
		.kind = RenderDrawCommandKind.TEXT,
		.rect = { .x = origin_x, .y = origin_y, .width = widest, .height = bounds_height },
		.a = draw.position,
		.color = draw.color,
		.font = draw.font,
		.pixel_size = pixel_size,
		.text_start = (int)start_glyph,
		.text_count = (int)(list.text_glyphs.len() - start_glyph),
		.text_scale = scale,
		.text_rotation = draw.rotation_radians,
	};
	render_draw_list_append(list, command);
	slot.diagnostics.text_commands++;
	return true;
}

fn bool render_draw_text_ex(RenderDrawList* list, RenderTextDraw draw, RenderError* error = null)
{
	return render_draw_list_text_ex(list, draw, error);
}

fn bool render_draw_text(
	RenderDrawList* list,
	RenderFont font,
	int pixel_size,
	String text,
	float x,
	float y,
	RenderColor color,
	RenderError* error = null
)
{
	RenderTextDraw draw = {
		.font = font,
		.pixel_size = pixel_size,
		.text = text,
		.position = { x, y },
		.scale = 1.0f,
		.rotation_radians = 0.0f,
		.color = color,
	};
	return render_draw_list_text_ex(list, draw, error);
}