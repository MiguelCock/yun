module yun::style;

import raylib6::rl;
import std::math::geometry;
import yun::render;
import yun::skin;
import yun::theme;

fn FolderLook paper_folder_look(Theme* base, skin::FolderStyle shape)
{
	bool dark         = style_is_dark(base);
	RLColor warm      = theme::mix(base.palette_orange, base.palette_peach, 0.35f);
	RLColor warm_soft = theme::mix(base.palette_yellow, base.palette_peach, 0.45f);
	RLColor warm_deep = theme::mix(base.palette_orange, base.palette_brown, 0.40f);
	RLColor body      = style_polar_surface(base, base.card_body, warm, dark ? 0.22f : 0.26f);
	RLColor panel     = style_polar_surface(base, base.card_title, warm_deep, dark ? 0.26f : 0.28f);
	RLColor front     = style_polar_surface(base, base.card_title, warm_soft, dark ? 0.30f : 0.30f);
	float radius      = 3.0f;
	if (shape == skin::FolderStyle.TRAY)
	{
		body = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.32f : 0.48f);
		panel = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.42f : 0.58f);
		front = style_polar_surface(base, base.surface_deep, warm, dark ? 0.26f : 0.36f);
		radius = 2.0f;
	}
	else if (shape == skin::FolderStyle.BOX)
	{
		body = style_polar_surface(base, base.card_title, warm_deep, dark ? 0.28f : 0.34f);
		panel = style_polar_surface(base, base.card_body, warm_deep, dark ? 0.36f : 0.42f);
		front = style_polar_surface(base, base.card_title, warm_soft, dark ? 0.22f : 0.28f);
		radius = 2.0f;
	}
	RLColor inset           = style_polar_surface(base, base.surface_deep, warm_deep, dark ? 0.22f : 0.20f);
	RLColor label           = style_polar_surface(base, base.card_body, base.palette_yellow, dark ? 0.18f : 0.16f);
	RLColor sheet           = style_polar_surface(base, base.card_body, warm_soft, dark ? 0.12f : 0.14f);
	RLColor highlight_color = style_polar_surface(base, base.card_body, base.palette_yellow, dark ? 0.35f : 0.35f);
	RLColor eff_body        = style_effective(body, base);
	RLColor eff_panel       = style_effective(panel, base);
	RLColor eff_label       = style_effective(label, base);
	RLColor border = theme::ensure_contrast(
		theme::mix(base.card_border, warm_deep, dark ? 0.38f : 0.42f),
		eff_body,
		1.5f
	);
	RLColor text       = theme::ensure_contrast(base.card_text, eff_panel, 4.5f);
	RLColor label_text = theme::ensure_contrast(base.card_text, eff_label, 4.5f);
	RLColor accent = theme::ensure_contrast(
		theme::mix(base.palette_red, base.palette_rose, dark ? 0.20f : 0.25f),
		eff_body,
		3.0f
	);
	FolderLook look = {
		.style = shape,
		.body = body,
		.panel = panel,
		.inset = inset,
		.front = front,
		.border = border,
		.text = text,
		.label = label,
		.label_text = label_text,
		.accent = accent,
		.shadow = theme::with_alpha(theme::mix(base.shadow, base.overlay, 0.20f), dark ? 225 : 145),
		.sheet = sheet,
		.highlight = theme::with_alpha(highlight_color, dark ? 90 : 85),
		.led = accent,
		.radius = radius,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.blueprint = false,
		.terminal = false,
		.border_enabled = false,
	};
	apply_folder_shape(&look, shape);
	return look;
}

fn void paper_sheets_stack(FolderMotif* m)
{
	FolderLook* look = &m.look;
	float px         = m.px;
	float sheet_w    = 36.0f * px;
	float sheet_h    = 29.0f * px;
	int count        = m.collapsed ? 2 : 3;
	float bottom;
	if (m.collapsed)
	{
		bottom = m.bounds.y + m.bounds.height - 10.0f * px;
	}
	else if (look.rails)
	{
		bottom = m.bounds.y + m.bounds.height - 22.0f;
	}
	else if (look.lid)
	{
		bottom = m.bounds.y + m.bounds.height - 24.0f;
	}
	else
	{
		bottom = m.bounds.y + m.bounds.height - 26.0f;
	}
	float right = m.bounds.x + m.bounds.width - 24.0f * px;
	if (right - sheet_w - (float)(count - 1) * 8.0f * px < m.bounds.x + 8.0f * px) return;
	float step = 8.0f * px;
	float rise = 4.0f * px;
	for (int j = count - 1; j >= 0; j--)
	{
		float x      = right - sheet_w - (float)j * step;
		float y      = bottom - sheet_h - (float)j * rise;
		Rect page    = { .x = x, .y = y, .width = sheet_w, .height = sheet_h };
		RLColor fill = theme::mix(look.sheet, look.body, 0.06f + 0.06f * (float)j);
		fill.a = 255;
		s_rounded_rect(
			{ .x = x + 1.0f * px, .y = y + 1.5f * px, .width = sheet_w, .height = sheet_h },
			1.0f * px,
			theme::with_alpha(look.shadow, 42)
		);
		s_rounded_rect(page, 1.0f * px, fill);
		if (j == 0)
		{
			render::render_workspace_line(
				{ x + 6.0f * px, y + 6.0f * px },
				{ x + sheet_w - 6.0f * px, y + 6.0f * px },
				1.0f * px,
				theme::with_alpha(look.border, 65)
			);
		}
	}
}

fn void paper_folder_front_motif(FolderMotif* m)
{
	FolderLook* look = &m.look;
	float px         = m.px;
	if (look.rails)
	{
		float top = m.bounds.y + m.bounds.height - 28.0f;
		render::render_workspace_line(
			{ m.bounds.x + 10.0f, top + 3.0f },
			{ m.bounds.x + m.bounds.width - 10.0f, top + 3.0f },
			1.0f * px,
			theme::with_alpha(look.highlight, 110)
		);
		render::render_workspace_line(
			{ m.bounds.x + 14.0f, top + 18.0f },
			{ m.bounds.x + m.bounds.width - 14.0f, top + 18.0f },
			1.0f * px,
			theme::with_alpha(look.border, 70)
		);
		return;
	}
	if (look.lid)
	{
		float top = m.bounds.y + m.bounds.height - 30.0f;
		render::render_workspace_line(
			{ m.bounds.x + 10.0f, top + 2.0f },
			{ m.bounds.x + m.bounds.width - 10.0f, top + 2.0f },
			1.0f * px,
			theme::with_alpha(look.highlight, 110)
		);
		return;
	}
	float left  = m.bounds.x + 16.0f * px;
	float right = m.bounds.x + m.bounds.width - 16.0f * px;
	if (right <= left) return;
	float y = m.bounds.y + m.bounds.height - 19.0f;
	render::render_workspace_line({ left, y }, { right, y }, 1.0f * px, theme::with_alpha(look.border, 90));
}

fn void paper_folder_motif(FolderMotif* m)
{
	FolderLook* look = &m.look;
	if (m.front)
	{
		paper_folder_front_motif(m);
		return;
	}
	float px = m.px;
	if (look.rails)
	{
		Rect area = m.well;
		if (area.width <= 0.0f || area.height <= 0.0f) area = m.body;
		if (area.width > 20.0f * px && area.height > 14.0f * px)
		{
			RLColor grain = theme::with_alpha(look.highlight, 55);
			float inset   = 10.0f * px;
			float y1      = area.y + area.height * 0.34f;
			float y2      = area.y + area.height * 0.66f;
			render::render_workspace_line(
				{ area.x + inset, y1 },
				{ area.x + area.width - inset, y1 },
				1.0f * px,
				grain
			);
			render::render_workspace_line(
				{ area.x + inset * 1.6f, y2 },
				{ area.x + area.width - inset * 1.6f, y2 },
				1.0f * px,
				grain
			);
		}
	}
	else if (look.lid && !m.collapsed && m.well.width > 20.0f * px && m.well.height > 12.0f * px)
	{
		float y = m.well.y + m.well.height * 0.20f;
		render::render_workspace_line(
			{ m.well.x + 8.0f * px, y },
			{ m.well.x + m.well.width - 8.0f * px, y },
			1.0f * px,
			theme::with_alpha(look.border, 45)
		);
	}
	paper_sheets_stack(m);
}