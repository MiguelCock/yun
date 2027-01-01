module yun::console;

import raylib6::rl;
import std::math::geometry;
import yun::theme;
import yun::ui;

fn void ConsolePanel.draw_path_bar(&self, Console* console, RLFont font)
{
	Rect field = self.path_field_rect();
	if (field.height < 1.0f) return;
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = ui::pxf((float)ui::SPACE_6);
	style.padding_y = ui::pxf((float)ui::SPACE_2);
	RLColor bg = style.bg;
	ui::rounded_rect(field, style.radius, bg);
	if (self.path_editing)
	{
		if (style.border_enabled)
		{
			ui::rounded_rect_lines(field, style.radius, 1.0f, style.focus_border);
		}
		else
		{
			ui::focus_ring(field);
		}
	}
	else if (style.border_enabled)
	{
		ui::rounded_rect_lines(field, style.radius, 1.0f, style.border);
	}
	float text_size = ui::type_small();
	float pad       = style.padding_x;
	float inner_w   = field.width - pad * 2.0f;
	if (inner_w <= 0.0f) return;
	@pool()
	{
		RLColor error_color = theme::current().diag_error;
		float error_w       = console.cwd_error.len > 0 ? ui::measure_text(font, console.cwd_error, text_size) : 0.0f;
		if (error_w > inner_w * 0.55f)
		{
			String shown_error = ui::elide_text(font, console.cwd_error, text_size, inner_w * 0.55f);
			error_w = ui::measure_text(font, shown_error, text_size);
			if (shown_error.len > 0)
			{
				ui::text_draw_in_rect(
					font,
					shown_error,
					{ .x = field.x + pad, .y = field.y, .width = inner_w, .height = field.height },
					field.x + field.width - pad - error_w,
					field.y + (field.height - text_size) / 2.0f,
					text_size,
					error_color
				);
			}
		}
		else if (console.cwd_error.len > 0)
		{
			ui::text_draw_in_rect(
				font,
				console.cwd_error,
				{ .x = field.x + pad, .y = field.y, .width = inner_w, .height = field.height },
				field.x + field.width - pad - error_w,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				error_color
			);
		}
		float path_w = inner_w - (error_w > 0.0f ? error_w + ui::pxf(8.0f) : 0.0f);
		if (path_w < ui::pxf(20.0f)) path_w = ui::pxf(20.0f);
		if (self.path_editing)
		{
			String view   = self.path_view();
			float caret_x = ui::text_caret_x(font, view, text_size, (usz)self.path_cursor);
			float scroll  = self.path_select_all
				? 0.0f
				: ui::text_scroll_to_caret(caret_x, path_w - ui::pxf(4.0f), 0.0f);
			Rect clip = {
				.x = field.x + pad,
				.y = field.y,
				.width = path_w,
				.height = field.height,
			};
			if (self.path_select_all && view.len > 0)
			{
				float selected_w = ui::measure_text(font, view, text_size);
				if (selected_w > path_w) selected_w = path_w;
				rl::draw_rectangle_rec(
					{
						.x = clip.x,
						.y = field.y + ui::pxf(3.0f),
						.width = selected_w,
						.height = field.height - ui::pxf(6.0f),
					},
					theme::current().editor_selection
				);
			}
			ui::text_draw_in_rect(
				font,
				view,
				clip,
				clip.x - scroll,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				style.text
			);
			float caret_screen = clip.x - scroll + caret_x;
			if (caret_screen < clip.x) caret_screen = clip.x;
			if (caret_screen > clip.x + clip.width - 1.0f) caret_screen = clip.x + clip.width - 1.0f;
			rl::draw_rectangle_rec(
				{
					.x = caret_screen,
					.y = field.y + ui::pxf(3.0f),
					.width = 1.0f,
					.height = field.height - ui::pxf(6.0f),
				},
				style.caret
			);
		}
		else
		{
			String display = console_display_cwd(tmem, console.root, console.cwd);
			String shown   = ui::elide_text(font, display, text_size, path_w);
			ui::text_draw_in_rect(
				font,
				shown,
				{ .x = field.x + pad, .y = field.y, .width = path_w, .height = field.height },
				field.x + pad,
				field.y + (field.height - text_size) / 2.0f,
				text_size,
				theme::ensure_contrast(theme::current().panel_text, bg, 4.5f)
			);
		}
	};
}