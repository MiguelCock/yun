module yun::render;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;

const int RENDER_MAX_FONTS                 = 16;
const int RENDER_TEXT_MAX_COVERAGE_ENTRIES = 4096;

struct RenderFontFaceMetrics
{
	float ascender;
	float descender;
	float line_gap;
	float units_per_em;
}

struct RenderAtlasShelf
{
	int y;
	int height;
	int cursor_x;
}

struct RenderFontPage
{
	RenderTexture texture;
	int width;
	int height;
	int padding;
	List{RenderAtlasShelf} shelves;
	char[] pixels;
	int glyph_count;
	ulong generation;
	ulong last_used;
}

struct RenderGlyphCacheEntry
{
	int pixel_size;
	int codepoint;
	int advance;
	int bearing_x;
	int bearing_y;
	int width;
	int height;
	int page;
	int atlas_x;
	int atlas_y;
	ulong last_used;
}

struct RenderCoverageEntry
{
	int codepoint;
	bool present;
}

struct RenderFontSlot
{
	uint generation;
	bool in_use;
	RenderRasterFont raster;
	RenderFontFaceMetrics face;
	int default_pixel_size;
	int atlas_page_size;
	int atlas_page_height;
	int max_pages;
	int max_glyphs;
	int atlas_padding;
	List{RenderFontPage} pages;
	List{RenderGlyphCacheEntry} glyphs;
	List{RenderCoverageEntry} coverage;
	ulong tick;
	RenderFontDiagnostics diagnostics;
}

RenderFontSlot[RENDER_MAX_FONTS] g_render_fonts;
usz g_render_text_atlas_budget = RENDER_TEXT_ATLAS_BUDGET_BYTES;
usz g_render_text_atlas_used;

fn usz render_font_page_bytes(int width, int height)
{
	return (usz)width * (usz)height * 4;
}

fn usz render_font_slot_atlas_bytes(RenderFontSlot* slot)
{
	if (slot == null) return 0;
	return (usz)slot.pages.len() * render_font_page_bytes(slot.atlas_page_size, slot.atlas_page_height) * 2;
}

fn int render_font_resolve_pixel_size(RenderFontSlot* slot, int pixel_size)
{
	if (pixel_size == 0 && slot != null) return slot.default_pixel_size;
	return pixel_size;
}

fn uint render_be16(char[] data, usz offset)
{
	return ((uint)(int)data[offset] & 0xFF) << 8 | ((uint)(int)data[offset + 1] & 0xFF);
}

fn int render_be16_signed(char[] data, usz offset)
{
	int value = (int)render_be16(data, offset);
	return value >= 0x8000 ? value - 0x10000 : value;
}

fn uint render_be32(char[] data, usz offset)
{
	return ((uint)(int)data[offset] & 0xFF) << 24 | ((uint)(int)data[offset + 1] & 0xFF) << 16
		| ((uint)(int)data[offset + 2] & 0xFF) << 8
		| ((uint)(int)data[offset + 3] & 0xFF);
}

fn bool render_tag_equals(char[] data, usz offset, String tag)
{
	if (offset + tag.len > data.len) return false;
	for (usz i = 0; i < tag.len; i++)
	{
		if (data[offset + i] != tag[i]) return false;
	}
	return true;
}

fn bool render_font_parse_metrics(char[] data, RenderFontFaceMetrics* out)
{
	if (data.len < 12) return false;
	uint magic = render_be32(data, 0);
	if (magic != 0x00010000 && magic != 0x4F54544F && magic != 0x74727565) return false;
	uint table_count = render_be16(data, 4);
	if (table_count == 0 || table_count > 128) return false;
	bool found_head =  false;
	bool found_hhea =  false;
	uint units      =  1000;
	int ascender    =  800;
	int descender   = -200;
	int line_gap    =  0;
	for (uint i = 0; i < table_count; i++)
	{
		usz record = 12 + (usz)i * 16;
		if (record + 16 > data.len) return false;
		uint offset = render_be32(data, record + 8);
		uint length = render_be32(data, record + 12);
		if ((usz)offset > data.len || (usz)length > data.len - (usz)offset) return false;
		if (render_tag_equals(data, record, "head"))
		{
			if ((usz)offset + 20 > data.len) return false;
			units = render_be16(data, (usz)offset + 18);
			found_head = true;
		}
		else if (render_tag_equals(data, record, "hhea"))
		{
			if ((usz)offset + 12 > data.len) return false;
			ascender = render_be16_signed(data, (usz)offset + 4);
			descender = render_be16_signed(data, (usz)offset + 6);
			line_gap = render_be16_signed(data, (usz)offset + 8);
			found_hhea = true;
		}
	}
	if (!found_head || !found_hhea) return false;
	if (units == 0) units = 1000;
	*out = {
		.ascender = (float)ascender,
		.descender = (float)descender,
		.line_gap = (float)line_gap,
		.units_per_em = (float)units,
	};
	return true;
}

fn void render_font_slot_release(RenderFontSlot* slot, bool destroy_textures)
{
	if (slot == null || !slot.in_use) return;
	usz atlas_bytes = render_font_slot_atlas_bytes(slot);
	if (g_render_text_atlas_used >= atlas_bytes)
	{
		g_render_text_atlas_used -= atlas_bytes;
	}
	else
	{
		g_render_text_atlas_used = 0;
	}
	if (destroy_textures && g_render.initialized && !g_render.in_frame)
	{
		for (sz i = 0; i < slot.pages.len(); i++)
		{
			RenderFontPage* page = slot.pages.get_ref(i);
			if (page.texture != 0) (void)render_texture_destroy(page.texture);
		}
	}
	for (sz i = 0; i < slot.pages.len(); i++)
	{
		RenderFontPage* page = slot.pages.get_ref(i);
		if (page.pixels.ptr != null) alloc::free(mem, page.pixels.ptr);
		page.shelves.free();
	}
	slot.pages.free();
	slot.glyphs.free();
	slot.coverage.free();
	render_raster_font_free(&slot.raster);
	*slot = { };
}

fn void render_fonts_shutdown()
{
	for (int i = 0; i < RENDER_MAX_FONTS; i++)
	{
		if (g_render_fonts[i].in_use)
		{
			render_font_slot_release(&g_render_fonts[i], true);
		}
		else
		{
			g_render_fonts[i] = { };
		}
	}
	g_render_text_atlas_used = 0;
	g_render_text_atlas_budget = RENDER_TEXT_ATLAS_BUDGET_BYTES;
}

fn RenderFontSlot* render_font_lookup_slot(RenderFont font)
{
	if (!g_render.initialized || font == 0) return null;
	if (!render_resource_handle_valid(font, RENDER_HANDLE_KIND_FONT)) return null;
	uint index = render_handle_index(font);
	if (index >= (uint)RENDER_MAX_FONTS) return null;
	RenderFontSlot* slot = &g_render_fonts[index];
	if (!slot.in_use || slot.generation != render_handle_generation(font)) return null;
	return slot;
}

fn RenderFontSlot* render_font_handle_slot(RenderFont font, RenderError* error)
{
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return null;
	}
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_HANDLE, "invalid, stale, or foreign font handle");
		return null;
	}
	return slot;
}

fn RenderFont render_font_load(RenderFontDesc desc, RenderError* error)
{
	render_error_clear(error);
	if (!g_render.initialized)
	{
		render_error_set(error, RenderErrorKind.NOT_INITIALIZED, "renderer is not initialized");
		return 0;
	}
	if (g_render.in_frame)
	{
		render_error_set(error, RenderErrorKind.FRAME_ACTIVE, "cannot create a font while a frame is active");
		return 0;
	}
	int default_px = desc.default_pixel_size;
	if (default_px == 0) default_px = RENDER_TEXT_DEFAULT_PIXEL_SIZE;
	if (default_px < 0 || default_px > RENDER_TEXT_MAX_PIXEL_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font default pixel size is out of range");
		return 0;
	}
	int page_width = desc.atlas_page_size;
	if (page_width == 0) page_width = RENDER_TEXT_DEFAULT_ATLAS_PAGE;
	int page_height = desc.atlas_page_height;
	if (page_height == 0) page_height = page_width;
	if (page_width < RENDER_TEXT_MIN_ATLAS_PAGE_SIZE || page_height < RENDER_TEXT_MIN_ATLAS_PAGE_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font atlas page size is too small");
		return 0;
	}
	if (page_width > RENDER_TEXT_MAX_ATLAS_PAGE_SIZE || page_height > RENDER_TEXT_MAX_ATLAS_PAGE_SIZE)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "font atlas page size exceeds the configured limit");
		return 0;
	}
	RenderCapabilities caps = render_device_info().capabilities;
	if (caps.max_texture_size > 0 && (page_width > caps.max_texture_size || page_height > caps.max_texture_size))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "font atlas page size exceeds the device texture limit");
		return 0;
	}
	int max_pages = desc.max_pages;
	if (max_pages == 0) max_pages = RENDER_TEXT_DEFAULT_MAX_PAGES;
	if (max_pages < 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font atlas page limit is invalid");
		return 0;
	}
	if (max_pages > RENDER_TEXT_MAX_PAGES)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "font atlas page limit exceeds the configured maximum");
		return 0;
	}
	int atlas_padding = desc.atlas_padding;
	if (atlas_padding <= 0) atlas_padding = RENDER_TEXT_ATLAS_PADDING;
	if (atlas_padding > RENDER_TEXT_MAX_ATLAS_PAGE_SIZE || atlas_padding * 2 >= page_width
		|| atlas_padding * 2 >= page_height)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font atlas padding leaves no usable page");
		return 0;
	}
	int max_glyphs = desc.max_glyphs;
	if (max_glyphs == 0) max_glyphs = RENDER_TEXT_DEFAULT_MAX_GLYPHS;
	if (max_glyphs < 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font glyph cache limit is invalid");
		return 0;
	}
	if (max_glyphs > RENDER_TEXT_MAX_GLYPHS)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "font glyph cache limit exceeds the configured maximum");
		return 0;
	}
	RenderRasterFont raster;
	if (!render_raster_font_load(desc.path, desc.bold, &raster, error)) return 0;
	RenderFontFaceMetrics face;
	if (!render_font_parse_metrics(raster.data, &face))
	{
		render_raster_font_free(&raster);
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font file is not a valid TrueType/OpenType font");
		return 0;
	}
	for (uint i = 0; i < (uint)RENDER_MAX_FONTS; i++)
	{
		RenderFontSlot* slot = &g_render_fonts[i];
		if (slot.in_use) continue;
		*slot = { };
		slot.pages.init(mem);
		slot.glyphs.init(mem);
		slot.coverage.init(mem);
		slot.raster = raster;
		slot.face = face;
		slot.default_pixel_size = default_px;
		slot.atlas_page_size = page_width;
		slot.atlas_page_height = page_height;
		slot.atlas_padding = atlas_padding;
		slot.max_pages = max_pages;
		slot.max_glyphs = max_glyphs;
		slot.generation = render_next_resource_generation();
		slot.in_use = true;
		return render_handle_make(RENDER_HANDLE_KIND_FONT, render_backend_tag(g_render.kind), slot.generation, i);
	}
	render_raster_font_free(&raster);
	render_error_set(error, RenderErrorKind.LIMIT, "font table is full");
	return 0;
}

fn bool render_font_destroy(RenderFont font)
{
	if (!g_render.initialized || font == 0) return false;
	if (g_render.in_frame) return false;
	RenderFontSlot* slot = render_font_lookup_slot(font);
	if (slot == null) return false;
	render_font_slot_release(slot, true);
	return true;
}

fn bool render_font_coverage_present(RenderFontSlot* slot, int codepoint)
{
	if (slot == null) return false;
	if (codepoint < 0 || codepoint > 0x10FFFF) return false;
	for (sz i = 0; i < slot.coverage.len(); i++)
	{
		RenderCoverageEntry entry = slot.coverage.get(i);
		if (entry.codepoint == codepoint) return entry.present;
	}
	bool present = render_raster_has_glyph(&slot.raster, codepoint);
	if (slot.coverage.len() >= RENDER_TEXT_MAX_COVERAGE_ENTRIES)
	{
		slot.coverage.remove_at(0);
	}
	slot.coverage.push({ .codepoint = codepoint, .present = present });
	slot.diagnostics.coverage_queries++;
	return present;
}