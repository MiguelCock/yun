module yun::git;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::ui;

fn void Panel.draw_commit(&self, State* git, Canvas* canvas, float text_size)
{
	Rect commit                    = self.commit_rect(canvas);
	Rect message                   = git_commit_message_rect(commit);
	ui::TextFieldStyle field_style = ui::text_field_style();
	ui::rounded_rect(message, field_style.radius, field_style.bg);
	if (field_style.border_enabled)
	{
		RLColor border = self.commit_focus ? field_style.focus_border : field_style.border;
		ui::rounded_rect_lines(message, field_style.radius, ui::BORDER_HAIRLINE, border);
	}
	else if (self.commit_focus)
	{
		ui::focus_ring(message);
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
				float line_y  = (float)(line - self.commit_scroll) * ui::type_label();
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

	Rect commit_button = git_commit_button_rect(commit);
	Rect amend_button  = git_amend_button_rect(commit);
	draw_button(git_commit_button_widget(), commit_button, "Commit", self.can_commit(git), text_size);
	draw_button(
		git_amend_button_widget(),
		amend_button,
		"Amend",
		self.can_commit(git) && !git.status.initial,
		text_size
	);
	Rect stage_all   = git_stage_all_rect(commit);
	Rect unstage_all = git_unstage_all_rect(commit);
	Rect refresh     = git_commit_refresh_rect(commit);
	draw_button(git_stage_all_widget(), stage_all, "Stage All", count_paths(git, false) > 0, text_size);
	draw_button(git_unstage_all_widget(), unstage_all, "Unstage", count_paths(git, true) > 0, text_size);
	draw_button(git_commit_refresh_widget(), refresh, "Refresh", true, text_size);
}