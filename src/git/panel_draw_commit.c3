module yun::git;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::input;
import yun::ui;

fn void Panel.draw_commit(&self, State* git, Canvas* canvas, float text_size)
{
	Rect commit = self.commit_rect(canvas);
	Rect message = {
		.x = commit.x + ui::pxf(PAD),
		.y = commit.y + ui::pxf(6.0f),
		.width = commit.width - ui::pxf(PAD * 2.0f),
		.height = ui::pxf(46.0f),
	};
	ui::TextFieldStyle field_style = ui::text_field_style();
	ui::rounded_rect(message, field_style.radius, field_style.bg);
	if (field_style.border_enabled)
	{
		RLColor border = self.commit_focus ? field_style.focus_border : field_style.border;
		ui::rounded_rect_lines(message, field_style.radius, 1.0f, border);
	}
	else if (self.commit_focus)
	{
		ui::focus_ring(message);
	}
	if (ui::pointer_in(message, input::mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}

	if (self.message_len == 0)
	{
		ui::text_draw_ex(
			ui::font(),
			"Commit message",
			{ message.x + ui::pxf(6.0f), message.y + ui::pxf(6.0f) },
			text_size,
			0.0f,
			field_style.placeholder
		);
	}
	else
	{
		int cursor_line = 0;
		for (int i = 0; i < self.message_cursor; i++)
		{
			if (self.message[i] == '\n') cursor_line++;
		}
		if (cursor_line < self.commit_scroll) self.commit_scroll = cursor_line;
		if (cursor_line >= self.commit_scroll + 2) self.commit_scroll = cursor_line - 1;
		int line       = 0;
		int line_start = 0;
		for (int i = 0; i <= self.message_len; i++)
		{
			bool end = i == self.message_len || self.message[i] == '\n';
			if (!end) continue;
			if (line >= self.commit_scroll && line < self.commit_scroll + 3)
			{
				float base_y  = message.y + ui::pxf(5.0f);
				float line_y  = (float)(line - self.commit_scroll) * (float)ui::tpx(15);
				int y         = (int)(base_y + line_y);
				String text   = (String)self.message[line_start:i - line_start];
				int sel_start = 0;
				int sel_end   = 0;
				self.message_selection(&sel_start, &sel_end);
				if (sel_start < sel_end)
				{
					int a = sel_start > line_start ? sel_start : line_start;
					int b = sel_end < i ? sel_end : i;
					if (a < b)
					{
						@pool()
						{
							float x1 = message.x + ui::pxf(
								6.0f
							) + ui::measure_text(ui::font(), text[0:a - line_start], text_size);
							float x2 = message.x + ui::pxf(
								6.0f
							) + ui::measure_text(ui::font(), text[0:b - line_start], text_size);
							rl::draw_rectangle_rec(
								{
									.x = x1,
									.y = (float)y,
									.width = math::max(1.0f, x2 - x1),
									.height = text_size,
								},
								ui::style_editor_selection()
							);
						};
					}
				}
				@pool()
				{
					ui::text_draw_ex(
						ui::font(),
						text.zstr_tcopy(),
						{ message.x + ui::pxf(6.0f), (float)y },
						text_size,
						0.0f,
						field_style.text
					);
				};
				if (self.message_cursor >= line_start && self.message_cursor <= i)
				{
					int column = self.message_cursor - line_start;
					@pool()
					{
						String prefix = text[0:column];
						float width   = ui::measure_text(ui::font(), prefix, text_size);
						rl::draw_rectangle_rec(
							{
								.x = message.x + ui::pxf(6.0f) + width,
								.y = (float)y,
								.width = 1.0f,
								.height = text_size,
							},
							field_style.caret
						);
					};
				}
			}
			line++;
			line_start = i + 1;
		}
	}

	float button_y = commit.y + ui::pxf(58.0f);
	float button_w = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(6.0f)) / 2.0f;
	Rect commit_button = {
		.x = commit.x + ui::pxf(PAD),
		.y = button_y,
		.width = button_w,
		.height = ui::pxf(22.0f),
	};
	Rect amend_button = {
		.x = commit_button.x + button_w + ui::pxf(6.0f),
		.y = button_y,
		.width = button_w,
		.height = ui::pxf(22.0f),
	};
	draw_button(commit_button, "Commit", self.can_commit(git), text_size);
	draw_button(amend_button, "Amend", self.can_commit(git) && !git.status.initial, text_size);

	float row2_y = button_y + ui::pxf(28.0f);
	float third  = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(12.0f)) / 3.0f;
	Rect stage_all = {
		.x = commit.x + ui::pxf(PAD),
		.y = row2_y,
		.width = third,
		.height = ui::pxf(22.0f),
	};
	Rect unstage_all = {
		.x = stage_all.x + third + ui::pxf(6.0f),
		.y = row2_y,
		.width = third,
		.height = ui::pxf(22.0f),
	};
	Rect refresh = {
		.x = unstage_all.x + third + ui::pxf(6.0f),
		.y = row2_y,
		.width = third,
		.height = ui::pxf(22.0f),
	};
	draw_button(stage_all, "Stage All", count_paths(git, false) > 0, text_size);
	draw_button(unstage_all, "Unstage", count_paths(git, true) > 0, text_size);
	draw_button(refresh, "Refresh", true, text_size);
}