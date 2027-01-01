module yun::render;

import std::core::mem;
import std::math;

const int RENDER_WORKSPACE_MAX_FONTS    = 16;
const int RENDER_WORKSPACE_MAX_REQUESTS = 16;
const int RENDER_WORKSPACE_WARM_MAX     = 4096;
const int RENDER_WORKSPACE_DEFAULT_PAGE = 1024;
const int RENDER_WORKSPACE_MAX_PAGES    = 2;
const int RENDER_WORKSPACE_MAX_GLYPHS   = 4096;

struct RenderWorkspaceFontFace
{
	String path;
	int pixel_size;
	RenderFont font;
	ulong last_used;
	bool raylib_layout;
	bool active;
}

struct RenderWorkspaceFontRequest
{
	String path;
	int pixel_size;
	int texture_width;
	int texture_height;
	int glyph_padding;
	bool active;
}

struct RenderWorkspaceWarmEntry
{
	int face;
	int codepoint;
}

RenderWorkspaceFontFace[RENDER_WORKSPACE_MAX_FONTS] g_workspace_fonts;
RenderWorkspaceFontRequest[RENDER_WORKSPACE_MAX_REQUESTS] g_workspace_requests;
RenderWorkspaceWarmEntry[RENDER_WORKSPACE_WARM_MAX] g_workspace_warm;
int g_workspace_warm_count;
ulong g_workspace_font_tick;

fn int render_workspace_font_find(String path, int pixel_size)
{
	if (path.len == 0 || pixel_size <= 0) return -1;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		RenderWorkspaceFontFace* face = &g_workspace_fonts[i];
		if (!face.active) continue;
		if (face.pixel_size != pixel_size) continue;
		if (face.path.compare_to(path) == 0) return i;
	}
	return -1;
}

fn int render_workspace_font_find_handle(RenderFont font)
{
	if (font == 0) return -1;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].active && g_workspace_fonts[i].font == font) return i;
	}
	return -1;
}

fn void render_workspace_warm_remove_face(int face_index)
{
	int write = 0;
	for (int i = 0; i < g_workspace_warm_count; i++)
	{
		if (g_workspace_warm[i].face == face_index) continue;
		g_workspace_warm[write] = g_workspace_warm[i];
		write++;
	}
	g_workspace_warm_count = write;
}

fn void render_workspace_font_drop_slot(int index)
{
	RenderWorkspaceFontFace* face = &g_workspace_fonts[index];
	if (!face.active) return;
	render_workspace_warm_remove_face(index);
	for (int r = g_workspace_warm_count - 1; r >= 0; r--)
	{
		if (g_workspace_warm[r].face > index) g_workspace_warm[r].face--;
	}
	if (face.font != 0) (void)render_font_destroy(face.font);
	if (face.path.len > 0) face.path.free(mem);
	*face = { };
}

fn int render_workspace_font_pick_slot()
{
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (!g_workspace_fonts[i].active) return i;
	}
	int slot     = 0;
	ulong oldest = g_workspace_fonts[0].last_used;
	for (int i = 1; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].last_used < oldest)
		{
			oldest = g_workspace_fonts[i].last_used;
			slot = i;
		}
	}
	render_workspace_font_drop_slot(slot);
	return slot;
}

fn bool render_workspace_font_prewarm_ascii(RenderFont font, int pixel_size)
{
	for (int cp = 32; cp <= 126; cp++)
	{
		RenderGlyph glyph;
		RenderError error;
		if (!render_font_glyph_ex(font, pixel_size, cp, &glyph, &error)) return false;
	}
	return true;
}

fn RenderFont render_workspace_font_create(String path, int pixel_size, int texture_width, int texture_height)
{
	bool has_metrics = texture_width >= RENDER_TEXT_MIN_ATLAS_PAGE_SIZE
		&& texture_height >= RENDER_TEXT_MIN_ATLAS_PAGE_SIZE
		&& texture_width <= RENDER_TEXT_MAX_ATLAS_PAGE_SIZE
		&& texture_height <= RENDER_TEXT_MAX_ATLAS_PAGE_SIZE;
	int page_width   = has_metrics ? texture_width : RENDER_WORKSPACE_DEFAULT_PAGE;
	int page_height  = has_metrics ? texture_height : page_width;
	RenderError error;
	RenderFont font = render_font_load(
		{
			.path = path,
			.default_pixel_size = pixel_size,
			.atlas_page_size = page_width,
			.atlas_page_height = page_height,
			.max_pages = RENDER_WORKSPACE_MAX_PAGES,
			.max_glyphs = RENDER_WORKSPACE_MAX_GLYPHS,
			.atlas_padding = RENDER_TEXT_TTF_PADDING,
		},
		&error
	);
	if (font == 0) return 0;
	bool ascii_ok = render_workspace_font_prewarm_ascii(font, pixel_size);
	int slot      = render_workspace_font_pick_slot();
	g_workspace_fonts[slot] = {
		.path = path.copy(mem),
		.pixel_size = pixel_size,
		.font = font,
		.last_used = ++g_workspace_font_tick,
		.raylib_layout = has_metrics && ascii_ok,
		.active = true,
	};
	return font;
}

fn RenderFont render_workspace_font_lookup(String path, int pixel_size)
{
	int index = render_workspace_font_find(path, pixel_size);
	if (index < 0) return 0;
	RenderWorkspaceFontFace* face = &g_workspace_fonts[index];
	if (face.font == 0) return 0;
	face.last_used = ++g_workspace_font_tick;
	return face.font;
}

fn bool render_workspace_font_raylib_layout(RenderFont font)
{
	int index = render_workspace_font_find_handle(font);
	if (index < 0) return false;
	g_workspace_fonts[index].last_used = ++g_workspace_font_tick;
	return g_workspace_fonts[index].raylib_layout;
}

fn void render_workspace_font_request(
	String path,
	int pixel_size,
	int texture_width,
	int texture_height,
	int glyph_padding
)
{
	if (path.len == 0 || pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE) return;
	if (render_workspace_font_find(path, pixel_size) >= 0) return;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_REQUESTS; i++)
	{
		RenderWorkspaceFontRequest* request = &g_workspace_requests[i];
		if (!request.active) continue;
		if (request.pixel_size == pixel_size && request.path.compare_to(path) == 0) return;
	}
	for (int i = 0; i < RENDER_WORKSPACE_MAX_REQUESTS; i++)
	{
		RenderWorkspaceFontRequest* request = &g_workspace_requests[i];
		if (request.active) continue;
		if (glyph_padding != RENDER_TEXT_TTF_PADDING)
		{
			texture_width = 0;
			texture_height = 0;
		}
		*request = {
			.path = path.copy(mem),
			.pixel_size = pixel_size,
			.texture_width = texture_width,
			.texture_height = texture_height,
			.glyph_padding = glyph_padding,
			.active = true,
		};
		return;
	}
}

fn void render_workspace_font_process_requests()
{
	if (!render_initialized() || render_frame_active()) return;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_REQUESTS; i++)
	{
		RenderWorkspaceFontRequest* request = &g_workspace_requests[i];
		if (!request.active) continue;
		String path        = request.path;
		int pixel_size     = request.pixel_size;
		int texture_width  = request.texture_width;
		int texture_height = request.texture_height;
		request.path = "";
		request.active = false;
		if (render_workspace_font_find(path, pixel_size) < 0)
		{
			(void)render_workspace_font_create(path, pixel_size, texture_width, texture_height);
		}
		if (path.len > 0) path.free(mem);
	}
}

fn void render_workspace_fonts_shutdown()
{
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].active) render_workspace_font_drop_slot(i);
	}
	for (int i = 0; i < RENDER_WORKSPACE_MAX_REQUESTS; i++)
	{
		if (g_workspace_requests[i].path.len > 0) g_workspace_requests[i].path.free(mem);
		g_workspace_requests[i] = { };
	}
	g_workspace_warm_count = 0;
	g_workspace_font_tick = 0;
}

fn void render_workspace_warm_add(int face, int codepoint)
{
	if (codepoint < 32 || codepoint == 127) return;
	if (g_workspace_warm_count >= RENDER_WORKSPACE_WARM_MAX) return;
	for (int i = 0; i < g_workspace_warm_count; i++)
	{
		if (g_workspace_warm[i].face == face && g_workspace_warm[i].codepoint == codepoint) return;
	}
	g_workspace_warm[g_workspace_warm_count] = { .face = face, .codepoint = codepoint };
	g_workspace_warm_count++;
}

fn void render_workspace_text_queue_warm(RenderFont font, int pixel_size, String text)
{
	if (font == 0 || pixel_size <= 0 || text.len == 0) return;
	int face = render_workspace_font_find_handle(font);
	if (face < 0 || g_workspace_fonts[face].pixel_size != pixel_size) return;
	usz index = 0;
	while (index < text.len)
	{
		RenderUtf8Step step = render_utf8_next(text, index);
		index += (usz)(step.bytes > 0 ? step.bytes : 1);
		if (step.codepoint > 126) render_workspace_warm_add(face, step.codepoint);
	}
}

fn bool render_workspace_text_prewarm()
{
	if (!render_initialized() || render_frame_active()) return false;
	bool ok = true;
	for (int i = 0; i < g_workspace_warm_count; i++)
	{
		RenderWorkspaceWarmEntry entry = g_workspace_warm[i];
		if (entry.face < 0 || entry.face >= RENDER_WORKSPACE_MAX_FONTS) continue;
		RenderWorkspaceFontFace* face = &g_workspace_fonts[entry.face];
		if (!face.active || face.font == 0) continue;
		RenderGlyph glyph;
		RenderError error;
		if (!render_font_glyph_ex(face.font, face.pixel_size, entry.codepoint, &glyph, &error)) ok = false;
	}
	g_workspace_warm_count = 0;
	return ok;
}