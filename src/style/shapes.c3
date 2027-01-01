module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;
import yun::skin;
import yun::theme;

fn float s_roundness(Rect r, float radius)
{
	float max = math::min(r.width, r.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

const int ROUNDED_SEGMENTS        = 4;
const float SHADOW_FLAT_RADIUS_PX = 8.0f;

fn void s_rect(Rect r, RLColor color)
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

fn void s_rounded_rect(Rect r, float radius, RLColor color)
{
	if (radius <= 0.0f)
	{
		render::render_workspace_rect(r, color);
		return;
	}
	render::render_workspace_rounded_rect_ex(r, radius, ROUNDED_SEGMENTS, color);
}

fn void s_rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (radius <= 0.0f)
	{
		render::render_workspace_rect_lines(r, thickness, color);
		return;
	}
	render::render_workspace_rounded_rect_lines_ex(r, radius, thickness, ROUNDED_SEGMENTS, color);
}

fn float card_border_thickness(CardFrame* f, float base_px)
{
	float zoom = f && f.zoom > 0.0f ? f.zoom : 1.0f;
	float px   = f && f.px > 0.0f ? f.px : 1.0f;
	return base_px * px / zoom;
}

fn float title_rule_thickness(CardFrame* f, float base_px = 1.0f)
{
	return card_border_thickness(f, base_px);
}

fn float shadow_world_px(float px, float zoom)
{
	float z = zoom > 0.0f ? zoom : 1.0f;
	float s = px > 0.0f ? px : 1.0f;
	return s / z;
}

fn Rect shadow_layer_rect(Rect r, float offset_x, float offset_y, float expand)
{
	return {
		.x = r.x + offset_x,
		.y = r.y + offset_y,
		.width = r.width + expand,
		.height = r.height + expand,
	};
}

fn Rect shadow_right_strip(Rect r, float offset_x, float offset_y, float expand)
{
	return {
		.x = r.x + r.width,
		.y = r.y + offset_y,
		.width = offset_x + expand,
		.height = r.height + expand,
	};
}

fn Rect shadow_bottom_strip(Rect r, float offset_x, float offset_y, float expand)
{
	return {
		.x = r.x + offset_x,
		.y = r.y + r.height,
		.width = r.width + expand,
		.height = offset_y + expand,
	};
}

fn void soft_shadow(
	Rect r,
	float radius,
	float screen_radius,
	float offset_x,
	float offset_y,
	float spread,
	RLColor color
)
{
	int base_alpha = (int)color[3] & 0xFF;
	if (base_alpha <= 0) return;
	bool flat = radius <= 0.0f || screen_radius <= SHADOW_FLAT_RADIUS_PX;
	for (int layer = 3; layer >= 1; layer--)
	{
		float expand  = spread * (float)(layer - 1) * 0.5f;
		float scale   = layer == 1 ? 0.62f : (layer == 2 ? 0.38f : 0.24f);
		RLColor shade = color;
		int alpha     = (int)((float)base_alpha * scale);
		if (alpha > 255) alpha = 255;
		shade[3] = (char)alpha;
		if (flat)
		{
			render::render_workspace_rect(shadow_right_strip(r, offset_x, offset_y, expand), shade);
			render::render_workspace_rect(shadow_bottom_strip(r, offset_x, offset_y, expand), shade);
		}
		else
		{
			s_rounded_rect(shadow_layer_rect(r, offset_x, offset_y, expand), radius + expand, shade);
		}
	}
}

fn void s_rounded_top(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		render::render_workspace_rect(r, color);
		return;
	}
	render::render_workspace_rect(
		{ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height },
		color
	);
	render::render_workspace_rect({ .x = r.x, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	render::render_workspace_rect(
		{ .x = r.x + r.width - rad, .y = r.y + rad, .width = rad, .height = r.height - rad },
		color
	);
	render::render_workspace_circle_sector(
		{ r.x + rad, r.y + rad },
		rad,
		math::PI,
		math::PI * 2.0f,
		ROUNDED_SEGMENTS,
		color
	);
	render::render_workspace_circle_sector(
		{ r.x + r.width - rad, r.y + rad },
		rad,
		math::PI,
		math::PI * 2.0f,
		ROUNDED_SEGMENTS,
		color
	);
}

fn CardFold card_fold_for(CardFrame* f, float preferred_px)
{
	CardFold fold = { };
	if (!f || f.open) return fold;
	Rect r = f.rect;
	if (r.width <= 0.0f || r.height <= 0.0f) return fold;
	float px           = f.px > 0.0f ? f.px : 1.0f;
	float title_bottom = f.title.y + f.title.height;
	float body_h       = r.y + r.height - title_bottom;
	if (body_h <= 0.0f) return fold;
	float radius = f.radius > 0.0f ? f.radius : 0.0f;
	float inset  = radius * 0.30f;
	float size   = math::max(preferred_px * px, radius * 1.35f + 2.0f * px);
	if (size > r.width * 0.26f) size = r.width * 0.26f;
	if (size > body_h * 0.60f) size = body_h * 0.60f;
	if (size < 1.5f * px) return fold;
	fold.active = true;
	fold.size = size;
	fold.bounds = r;
	fold.ear = {
		.x = r.x + r.width - inset - size,
		.y = r.y + r.height - inset - size,
		.width = size,
		.height = size,
	};
	return fold;
}

fn CardFold card_fold(CardFrame* f)
{
	return card_fold_for(f, 16.0f);
}

fn float card_fold_size_hint(StyleId id)
{
	switch (id)
	{
		case StyleId.CLASSIC:
			return 15.0f;
		case StyleId.PAPER:
			return 18.0f;
		case StyleId.BLUEPRINT:
			return 18.0f;
		case StyleId.TERMINAL:
			return 17.0f;
	}
}

fn CardFold card_fold_style(CardFrame* f)
{
	return card_fold_for(f, card_fold_size_hint(style_card_id(skin::card_style())));
}

fn RLColor card_fold_fill(CardFrame* f, RLColor color, int solid_alpha, int image_alpha)
{
	int alpha = f.has_body_image ? image_alpha : solid_alpha;
	if (alpha < 0) alpha = 0;
	if (alpha > 255) alpha = 255;
	return theme::with_alpha(color, (char)alpha);
}

fn void card_fold_triangle(Rect ear, RLColor color)
{
	if (ear.width <= 0.0f || ear.height <= 0.0f) return;
	render::render_workspace_triangle(
		{ ear.x, ear.y + ear.height },
		{ ear.x + ear.width, ear.y },
		{ ear.x + ear.width, ear.y + ear.height },
		color
	);
}

fn void card_fold_crease_offset(Rect ear, float offset, float thickness, RLColor color)
{
	if (ear.width <= 0.0f || ear.height <= 0.0f || thickness <= 0.0f) return;
	float x0 = ear.x - offset;
	float y0 = ear.y + ear.height - offset;
	float x1 = ear.x + ear.width - offset;
	float y1 = ear.y - offset;
	render::render_workspace_line({ x0, y0 }, { x1, y1 }, thickness, color);
}

fn void card_fold_crease(Rect ear, float thickness, RLColor color)
{
	card_fold_crease_offset(ear, 0.0f, thickness, color);
}

fn void card_fold_round_line(RLVector2 a, RLVector2 b, float thickness, RLColor color)
{
	if (thickness <= 0.0f) return;
	render::render_workspace_line(a, b, thickness, color);
	render::render_workspace_circle(a, thickness * 0.5f, color);
	render::render_workspace_circle(b, thickness * 0.5f, color);
}

fn void card_closed_back(CardFrame* f)
{
	if (!f || f.open) return;
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	StyleId id    = style_card_id(skin::card_style());
	float px      = f.px > 0.0f ? f.px : 1.0f;
	if (id == StyleId.PAPER)
	{
		Rect edge = {
			.x = f.rect.x + 1.0f * px,
			.y = f.rect.y + 1.5f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(edge, f.radius, theme::with_alpha(theme::mix(look.title, look.border, 0.25f), 215));
		Rect back = {
			.x = f.rect.x + 2.0f * px,
			.y = f.rect.y + 2.8f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		RLColor sheet = theme::mix(look.body, look.title, 0.34f);
		s_rounded_rect(back, f.radius, card_fold_fill(f, sheet, 232, 160));
	}
	else if (id == StyleId.CLASSIC)
	{
		Rect edge = {
			.x = f.rect.x + 1.5f * px,
			.y = f.rect.y + 1.5f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(edge, f.radius, theme::with_alpha(theme::mix(look.body, look.border, 0.35f), 150));
	}
	else if (id == StyleId.BLUEPRINT)
	{
		Rect back = {
			.x = f.rect.x + 1.5f * px,
			.y = f.rect.y + 2.0f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(back, f.radius, theme::with_alpha(theme::mix(look.cover_bg, look.border, 0.35f), 190));
	}
	else if (id == StyleId.TERMINAL)
	{
		Rect back = {
			.x = f.rect.x + 1.0f * px,
			.y = f.rect.y + 2.0f * px,
			.width = f.rect.width,
			.height = f.rect.height,
		};
		s_rounded_rect(back, f.radius, theme::with_alpha(theme::mix(look.cover_bg, look.border, 0.4f), 200));
	}
}

fn void card_shadow(CardFrame* f)
{
	CardLook look = card_look();
	if (look.has_shadow && look.shadow.a != 0)
	{
		StyleId id  = style_card_id(skin::card_style());
		float off   = look.shadow_offset * shadow_world_px(f.px, f.zoom);
		float x_mul = id == StyleId.PAPER ? 0.45f : 0.55f;
		soft_shadow(f.rect, f.radius, f.radius * f.zoom, off * x_mul, off, off * 0.55f, look.shadow);
	}
	card_closed_back(f);
}