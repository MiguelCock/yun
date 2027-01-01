module yun::render;

import std::core::mem;
import std::math;

const int RENDER_WORKSPACE_MAX_FONTS = 8;
const int RENDER_WORKSPACE_WARM_MAX  = 4096;
const int RENDER_WORKSPACE_SIZE_MAX  = 64;

struct RenderWorkspaceFontFace
{
	String path;
	bool bold;
	RenderFont font;
	ulong last_used;
	bool active;
}

struct RenderWorkspaceWarmEntry
{
	int face;
	int pixel_size;
	int codepoint;
}

struct RenderWorkspaceWarmSize
{
	int face;
	int pixel_size;
}

RenderWorkspaceFontFace[RENDER_WORKSPACE_MAX_FONTS] g_workspace_fonts;
RenderWorkspaceWarmEntry[RENDER_WORKSPACE_WARM_MAX] g_workspace_warm;
RenderWorkspaceWarmSize[RENDER_WORKSPACE_SIZE_MAX] g_workspace_warm_sizes;
int g_workspace_font_count;
int g_workspace_warm_count;
int g_workspace_warm_size_count;
ulong g_workspace_font_tick;

fn int render_workspace_font_find(String path, bool bold)
{
	if (path.len == 0) return -1;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		RenderWorkspaceFontFace* face = &g_workspace_fonts[i];
		if (!face.active) continue;
		if (face.bold != bold) continue;
		if (face.path.compare_to(path) == 0) return i;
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
	write = 0;
	for (int i = 0; i < g_workspace_warm_size_count; i++)
	{
		if (g_workspace_warm_sizes[i].face == face_index) continue;
		g_workspace_warm_sizes[write] = g_workspace_warm_sizes[i];
		write++;
	}
	g_workspace_warm_size_count = write;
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

fn RenderFont render_workspace_font_lookup(String path, bool bold)
{
	int index = render_workspace_font_find(path, bold);
	if (index < 0) return 0;
	RenderWorkspaceFontFace* face = &g_workspace_fonts[index];
	if (face.font == 0) return 0;
	face.last_used = ++g_workspace_font_tick;
	return face.font;
}

fn RenderFont render_workspace_font_preload(String path, bool bold)
{
	if (path.len == 0) return 0;
	int existing = render_workspace_font_find(path, bold);
	if (existing >= 0)
	{
		RenderWorkspaceFontFace* face = &g_workspace_fonts[existing];
		face.last_used = ++g_workspace_font_tick;
		return face.font;
	}
	if (!render_initialized() || render_frame_active()) return 0;
	int slot = -1;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (!g_workspace_fonts[i].active)
		{
			slot = i;
			break;
		}
	}
	if (slot < 0)
	{
		ulong oldest = g_workspace_fonts[0].last_used;
		slot = 0;
		for (int i = 1; i < RENDER_WORKSPACE_MAX_FONTS; i++)
		{
			if (g_workspace_fonts[i].last_used < oldest)
			{
				oldest = g_workspace_fonts[i].last_used;
				slot = i;
			}
		}
		render_workspace_font_drop_slot(slot);
	}
	RenderError error;
	RenderFont font = render_font_load(
		{
			.path = path,
			.bold = bold,
			.default_pixel_size = 16,
			.atlas_page_size = 1024,
			.max_pages = 4,
			.max_glyphs = 4096,
			.atlas_padding = RENDER_TEXT_TTF_PADDING,
		},
		&error
	);
	if (font == 0) return 0;
	g_workspace_fonts[slot] = {
		.path = path.copy(mem),
		.bold = bold,
		.font = font,
		.last_used = ++g_workspace_font_tick,
		.active = true,
	};
	if (slot + 1 > g_workspace_font_count) g_workspace_font_count = slot + 1;
	return font;
}

fn void render_workspace_fonts_shutdown()
{
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].active) render_workspace_font_drop_slot(i);
	}
	g_workspace_font_count = 0;
	g_workspace_warm_count = 0;
	g_workspace_warm_size_count = 0;
	g_workspace_font_tick = 0;
}

fn void render_workspace_warm_add(int face, int pixel_size, int codepoint)
{
	if (codepoint < 32) return;
	if (g_workspace_warm_count >= RENDER_WORKSPACE_WARM_MAX) return;
	for (int i = 0; i < g_workspace_warm_count; i++)
	{
		if (g_workspace_warm[i].face == face && g_workspace_warm[i].pixel_size == pixel_size
			&& g_workspace_warm[i].codepoint == codepoint) return;
	}
	g_workspace_warm[g_workspace_warm_count] = {
		.face = face,
		.pixel_size = pixel_size,
		.codepoint = codepoint,
	};
	g_workspace_warm_count++;
}

fn void render_workspace_text_queue_warm(RenderFont font, int pixel_size, String text)
{
	if (font == 0 || pixel_size <= 0 || text.len == 0) return;
	int face = -1;
	for (int i = 0; i < RENDER_WORKSPACE_MAX_FONTS; i++)
	{
		if (g_workspace_fonts[i].active && g_workspace_fonts[i].font == font)
		{
			face = i;
			break;
		}
	}
	if (face < 0) return;
	bool known_size = false;
	for (int i = 0; i < g_workspace_warm_size_count; i++)
	{
		if (g_workspace_warm_sizes[i].face == face && g_workspace_warm_sizes[i].pixel_size == pixel_size)
		{
			known_size = true;
			break;
		}
	}
	if (!known_size && g_workspace_warm_size_count < RENDER_WORKSPACE_SIZE_MAX)
	{
		g_workspace_warm_sizes[g_workspace_warm_size_count] = { .face = face, .pixel_size = pixel_size };
		g_workspace_warm_size_count++;
		for (int cp = 32; cp <= 126; cp++) render_workspace_warm_add(face, pixel_size, cp);
	}
	usz index = 0;
	while (index < text.len)
	{
		RenderUtf8Step step = render_utf8_next(text, index);
		index += (usz)(step.bytes > 0 ? step.bytes : 1);
		if (step.codepoint >= 127) render_workspace_warm_add(face, pixel_size, step.codepoint);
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
		if (!render_font_glyph_ex(face.font, entry.pixel_size, entry.codepoint, &glyph, &error))
		{
			ok = false;
		}
	}
	g_workspace_warm_count = 0;
	g_workspace_warm_size_count = 0;
	return ok;
}