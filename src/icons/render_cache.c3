module yun::icons;

import raylib6::rl;
import std::core::mem;
import std::io::file;
import std::math::geometry;
import yun::image;
import yun::render;

const int MAX_RENDER_ICONS          = 64;
const int MAX_PENDING_ICON_DESTROYS = 1024;

struct RenderIconEntry
{
	String group;
	String name;
	RenderTexture texture;
	int width;
	int height;
	ulong last_used;
	bool active;
}

RenderIconEntry[MAX_RENDER_ICONS] g_render_icons;
RenderTexture[MAX_PENDING_ICON_DESTROYS] g_pending_icon_destroys;
int g_pending_icon_destroy_count;
ulong g_render_icon_tick;
int g_render_icon_generation;

fn RenderIconEntry* render_icon_find(String group, String name)
{
	for (int i = 0; i < MAX_RENDER_ICONS; i++)
	{
		RenderIconEntry* entry = &g_render_icons[i];
		if (!entry.active) continue;
		if (entry.group.compare_to(group) != 0) continue;
		if (entry.name.compare_to(name) != 0) continue;
		return entry;
	}
	return null;
}

fn void render_icon_destroy_or_defer(RenderTexture texture)
{
	if (texture == 0) return;
	if (!render::render_frame_active())
	{
		(void)render::render_texture_destroy(texture);
		return;
	}
	if (g_pending_icon_destroy_count < MAX_PENDING_ICON_DESTROYS)
	{
		g_pending_icon_destroys[g_pending_icon_destroy_count++] = texture;
	}
}

fn void render_icon_cache_flush_pending()
{
	if (render::render_frame_active()) return;
	for (int i = 0; i < g_pending_icon_destroy_count; i++)
	{
		if (g_pending_icon_destroys[i] != 0) (void)render::render_texture_destroy(g_pending_icon_destroys[i]);
		g_pending_icon_destroys[i] = 0;
	}
	g_pending_icon_destroy_count = 0;
}

fn void render_icon_drop_entry(RenderIconEntry* entry)
{
	if (!entry.active) return;
	render_icon_destroy_or_defer(entry.texture);
	if (entry.group.len > 0) entry.group.free(mem);
	if (entry.name.len > 0) entry.name.free(mem);
	*entry = { };
}

fn int workspace_icon_stamp()
{
	return (int)g_file_theme * 100000 + g_render_icon_generation;
}

fn void render_icon_cache_clear_group(String group)
{
	g_render_icon_generation++;
	for (int i = 0; i < MAX_RENDER_ICONS; i++)
	{
		RenderIconEntry* entry = &g_render_icons[i];
		if (!entry.active || entry.group.compare_to(group) != 0) continue;
		render_icon_drop_entry(entry);
	}
	render_icon_cache_flush_pending();
}

fn void render_icon_cache_shutdown()
{
	for (int i = 0; i < MAX_RENDER_ICONS; i++)
	{
		if (g_render_icons[i].active) render_icon_drop_entry(&g_render_icons[i]);
	}
	render_icon_cache_flush_pending();
	g_render_icon_tick = 0;
}

fn bool render_icon_find_path(String group, String name, String* out_path)
{
	@pool()
	{
		if (g_override_dir.len > 0)
		{
			String override_path = string::format(tmem, "%s/%s/%s.png", g_override_dir, group, name);
			if (file::exists(override_path))
			{
				*out_path = override_path.copy(mem);
				return true;
			}
		}
		String asset_path = string::format(tmem, "assets/icons/%s/%s.png", group, name);
		if (file::exists(asset_path))
		{
			*out_path = asset_path.copy(mem);
			return true;
		}
		String exe = rl::get_application_directory().str_view();
		if (exe.len > 0)
		{
			String exe_path = string::format(tmem, "%sassets/icons/%s/%s.png", exe, group, name);
			if (file::exists(exe_path))
			{
				*out_path = exe_path.copy(mem);
				return true;
			}
		}
	};
	return false;
}

fn bool render_icon_prepare(String group, String name)
{
	if (group.len == 0 || name.len == 0) return false;
	if (!render::render_initialized() || render::render_frame_active()) return false;
	render_icon_cache_flush_pending();
	if (render_icon_find(group, name) != null) return true;
	String path;
	if (!render_icon_find_path(group, name, &path)) return false;
	defer if (path.len > 0) path.free(mem);
	image::DecodedImage? decoded = image::load_still(path);
	if (catch err = decoded) return false;
	image::DecodedImage source = decoded;
	defer source.free();
	image::PreparedFrame? prepared = image::prepare_frame(source.image, 0);
	if (catch err2 = prepared) return false;
	image::PreparedFrame frame = prepared;
	defer frame.free();
	if (frame.width <= 0 || frame.height <= 0 || frame.row_stride < (usz)frame.width * 4) return false;
	RenderIconEntry* slot = null;
	for (int i = 0; i < MAX_RENDER_ICONS; i++)
	{
		if (!g_render_icons[i].active)
		{
			slot = &g_render_icons[i];
			break;
		}
	}
	if (slot == null)
	{
		int oldest_index = 0;
		ulong oldest     = g_render_icons[0].last_used;
		for (int i = 1; i < MAX_RENDER_ICONS; i++)
		{
			if (g_render_icons[i].last_used < oldest)
			{
				oldest = g_render_icons[i].last_used;
				oldest_index = i;
			}
		}
		slot = &g_render_icons[oldest_index];
		render_icon_drop_entry(slot);
	}
	RenderError error;
	RenderTexture texture = render::render_texture_create(
		{
			.width = frame.width,
			.height = frame.height,
			.format = render::RenderPixelFormat.RGBA8,
			.filter_linear = true,
			.clamp_to_edge = false,
			.mip_levels = 1,
		},
		&error
	);
	if (texture == 0) return false;
	RenderTextureUpload upload = {
		.x = 0,
		.y = 0,
		.width = frame.width,
		.height = frame.height,
		.pixels = frame.pixels,
		.row_stride = frame.row_stride,
	};
	if (!render::render_texture_upload(texture, upload, &error))
	{
		(void)render::render_texture_destroy(texture);
		return false;
	}
	*slot = {
		.group = group.copy(mem),
		.name = name.copy(mem),
		.texture = texture,
		.width = frame.width,
		.height = frame.height,
		.last_used = ++g_render_icon_tick,
		.active = true,
	};
	return true;
}

fn bool render_icon_draw_workspace(String group, String name, Rect box, RLColor color)
{
	if (!render::render_workspace_recording()) return false;
	RenderIconEntry* entry = render_icon_find(group, name);
	if (entry == null || entry.texture == 0 || entry.width <= 0 || entry.height <= 0) return false;
	entry.last_used = ++g_render_icon_tick;
	render::render_workspace_texture_pro(
		entry.texture,
		{ .x = 0.0f, .y = 0.0f, .width = (float)entry.width, .height = (float)entry.height },
		box,
		{ 0.0f, 0.0f },
		0.0f,
		color
	);
	return true;
}

fn void prepare_workspace_ui_icons()
{
	if (g_file_theme == FileIconTheme.NONE && g_ui_theme != UiIconTheme.CODICONS) return;
	if (g_ui_theme == UiIconTheme.CODICONS)
	{
		for (int i = 0; i < (int)IconKind.COUNT; i++)
		{
			String name = codicon_name((IconKind)i);
			if (name.len == 0) continue;
			(void)render_icon_prepare("codicons", name);
		}
	}
}

fn void prepare_folder_icons()
{
	if (g_file_theme == FileIconTheme.NONE) return;
	String theme = file_icon_theme_name(g_file_theme);
	if (theme.len == 0) return;
	(void)render_icon_prepare(theme, folder_icon_name(g_file_theme, false));
	(void)render_icon_prepare(theme, folder_icon_name(g_file_theme, true));
}

fn void prepare_file_icon_path(String path)
{
	if (g_file_theme == FileIconTheme.NONE) return;
	String theme = file_icon_theme_name(g_file_theme);
	if (theme.len == 0) return;
	(void)render_icon_prepare(theme, file_icon_name(g_file_theme, path));
}