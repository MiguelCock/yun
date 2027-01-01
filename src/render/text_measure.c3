module yun::render;

import std::collections::list;

fn float render_text_line_step(int pixel_size, float scale)
{
	return (float)pixel_size * scale + (float)RENDER_TEXT_LINE_SPACING;
}

fn bool render_font_measure_impl(
	RenderFontSlot* slot,
	int pixel_size,
	float scale,
	String text,
	float* out_width,
	float* out_height,
	RenderError* error
)
{
	pixel_size = render_font_resolve_pixel_size(slot, pixel_size);
	if (pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font pixel size is out of range");
		return false;
	}
	if (scale == 0.0f) scale = 1.0f;
	if (scale < 0.0f)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "text scale must not be negative");
		return false;
	}
	slot.diagnostics.measure_calls++;
	float line_width   = 0.0f;
	float widest_width = 0.0f;
	int newline_count  = 0;
	if (text.len == 0)
	{
		if (out_width != null) *out_width = 0.0f;
		if (out_height != null) *out_height = 0.0f;
		return true;
	}
	usz index = 0;
	while (index < text.len)
	{
		RenderUtf8Step step = render_utf8_next(text, index);
		index += (usz)(step.bytes > 0 ? step.bytes : 1);
		int codepoint = step.codepoint;
		if (codepoint == '\n')
		{
			if (line_width > widest_width) widest_width = line_width;
			line_width = 0.0f;
			newline_count++;
			continue;
		}
		if (codepoint == 0) continue;
		RenderGlyph glyph;
		if (!render_font_resolve_glyph(slot, pixel_size, codepoint, &glyph, error)) return false;
		if (glyph.advance > 0.0f)
		{
			line_width += glyph.advance;
		}
		else
		{
			line_width += glyph.bearing_x + (float)glyph.width;
		}
	}
	if (line_width > widest_width) widest_width = line_width;
	float total_width  = widest_width * scale;
	float total_height = (float)pixel_size * scale + (float)newline_count * render_text_line_step(pixel_size, scale);
	if (out_width != null) *out_width = total_width;
	if (out_height != null) *out_height = total_height;
	return true;
}

fn bool render_font_measure(
	RenderFont font,
	int pixel_size,
	String text,
	float* width,
	float* height,
	RenderError* error
)
{
	render_error_clear(error);
	RenderFontSlot* slot = render_font_handle_slot(font, error);
	if (slot == null) return false;
	return render_font_measure_impl(slot, pixel_size, 1.0f, text, width, height, error);
}

fn bool render_font_measure_scaled(
	RenderFont font,
	int pixel_size,
	float scale,
	String text,
	float* width,
	float* height,
	RenderError* error
)
{
	render_error_clear(error);
	RenderFontSlot* slot = render_font_handle_slot(font, error);
	if (slot == null) return false;
	return render_font_measure_impl(slot, pixel_size, scale, text, width, height, error);
}