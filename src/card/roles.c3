module yun::card;

import raylib6::rl;
import std::math;
import yun::icons;
import yun::image;
import yun::language;
import yun::render;
import yun::style;
import yun::theme;

enum FileRole : int
{
	CODE,
	DOCUMENT,
	IMAGE,
	CONFIG,
	SECRET,
	GENERIC,
}

fn String path_basename(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return path[start:path.len - start];
}

fn bool ends_with_ci(String text, String suffix)
{
	if (suffix.len == 0 || suffix.len > text.len) return false;
	return text[text.len - suffix.len:suffix.len].compare_to_ignore_case(suffix) == 0;
}

fn bool contains_ci(String text, String needle)
{
	if (needle.len == 0 || needle.len > text.len) return false;
	for (usz i = 0; i + needle.len <= text.len; i++)
	{
		if (text[i:needle.len].compare_to_ignore_case(needle) == 0) return true;
	}
	return false;
}

fn bool secret_basename(String base)
{
	if (ends_with_ci(
		base,
		".example"
	) || ends_with_ci(base, ".sample") || ends_with_ci(base, ".template")) return false;
	if (base.compare_to_ignore_case(".env") == 0) return true;
	if (base.len > 5 && base[0:4].compare_to_ignore_case(".env") == 0 && base[4] == '.') return true;
	if (base.compare_to_ignore_case(
		".npmrc"
	) == 0 || base.compare_to_ignore_case(
		".netrc"
	) == 0 || base.compare_to_ignore_case(
		".git-credentials"
	) == 0 || base.compare_to_ignore_case("id_rsa") == 0 || base.compare_to_ignore_case("id_ed25519") == 0) return true;
	if (contains_ci(base, "secret") || contains_ci(base, "credential") || contains_ci(base, "private_key")) return true;
	String[] suffixes = { ".pem", ".key", ".p12", ".pfx", ".keystore", ".kdbx", ".jks", ".asc" };
	for (usz i = 0; i < suffixes.len; i++)
	{
		if (ends_with_ci(base, suffixes[i])) return true;
	}
	return false;
}

fn FileRole file_role(String path)
{
	String base = path_basename(path);
	if (secret_basename(base)) return FileRole.SECRET;
	if (base.len >= 4 && base[0:4].compare_to_ignore_case(".env") == 0) return FileRole.CONFIG;
	if (image::supported(path)) return FileRole.IMAGE;
	language::Language lang = language::language_for_path(path);
	if (lang == language::Language.MARKDOWN || lang == language::Language.MARKDOWN_INLINE) return FileRole.DOCUMENT;
	if (lang == language::Language.JSON || lang == language::Language.YAML || lang == language::Language.TOML
		|| lang == language::Language.INI
		|| lang == language::Language.HCL
		|| lang == language::Language.XML)
	{
		return FileRole.CONFIG;
	}
	if (lang != language::Language.NONE) return FileRole.CODE;
	if (ends_with_ci(
		base,
		".txt"
	) || ends_with_ci(
		base,
		".rst"
	) || ends_with_ci(
		base,
		".pdf"
	) || ends_with_ci(base, ".doc") || ends_with_ci(base, ".docx") || ends_with_ci(base, ".odt"))
	{
		return FileRole.DOCUMENT;
	}
	if (ends_with_ci(
		base,
		".cfg"
	) || ends_with_ci(
		base,
		".conf"
	) || ends_with_ci(base, ".ini") || ends_with_ci(base, ".lock")) return FileRole.CONFIG;
	return FileRole.GENERIC;
}

fn bool role_accepts_language_accent(FileRole role)
{
	return role == FileRole.CODE || role == FileRole.DOCUMENT || role == FileRole.CONFIG;
}

fn RLColor role_base_color(FileRole role, String path, RLColor language_accent, bool language_colors_enabled)
{
	style::CardLook look = style::card_look();
	if (role == FileRole.SECRET) return look.role_secret;
	if (role == FileRole.IMAGE) return look.role_image;
	if (role == FileRole.GENERIC) return look.role_default;
	if (language_colors_enabled && role_accepts_language_accent(
		role
	) && language::language_for_path(path) != language::Language.NONE)
	{
		return language_accent;
	}
	if (role == FileRole.CODE) return language_accent;
	if (role == FileRole.DOCUMENT) return look.role_document;
	if (role == FileRole.CONFIG) return look.role_config;
	return look.role_default;
}

fn RLColor role_color_on(FileRole role, String path, RLColor language_accent, bool language_colors_enabled, RLColor bg)
{
	RLColor color = role_base_color(role, path, language_accent, language_colors_enabled);
	return theme::ensure_contrast(color, bg, 3.0f);
}

fn RLColor role_color(FileRole role, RLColor accent)
{
	style::CardLook look = style::card_look();
	Theme* base          = theme::base();
	RLColor body_bg      = style::style_card_body_bg(base, look.body);
	RLColor title_bg     = style::style_card_title_bg(base, look.body, look.title);
	RLColor cover_bg     = style::style_card_cover_bg(base, look.body, look.cover_bg);
	RLColor color        = role_base_color(role, "", accent, false);
	return style::style_contrast3(color, body_bg, title_bg, cover_bg, 3.0f);
}

fn void draw_role_glyph(FileRole role, Rect b, RLColor color)
{
	float stroke = icons::icon_stroke(b.width);
	RLColor fill = color;
	fill.a = 75;
	if (role == FileRole.SECRET)
	{
		render::render_workspace_line(
			{ b.x + b.width * 0.32f, b.y + b.height * 0.46f },
			{ b.x + b.width * 0.32f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.68f, b.y + b.height * 0.46f },
			{ b.x + b.width * 0.68f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.32f, b.y + b.height * 0.34f },
			{ b.x + b.width * 0.5f, b.y + b.height * 0.22f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.5f, b.y + b.height * 0.22f },
			{ b.x + b.width * 0.68f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		render::render_workspace_rect(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.44f, b.width * 0.56f, b.height * 0.40f },
			fill
		);
		render::render_workspace_rect_lines(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.44f, b.width * 0.56f, b.height * 0.40f },
			stroke,
			color
		);
		render::render_workspace_circle({ b.x + b.width * 0.5f, b.y + b.height * 0.64f }, stroke * 0.75f, color);
		return;
	}
	if (role == FileRole.DOCUMENT)
	{
		render::render_workspace_legacy_begin();
		icons::draw_builtin_file_icon(b, color);
		render::render_workspace_legacy_end();
		render::render_workspace_line(
			{ b.x + b.width * 0.34f, b.y + b.height * 0.55f },
			{ b.x + b.width * 0.66f, b.y + b.height * 0.55f },
			stroke * 0.75f,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.34f, b.y + b.height * 0.68f },
			{ b.x + b.width * 0.60f, b.y + b.height * 0.68f },
			stroke * 0.75f,
			color
		);
		return;
	}
	if (role == FileRole.IMAGE)
	{
		render::render_workspace_rect(
			{ b.x + b.width * 0.12f, b.y + b.height * 0.18f, b.width * 0.76f, b.height * 0.64f },
			fill
		);
		render::render_workspace_rect_lines(
			{ b.x + b.width * 0.12f, b.y + b.height * 0.18f, b.width * 0.76f, b.height * 0.64f },
			stroke,
			color
		);
		render::render_workspace_triangle(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.72f },
			{ b.x + b.width * 0.42f, b.y + b.height * 0.44f },
			{ b.x + b.width * 0.62f, b.y + b.height * 0.72f },
			color
		);
		render::render_workspace_circle({ b.x + b.width * 0.68f, b.y + b.height * 0.36f }, stroke * 1.1f, color);
		return;
	}
	if (role == FileRole.CONFIG)
	{
		for (int i = 0; i < 3; i++)
		{
			float y = b.y + b.height * (0.26f + (float)i * 0.24f);
			render::render_workspace_line(
				{ b.x + b.width * 0.18f, y },
				{ b.x + b.width * 0.82f, y },
				stroke * 0.85f,
				color
			);
			float kx = b.x + b.width * (i == 1 ? 0.68f : 0.36f);
			render::render_workspace_rect({ kx - stroke, y - stroke, stroke * 2.0f, stroke * 2.0f }, color);
		}
		return;
	}
	if (role == FileRole.CODE)
	{
		render::render_workspace_line(
			{ b.x + b.width * 0.40f, b.y + b.height * 0.28f },
			{ b.x + b.width * 0.18f, b.y + b.height * 0.5f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.18f, b.y + b.height * 0.5f },
			{ b.x + b.width * 0.40f, b.y + b.height * 0.72f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.60f, b.y + b.height * 0.28f },
			{ b.x + b.width * 0.82f, b.y + b.height * 0.5f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ b.x + b.width * 0.82f, b.y + b.height * 0.5f },
			{ b.x + b.width * 0.60f, b.y + b.height * 0.72f },
			stroke,
			color
		);
		return;
	}
	render::render_workspace_legacy_begin();
	icons::draw_builtin_file_icon(b, color);
	render::render_workspace_legacy_end();
}