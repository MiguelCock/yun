module yun::render;

import std::math::geometry;
import std::math::vector;

const int RENDER_TEXT_DEFAULT_PIXEL_SIZE    = 16;
const int RENDER_TEXT_MAX_PIXEL_SIZE        = 512;
const int RENDER_TEXT_MIN_ATLAS_PAGE_SIZE   = 32;
const int RENDER_TEXT_DEFAULT_ATLAS_PAGE    = 512;
const int RENDER_TEXT_MAX_ATLAS_PAGE_SIZE   = 2048;
const int RENDER_TEXT_DEFAULT_MAX_PAGES     = 4;
const int RENDER_TEXT_MAX_PAGES             = 8;
const int RENDER_TEXT_DEFAULT_MAX_GLYPHS    = 2048;
const int RENDER_TEXT_MAX_GLYPHS            = 8192;
const int RENDER_TEXT_LINE_SPACING          = 2;
const int RENDER_TEXT_ATLAS_PADDING         = 1;
const int RENDER_TEXT_TTF_PADDING           = 4;
const int RENDER_TEXT_FALLBACK_CODEPOINT    = 0x3F;
const int RENDER_TEXT_REPLACEMENT_CODEPOINT = 0xFFFD;
const String RENDER_TEXT_BUNDLED_FONT       = "assets/fonts/JetBrainsMono-Regular.ttf";
const String RENDER_TEXT_BUNDLED_BOLD_FONT  = "assets/fonts/JetBrainsMono-Bold.ttf";
const usz RENDER_TEXT_ATLAS_BUDGET_BYTES    = 128 * 1024 * 1024;

struct RenderFontDesc
{
	String path;
	bool bold;
	int default_pixel_size;
	int atlas_page_size;
	int atlas_page_height;
	int max_pages;
	int max_glyphs;
	int atlas_padding;
}

struct RenderFontMetrics
{
	float ascent;
	float descent;
	float line_height;
	float glyph_height;
}

struct RenderGlyph
{
	int codepoint;
	int pixel_size;
	float advance;
	float bearing_x;
	float bearing_y;
	int atlas_page;
	int atlas_x;
	int atlas_y;
	int width;
	int height;
	bool missing;
	bool valid;
}

struct RenderFontAtlasInfo
{
	int page;
	int width;
	int height;
	RenderTexture texture;
	int glyphs;
	ulong generation;
}

struct RenderFontDiagnostics
{
	int pages;
	int max_pages;
	int page_size;
	int cached_glyphs;
	ulong coverage_queries;
	ulong glyph_queries;
	ulong glyph_cache_hits;
	ulong glyph_rasterized;
	ulong missing_glyphs;
	ulong page_allocations;
	ulong page_evictions;
	ulong page_reuses;
	ulong texture_uploads;
	ulong measure_calls;
	ulong text_commands;
	ulong text_glyphs;
	ulong atlas_bytes;
}

struct RenderTextDraw
{
	RenderFont font;
	int pixel_size;
	String text;
	Vec2 position;
	float scale;
	float rotation_radians;
	RenderColor color;
}

struct RenderTextGlyph
{
	RenderFont font;
	RenderTexture texture;
	int font_page;
	ulong page_generation;
	int codepoint;
	int pixel_size;
	bool missing;
	Rect src;
	int texture_width;
	int texture_height;
	float width;
	float height;
	float rotation;
	Vec2[4] corners;
	Rect draw_src;
	Vec2[4] draw_corners;
	float draw_width;
	float draw_height;
}