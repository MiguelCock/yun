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
	if (face.font != 0) (void)render_font_destroy(face.font);
	if (face.path.len > 0) face.path.free(mem);
	*face = { };
}

fn int render_workspace_font_pick_slot_index()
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

fn bool render_workspace_font_source_valid(String path)
{
	if (path.len == 0) return false;
	RenderRasterFont raster;
	RenderError error;
	if (!render_raster_font_load(path, false, &raster, &error)) return false;
	RenderFontFaceMetrics face;
	bool valid = render_font_parse_metrics(raster.data, &face);
	render_raster_font_free(&raster);
	return valid;
}

fn RenderFont render_workspace_font_load_configured(String path, int pixel_size, int page_width, int page_height)
{
	RenderError error;
	return render_font_load(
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
}

fn void render_workspace_font_restore_slot(int slot, RenderWorkspaceFontFace* backup, int page_width, int page_height)
{
	RenderFont restored = render_workspace_font_load_configured(
		backup.path,
		backup.pixel_size,
		page_width,
		page_height
	);
	if (restored == 0 || !render_workspace_font_prewarm_ascii(restored, backup.pixel_size))
	{
		if (restored != 0) (void)render_font_destroy(restored);
		if (backup.path.len > 0) backup.path.free(mem);
		*backup = { };
		return;
	}
	g_workspace_fonts[slot] = {
		.path = backup.path,
		.pixel_size = backup.pixel_size,
		.font = restored,
		.last_used = ++g_workspace_font_tick,
		.raylib_layout = backup.raylib_layout,
		.active = true,
	};
	*backup = { };
}

fn RenderFont render_workspace_font_create(String path, int pixel_size, int texture_width, int texture_height)
{
	if (path.len == 0 || pixel_size <= 0 || pixel_size > RENDER_TEXT_MAX_PIXEL_SIZE) return 0;
	int existing = render_workspace_font_find(path, pixel_size);
	if (existing >= 0) return g_workspace_fonts[existing].font;
	if (!render_workspace_font_source_valid(path)) return 0;
	bool has_metrics        = texture_width >= RENDER_TEXT_MIN_ATLAS_PAGE_SIZE
		&& texture_height >= RENDER_TEXT_MIN_ATLAS_PAGE_SIZE
		&& texture_width <= RENDER_TEXT_MAX_ATLAS_PAGE_SIZE
		&& texture_height <= RENDER_TEXT_MAX_ATLAS_PAGE_SIZE;
	int page_width          = has_metrics ? texture_width : RENDER_WORKSPACE_DEFAULT_PAGE;
	int page_height         = has_metrics ? texture_height : page_width;
	RenderCapabilities caps = render_device_info().capabilities;
	if (caps.max_texture_size > 0
		&& (page_width > caps.max_texture_size || page_height > caps.max_texture_size)) return 0;
	int slot                       = render_workspace_font_pick_slot_index();
	RenderWorkspaceFontFace backup = { };
	int backup_page_width          = 0;
	int backup_page_height         = 0;
	if (g_workspace_fonts[slot].active)
	{
		backup = g_workspace_fonts[slot];
		RenderFontSlot* old_slot = render_font_lookup_slot(backup.font);
		if (old_slot != null)
		{
			backup_page_width = old_slot.atlas_page_size;
			backup_page_height = old_slot.atlas_page_height;
		}
		(void)render_font_destroy(backup.font);
		render_workspace_warm_remove_face(slot);
		g_workspace_fonts[slot] = { };
	}
	RenderFont font = render_workspace_font_load_configured(path, pixel_size, page_width, page_height);
	if (font == 0 || !render_workspace_font_prewarm_ascii(font, pixel_size))
	{
		if (font != 0) (void)render_font_destroy(font);
		if (backup.active) render_workspace_font_restore_slot(slot, &backup, backup_page_width, backup_page_height);
		return 0;
	}
	if (backup.path.len > 0) backup.path.free(mem);
	g_workspace_fonts[slot] = {
		.path = path.copy(mem),
		.pixel_size = pixel_size,
		.font = font,
		.last_used = ++g_workspace_font_tick,
		.raylib_layout = has_metrics,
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
	if (glyph_padding != RENDER_TEXT_TTF_PADDING) return;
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
		*request = {
			.path = path.copy(mem),
			.pixel_size = pixel_size,
			.texture_width = texture_width,
			.texture_height = texture_height,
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
		render_workspace_warm_add(face, step.codepoint);
	}
}

fn bool render_workspace_text_prewarm()
{
	if (!render_initialized() || render_frame_active()) return false;
	bool ok   = true;
	int write = 0;
	for (int i = 0; i < g_workspace_warm_count; i++)
	{
		RenderWorkspaceWarmEntry entry = g_workspace_warm[i];
		if (entry.face < 0 || entry.face >= RENDER_WORKSPACE_MAX_FONTS) continue;
		RenderWorkspaceFontFace* face = &g_workspace_fonts[entry.face];
		if (!face.active || face.font == 0) continue;
		RenderGlyph glyph;
		RenderError error;
		if (!render_font_glyph_ex(face.font, face.pixel_size, entry.codepoint, &glyph, &error))
		{
			ok = false;
			g_workspace_warm[write] = entry;
			write++;
		}
	}
	g_workspace_warm_count = write;
	return ok;
}

fn int render_workspace_font_active_count()
{
	int count = 0;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].active) count++;
	}
	return count;
}

fn int render_workspace_font_warm_pending()
{
	return g_workspace_warm_count;
}