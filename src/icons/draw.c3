module yun::icons;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;

fn void icon_line(Vec2 a, Vec2 b, float stroke, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_line(a, b, stroke, color);
	}
	else
	{
		rl::draw_line_ex(a, b, stroke, color);
	}
}

fn void icon_rect(Rect r, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_rect(r, color);
	}
	else
	{
		rl::draw_rectangle_rec(r, color);
	}
}

fn void icon_rect_lines(Rect r, float thickness, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_rect_lines(r, thickness, color);
	}
	else
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
	}
}

fn void icon_circle(Vec2 center, float radius, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_circle(center, radius, color);
	}
	else
	{
		rl::draw_circle_v(center, radius, color);
	}
}

fn void icon_circle_lines(Vec2 center, float radius, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_circle_lines(center, radius, color);
	}
	else
	{
		rl::draw_circle_lines_v(center, radius, color);
	}
}

fn void icon_circle_sector(Vec2 center, float radius, float start_deg, float end_deg, int segments, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_circle_sector(
			center,
			radius,
			math::deg_to_rad(start_deg),
			math::deg_to_rad(end_deg),
			segments,
			color
		);
	}
	else
	{
		rl::draw_circle_sector(center, radius, start_deg, end_deg, segments, color);
	}
}

fn void icon_ring_lines(
	Vec2 center,
	float inner_radius,
	float outer_radius,
	float start_deg,
	float end_deg,
	int segments,
	RLColor color
)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_ring_lines(
			center,
			inner_radius,
			outer_radius,
			math::deg_to_rad(start_deg),
			math::deg_to_rad(end_deg),
			segments,
			color
		);
	}
	else
	{
		rl::draw_ring_lines(center, inner_radius, outer_radius, start_deg, end_deg, segments, color);
	}
}

fn void icon_triangle(Vec2 a, Vec2 b, Vec2 c, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_triangle(a, b, c, color);
	}
	else
	{
		rl::draw_triangle(a, b, c, color);
	}
}

fn void icon_texture_fallback(RLTexture2D texture, Rect source, Rect dest, RLColor color)
{
	if (render::render_workspace_recording())
	{
		render::render_workspace_legacy_begin();
		rl::draw_texture_pro(texture, source, dest, { 0.0f, 0.0f }, 0.0f, color);
		render::render_workspace_legacy_end();
	}
	else
	{
		rl::draw_texture_pro(texture, source, dest, { 0.0f, 0.0f }, 0.0f, color);
	}
}

fn void seg(Rect b, float x1, float y1, float x2, float y2, float stroke, RLColor color)
{
	icon_line({ b.x + b.width * x1, b.y + b.height * y1 }, { b.x + b.width * x2, b.y + b.height * y2 }, stroke, color);
}

fn void draw(IconKind icon, Rect b, RLColor color)
{
	if (g_ui_theme == UiIconTheme.CODICONS)
	{
		String codicon = codicon_name(icon);
		if (render_icon_draw_workspace("codicons", codicon, b, color)) return;
		RLTexture2D texture = ui_texture(icon);
		if (texture.is_valid())
		{
			icon_texture_fallback(
				texture,
				{ .x = 0.0f, .y = 0.0f, .width = (float)texture.width, .height = (float)texture.height },
				b,
				color
			);
			return;
		}
	}
	float stroke = icon_stroke(b.width);
	switch (icon)
	{
		case IconKind.NEW_FILE:
			icon_rect_lines(
				{ b.x + b.width * 0.25f, b.y + b.height * 0.12f, b.width * 0.5f, b.height * 0.76f },
				stroke,
				color
			);
			seg(b, 0.5f, 0.35f, 0.5f, 0.65f, stroke, color);
			seg(b, 0.35f, 0.5f, 0.65f, 0.5f, stroke, color);
		case IconKind.OPEN:
			seg(b, 0.15f, 0.3f, 0.45f, 0.3f, stroke, color);
			seg(b, 0.45f, 0.3f, 0.55f, 0.4f, stroke, color);
			seg(b, 0.55f, 0.4f, 0.85f, 0.4f, stroke, color);
			icon_rect_lines(
				{ b.x + b.width * 0.15f, b.y + b.height * 0.4f, b.width * 0.7f, b.height * 0.4f },
				stroke,
				color
			);
		case IconKind.SAVE:
			icon_rect_lines(
				{ b.x + b.width * 0.18f, b.y + b.height * 0.15f, b.width * 0.64f, b.height * 0.7f },
				stroke,
				color
			);
			icon_rect_lines(
				{ b.x + b.width * 0.33f, b.y + b.height * 0.5f, b.width * 0.34f, b.height * 0.35f },
				stroke,
				color
			);
			icon_rect({ b.x + b.width * 0.35f, b.y + b.height * 0.18f, b.width * 0.3f, b.height * 0.22f }, color);
		case IconKind.SETTINGS:
			icon_ring_lines(
				{ b.x + b.width * 0.5f, b.y + b.height * 0.5f },
				b.width * 0.18f,
				b.width * 0.28f,
				0.0f,
				360.0f,
				24,
				color
			);
			for (int i = 0; i < 4; i++)
			{
				float a = (float)i * math::PI * 0.5f;
				seg(
					b,
					0.5f + math::cos(a) * 0.28f,
					0.5f + math::sin(a) * 0.28f,
					0.5f + math::cos(a) * 0.42f,
					0.5f + math::sin(a) * 0.42f,
					stroke,
					color
				);
			}
		case IconKind.CONNECTIONS:
			icon_circle_lines({ b.x + b.width * 0.25f, b.y + b.height * 0.35f }, b.width * 0.12f, color);
			icon_circle_lines({ b.x + b.width * 0.75f, b.y + b.height * 0.65f }, b.width * 0.12f, color);
			seg(b, 0.34f, 0.42f, 0.66f, 0.58f, stroke, color);
		case IconKind.AI:
			draw_sparkle(b, 0.42f, 0.46f, 0.34f, 0.11f, stroke, color);
			draw_sparkle(b, 0.79f, 0.22f, 0.14f, 0.045f, stroke * 0.8f, color);
		case IconKind.ARROWS:
			seg(b, 0.2f, 0.25f, 0.8f, 0.25f, stroke, color);
			seg(b, 0.2f, 0.5f, 0.65f, 0.5f, stroke, color);
			seg(b, 0.2f, 0.75f, 0.5f, 0.75f, stroke, color);
			icon_circle({ b.x + b.width * 0.86f, b.y + b.height * 0.25f }, stroke * 0.7f, color);
			icon_circle({ b.x + b.width * 0.71f, b.y + b.height * 0.5f }, stroke * 0.7f, color);
			icon_circle({ b.x + b.width * 0.56f, b.y + b.height * 0.75f }, stroke * 0.7f, color);
		case IconKind.QUIT:
			icon_ring_lines(
				{ b.x + b.width * 0.5f, b.y + b.height * 0.52f },
				b.width * 0.28f,
				b.width * 0.38f,
				40.0f,
				320.0f,
				24,
				color
			);
			seg(b, 0.5f, 0.12f, 0.5f, 0.5f, stroke, color);
		case IconKind.PREVIEW:
			icon_ring_lines(
				{ b.x + b.width * 0.5f, b.y + b.height * 0.5f },
				b.width * 0.1f,
				b.width * 0.34f,
				0.0f,
				360.0f,
				24,
				color
			);
			icon_circle({ b.x + b.width * 0.5f, b.y + b.height * 0.5f }, b.width * 0.08f, color);
		case IconKind.MAXIMIZE:
			seg(b, 0.2f, 0.4f, 0.2f, 0.2f, stroke, color);
			seg(b, 0.2f, 0.2f, 0.4f, 0.2f, stroke, color);
			seg(b, 0.8f, 0.4f, 0.8f, 0.2f, stroke, color);
			seg(b, 0.8f, 0.2f, 0.6f, 0.2f, stroke, color);
			seg(b, 0.2f, 0.6f, 0.2f, 0.8f, stroke, color);
			seg(b, 0.2f, 0.8f, 0.4f, 0.8f, stroke, color);
			seg(b, 0.8f, 0.6f, 0.8f, 0.8f, stroke, color);
			seg(b, 0.8f, 0.8f, 0.6f, 0.8f, stroke, color);
		case IconKind.RESTORE:
			seg(b, 0.38f, 0.38f, 0.2f, 0.2f, stroke, color);
			seg(b, 0.2f, 0.2f, 0.2f, 0.42f, stroke, color);
			seg(b, 0.38f, 0.38f, 0.42f, 0.2f, stroke, color);
			seg(b, 0.62f, 0.38f, 0.8f, 0.2f, stroke, color);
			seg(b, 0.8f, 0.2f, 0.8f, 0.42f, stroke, color);
			seg(b, 0.62f, 0.38f, 0.58f, 0.2f, stroke, color);
			seg(b, 0.38f, 0.62f, 0.2f, 0.8f, stroke, color);
			seg(b, 0.2f, 0.8f, 0.2f, 0.58f, stroke, color);
			seg(b, 0.38f, 0.62f, 0.42f, 0.8f, stroke, color);
			seg(b, 0.62f, 0.62f, 0.8f, 0.8f, stroke, color);
			seg(b, 0.8f, 0.8f, 0.8f, 0.58f, stroke, color);
			seg(b, 0.62f, 0.62f, 0.58f, 0.8f, stroke, color);
		case IconKind.MINIMIZE:
			seg(b, 0.3f, 0.5f, 0.5f, 0.7f, stroke, color);
			seg(b, 0.5f, 0.7f, 0.7f, 0.5f, stroke, color);
		case IconKind.CLOSE:
			seg(b, 0.25f, 0.25f, 0.75f, 0.75f, stroke, color);
			seg(b, 0.75f, 0.25f, 0.25f, 0.75f, stroke, color);
		case IconKind.SEARCH:
			icon_ring_lines(
				{ b.x + b.width * 0.42f, b.y + b.height * 0.42f },
				b.width * 0.18f,
				b.width * 0.28f,
				0.0f,
				360.0f,
				24,
				color
			);
			seg(b, 0.62f, 0.62f, 0.82f, 0.82f, stroke, color);
		case IconKind.PROBLEMS:
			seg(b, 0.5f, 0.15f, 0.15f, 0.82f, stroke, color);
			seg(b, 0.15f, 0.82f, 0.85f, 0.82f, stroke, color);
			seg(b, 0.85f, 0.82f, 0.5f, 0.15f, stroke, color);
			seg(b, 0.5f, 0.38f, 0.5f, 0.62f, stroke, color);
			icon_circle({ b.x + b.width * 0.5f, b.y + b.height * 0.72f }, stroke * 0.55f, color);
		case IconKind.SYMBOLS:
			seg(b, 0.38f, 0.15f, 0.28f, 0.22f, stroke, color);
			seg(b, 0.28f, 0.22f, 0.28f, 0.78f, stroke, color);
			seg(b, 0.28f, 0.78f, 0.38f, 0.85f, stroke, color);
			seg(b, 0.62f, 0.15f, 0.72f, 0.22f, stroke, color);
			seg(b, 0.72f, 0.22f, 0.72f, 0.78f, stroke, color);
			seg(b, 0.72f, 0.78f, 0.62f, 0.85f, stroke, color);
		case IconKind.CONSOLE:
			icon_rect_lines(
				{ b.x + b.width * 0.1f, b.y + b.height * 0.18f, b.width * 0.8f, b.height * 0.64f },
				stroke,
				color
			);
			seg(b, 0.28f, 0.42f, 0.4f, 0.5f, stroke, color);
			seg(b, 0.4f, 0.5f, 0.28f, 0.58f, stroke, color);
			seg(b, 0.52f, 0.62f, 0.7f, 0.62f, stroke, color);
		case IconKind.KEYBOARD:
			icon_rect_lines(
				{ b.x + b.width * 0.08f, b.y + b.height * 0.25f, b.width * 0.84f, b.height * 0.5f },
				stroke,
				color
			);
			for (int i = 0; i < 3; i++)
			{
				icon_circle(
					{ b.x + b.width * (0.25f + (float)i * 0.25f), b.y + b.height * 0.48f },
					stroke * 0.45f,
					color
				);
			}
			seg(b, 0.3f, 0.62f, 0.7f, 0.62f, stroke, color);
		case IconKind.THEME:
			icon_ring_lines(
				{ b.x + b.width * 0.5f, b.y + b.height * 0.5f },
				b.width * 0.34f,
				b.width * 0.42f,
				0.0f,
				360.0f,
				24,
				color
			);
			icon_circle_sector(
				{ b.x + b.width * 0.5f, b.y + b.height * 0.5f },
				b.width * 0.33f,
				270.0f,
				90.0f,
				16,
				color
			);
		case IconKind.PLAY:
			icon_triangle(
				{ b.x + b.width * 0.35f, b.y + b.height * 0.2f },
				{ b.x + b.width * 0.35f, b.y + b.height * 0.8f },
				{ b.x + b.width * 0.8f, b.y + b.height * 0.5f },
				color
			);
		case IconKind.STOP:
			icon_rect({ b.x + b.width * 0.28f, b.y + b.height * 0.28f, b.width * 0.44f, b.height * 0.44f }, color);
		case IconKind.TRASH:
			seg(b, 0.25f, 0.28f, 0.75f, 0.28f, stroke, color);
			seg(b, 0.4f, 0.18f, 0.6f, 0.18f, stroke, color);
			icon_rect_lines(
				{ b.x + b.width * 0.3f, b.y + b.height * 0.3f, b.width * 0.4f, b.height * 0.55f },
				stroke,
				color
			);
		case IconKind.CHEVRON_DOWN:
			seg(b, 0.25f, 0.4f, 0.5f, 0.65f, stroke, color);
			seg(b, 0.5f, 0.65f, 0.75f, 0.4f, stroke, color);
		case IconKind.CHEVRON_RIGHT:
			seg(b, 0.4f, 0.25f, 0.65f, 0.5f, stroke, color);
			seg(b, 0.65f, 0.5f, 0.4f, 0.75f, stroke, color);
		case IconKind.GIT:
			icon_circle_lines({ b.x + b.width * 0.3f, b.y + b.height * 0.22f }, b.width * 0.1f, color);
			icon_circle_lines({ b.x + b.width * 0.7f, b.y + b.height * 0.22f }, b.width * 0.1f, color);
			icon_circle_lines({ b.x + b.width * 0.5f, b.y + b.height * 0.8f }, b.width * 0.1f, color);
			seg(b, 0.3f, 0.32f, 0.3f, 0.58f, stroke, color);
			seg(b, 0.3f, 0.58f, 0.5f, 0.72f, stroke, color);
			seg(b, 0.7f, 0.32f, 0.7f, 0.48f, stroke, color);
			seg(b, 0.7f, 0.48f, 0.5f, 0.62f, stroke, color);
		case IconKind.EXPLORER:
			seg(b, 0.2f, 0.18f, 0.2f, 0.82f, stroke, color);
			seg(b, 0.2f, 0.32f, 0.42f, 0.32f, stroke, color);
			seg(b, 0.2f, 0.68f, 0.42f, 0.68f, stroke, color);
			icon_rect_lines(
				{ b.x + b.width * 0.44f, b.y + b.height * 0.2f, b.width * 0.38f, b.height * 0.24f },
				stroke,
				color
			);
			icon_rect_lines(
				{ b.x + b.width * 0.44f, b.y + b.height * 0.56f, b.width * 0.38f, b.height * 0.24f },
				stroke,
				color
			);
		case IconKind.COUNT:
			break;
	}
}