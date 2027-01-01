module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;
import yun::theme;

fn void paper_card_frame(CardFrame* f)
{
	Theme* base   = theme::base();
	bool dark     = style_is_dark(base);
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float bottom = f.rect.y + f.rect.height;
		float left   = f.rect.x + 8.0f * px;
		float right  = f.rect.x + f.rect.width - fold.size;
		if (right > left + 12.0f * px)
		{
			render::render_workspace_rect(
				{
					.x = left,
					.y = bottom - 4.0f * px,
					.width = right - left,
					.height = 1.0f * px,
				},
				theme::with_alpha(look.ornament_soft, 130)
			);
			render::render_workspace_rect(
				{
					.x = left + 4.0f * px,
					.y = bottom - 2.0f * px,
					.width = math::max(0.0f, right - left - 4.0f * px),
					.height = 1.0f * px,
				},
				theme::with_alpha(look.shadow, 80)
			);
		}
		float edge_x = f.rect.x + f.rect.width - 4.0f * px;
		float top    = f.title.y + f.title.height + 4.0f * px;
		float lower  = bottom - fold.size;
		if (lower > top + 8.0f * px)
		{
			render::render_workspace_rect(
				{
					.x = edge_x,
					.y = top,
					.width = 1.0f * px,
					.height = lower - top,
				},
				theme::with_alpha(look.ornament_soft, 120)
			);
		}
	}
	float rule_h = title_rule_thickness(f, 2.0f);
	render::render_workspace_rect(
		{
			.x = f.rect.x,
			.y = f.title.y + f.title.height - rule_h,
			.width = f.rect.width,
			.height = rule_h,
		},
		theme::with_alpha(look.ornament, 215)
	);
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.0f), f.border);
	}
	float tape_w = 56.0f * f.px;
	float tape_h = 12.0f * f.px;
	Rect tape = {
		.x = f.rect.x + f.rect.width * 0.5f - tape_w * 0.5f,
		.y = f.rect.y - 5.0f * f.px,
		.width = tape_w,
		.height = tape_h,
	};
	RLColor tape_fill = theme::with_alpha(theme::mix(look.title, base.palette_yellow, dark ? 0.30f : 0.35f), 190);
	s_rounded_rect(tape, 1.0f * f.px, tape_fill);
	render::render_workspace_rect(
		{
			.x = tape.x + 2.0f * f.px,
			.y = tape.y + tape.height - 1.5f * f.px,
			.width = tape.width - 4.0f * f.px,
			.height = 1.0f * f.px,
		},
		theme::with_alpha(theme::mix(look.border, base.palette_orange, 0.40f), 105)
	);
}

fn void paper_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look    = card_look();
	float px         = f.px > 0.0f ? f.px : 1.0f;
	float shadow_off = 1.5f * px;
	Rect under = {
		.x = fold.ear.x - shadow_off,
		.y = fold.ear.y - shadow_off,
		.width = fold.ear.width,
		.height = fold.ear.height,
	};
	card_fold_triangle(under, theme::with_alpha(look.shadow, f.has_body_image ? 55 : 95));
	RLColor flap = theme::mix(look.title, look.body, 0.45f);
	card_fold_triangle(fold.ear, card_fold_fill(f, flap, 248, 140));
	card_fold_crease_offset(
		fold.ear,
		2.2f * px,
		1.0f * px,
		theme::with_alpha(look.shadow, f.has_body_image ? 70 : 125)
	);
	card_fold_crease_offset(fold.ear, 1.0f * px, 1.0f * px, theme::with_alpha(look.ornament, 150));
	card_fold_crease(fold.ear, math::max(1.0f * px, 1.25f * px), theme::with_alpha(look.border, 220));
}

fn void paper_cover_rules(CardFrame* f, CardLook look, float top, float bottom, float rule_right)
{
	float px   = f.px;
	float left = f.rect.x + 14.0f * px;
	if (rule_right <= left + 10.0f * px) return;
	float gap = 14.0f * px;
	for (float y = top; y < bottom; y += gap)
	{
		render::render_workspace_line({ left, y }, { rule_right, y }, 1.0f * px, look.ornament_soft);
	}
	float margin_x = f.rect.x + 26.0f * px;
	if (margin_x < rule_right - 6.0f * px)
	{
		render::render_workspace_line(
			{ margin_x, top - 4.0f * px },
			{ margin_x, bottom },
			1.0f * px,
			theme::with_alpha(look.ornament, 160)
		);
	}
}

fn void paper_cover_secret(CardFrame* f, CardLook look)
{
	Theme* base  = theme::base();
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	float cx     = f.rect.x + f.rect.width * 0.5f;
	float cy     = body_y + body_h * 0.56f;
	float radius = math::min(15.0f * px, body_h * 0.22f);
	if (radius < 2.0f * px) return;
	float tuck   = math::min(14.0f * px, f.rect.width * 0.06f);
	float left   = f.rect.x + tuck;
	float right  = f.rect.x + f.rect.width - tuck;
	float flap_y = body_y + body_h * 0.24f;
	RLColor fold = theme::with_alpha(theme::mix(look.role_secret, look.body, 0.35f), 130);
	render::render_workspace_line({ left, flap_y }, { cx, cy - radius * 0.45f }, 1.25f * px, fold);
	render::render_workspace_line({ right, flap_y }, { cx, cy - radius * 0.45f }, 1.25f * px, fold);
	render::render_workspace_circle(
		{ cx + 1.2f * px, cy + 1.6f * px },
		radius,
		theme::with_alpha(theme::mix(base.shadow, look.role_secret, 0.25f), 90)
	);
	render::render_workspace_circle({ cx, cy }, radius, look.role_secret);
	RLColor inner = theme::with_alpha(
		theme::ensure_contrast(theme::mix(base.palette_yellow, base.card_body, 0.35f), look.role_secret, 3.0f),
		230
	);
	render::render_workspace_circle_lines({ cx, cy }, radius * 0.68f, inner);
	render::render_workspace_circle({ cx, cy }, radius * 0.18f, inner);
}

fn void paper_cover_image(CardFrame* f)
{
	Theme* base  = theme::base();
	bool dark    = style_is_dark(base);
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	float inset  = 10.0f * px;
	float top    = 6.0f * px;
	if (f.rect.width <= inset * 2.0f + 8.0f * px || body_h <= top * 2.0f + 8.0f * px) return;
	Rect frame = {
		.x = f.rect.x + inset,
		.y = body_y + top,
		.width = f.rect.width - inset * 2.0f,
		.height = body_h - top * 2.0f,
	};
	RLColor photo_bg   = style_polar_surface(base, base.card_body, base.palette_sky, dark ? 0.35f : 0.45f);
	RLColor frame_fill = style_polar_surface(base, base.card_body, base.palette_peach, dark ? 0.24f : 0.08f);
	s_rounded_rect(
		{ .x = frame.x + 1.0f * px, .y = frame.y + 1.5f * px, .width = frame.width, .height = frame.height },
		1.5f * px,
		theme::with_alpha(theme::mix(base.shadow, base.overlay, 0.20f), dark ? 110 : 70)
	);
	s_rounded_rect(frame, 1.5f * px, frame_fill);
	float pad = math::min(5.0f * px, math::min(frame.width, frame.height) * 0.12f);
	Rect photo = {
		.x = frame.x + pad,
		.y = frame.y + pad,
		.width = frame.width - pad * 2.0f,
		.height = frame.height - pad * 2.0f,
	};
	if (photo.width <= 4.0f * px || photo.height <= 4.0f * px) return;
	render::render_workspace_rect(photo, photo_bg);
	float base_y = photo.y + photo.height;
	render::render_workspace_triangle(
		{ photo.x, base_y },
		{ photo.x + photo.width * 0.36f, base_y - photo.height * 0.42f },
		{ photo.x + photo.width * 0.68f, base_y },
		style_polar_surface(base, photo_bg, base.palette_teal, dark ? 0.45f : 0.35f)
	);
	render::render_workspace_triangle(
		{ photo.x + photo.width * 0.42f, base_y },
		{ photo.x + photo.width * 0.76f, base_y - photo.height * 0.25f },
		{ photo.x + photo.width, base_y },
		style_polar_surface(base, photo_bg, base.palette_blue, dark ? 0.55f : 0.50f)
	);
	render::render_workspace_circle(
		{ photo.x + photo.width * 0.76f, photo.y + photo.height * 0.30f },
		math::min(photo.width, photo.height) * 0.10f,
		theme::mix(base.palette_yellow, base.palette_peach, 0.35f)
	);
}

fn void paper_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	*glyph = { };
	*draw_glyph = false;
	float px     = f.px;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 6.0f * px || f.rect.width <= 12.0f * px) return;
	if (f.open) return;

	float fold_reserve = fold.active ? fold.size : 0.0f;
	float top          = body_y + 12.0f * px;
	float bottom       = f.rect.y + f.rect.height - 10.0f * px - fold_reserve * 0.35f;
	if (f.role == 4)
	{
		paper_cover_secret(f, look);
		return;
	}
	if (f.role == 2)
	{
		if (card_cover_body_fill_allowed(f))
		{
			paper_cover_image(f);
		}
		return;
	}
	bool glyph_role = f.role == 0 || f.role == 1 || f.role == 3 || f.role == 5;
	if (glyph_role)
	{
		float glyph_size = math::min(28.0f * px, math::max(0.0f, body_h - 12.0f * px - fold_reserve * 0.5f));
		glyph_size = math::min(glyph_size, math::max(0.0f, f.rect.width * 0.22f));
		if (glyph_size >= 6.0f * px)
		{
			*glyph = {
				.x = f.rect.x + f.rect.width - glyph_size - 14.0f * px - fold_reserve * 0.45f,
				.y = body_y + (body_h - glyph_size) * 0.5f - 1.0f * px,
				.width = glyph_size,
				.height = glyph_size,
			};
			*draw_glyph = true;
		}
	}
	float rule_right = *draw_glyph ? glyph.x - 10.0f * px : f.rect.x + f.rect.width - 14.0f * px - fold_reserve * 0.45f;
	paper_cover_rules(f, look, top, bottom, rule_right);
	if (f.role == 3)
	{
		float config_fold = math::min(14.0f * px, body_h * 0.22f);
		if (config_fold >= 2.0f * px)
		{
			render::render_workspace_triangle(
				{ f.rect.x + f.rect.width - config_fold, body_y },
				{ f.rect.x + f.rect.width, body_y },
				{ f.rect.x + f.rect.width, body_y + config_fold },
				theme::with_alpha(look.role_config, 215)
			);
		}
	}
}