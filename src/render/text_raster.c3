module yun::render;

import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::io::file;

struct RenderRasterFont
{
	char[] data;
}

struct RenderRasterGlyph
{
	int codepoint;
	int advance;
	int offset_x;
	int offset_y;
	int width;
	int height;
	char[] coverage;
	bool present;
}

fn bool render_raster_font_load(String path, bool bold, RenderRasterFont* out, RenderError* error)
{
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "raster font output is required");
		return false;
	}
	*out = { };
	String candidate = path;
	if (candidate.len == 0)
	{
		candidate = bold ? RENDER_TEXT_BUNDLED_BOLD_FONT : RENDER_TEXT_BUNDLED_FONT;
	}
	if (file::exists(candidate))
	{
		char[]? loaded = file::load(mem, candidate);
		if (catch err = loaded)
		{
			render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font file could not be loaded");
			return false;
		}
		out.data = loaded;
		return true;
	}
	@pool()
	{
		String exe = rl::get_application_directory().str_view();
		if (exe.len > 0)
		{
			String joined = string::format(tmem, "%s%s", exe, candidate);
			if (file::exists(joined))
			{
				char[]? loaded = file::load(mem, joined);
				if (catch err = loaded)
				{
					render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font file could not be loaded");
					return false;
				}
				out.data = loaded;
				return true;
			}
		}
	};
	render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font file could not be loaded");
	return false;
}

fn void render_raster_font_free(RenderRasterFont* raster)
{
	if (raster == null) return;
	if (raster.data.ptr != null) alloc::free(mem, raster.data.ptr);
	*raster = { };
}

fn void render_raster_glyph_free(RenderRasterGlyph* glyph)
{
	if (glyph == null) return;
	if (glyph.coverage.ptr != null) alloc::free(mem, glyph.coverage.ptr);
	glyph.coverage = { };
}

fn bool render_raster_glyph(
	RenderRasterFont* raster,
	int pixel_size,
	int codepoint,
	RenderRasterGlyph* out,
	RenderError* error
)
{
	if (out == null)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "glyph output is required");
		return false;
	}
	*out = { .codepoint = codepoint };
	if (raster == null || raster.data.ptr == null || raster.data.len == 0)
	{
		render_error_set(error, RenderErrorKind.INVALID_ARGUMENT, "font data is unavailable");
		return false;
	}
	int[1] cps = { codepoint };
	int count  = 0;
	rl::RLGlyphInfo* glyphs = rl::load_font_data(
		raster.data.ptr,
		(int)raster.data.len,
		pixel_size,
		&cps[0],
		1,
		rl::RLFontType.DEFAULT,
		&count
	);
	if (glyphs == null || count <= 0)
	{
		if (glyphs != null) rl::unload_font_data(glyphs, count);
		return true;
	}
	rl::RLGlyphInfo glyph = glyphs[0];
	out.present = true;
	out.codepoint = glyph.value;
	out.advance = glyph.advance_x;
	out.offset_x = glyph.offset_x[0];
	out.offset_y = glyph.offset_x[1];
	out.width = glyph.image.width;
	out.height = glyph.image.height;
	if (glyph.image.data != null && out.width > 0 && out.height > 0)
	{
		usz length = (usz)out.width * (usz)out.height;
		out.coverage = alloc::alloc_array(mem, char, (sz)length);
		mem::copy(out.coverage.ptr, glyph.image.data, (sz)length);
	}
	rl::unload_font_data(glyphs, count);
	return true;
}

fn bool render_raster_has_glyph(RenderRasterFont* raster, int codepoint)
{
	if (raster == null || raster.data.ptr == null || raster.data.len == 0) return false;
	int[1] cps = { codepoint };
	int count  = 0;
	rl::RLGlyphInfo* glyphs = rl::load_font_data(
		raster.data.ptr,
		(int)raster.data.len,
		8,
		&cps[0],
		1,
		rl::RLFontType.DEFAULT,
		&count
	);
	bool present = glyphs != null && count > 0;
	if (glyphs != null) rl::unload_font_data(glyphs, count);
	return present;
}