module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::input;
import yun::theme;
import yun::ui;

fn void Panel.draw_branch(&self, State* git, Rect header, float text_size)
{
	Rect row = {
		.x = header.x,
		.y = header.y + header.height,
		.width = header.width,
		.height = ui::pxf(BRANCH_H),
	};
	RLVector2 mouse            = input::mouse_position();
	ui::ListRowStyle row_style = ui::list_row_style();
	ui::ControlState state = ui::control_state_full(
		row,
		mouse,
		input::mouse_button_down(rl::RLMouseButton.LEFT),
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
		ui::text_draw_ex(
			ui::font(),
			label.zstr_tcopy(),
			{ row.x + ui::pxf(PAD), row.y + (row.height - text_size) * 0.5f },
			text_size,
			0.0f,
			row_style.meta
		);
	};
}

fn void Panel.draw_branch_picker(&self, State* git, Canvas* canvas, float text_size)
{
	if (!self.branch_open) return;
	Rect modal = self.branch_modal_rect(canvas);
	ui::modal_scrim_full();
	ui::modal_panel(modal);
	ui::text_draw_ex(
		ui::font(),
		self.branch_create ? "New branch" : "Switch branch",
		{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(10.0f) },
		(float)ui::tpx(15),
		0.0f,
		theme::current().panel_text
	);
	if (self.branch_warning.len > 0)
	{
		ui::text_draw_ex(
			ui::font(),
			self.branch_warning.zstr_tcopy(),
			{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(30.0f) },
			(float)ui::tpx(11),
			0.0f,
			theme::current().git_conflict
		);
	}

	if (self.branch_create)
	{
		@pool()
		{
			String current = git.has_status && git.status.branch.len > 0 ? git.status.branch : "HEAD";
			String hint    = string::format(tmem, "Create from %s", current);
			ui::text_draw_ex(
				ui::font(),
				hint.zstr_tcopy(),
				{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(34.0f) },
				(float)ui::tpx(12),
				0.0f,
				theme::current().panel_dim
			);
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
		if (ui::pointer_in(field, input::mouse_position()))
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
	RLVector2 mouse            = input::mouse_position();
	bool mouse_down            = input::mouse_button_down(rl::RLMouseButton.LEFT);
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
		ui::ListRowLeadingLayout leading = ui::list_row_leading_layout(
			row,
			ui::pxf(10.0f),
			ui::pxf(2.0f),
			ui::pxf(14.0f),
			ui::pxf(10.0f),
			0.0f,
			true
		);
		ui::text_draw(
			ui::font(),
			branch.current ? "*" : " ",
			leading.leading.x,
			leading.leading.y,
			(float)ui::tpx(13),
			row_style.meta
		);
		ui::text_draw(ui::font(), branch.name, leading.label.x, leading.label.y, (float)ui::tpx(13), name_color);
		if (branch.upstream.len > 0)
		{
			@pool()
			{
				float width = ui::measure_text(ui::font(), branch.upstream, (float)ui::tpx(11));
				ui::text_draw_ex(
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