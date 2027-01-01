module yun::ui;

import raylib6::rl;
import std::math;
import yun::skin;
import yun::theme;

fn Rect screen_rect()
{
	return {
		.x = 0.0f,
		.y = 0.0f,
		.width = (float)rl::get_screen_width(),
		.height = (float)rl::get_screen_height(),
	};
}

fn Rect panel_header_rect(Rect panel, float header_height)
{
	float height = math::min(header_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return { .x = panel.x, .y = panel.y, .width = panel.width, .height = height };
}

fn Rect panel_body_rect(Rect panel, float header_height)
{
	float height = math::min(header_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return {
		.x = panel.x,
		.y = panel.y + height,
		.width = panel.width,
		.height = panel.height - height,
	};
}

fn void panel_header_surface(Rect header, PanelStyle style)
{
	if (header.height <= 0.0f || header.width <= 0.0f) return;
	surface_draw_top(header, style.header_bg, style.radius, skin::SurfaceId.PANEL_HEADER);
}

struct HeaderIconLayout
{
	Rect icon;
	Rect title;
}

fn HeaderIconLayout header_icon_layout(Rect header, float pad_x, float pad_y, float icon_size, float gap)
{
	Rect icon = {
		.x = header.x + pad_x,
		.y = header.y + pad_y,
		.width = icon_size,
		.height = icon_size,
	};
	float title_x = icon.x + icon_size + gap;
	Rect title = {
		.x = title_x,
		.y = header.y + pad_y,
		.width = math::max(0.0f, header.x + header.width - title_x - pad_x),
		.height = math::max(0.0f, header.height - pad_y * 2.0f),
	};
	return { .icon = icon, .title = title };
}

fn void panel_header_draw(RLFont font, Rect header, String title, float text_size, PanelStyle style)
{
	if (header.height <= 0.0f || header.width <= 0.0f) return;
	panel_header_surface(header, style);
	RLColor separator = style.separator;
	float sep_h       = BORDER_HAIRLINE;
	rl::draw_rectangle_rec(
		{ .x = header.x, .y = header.y + header.height - sep_h, .width = header.width, .height = sep_h },
		separator
	);
	float pad = pxf((float)HEADER_PAD_X);
	@pool()
	{
		String shown = elide_text(font, title, text_size, header.width - pad * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			text_draw_ex(
				font,
				shown.zstr_tcopy(),
				{ header.x + pad, header.y + (header.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				style.header_text
			);
		}
	};
}

fn void modal_scrim(Rect screen)
{
	rl::draw_rectangle_rec(screen, theme::current().overlay_scrim);
}

fn void modal_scrim_full()
{
	modal_scrim(screen_rect());
}

fn void modal_panel(Rect r)
{
	panel_draw(r, modal_style());
}

fn Rect popover_place(Rect anchor, float width, float height, float screen_w, float screen_h, float gap, float margin)
{
	float x = anchor.x;
	if (x + width > screen_w - margin) x = anchor.x + anchor.width - width;
	float max_x = screen_w - margin - width;
	if (max_x < margin)
	{
		x = margin;
	}
	else
	{
		if (x < margin) x = margin;
		if (x > max_x) x = max_x;
	}
	float y = anchor.y + anchor.height + gap;
	if (y + height > screen_h - margin)
	{
		float above = anchor.y - gap - height;
		if (above >= margin)
		{
			y = above;
		}
		else
		{
			y = screen_h - margin - height;
			if (y < margin) y = margin;
		}
	}
	return { .x = x, .y = y, .width = width, .height = height };
}

fn void popover_draw(Rect r)
{
	PanelStyle style = modal_style();
	panel_draw(r, style);
}

fn Rect footer_rect(Rect panel, float footer_height)
{
	float height = math::min(footer_height, panel.height);
	if (height < 0.0f) height = 0.0f;
	return {
		.x = panel.x,
		.y = panel.y + panel.height - height,
		.width = panel.width,
		.height = height,
	};
}

fn void footer_draw(RLFont font, Rect footer, String hint, float text_size)
{
	if (footer.height <= 0.0f || footer.width <= 0.0f) return;
	RLColor separator = theme::current().separator;
	rl::draw_rectangle_rec(
		{ .x = footer.x, .y = footer.y, .width = footer.width, .height = BORDER_HAIRLINE },
		separator
	);
	if (hint.len == 0) return;
	float pad = pxf((float)HEADER_PAD_X);
	@pool()
	{
		String shown = elide_text(font, hint, text_size, footer.width - pad * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			text_draw_ex(
				font,
				shown.zstr_tcopy(),
				{ footer.x + pad, footer.y + (footer.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				theme::current().panel_dim
			);
		}
	};
}

fn Rect section_rect(Rect area, float height)
{
	float h = math::min(height, area.height);
	if (h < 0.0f) h = 0.0f;
	return { .x = area.x, .y = area.y, .width = area.width, .height = h };
}

fn void section_draw(RLFont font, Rect r, String label, int count, float text_size)
{
	float pad = pxf((float)HEADER_PAD_X);
	@pool()
	{
		float count_w      = 0.0f;
		String shown_count = "";
		if (count >= 0)
		{
			shown_count = string::format(tmem, "%d", (long)count);
			count_w = measure_text(font, shown_count, text_size);
		}
		float max_label      = r.width - pad * 2.0f - (count_w > 0.0f ? count_w + pxf(8.0f) : 0.0f);
		String shown         = elide_text(font, label, text_size, max_label);
		RLVector2 label_size = measure_text_size(font, shown, text_size);
		float text_h         = label_size[1] > 0.0f ? label_size[1] : text_size;
		float y              = r.y + (r.height - text_h) * 0.5f;
		if (shown.len > 0)
		{
			text_draw_ex(font, shown.zstr_tcopy(), { r.x + pad, y }, text_size, 0.0f, theme::current().header_text);
		}
		if (shown_count.len > 0)
		{
			RLVector2 count_size = measure_text_size(font, shown_count, text_size);
			float count_y        = r.y + (r.height - count_size[1]) * 0.5f;
			text_draw_ex(
				font,
				shown_count.zstr_tcopy(),
				{ r.x + r.width - pad - count_w, count_y },
				text_size,
				0.0f,
				theme::current().panel_dim
			);
		}
	};
}