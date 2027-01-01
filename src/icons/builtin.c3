module yun::icons;

import raylib6::rl;
import std::math;
import std::math::geometry;

fn void draw_sparkle(Rect b, float cx, float cy, float outer, float inner, float stroke, RLColor color)
{
	float[8] px;
	float[8] py;
	for (int i = 0; i < 8; i++)
	{
		float a = -math::PI * 0.5f + (float)i * math::PI * 0.25f;
		float r =  (i & 1) == 0 ? outer : inner;
		px[i] = cx + math::cos(a) * r;
		py[i] = cy + math::sin(a) * r;
	}
	for (int i = 0; i < 8; i++)
	{
		int j = (i + 1) % 8;
		icon_line(
			{ b.x + b.width * px[i], b.y + b.height * py[i] },
			{ b.x + b.width * px[j], b.y + b.height * py[j] },
			stroke,
			color
		);
	}
	icon_circle({ b.x + b.width * cx, b.y + b.height * cy }, stroke * 0.55f, color);
}

fn void draw_builtin_file_icon(Rect box, RLColor tint)
{
	float stroke = icon_stroke(box.width);
	RLColor fill = tint;
	fill.a = 45;
	icon_rect(
		{
			.x = box.x + box.width * 0.22f,
			.y = box.y + box.height * 0.10f,
			.width = box.width * 0.56f,
			.height = box.height * 0.80f,
		},
		fill
	);
	icon_line(
		{ box.x + box.width * 0.22f, box.y + box.height * 0.12f },
		{ box.x + box.width * 0.62f, box.y + box.height * 0.12f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.62f, box.y + box.height * 0.12f },
		{ box.x + box.width * 0.78f, box.y + box.height * 0.28f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.78f, box.y + box.height * 0.28f },
		{ box.x + box.width * 0.78f, box.y + box.height * 0.88f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.78f, box.y + box.height * 0.88f },
		{ box.x + box.width * 0.22f, box.y + box.height * 0.88f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.22f, box.y + box.height * 0.88f },
		{ box.x + box.width * 0.22f, box.y + box.height * 0.12f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.35f, box.y + box.height * 0.48f },
		{ box.x + box.width * 0.65f, box.y + box.height * 0.48f },
		stroke * 0.8f,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.35f, box.y + box.height * 0.62f },
		{ box.x + box.width * 0.60f, box.y + box.height * 0.62f },
		stroke * 0.8f,
		tint
	);
}

fn void draw_builtin_folder_icon(bool open, Rect box, RLColor tint)
{
	float stroke = icon_stroke(box.width);
	RLColor fill = tint;
	fill.a = 55;
	icon_rect(
		{
			.x = box.x + box.width * 0.08f,
			.y = box.y + box.height * 0.30f,
			.width = box.width * 0.84f,
			.height = box.height * 0.56f,
		},
		fill
	);
	icon_rect(
		{
			.x = box.x + box.width * 0.10f,
			.y = box.y + box.height * 0.16f,
			.width = box.width * 0.34f,
			.height = box.height * 0.18f,
		},
		fill
	);
	icon_line(
		{ box.x + box.width * 0.10f, box.y + box.height * 0.34f },
		{ box.x + box.width * 0.10f, box.y + box.height * 0.18f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.10f, box.y + box.height * 0.18f },
		{ box.x + box.width * 0.40f, box.y + box.height * 0.18f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.40f, box.y + box.height * 0.18f },
		{ box.x + box.width * 0.48f, box.y + box.height * 0.30f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.08f, box.y + box.height * 0.32f },
		{ box.x + box.width * 0.92f, box.y + box.height * 0.32f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.92f, box.y + box.height * 0.32f },
		{ box.x + box.width * 0.92f, box.y + box.height * 0.86f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.92f, box.y + box.height * 0.86f },
		{ box.x + box.width * 0.08f, box.y + box.height * 0.86f },
		stroke,
		tint
	);
	icon_line(
		{ box.x + box.width * 0.08f, box.y + box.height * 0.86f },
		{ box.x + box.width * 0.08f, box.y + box.height * 0.32f },
		stroke,
		tint
	);
	if (open)
	{
		icon_line(
			{ box.x + box.width * 0.20f, box.y + box.height * 0.44f },
			{ box.x + box.width * 0.80f, box.y + box.height * 0.44f },
			stroke * 0.75f,
			tint
		);
	}
}

fn bool draw_file(String path, Rect box, RLColor tint)
{
	if (g_file_theme != FileIconTheme.NONE)
	{
		String name  = file_icon_name(g_file_theme, path);
		String theme = file_icon_theme_name(g_file_theme);
		if (render_icon_draw_workspace(theme, name, box, tint)) return true;
		RLTexture2D texture = file_texture(g_file_theme, name);
		if (texture.is_valid())
		{
			icon_texture_fallback(
				texture,
				{ .x = 0.0f, .y = 0.0f, .width = (float)texture.width, .height = (float)texture.height },
				box,
				tint
			);
			return true;
		}
	}
	draw_builtin_file_icon(box, tint);
	return true;
}

fn String folder_icon_name(FileIconTheme theme, bool open)
{
	if (theme == FileIconTheme.NONE) return "";
	if (theme == FileIconTheme.VSCODE) return open ? "default_folder_opened" : "default_folder";
	return open ? "folder-open" : "folder";
}

fn bool draw_folder(bool open, Rect box, RLColor tint)
{
	if (g_file_theme != FileIconTheme.NONE)
	{
		String name  = folder_icon_name(g_file_theme, open);
		String theme = file_icon_theme_name(g_file_theme);
		if (render_icon_draw_workspace(theme, name, box, tint)) return true;
		RLTexture2D texture = file_texture(g_file_theme, name);
		if (texture.is_valid())
		{
			icon_texture_fallback(
				texture,
				{ .x = 0.0f, .y = 0.0f, .width = (float)texture.width, .height = (float)texture.height },
				box,
				tint
			);
			return true;
		}
	}
	draw_builtin_folder_icon(open, box, tint);
	return true;
}