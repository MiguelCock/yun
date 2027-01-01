module yun::ui;

import std::math;
import std::math::geometry;
import yun::theme;

struct DialogLayout
{
	Rect panel;
	Rect header;
	Rect body;
	Rect footer;
}

fn DialogLayout dialog_layout(
	Rect screen,
	float width,
	float height,
	float margin,
	float header_height,
	float footer_height
)
{
	float max_width  = math::max(0.0f, screen.width - margin * 2.0f);
	float max_height = math::max(0.0f, screen.height - margin * 2.0f);
	float actual_w   = math::min(width, max_width);
	float actual_h   = math::min(height, max_height);
	Rect panel = {
		.x = screen.x + (screen.width - actual_w) * 0.5f,
		.y = screen.y + (screen.height - actual_h) * 0.5f,
		.width = actual_w,
		.height = actual_h,
	};
	Rect header = panel_header_rect(panel, header_height);
	Rect footer = footer_rect(panel, footer_height);
	Rect body = {
		.x = panel.x,
		.y = header.y + header.height,
		.width = panel.width,
		.height = math::max(0.0f, footer.y - (header.y + header.height)),
	};
	return { .panel = panel, .header = header, .body = body, .footer = footer };
}

fn void dialog_draw_panel(DialogLayout layout)
{
	PanelStyle style = modal_style();
	panel_draw(layout.panel, style);
	if (layout.header.height > 0.0f)
	{
		rounded_rect(
			{
				.x = layout.header.x,
				.y = layout.header.y + layout.header.height - 1.0f,
				.width = layout.header.width,
				.height = 1.0f,
			},
			0.0f,
			theme::current().separator
		);
	}
	if (layout.footer.height > 0.0f)
	{
		rounded_rect(
			{
				.x = layout.footer.x,
				.y = layout.footer.y,
				.width = layout.footer.width,
				.height = 1.0f,
			},
			0.0f,
			theme::current().separator
		);
	}
}

fn void dialog_draw_surface(Rect screen, DialogLayout layout)
{
	modal_scrim(screen);
	dialog_draw_panel(layout);
}