module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::theme;
import yun::ui;

fn ui::ControlState git_control_state(ui::WidgetId id, bool enabled, bool selected)
{
	return ui::control_state_from(
		{
			.hovered = ui::interaction_is_hovered(id),
			.pressed = ui::interaction_is_pressed(id),
			.selected = selected,
			.disabled = !enabled,
		}
	);
}

fn void draw_button(ui::WidgetId widget, Rect rect, String label, bool enabled, float text_size)
{
	ui::ButtonStyle style  = ui::button_style();
	ui::ControlState state = git_control_state(widget, enabled, false);
	ui::button_draw(ui::font(), rect, label, text_size, state, style);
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

	Rect refresh = git_refresh_button_rect(header);
	draw_button(git_header_refresh_widget(), refresh, "Refresh", true, (float)ui::tpx(12));

	self.draw_branch(git, header, (float)ui::tpx(13));

	Rect remote = self.remote_rect(canvas);
	if (git.is_repo)
	{
		bool upstream = self.needs_publish(git);
		draw_button(
			git_remote_button_widget(0),
			git_remote_button_rect(remote, 0),
			"Fetch",
			self.can_remote(git),
			(float)ui::tpx(11)
		);
		draw_button(
			git_remote_button_widget(1),
			git_remote_button_rect(remote, 1),
			"Pull",
			self.can_pull(git),
			(float)ui::tpx(11)
		);
		draw_button(
			git_remote_button_widget(2),
			git_remote_button_rect(remote, 2),
			upstream ? "Publish" : "Push",
			self.can_push(git),
			(float)ui::tpx(11)
		);
		draw_button(
			git_remote_button_widget(3),
			git_remote_button_rect(remote, 3),
			git.sync_pending ? "Syncing" : "Sync",
			self.can_pull(git),
			(float)ui::tpx(11)
		);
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
			ui::ControlState state = git_control_state(git_row_widget(i), true, selected);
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
			GitEntry* entry = self.entry_for(git, current.entry);
			if (!entry) continue;
			char badge     = entry_badge(entry);
			char[2] letter = { badge, 0 };
			ui::ListRowLeadingLayout leading = ui::list_row_leading_layout(
				row,
				ui::pxf(8.0f),
				ui::pxf(3.0f),
				ui::pxf(18.0f),
				ui::pxf(8.0f),
				0.0f,
				true
			);
			ui::text_draw_ex(
				ui::font(),
				(ZString)&letter[0],
				{ leading.leading.x, leading.leading.y },
				(float)ui::tpx(13),
				0.0f,
				entry_color(entry)
			);
			ui::text_draw(
				ui::font(),
				entry.path,
				leading.label.x,
				leading.label.y,
				(float)ui::tpx(13),
				ui::list_row_text_color(state, row_style)
			);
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
			theme::current().editor_scrollbar,
			theme::current().panel_dim,
			theme::current().panel_text
		);
	}

	if (git.error.kind != GitErrorKind.NONE && git.is_repo)
	{
		ui::text_draw_ex(
			ui::font(),
			git.error.message.zstr_tcopy(),
			{ panel.x + ui::pxf(PAD), list.y + list.height - ui::pxf(18.0f) },
			(float)ui::tpx(12),
			0.0f,
			theme::current().git_conflict
		);
	}

	self.draw_commit(git, canvas, (float)ui::tpx(13));

	if (self.confirm_open)
	{
		ui::modal_scrim_full();
		Rect modal = git_confirm_modal_rect(panel);
		ui::modal_panel(modal);
		ui::text_draw_ex(
			ui::font(),
			"Discard changes?",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(16.0f) },
			(float)ui::tpx(15),
			0.0f,
			theme::current().panel_text
		);
		ui::text_draw_ex(
			ui::font(),
			"This cannot be undone.",
			{ modal.x + ui::pxf(16.0f), modal.y + ui::pxf(38.0f) },
			(float)ui::tpx(12),
			0.0f,
			theme::current().panel_dim
		);
		Rect discard = git_confirm_discard_rect(modal);
		Rect cancel  = git_confirm_cancel_rect(modal);
		draw_button(git_confirm_discard_widget(), discard, "Discard", true, (float)ui::tpx(12));
		draw_button(git_confirm_cancel_widget(), cancel, "Cancel", true, (float)ui::tpx(12));
	}

	if (self.error_open)
	{
		ui::modal_scrim_full();
		Rect modal = git_error_modal_rect(panel);
		ui::modal_panel(modal);
		ui::text_draw_ex(
			ui::font(),
			git.error.message.zstr_tcopy(),
			{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(12.0f) },
			(float)ui::tpx(14),
			0.0f,
			theme::current().panel_text
		);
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
					ui::text_draw_ex(
						ui::font(),
						row.zstr_tcopy(),
						{ modal.x + ui::pxf(14.0f), modal.y + ui::pxf(38.0f + (float)line * 17.0f) },
						(float)ui::tpx(12),
						0.0f,
						theme::current().panel_dim
					);
				};
			}
			line++;
			start = i + 1;
		}
		ui::text_draw_ex(
			ui::font(),
			"Esc: close",
			{ modal.x + modal.width - ui::pxf(70.0f), modal.y + modal.height - ui::pxf(24.0f) },
			(float)ui::tpx(11),
			0.0f,
			theme::current().panel_disabled
		);
	}

	self.draw_branch_picker(git, canvas, text_size);
}