module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::render;
import yun::theme;

fn void terminal_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	CardFold fold = card_fold_style(f);
	if (!f.has_images)
	{
		s_rounded_rect(f.rect, f.radius, f.body);
		s_rounded_top(f.title, f.radius, f.title_fill);
	}
	float body_y = f.title.y + f.title.height;
	float body_h = f.rect.y + f.rect.height - body_y;
	if (body_h > 0.0f && f.rect.width > 0.0f)
	{
		float rule_h = title_rule_thickness(f, 1.0f);
		render::render_workspace_rect(
			{
				.x = f.rect.x,
				.y = body_y - rule_h,
				.width = f.rect.width,
				.height = rule_h,
			},
			theme::with_alpha(look.border, 170)
		);
	}
	float inset = 3.0f * f.px;
	Rect bezel = {
		.x = f.rect.x + inset,
		.y = body_y + inset,
		.width = f.rect.width - inset * 2.0f,
		.height = body_h - inset * 2.0f,
	};
	if (bezel.width > 2.0f * f.px && bezel.height > 2.0f * f.px)
	{
		s_rounded_rect_lines(bezel, 0.0f, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 110));
	}
	if (fold.active)
	{
		float px     = f.px > 0.0f ? f.px : 1.0f;
		float bottom = f.rect.y + f.rect.height - 2.0f * px;
		float left   = f.rect.x + 6.0f * px;
		float right  = f.rect.x + f.rect.width - fold.size;
		if (right > left + 8.0f * px)
		{
			render::render_workspace_rect(
				{
					.x = left,
					.y = bottom,
					.width = right - left,
					.height = 1.0f * px,
				},
				theme::with_alpha(look.ornament_soft, 110)
			);
		}
		float top    = body_y + 6.0f * px;
		float lower  = bottom - fold.size;
		float edge_x = f.rect.x + f.rect.width - 2.0f * px;
		if (lower > top + 8.0f * px)
		{
			render::render_workspace_rect(
				{
					.x = edge_x,
					.y = top,
					.width = 1.0f * px,
					.height = lower - top,
				},
				theme::with_alpha(look.ornament_soft, 95)
			);
		}
	}
	if (look.has_border)
	{
		s_rounded_rect_lines(f.rect, f.radius, card_border_thickness(f, f.focused ? 2.0f : 1.0f), f.border);
	}
}

fn void terminal_card_fold(CardFrame* f)
{
	CardFold fold = card_fold_style(f);
	if (!fold.active) return;
	CardLook look = card_look();
	float px      = f.px > 0.0f ? f.px : 1.0f;
	RLColor panel = theme::mix(look.cover_bg, look.title, 0.35f);
	card_fold_triangle(fold.ear, card_fold_fill(f, panel, 250, 150));
	float bezel_inset = math::max(1.5f * px, fold.size * 0.16f);
	card_fold_crease_offset(
		fold.ear,
		bezel_inset,
		math::max(1.0f * px, 1.2f * px),
		theme::with_alpha(look.border, 200)
	);
	RLColor scan = theme::with_alpha(look.accent, 34);
	for (int i = 0; i < 3; i++)
	{
		float v  = fold.size * (0.55f + 0.14f * (float)i);
		float y  = fold.ear.y + v;
		float x0 = fold.ear.x + fold.size - v;
		float x1 = fold.ear.x + fold.size;
		if (x1 > x0 + 2.0f * px && y > fold.ear.y && y < fold.ear.y + fold.ear.height)
		{
			render::render_workspace_rect(
				{
					.x = x0 + 1.0f * px,
					.y = y,
					.width = x1 - x0 - 2.0f * px,
					.height = 1.0f * px,
				},
				scan
			);
		}
	}
	card_fold_crease(fold.ear, math::max(1.0f * px, 1.3f * px), look.ornament);
}

fn void terminal_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	*glyph = { };
	*draw_glyph = false;
	float body_y = f.rect.y + f.title.height;
	float body_h = f.rect.height - f.title.height;
	if (body_h <= 0.0f) return;
	float inset_x = (float)(6.0f * f.px);
	float inset_y = (float)(5.0f * f.px);
	Rect screen = {
		.x = f.rect.x + inset_x,
		.y = body_y + inset_y,
		.width = math::max(0.0f, f.rect.width - inset_x * 2.0f),
		.height = math::max(0.0f, body_h - inset_y * 2.0f),
	};
	if (screen.width <= 2.0f || screen.height <= 2.0f) return;
	bool fill_allowed = card_cover_body_fill_allowed(f);
	if (f.open)
	{
		if (fill_allowed) s_rounded_rect(screen, 0.0f, look.cover_bg);
		return;
	}
	if (fill_allowed) s_rounded_rect(screen, 0.0f, look.cover_bg);
	s_rounded_rect_lines(screen, 0.0f, 1.0f * f.px, theme::with_alpha(look.ornament_soft, 150));
	int scan = 0;
	for (float sy = screen.y + 5.0f * f.px; sy < screen.y + screen.height - 1.0f * f.px && scan < 24; sy += 6.0f * f.px)
	{
		render::render_workspace_rect(
			{
				.x = screen.x + 2.0f * f.px,
				.y = sy,
				.width = math::max(0.0f, screen.width - 4.0f * f.px),
				.height = 1.0f * f.px,
			},
			theme::with_alpha(look.accent, 12)
		);
		scan++;
	}
	float glyph_size = math::min((float)(30.0f * f.px), screen.height - (float)(12.0f * f.px));
	if (glyph_size <= 0.0f) return;
	*glyph = {
		.x = screen.x + (float)(10.0f * f.px),
		.y = screen.y + (screen.height - glyph_size) * 0.5f,
		.width = glyph_size,
		.height = glyph_size,
	};
	*draw_glyph = true;
}

fn void terminal_folder_motif(FolderMotif* m)
{
	if (m.front || m.with_images) return;
	FolderLook* look = &m.look;
	float px         = m.px;
	Rect area        = m.well;
	if (area.width <= 4.0f || area.height <= 4.0f)
	{
		area = m.body;
	}
	if (area.width <= 4.0f || area.height <= 4.0f) return;
	if (!m.collapsed && area.width > (float)(32.0f * px) && area.height > (float)(20.0f * px))
	{
		float step    = (float)(14.0f * px);
		float inset_x = (float)(6.0f * px);
		float y_end   = area.y + area.height - (float)(8.0f * px);
		int lines     = 0;
		for (float y = area.y + (float)(10.0f * px); y < y_end && lines < 5; y += step)
		{
			render::render_workspace_rect(
				{
					.x = area.x + inset_x,
					.y = y,
					.width = math::max(0.0f, area.width - inset_x * 2.0f),
					.height = 1.0f * px,
				},
				theme::with_alpha(look.accent, 14)
			);
			lines++;
		}
	}
	float led = (float)(3.0f * px);
	if (led < 1.0f) led = 1.0f;
	float led_x = m.bounds.x + (float)(8.0f * px);
	float led_y = m.bounds.y + m.bounds.height - (float)(8.0f * px) - led;
	if (led_x + led <= m.bounds.x + m.bounds.width && led_y >= m.bounds.y)
	{
		render::render_workspace_rect({ .x = led_x, .y = led_y, .width = led, .height = led }, look.led);
	}
}

fn void terminal_panel_ornament(Rect r, float radius, bool modal)
{
	(void)radius;
	(void)modal;
	Theme* t     = theme::current();
	RLColor mark = theme::with_alpha(t.card_focus, 220);
	float len    = 10.0f;
	float thick  = 2.0f;
	float off    = 7.0f;
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = len, .height = thick }, mark);
	rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = thick, .height = len }, mark);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - len, .y = r.y + r.height - off - thick, .width = len, .height = thick },
		mark
	);
	rl::draw_rectangle_rec(
		{ .x = r.x + r.width - off - thick, .y = r.y + r.height - off - len, .width = thick, .height = len },
		mark
	);
}