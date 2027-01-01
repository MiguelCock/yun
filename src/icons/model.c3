module yun::icons;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::os::env;

enum IconKind : int
{
	NEW_FILE,
	OPEN,
	SAVE,
	SETTINGS,
	CONNECTIONS,
	AI,
	QUIT,
	PREVIEW,
	MAXIMIZE,
	RESTORE,
	MINIMIZE,
	CLOSE,
	SEARCH,
	PROBLEMS,
	SYMBOLS,
	CONSOLE,
	KEYBOARD,
	THEME,
	PLAY,
	STOP,
	TRASH,
	CHEVRON_DOWN,
	CHEVRON_RIGHT,
	GIT,
	ARROWS,
	EXPLORER,
	COUNT,
}

enum UiIconTheme : int
{
	VECTOR,
	CODICONS,
}

enum FileIconTheme : int
{
	NONE,
	MATERIAL,
	VSCODE,
}

const int ICON_COUNT = (int)IconKind.COUNT;

struct FileIconCacheEntry
{
	String theme;
	String name;
	RLTexture2D texture;
	bool valid;
}

Allocator g_allocator;
UiIconTheme g_ui_theme     = UiIconTheme.VECTOR;
FileIconTheme g_file_theme = FileIconTheme.NONE;
String g_override_dir      = "";
RLTexture2D[ICON_COUNT] g_ui_textures;
bool[ICON_COUNT] g_ui_loaded;
List{FileIconCacheEntry} g_file_icons;

fn void init(Allocator allocator)
{
	g_allocator = allocator;
	g_file_icons.init(allocator);
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir) return;
		Path? dir = config_dir.append(tmem, "yun/icons");
		if (catch err = dir) return;
		g_override_dir = ((String)dir).copy(allocator);
	};
}

fn void clear_ui_cache()
{
	for (int i = 0; i < ICON_COUNT; i++)
	{
		if (g_ui_loaded[i] && g_ui_textures[i].is_valid()) rl::unload_texture(g_ui_textures[i]);
		g_ui_loaded[i] = false;
	}
	render_icon_cache_clear_group("codicons");
}

fn void clear_file_cache()
{
	for (sz i = 0; i < g_file_icons.len(); i++)
	{
		if (g_file_icons[i].valid && g_file_icons[i].texture.is_valid()) rl::unload_texture(g_file_icons[i].texture);
	}
	g_file_icons.clear();
	render_icon_cache_clear_group("material");
	render_icon_cache_clear_group("vscode");
}

fn void shutdown()
{
	clear_ui_cache();
	clear_file_cache();
	render_icon_cache_shutdown();
	g_file_icons.free();
	if (g_override_dir.len) g_override_dir.free(g_allocator);
	g_override_dir = "";
}

fn void set_ui_theme(UiIconTheme theme)
{
	if (theme == g_ui_theme) return;
	clear_ui_cache();
	g_ui_theme = theme;
}

fn void set_file_theme(FileIconTheme theme)
{
	if (theme == g_file_theme) return;
	clear_file_cache();
	g_file_theme = theme;
}