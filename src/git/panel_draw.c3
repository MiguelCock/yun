module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::theme;
import yun::ui;

fn void draw_button(Rect rect, String label, bool enabled, float text_size)
{
	ui::ButtonStyle style  = ui::button_style();
	ui::ControlState state = ui::control_state(rect, enabled, false);
	ui::button_draw(ui::font(), rect, label, text_size, state, style);
	if (enabled && ui::pointer_in(rect, rl::get_mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
}

fn void Panel.draw_branch(&self, State* git, Rect header, float text_size)
{
	Rect row = {
		.x = header.x,
		.y = header.y + header.height,
		.width = header.width,
		.height = ui::pxf(BRANCH_H),
	};
	RLVector2 mouse            = rl::get_mouse_position();
	ui::ListRowStyle row_style = ui::list_row_style();
	ui::ControlState state = ui::control_state_full(
		row,
		mouse,
		rl::is_mouse_button_down(rl::RLMouseButton.LEFT),
		true,
		false,
		false,
		false
	);
	RLColor fill = ui::list_row_fill(state, row_style);
	if (fill[3] != 0)
	{
		ui::row(
			{ .x = row.x + ui::pxf(4.0f), .y = row.y, .width = row.width - ui::pxf(8.0f), .height = row.height },
			fill
		);
	}
	if (ui::pointer_in(row, mouse) && (state == ui::ControlState.HOVER || state == ui::ControlState.PRESSED))
	{
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	}
	@pool()
	{
		String label;
		if (git.error.kind != GitErrorKind.NONE && !git.is_repo)
		{
			label = git.error.message;
		}
		else if (!git.is_repo)
		{
			label = "Not a Git repository";
		}
		else if (git.has_status && git.status.detached)
		{
			label = "HEAD detached";
		}
		else if (git.has_status && git.status.branch.len > 0)
		{
			if (git.status.upstream.len > 0)
			{
				label = string::format(
					tmem,
					"%s  [%s]  +%d -%d",
					git.status.branch,
					git.status.upstream,
					(long)git.status.ahead,
					(long)git.status.behind
				);
			}
			else
			{
				label = string::format(
					tmem,
					"%s  +%d -%d",
					git.status.branch,
					(long)git.status.ahead,
					(long)git.status.behind
				);
			}
		}
		else
		{
			label = "Loading status...";
		}
		rl::draw_text_ex(
			ui::font(),
			label.zstr_tcopy(),
			{ row.x + ui::pxf(PAD), row.y + (row.height - text_size) * 0.5f },
			text_size,
			0.0f,
			row_style.meta
		);
	};
}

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
	RLColor border = self.commit_focus ? field_style.focus_border : field_style.border;
	ui::rounded_rect_lines(message, field_style.radius, 1.0f, border);
	if (ui::pointer_in(message, rl::get_mouse_position()))
	{
		ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
	}

	if (self.message_len == 0)
	{
		rl::draw_text_ex(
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
				float base_y = message.y + ui::pxf(5.0f);
				float line_y = (float)(line - self.commit_scroll) * (float)ui::tpx(15);
				int y        = (int)(base_y + line_y);
				String text  = (String)self.message[line_start:i - line_start];
				@pool()
				{
					rl::draw_text_ex(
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

fn void Panel.draw_branch_picker(&self, State* git, Canvas* canvas, float text_size)
{
	if (!self.branch_open) return;
	Rect panel = self.rect(canvas);
	Rect modal = self.branch_modal_rect(canvas);
	ui::modal_scrim(panel);
	ui::modal_panel(modal);
	rl::draw_text_ex(
		ui::font(),
		self.branch_create ? "New branch" : "Switch branch",
		{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(10.0f) },
		(float)ui::tpx(15),
		0.0f,
		theme::current()
		.panel_text);
	if (self.branch_warning.len > 0)
	{
		rl::draw_text_ex(
			ui::font(),
			self.branch_warning.zstr_tcopy(),
			{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(30.0f) },
			(float)ui::tpx(11),
			0.0f,
			theme::current()
			.git_conflict);
	}

	if (self.branch_create)
	{
		@pool()
		{
			String current = git.has_status && git.status.branch.len > 0 ? git.status.branch : "HEAD";
			String hint    = string::format(tmem, "Create from %s", current);
			rl::draw_text_ex(
				ui::font(),
				hint.zstr_tcopy(),
				{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(34.0f) },
				(float)ui::tpx(12),
				0.0f,
				theme::current()
				.panel_dim);
		};
		Rect field = {
			.x = modal.x + ui::pxf(14.0f),
			.y = modal.y + ui::pxf(54.0f),
			.width = modal.width - ui::pxf(28.0f),
			.height = ui::pxf(28.0f),
		};
		ui::TextFieldStyle field_style = ui::text_field_style();
		field_style.padding_x = ui::pxf(6.0f);
		field_style.padding_y = ui::pxf(5.0f);
		ui::TextFieldView field_view = {
			.text = self.branch_input_view(),
			.placeholder = "branch-name",
			.caret = (usz)self.branch_input_len,
			.scroll = 0.0f,
			.active = true,
		};
		ui::text_field_draw(ui::font(), field, field_view, text_size, ui::ControlState.FOCUSED, field_style);
		if (ui::pointer_in(field, rl::get_mouse_position()))
		{
			ui::request_cursor(rl::RLMouseCursor.IBEAM, 4);
		}
		Rect create = {
			.x = modal.x + ui::pxf(14.0f),
			.y = modal.y + modal.height - ui::pxf(34.0f),
			.width = (modal.width - ui::pxf(36.0f)) / 2.0f,
			.height = ui::pxf(24.0f),
		};
		Rect cancel = {
			.x = create.x + create.width + ui::pxf(8.0f),
			.y = create.y,
			.width = create.width,
			.height = create.height,
		};
		draw_button(create, "Create", self.branch_input_len > 0 && !git.busy_or_refreshing(), (float)ui::tpx(12));
		draw_button(cancel, "Cancel", true, (float)ui::tpx(12));
		return;
	}

	Rect list                  = self.branch_list_rect(canvas);
	ui::ScrollList branch_list = self.branch_scroll_list(git, canvas);
	rl::begin_scissor_mode((int)list.x, (int)list.y, (int)list.width, (int)list.height);
	if (git.branches.len() == 0)
	{
		if (git.branches_loaded)
		{
			ui::empty_state(ui::font(), list, "No local branches", "Create a branch to get started.");
		}
		else
		{
			ui::loading_state(ui::font(), list, "Loading branches...");
		}
	}
	int last                   = math::min(self.branch_scroll + branch_list.visible_rows(), (int)git.branches.len());
	RLVector2 mouse            = rl::get_mouse_position();
	bool mouse_down            = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle row_style = ui::list_row_style();
	for (int i = self.branch_scroll; i < last; i++)
	{
		GitBranch* branch      = &git.branches[i];
		Rect row               = branch_list.row_rect(i);
		bool selected          = i == self.branch_selected;
		ui::ControlState state = ui::control_state_full(row, mouse, mouse_down, true, false, selected, false);
		RLColor fill           = ui::list_row_fill(state, row_style);
		if (fill[3] != 0)
		{
			ui::row(
				{ .x = row.x + ui::pxf(4.0f), .y = row.y, .width = row.width - ui::pxf(8.0f), .height = row.height },
				fill
			);
		}
		if (ui::pointer_in(row, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		}
		RLColor name_color = ui::list_row_text_color(state, row_style);
		rl::draw_text_ex(
			ui::font(),
			branch.current ? "*" : " ",
			{ row.x + ui::pxf(10.0f), row.y + ui::pxf(2.0f) },
			(float)ui::tpx(13),
			0.0f,
			row_style.meta
		);
		@pool()
		{
			rl::draw_text_ex(
				ui::font(),
				branch.name.zstr_tcopy(),
				{ row.x + ui::pxf(24.0f), row.y + ui::pxf(2.0f) },
				(float)ui::tpx(13),
				0.0f,
				name_color
			);
		};
		if (branch.upstream.len > 0)
		{
			@pool()
			{
				float width = ui::measure_text(ui::font(), branch.upstream, (float)ui::tpx(11));
				rl::draw_text_ex(
					ui::font(),
					branch.upstream.zstr_tcopy(),
					{ row.x + row.width - width - ui::pxf(10.0f), row.y + ui::pxf(4.0f) },
					(float)ui::tpx(11),
					0.0f,
					row_style.meta
				);
			};
		}
	}
	rl::end_scissor_mode();

	Rect switch_button = {
		.x = modal.x + ui::pxf(14.0f),
		.y = modal.y + modal.height - ui::pxf(34.0f),
		.width = (modal.width - ui::pxf(36.0f)) / 2.0f,
		.height = ui::pxf(24.0f),
	};
	Rect new_button = {
		.x = switch_button.x + switch_button.width + ui::pxf(8.0f),
		.y = switch_button.y,
		.width = switch_button.width,
		.height = switch_button.height,
	};
	bool can_switch = self.branch_selected >= 0 && self.branch_selected < (int)git.branches.len()
		&& !git.branches[self.branch_selected].current
		&& !git.busy;
	draw_button(switch_button, "Switch", can_switch, (float)ui::tpx(12));
	draw_button(new_button, "New", !git.busy_or_refreshing(), (float)ui::tpx(12));
}

fn void Panel.draw(&self, State* git, Canvas* canvas, float text_size)
{
	if (!self.visible) return;
	Rect panel           = self.rect(canvas);
	Rect header          = self.header_rect(canvas);
	Rect list            = self.list_rect(canvas);
	ui::PanelStyle style = ui::panel_style();
	style.radius = 0.0f;
	if (self.focused) style.border = theme::current().focus_ring;
	ui::panel_draw(panel, style);
	ui::panel_header_draw(ui::font(), header, "SOURCE CONTROL", (float)ui::tpx(14), style);

	Rect refresh = {
		.x = header.x + header.width - ui::pxf(64.0f),
		.y = header.y + ui::pxf(5.0f),
		.width = ui::pxf(56.0f),
		.height = ui::pxf(20.0f),
	};
	draw_button(refresh, "Refresh", true, (float)ui::tpx(12));

	self.draw_branch(git, header, (float)ui::tpx(13));

	Rect remote = self.remote_rect(canvas);
	if (git.is_repo)
	{
		float gap         = ui::pxf(4.0f);
		float button_w    = (remote.width - ui::pxf(PAD) * 2.0f - gap * 3.0f) / 4.0f;
		float x           = remote.x + ui::pxf(PAD);
		float button_y    = remote.y + ui::pxf(2.0f);
		Rect fetch_button = { .x = x, .y = button_y, .width = button_w, .height = ui::pxf(21.0f) };
		x += button_w + gap;
		Rect pull_button = { .x = x, .y = button_y, .width = button_w, .height = fetch_button.height };
		x += button_w + gap;
		Rect push_button = { .x = x, .y = button_y, .width = button_w, .height = fetch_button.height };
		x += button_w + gap;
		Rect sync_button = { .x = x, .y = button_y, .width = button_w, .height = fetch_button.height };
		bool upstream    = self.needs_publish(git);
		draw_button(fetch_button, "Fetch", self.can_remote(git), (float)ui::tpx(11));
		draw_button(pull_button, "Pull", self.can_pull(git), (float)ui::tpx(11));
		draw_button(push_button, upstream ? "Publish" : "Push", self.can_push(git), (float)ui::tpx(11));
		draw_button(sync_button, git.sync_pending ? "Syncing" : "Sync", self.can_pull(git), (float)ui::tpx(11));
	}

	rl::begin_scissor_mode((int)list.x, (int)list.y, (int)list.width, (int)list.height);
	if (!git.is_repo)
	{
		String message = git.error.kind == GitErrorKind.NONE ? "Not a Git repository" : git.error.message;
		ui::empty_state(ui::font(), list, message, "Open a folder inside a Git repository.");
	}
	else if (!git.has_status)
	{
		ui::loading_state(ui::font(), list, "Loading status...");
	}
	else if (self.rows.len() == 0
		|| (self.staged == 0 && self.changes == 0 && self.untracked == 0 && self.conflicts == 0))
	{
		ui::empty_state(ui::font(), list, "No changes", "The working tree is clean.");
	}
	else
	{
		ui::ScrollList list_scroll = self.list_scroll(canvas);
		int last                   = math::min(self.scroll + list_scroll.visible_rows(), (int)self.rows.len());
		RLVector2 mouse            = rl::get_mouse_position();
		bool mouse_down            = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
		ui::ListRowStyle row_style = ui::list_row_style();
		for (int i = self.scroll; i < last; i++)
		{
			Rect row         = list_scroll.row_rect(i);
			PanelRow current = self.rows[i];
			if (!row_is_file(current.kind))
			{
				Rect section = { .x = row.x, .y = row.y, .width = row.width, .height = ui::pxf(SECTION_H) };
				switch (current.kind)
				{
					case PanelRowKind.CONFLICT_HEADER:
						ui::section_draw(ui::font(), section, "Merge Changes", self.conflicts, (float)ui::tpx(12));
					case PanelRowKind.STAGED_HEADER:
						ui::section_draw(ui::font(), section, "Staged Changes", self.staged, (float)ui::tpx(12));
					case PanelRowKind.CHANGES_HEADER:
						ui::section_draw(ui::font(), section, "Changes", self.changes, (float)ui::tpx(12));
					case PanelRowKind.UNTRACKED_HEADER:
						ui::section_draw(ui::font(), section, "Untracked", self.untracked, (float)ui::tpx(12));
					case PanelRowKind.FILE_CONFLICT:
					case PanelRowKind.FILE_STAGED:
					case PanelRowKind.FILE_UNSTAGED:
					case PanelRowKind.FILE_UNTRACKED:
						break;
				}
				continue;
			}
			bool selected          = i == self.selected;
			ui::ControlState state = ui::control_state_full(row, mouse, mouse_down, true, false, selected, false);
			RLColor fill           = ui::list_row_fill(state, row_style);
			if (fill[3] != 0)
			{
				ui::row(
					{
						.x = row.x + ui::pxf(4.0f),
						.y = row.y,
						.width = row.width - ui::pxf(8.0f),
						.height = row.height
					},
					fill
				);
			}
			if (ui::pointer_in(row, mouse))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			}
			GitEntry* entry = self.entry_for(git, current.entry);
			if (!entry) continue;
			char badge     = entry_badge(entry);
			char[2] letter = { badge, 0 };
			rl::draw_text_ex(
				ui::font(),
				(ZString)&letter[0],
				{ row.x + ui::pxf(8.0f), row.y + ui::pxf(3.0f) },
				(float)ui::tpx(13),
				0.0f,
				entry_color(entry)
			);
			@pool()
			{
				rl::draw_text_ex(
					ui::font(),
					entry.path.zstr_tcopy(),
					{ row.x + ui::pxf(26.0f), row.y + ui::pxf(3.0f) },
					(float)ui::tpx(13),
					0.0f,
					ui::list_row_text_color(state, row_style)
				);
			};
		}
	}
	rl::end_scissor_mode();
	int visible_rows = self.visible_rows(canvas);
	if ((int)self.rows.len() > visible_rows)
	{
		Rect track = {
			.x = list.x + list.width - ui::pxf(4.0f),
			.y = list.y,
			.width = ui::pxf(3.0f),
			.height = list.height,
		};
		ui::draw_scrollbar(
			track,
			(float)self.rows.len(),
			(float)visible_rows,
			(float)self.scroll,
			false,
			theme::current()
			.editor_scrollbar, theme::current().panel_dim, theme::current().panel_text);
	}

	if (git.error.kind != GitErrorKind.NONE && git.is_repo)
	{
		rl::draw_text_ex(
			ui::font(),
			git.error.message.zstr_tcopy(),
			{ panel.x + ui::pxf(PAD), list.y + list.height - ui::pxf(18.0f) },
			(float)ui::tpx(12),
			0.0f,
			theme::current()
			.git_conflict);
	}

	self.draw_commit(git, canvas, (float)ui::tpx(13));

	if (self.confirm_open)
	{
		ui::modal_scrim(panel);
		Rect modal = {
			.x = panel.x + panel.width / 2.0f - ui::pxf(150.0f),
			.y = panel.y + panel.height / 2.0f - ui::pxf(50.0f),
			.width = ui::pxf(300.0f),
			.height = ui::pxf(100.0f),
		};
		ui::modal_panel(modal);
		rl::draw_text_ex(
			ui::font(),
			"Discard changes?",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(16.0f) },
			(float)ui::tpx(15),
			0.0f,
			theme::current()
			.panel_text);
		rl::draw_text_ex(
			ui::font(),
			"This cannot be undone.",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(38.0f) },
			(float)ui::tpx(12),
			0.0f,
			theme::current()
			.panel_dim);
		Rect discard = {
			.x = modal.x + ui::pxf(16.0f),
			.y = modal.y + modal.height - ui::pxf(36.0f),
			.width = ui::pxf(110.0f),
			.height = ui::pxf(24.0f),
		};
		Rect cancel = {
			.x = modal.x + modal.width - ui::pxf(126.0f),
			.y = discard.y,
			.width = ui::pxf(110.0f),
			.height = ui::pxf(24.0f),
		};
		draw_button(discard, "Discard", true, (float)ui::tpx(12));
		draw_button(cancel, "Cancel", true, (float)ui::tpx(12));
	}

	if (self.error_open)
	{
		ui::modal_scrim(panel);
		Rect modal = {
			.x = panel.x + panel.width / 2.0f - ui::pxf(170.0f),
			.y = panel.y + panel.height / 2.0f - ui::pxf(90.0f),
			.width = ui::pxf(340.0f),
			.height = ui::pxf(180.0f),
		};
		ui::modal_panel(modal);
		rl::draw_text_ex(
			ui::font(),
			git.error.message.zstr_tcopy(),
			{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(12.0f) },
			(float)ui::tpx(14),
			0.0f,
			theme::current()
			.panel_text);
		String detail = git.error.detail.len > 0 ? git.error.detail : "No additional details.";
		int line      = 0;
		usz start     = 0;
		for (usz i = 0; i <= detail.len && line < 8; i++)
		{
			if (i < detail.len && detail[i] != '\n') continue;
			if (i > start)
			{
				String row = detail[start:i - start];
				@pool()
				{
					rl::draw_text_ex(
						ui::font(),
						row.zstr_tcopy(),
						{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(38.0f + (float)line * 17.0f) },
						(float)ui::tpx(12),
						0.0f,
						theme::current()
						.panel_dim);
				};
			}
			line++;
			start = i + 1;
		}
		rl::draw_text_ex(
			ui::font(),
			"Esc: close",
			{ modal.x + modal.width - ui::pxf(70.0f), modal.y + modal.height - ui::pxf(24.0f) },
			(float)ui::tpx(11),
			0.0f,
			theme::current()
			.panel_disabled);
	}

	self.draw_branch_picker(git, canvas, text_size);
}