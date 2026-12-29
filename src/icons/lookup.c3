module yun::icons;

import raylib6::rl;
import std::io::file;
import std::math;
import std::math::geometry;
import yun::language;
import yun::ui;

const float ICON_MIN_OPTICAL = 15.0f;

fn float icon_size(int logical)
{
	float px = ui::pxf((float)logical);
	if (logical >= 16 && px < ICON_MIN_OPTICAL) px = ICON_MIN_OPTICAL;
	return px;
}

fn float icon_stroke(float box_size)
{
	return math::max(1.5f, box_size * 0.11f);
}

fn Rect icon_box(Rect button, int logical)
{
	float size = icon_size(logical);
	return {
		.x = button.x + (button.width - size) * 0.5f,
		.y = button.y + (button.height - size) * 0.5f,
		.width = size,
		.height = size,
	};
}

fn String codicon_name(IconKind icon)
{
	switch (icon)
	{
		case IconKind.NEW_FILE:
			return "new-file";
		case IconKind.OPEN:
			return "open";
		case IconKind.SAVE:
			return "save";
		case IconKind.SETTINGS:
			return "settings";
		case IconKind.CONNECTIONS:
			return "connections";
		case IconKind.AI:
			return "sparkle";
		case IconKind.QUIT:
			return "quit";
		case IconKind.PREVIEW:
			return "preview";
		case IconKind.MAXIMIZE:
			return "maximize";
		case IconKind.RESTORE:
			return "restore";
		case IconKind.MINIMIZE:
			return "minimize";
		case IconKind.CLOSE:
			return "close";
		case IconKind.SEARCH:
			return "search";
		case IconKind.PROBLEMS:
			return "problems";
		case IconKind.SYMBOLS:
			return "symbols";
		case IconKind.CONSOLE:
			return "console";
		case IconKind.KEYBOARD:
			return "keyboard";
		case IconKind.THEME:
			return "theme";
		case IconKind.PLAY:
			return "play";
		case IconKind.STOP:
			return "stop";
		case IconKind.TRASH:
			return "trash";
		case IconKind.CHEVRON_DOWN:
			return "chevron-down";
		case IconKind.CHEVRON_RIGHT:
			return "chevron-right";
		case IconKind.GIT:
			return "source-control";
		case IconKind.ARROWS:
			return "references";
		case IconKind.EXPLORER:
			return "list-tree";
		case IconKind.COUNT:
			return "";
	}
}

fn String file_icon_theme_name(FileIconTheme theme)
{
	if (theme == FileIconTheme.MATERIAL) return "material";
	if (theme == FileIconTheme.VSCODE) return "vscode";
	return "";
}

fn String ui_icon_theme_name()
{
	return g_ui_theme == UiIconTheme.CODICONS ? "codicons" : "vector";
}

fn String file_icon_theme_current_name()
{
	String name = file_icon_theme_name(g_file_theme);
	return name.len > 0 ? name : "none";
}

fn RLTexture2D load_texture_from(String path)
{
	RLTexture2D texture = { };
	if (!file::exists(path)) return texture;
	texture = rl::load_texture(path.zstr_tcopy());
	if (texture.is_valid()) texture.set_filter(RLTextureFilter.BILINEAR);
	return texture;
}

fn String file_icon_name(FileIconTheme theme, String path)
{
	language::Language lang = language::language_for_path(path);
	String fallback         = theme == FileIconTheme.VSCODE ? "default_file" : "file";
	switch (lang)
	{
		case language::Language.C3:
			return theme == FileIconTheme.VSCODE ? "file_type_c3" : "c3";
		case language::Language.C:
			return theme == FileIconTheme.VSCODE ? "file_type_c" : "c";
		case language::Language.PYTHON:
			return theme == FileIconTheme.VSCODE ? "file_type_python" : "python";
		case language::Language.JAVASCRIPT:
			return theme == FileIconTheme.VSCODE ? "file_type_js" : "javascript";
		case language::Language.GO:
			return theme == FileIconTheme.VSCODE ? "file_type_go" : "go";
		case language::Language.RUST:
			return theme == FileIconTheme.VSCODE ? "file_type_rust" : "rust";
		case language::Language.ZIG:
			return theme == FileIconTheme.VSCODE ? "file_type_zig" : "zig";
		case language::Language.ODIN:
			return theme == FileIconTheme.VSCODE ? "default_file" : "odin";
		case language::Language.V:
			return fallback;
		case language::Language.NIM:
			return theme == FileIconTheme.VSCODE ? "file_type_nim" : "nim";
		case language::Language.CPP:
			return theme == FileIconTheme.VSCODE ? "file_type_cpp" : "cpp";
		case language::Language.JAVA:
			return theme == FileIconTheme.VSCODE ? "file_type_java" : "java";
		case language::Language.KOTLIN:
			return theme == FileIconTheme.VSCODE ? "file_type_kotlin" : "kotlin";
		case language::Language.SCALA:
			return theme == FileIconTheme.VSCODE ? "file_type_scala" : "scala";
		case language::Language.C_SHARP:
			return theme == FileIconTheme.VSCODE ? "file_type_csharp" : "csharp";
		case language::Language.TYPESCRIPT:
		case language::Language.TSX:
			return theme == FileIconTheme.VSCODE ? "file_type_typescript" : "typescript";
		case language::Language.CSS:
			return theme == FileIconTheme.VSCODE ? "file_type_css" : "css";
		case language::Language.HTML:
			return theme == FileIconTheme.VSCODE ? "file_type_html" : "html";
		case language::Language.LUA:
			return theme == FileIconTheme.VSCODE ? "file_type_lua" : "lua";
		case language::Language.PHP:
			return theme == FileIconTheme.VSCODE ? "file_type_php" : "php";
		case language::Language.RUBY:
			return theme == FileIconTheme.VSCODE ? "file_type_ruby" : "ruby";
		case language::Language.R:
			return theme == FileIconTheme.VSCODE ? "file_type_r" : "r";
		case language::Language.JULIA:
			return theme == FileIconTheme.VSCODE ? "file_type_julia" : "julia";
		case language::Language.HASKELL:
			return theme == FileIconTheme.VSCODE ? "file_type_haskell" : "haskell";
		case language::Language.GLEAM:
			return theme == FileIconTheme.VSCODE ? "file_type_gleam" : "gleam";
		case language::Language.ERLANG:
			return theme == FileIconTheme.VSCODE ? "file_type_erlang" : "erlang";
		case language::Language.ELIXIR:
			return theme == FileIconTheme.VSCODE ? "file_type_elixir" : "elixir";
		case language::Language.DART:
			return theme == FileIconTheme.VSCODE ? "file_type_dartlang" : "dart";
		case language::Language.MARKDOWN:
		case language::Language.MARKDOWN_INLINE:
			return theme == FileIconTheme.VSCODE ? "file_type_markdown" : "markdown";
		default:
			return fallback;
	}
}

fn RLTexture2D load_icon_texture(String theme, String name)
{
	RLTexture2D texture = { };
	@pool()
	{
		if (g_override_dir.len > 0)
		{
			String path = string::format(tmem, "%s/%s/%s.png", g_override_dir, theme, name);
			texture = load_texture_from(path);
		}
		if (!texture.is_valid())
		{
			String path = string::format(tmem, "assets/icons/%s/%s.png", theme, name);
			texture = load_texture_from(path);
		}
		if (!texture.is_valid())
		{
			String exe  = rl::get_application_directory().str_view();
			String path = string::format(tmem, "%sassets/icons/%s/%s.png", exe, theme, name);
			texture = load_texture_from(path);
		}
	};
	return texture;
}

fn RLTexture2D ui_texture(IconKind icon)
{
	int index = (int)icon;
	if (index < 0 || index >= ICON_COUNT) return { };
	if (g_ui_loaded[index]) return g_ui_textures[index];
	g_ui_loaded[index] = true;
	String name = codicon_name(icon);
	if (name.len > 0) g_ui_textures[index] = load_icon_texture("codicons", name);
	return g_ui_textures[index];
}

fn RLTexture2D file_texture(FileIconTheme theme, String name)
{
	if (g_file_theme == FileIconTheme.NONE || name.len == 0) return { };
	String theme_name = file_icon_theme_name(theme);
	for (sz i = 0; i < g_file_icons.len(); i++)
	{
		FileIconCacheEntry entry = g_file_icons[i];
		if (entry.theme.compare_to(theme_name) == 0 && entry.name.compare_to(name) == 0) return entry.texture;
	}
	RLTexture2D texture = load_icon_texture(theme_name, name);
	g_file_icons.push({ .theme = theme_name, .name = name, .texture = texture, .valid = texture.is_valid() });
	return texture;
}