module yun::render;

import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;

fn bool render_atlas_page_plan(
	RenderFontPage* page,
	int width,
	int height,
	int* out_shelf,
	int* out_x,
	int* out_y,
	int* out_new_y
)
{
	int pad     = page.padding > 0 ? page.padding : RENDER_TEXT_ATLAS_PADDING;
	int spacing = pad > RENDER_TEXT_ATLAS_PADDING ? pad * 2 : pad;
	for (sz i = 0; i < page.shelves.len(); i++)
	{
		RenderAtlasShelf shelf = page.shelves.get(i);
		if (height <= shelf.height && shelf.cursor_x + width <= page.size - pad)
		{
			*out_shelf = (int)i;
			*out_x = shelf.cursor_x;
			*out_y = shelf.y;
			*out_new_y = 0;
			return true;
		}
	}
	int next_y = pad;
	if (page.shelves.len() > 0)
	{
		RenderAtlasShelf last = page.shelves.get(page.shelves.len() - 1);
		next_y = last.y + last.height + spacing;
	}
	if (next_y + height > page.size - pad) return false;
	*out_shelf = -1;
	*out_x = pad;
	*out_y = next_y;
	*out_new_y = next_y;
	return true;
}

fn void render_atlas_page_commit(RenderFontPage* page, int shelf_index, int x, int height, int width, int new_y)
{
	int pad     = page.padding > 0 ? page.padding : RENDER_TEXT_ATLAS_PADDING;
	int spacing = pad > RENDER_TEXT_ATLAS_PADDING ? pad * 2 : pad;
	if (shelf_index >= 0)
	{
		RenderAtlasShelf* shelf = page.shelves.get_ref(shelf_index);
		shelf.cursor_x = x + width + spacing;
		return;
	}
	page.shelves.push(
		{
			.y = new_y,
			.height = height,
			.cursor_x = x + width + spacing,
		}
	);
}

fn bool render_font_page_create(RenderFontSlot* slot, RenderError* error)
{
	int size         = slot.atlas_page_size;
	usz page_bytes   = render_font_page_bytes(size);
	usz needed_bytes = page_bytes * 2;
	if (g_render_text_atlas_used > g_render_text_atlas_budget
		|| needed_bytes > g_render_text_atlas_budget - g_render_text_atlas_used)
	{
		render_error_set(error, RenderErrorKind.LIMIT, "font atlas memory budget exceeded");
		return false;
	}
	RenderTexture texture = render_texture_create(
		{
			.width = size,
			.height = size,
			.format = RenderPixelFormat.RGBA8,
			.filter_linear = false,
			.clamp_to_edge = true,
			.mip_levels = 1,
			.usage = RENDER_TEXTURE_USAGE_DEFAULT,
		},
		error
	);
	if (texture == 0) return false;
	char[] pixels = alloc::alloc_array(mem, char, (sz)page_bytes);
	mem::set(pixels.ptr, 0, (sz)page_bytes);
	RenderFontPage page = {
		.texture = texture,
		.size = size,
		.padding = slot.atlas_padding,
		.pixels = pixels,
		.generation = 1,
		.last_used = ++slot.tick,
	};
	page.shelves.init(mem, 16);
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = size,
		.height = size,
		.pixels = pixels.ptr,
		.row_stride = (usz)size * 4,
	};
	if (!render_texture_upload(texture, upload, error))
	{
		(void)render_texture_destroy(texture);
		alloc::free(mem, pixels.ptr);
		page.shelves.free();
		return false;
	}
	slot.pages.push(page);
	g_render_text_atlas_used += needed_bytes;
	slot.diagnostics.page_allocations++;
	slot.diagnostics.texture_uploads++;
	return true;
}

fn bool render_font_page_reset(RenderFontSlot* slot, RenderFontPage* page, RenderError* error)
{
	usz bytes    = render_font_page_bytes(page.size);
	char[] zeros = alloc::alloc_array(mem, char, (sz)bytes);
	mem::set(zeros.ptr, 0, (sz)bytes);
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = page.size,
		.height = page.size,
		.pixels = zeros.ptr,
		.row_stride = (usz)page.size * 4,
	};
	bool uploaded = render_texture_upload(page.texture, upload, error);
	alloc::free(mem, zeros.ptr);
	if (!uploaded) return false;
	mem::set(page.pixels.ptr, 0, (sz)bytes);
	page.shelves.clear();
	page.glyph_count = 0;
	page.generation++;
	if (page.generation == 0) page.generation = 1;
	page.last_used = ++slot.tick;
	slot.diagnostics.texture_uploads++;
	return true;
}

fn void render_font_remove_page_entries(RenderFontSlot* slot, int page_index)
{
	for (sz i = slot.glyphs.len(); i > 0; i--)
	{
		RenderGlyphCacheEntry entry = slot.glyphs.get(i - 1);
		if (entry.page == page_index) slot.glyphs.remove_at(i - 1);
	}
}

fn void render_font_evict_oldest_glyph(RenderFontSlot* slot)
{
	if (slot.glyphs.len() == 0) return;
	sz oldest         = 0;
	ulong oldest_tick = slot.glyphs.get(0).last_used;
	for (sz i = 1; i < slot.glyphs.len(); i++)
	{
		ulong tick = slot.glyphs.get(i).last_used;
		if (tick < oldest_tick)
		{
			oldest_tick = tick;
			oldest = i;
		}
	}
	slot.glyphs.remove_at(oldest);
}

fn int render_font_pick_lru_page(RenderFontSlot* slot)
{
	int chosen   = 0;
	ulong oldest = slot.pages.get(0).last_used;
	for (sz i = 1; i < slot.pages.len(); i++)
	{
		ulong tick = slot.pages.get(i).last_used;
		if (tick < oldest)
		{
			oldest = tick;
			chosen = (int)i;
		}
	}
	return chosen;
}

fn void render_font_zero_glyph_pixels(RenderFontPage* page, int x, int y, int width, int height)
{
	for (int row = 0; row < height; row++)
	{
		usz offset = ((usz)(y + row) * (usz)page.size + (usz)x) * 4;
		mem::set(page.pixels.ptr + offset, 0, (sz)((usz)width * 4));
	}
}

fn bool render_font_place_bitmap(
	RenderFontSlot* slot,
	int width,
	int height,
	char[] coverage,
	RenderError* error,
	int* out_page,
	int* out_x,
	int* out_y,
	ulong* out_generation
)
{
	int usable = slot.atlas_page_size - slot.atlas_padding * 2;
	if (width > usable || height > usable || coverage.len < (usz)(width * height))
	{
		render_error_set(error, RenderErrorKind.LIMIT, "glyph bitmap does not fit in the atlas page");
		return false;
	}
	int page_index  = -1;
	int shelf_index =  0;
	int atlas_x     =  0;
	int atlas_y     =  0;
	int new_y       =  0;
	for (sz i = 0; i < slot.pages.len(); i++)
	{
		if (render_atlas_page_plan(slot.pages.get_ref(i), width, height, &shelf_index, &atlas_x, &atlas_y, &new_y))
		{
			page_index = (int)i;
			break;
		}
	}
	if (page_index < 0)
	{
		if (slot.pages.len() < (sz)slot.max_pages)
		{
			if (!render_font_page_create(slot, error)) return false;
			page_index = (int)slot.pages.len() - 1;
			if (!render_atlas_page_plan(
				slot.pages.get_ref(page_index),
				width,
				height,
				&shelf_index,
				&atlas_x,
				&atlas_y,
				&new_y
			))
			{
				render_error_set(error, RenderErrorKind.LIMIT, "glyph bitmap does not fit in the atlas page");
				return false;
			}
		}
		else
		{
			page_index = render_font_pick_lru_page(slot);
			if (!render_font_page_reset(slot, slot.pages.get_ref(page_index), error)) return false;
			render_font_remove_page_entries(slot, page_index);
			slot.diagnostics.page_evictions++;
			slot.diagnostics.page_reuses++;
			if (!render_atlas_page_plan(
				slot.pages.get_ref(page_index),
				width,
				height,
				&shelf_index,
				&atlas_x,
				&atlas_y,
				&new_y
			))
			{
				render_error_set(error, RenderErrorKind.LIMIT, "glyph bitmap does not fit in the atlas page");
				return false;
			}
		}
	}
	RenderFontPage* page = slot.pages.get_ref(page_index);
	for (int row = 0; row < height; row++)
	{
		for (int col = 0; col < width; col++)
		{
			usz offset = ((usz)(atlas_y + row) * (usz)page.size + (usz)(atlas_x + col)) * 4;
			page.pixels[offset] = (char)255;
			page.pixels[offset + 1] = (char)255;
			page.pixels[offset + 2] = (char)255;
			page.pixels[offset + 3] = coverage[(usz)row * (usz)width + (usz)col];
		}
	}
	usz start = ((usz)atlas_y * (usz)page.size + (usz)atlas_x) * 4;
	RenderTextureUpload upload = {
		.x = atlas_x,
		.y = atlas_y,
		.width = width,
		.height = height,
		.pixels = page.pixels.ptr + start,
		.row_stride = (usz)page.size * 4,
	};
	if (!render_texture_upload(page.texture, upload, error))
	{
		render_font_zero_glyph_pixels(page, atlas_x, atlas_y, width, height);
		return false;
	}
	render_atlas_page_commit(page, shelf_index, atlas_x, height, width, new_y);
	page.glyph_count++;
	page.last_used = ++slot.tick;
	slot.diagnostics.texture_uploads++;
	*out_page = page_index;
	*out_x = atlas_x;
	*out_y = atlas_y;
	*out_generation = page.generation;
	return true;
}

fn void render_font_fill_glyph_from_entry(
	RenderGlyphCacheEntry entry,
	int requested_codepoint,
	int pixel_size,
	bool missing,
	RenderGlyph* out
)
{
	*out = {
		.codepoint = requested_codepoint,
		.pixel_size = pixel_size,
		.advance = (float)entry.advance,
		.bearing_x = (float)entry.bearing_x,
		.bearing_y = (float)entry.bearing_y,
		.atlas_page = entry.page,
		.atlas_x = entry.atlas_x,
		.atlas_y = entry.atlas_y,
		.width = entry.width,
		.height = entry.height,
		.missing = missing,
		.valid = true,
	};
}

fn bool render_font_resolve_glyph(
	RenderFontSlot* slot,
	int pixel_size,
	int codepoint,
	RenderGlyph* out,
	RenderError* error
)
{
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glyph output is required");
		return false;
	}
	pixel_size = render_font_resolve_pixel_size(slot, pixel_size);
	*out = { .codepoint = codepoint, .pixel_size = pixel_size };
	if (pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font pixel size is out of range");
		return false;
	}
	slot.diagnostics.glyph_queries++;
	int resolved  = codepoint;
	bool missing  = false;
	bool valid_cp = codepoint >= 0 && codepoint <= 0x10FFFF;
	if (!valid_cp || !render_font_coverage_present(slot, codepoint))
	{
		missing = true;
		if (codepoint != RENDER_TEXT_FALLBACK_CODEPOINT && render_font_coverage_present(
			slot,
			RENDER_TEXT_FALLBACK_CODEPOINT
		))
		{
			resolved = RENDER_TEXT_FALLBACK_CODEPOINT;
		}
		else
		{
			resolved = -1;
		}
	}
	if (resolved < 0)
	{
		out.missing = true;
		out.valid = true;
		slot.diagnostics.missing_glyphs++;
		return true;
	}
	for (sz i = 0; i < slot.glyphs.len(); i++)
	{
		RenderGlyphCacheEntry entry = slot.glyphs.get(i);
		if (entry.pixel_size != pixel_size || entry.codepoint != resolved) continue;
		ulong tick = ++slot.tick;
		slot.glyphs.get_ref(i).last_used = tick;
		if (entry.page >= 0 && entry.page < (int)slot.pages.len())
		{
			slot.pages.get_ref(entry.page).last_used = tick;
		}
		slot.diagnostics.glyph_cache_hits++;
		if (missing) slot.diagnostics.missing_glyphs++;
		render_font_fill_glyph_from_entry(entry, codepoint, pixel_size, missing, out);
		return true;
	}
	RenderRasterGlyph raster;
	if (!render_raster_glyph(&slot.raster, pixel_size, resolved, &raster, error)) return false;
	bool has_bitmap = raster.present && raster.width > 0 && raster.height > 0 && raster.coverage.ptr != null;
	bool nonzero    = false;
	if (has_bitmap)
	{
		for (usz i = 0; i < raster.coverage.len; i++)
		{
			if (raster.coverage[i] != 0)
			{
				nonzero = true;
				break;
			}
		}
	}
	int page    = -1;
	int atlas_x =  0;
	int atlas_y =  0;
	if (nonzero)
	{
		ulong generation;
		if (!render_font_place_bitmap(
			slot,
			raster.width,
			raster.height,
			raster.coverage,
			error,
			&page,
			&atlas_x,
			&atlas_y,
			&generation
		))
		{
			render_raster_glyph_free(&raster);
			return false;
		}
	}
	RenderGlyphCacheEntry entry = {
		.pixel_size = pixel_size,
		.codepoint = resolved,
		.advance = raster.present ? raster.advance : 0,
		.bearing_x = raster.present ? raster.offset_x : 0,
		.bearing_y = raster.present ? raster.offset_y : 0,
		.width = raster.present ? raster.width : 0,
		.height = raster.present ? raster.height : 0,
		.page = page,
		.atlas_x = atlas_x,
		.atlas_y = atlas_y,
		.last_used = ++slot.tick,
	};
	bool raster_present = raster.present;
	render_raster_glyph_free(&raster);
	if ((int)slot.glyphs.len() >= slot.max_glyphs) render_font_evict_oldest_glyph(slot);
	slot.glyphs.push(entry);
	if (raster_present) slot.diagnostics.glyph_rasterized++;
	if (missing) slot.diagnostics.missing_glyphs++;
	render_font_fill_glyph_from_entry(entry, codepoint, pixel_size, missing, out);
	if (!raster_present && !missing) out.missing = true;
	return true;
}

fn bool render_font_glyph_ex(RenderFont font, int pixel_size, int codepoint, RenderGlyph* out, RenderError* error)
{
	render_error_clear(error);
	RenderFontSlot* slot = render_font_handle_slot(font, error);
	if (slot == null) return false;
	return render_font_resolve_glyph(slot, pixel_size, codepoint, out, error);
}

fn RenderGlyph render_font_glyph(RenderFont font, int pixel_size, int codepoint)
{
	RenderGlyph glyph;
	RenderError error;
	if (!render_font_glyph_ex(font, pixel_size, codepoint, &glyph, &error)) return { };
	return glyph;
}