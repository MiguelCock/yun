module yun::render;

import std::collections::list;

fn bool render_font_valid(RenderFont font)
{
	return render_font_lookup_slot(font) != null;
}

fn int render_font_has_glyph(RenderFont font, int codepoint)
{
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null) return 0;
	return render_font_coverage_present(slot, codepoint) ? 1 : 0;
}

fn bool render_font_metrics(RenderFont font, int pixel_size, RenderFontMetrics* out, RenderError* error)
{
	render_error_clear(error);
	RenderFontSlot* slot = render_font_handle_slot(font, error);
	if (slot == null) return false;
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font metrics output is required");
		return false;
	}
	if (pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font pixel size is out of range");
		return false;
	}
	float units  = slot.face.units_per_em > 0.0f ? slot.face.units_per_em : 1000.0f;
	float scale  = (float)pixel_size / units;
	float ascent = slot.face.ascender * scale;
	if (ascent <= 0.0f) ascent = (float)pixel_size;
	float descent = -slot.face.descender * scale;
	if (descent < 0.0f) descent = 0.0f;
	float line_height = (slot.face.ascender - slot.face.descender + slot.face.line_gap) * scale;
	if (line_height <= 0.0f) line_height = (float)pixel_size;
	*out = {
		.ascent = ascent,
		.descent = descent,
		.line_height = line_height,
		.glyph_height = (float)pixel_size,
	};
	return true;
}

fn RenderTexture render_font_atlas(RenderFont font, int page)
{
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null || page < 0 || page >= (int)slot.pages.len()) return 0;
	return slot.pages[page].texture;
}

fn int render_font_atlas_page_count(RenderFont font)
{
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null) return 0;
	return (int)slot.pages.len();
}

fn bool render_font_atlas_info(RenderFont font, int page, RenderFontAtlasInfo* out, RenderError* error)
{
	render_error_clear(error);
	RenderFontSlot* slot = render_font_handle_slot(font, error);
	if (slot == null) return false;
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "atlas info output is required");
		return false;
	}
	if (page < 0 || page >= (int)slot.pages.len())
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "atlas page index is out of range");
		return false;
	}
	RenderFontPage* entry = slot.pages.get_ref(page);
	*out = {
		.page = page,
		.width = entry.size,
		.height = entry.size,
		.texture = entry.texture,
		.glyphs = entry.glyph_count,
		.generation = entry.generation,
	};
	return true;
}

fn bool render_font_get_diagnostics(RenderFont font, RenderFontDiagnostics* out)
{
	if (out == null) return false;
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null)
	{
		*out = { };
		return false;
	}
	*out = slot.diagnostics;
	out.pages = (int)slot.pages.len();
	out.max_pages = slot.max_pages;
	out.page_size = slot.atlas_page_size;
	out.cached_glyphs = (int)slot.glyphs.len();
	return true;
}