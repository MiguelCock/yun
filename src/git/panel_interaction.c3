module yun::git;

import std::math;
import yun::canvas;
import yun::ui;

const uint GIT_DOCK_BASE           = 100000;
const uint GIT_BUTTON_BASE         = 100100;
const uint GIT_ROW_BASE            = 110000;
const uint GIT_MODAL_BASE          = 1000000;
const uint GIT_BRANCH_ROW_BASE     = 1100000;
const uint GIT_DIFF_BASE           = 1200000;
const uint GIT_DIFF_ROW_BASE       = 1300000;
const uint GIT_CONFLICT_BASE       = 1400000;
const uint GIT_HISTORY_BASE        = 1500000;
const uint GIT_HISTORY_COMMIT_BASE = 1600000;
const uint GIT_HISTORY_FILE_BASE   = 1700000;
const uint GIT_ABORT_MODAL_BASE    = 500000;

fn ui::WidgetId git_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_DOCK_BASE);
}

fn ui::WidgetId git_list_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_DOCK_BASE + 1);
}

fn ui::WidgetId git_header_refresh_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE);
}

fn ui::WidgetId git_branch_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 1);
}

fn ui::WidgetId git_remote_button_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 10 + (uint)index);
}

fn ui::WidgetId git_commit_message_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 20);
}

fn ui::WidgetId git_commit_button_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 21);
}

fn ui::WidgetId git_amend_button_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 22);
}

fn ui::WidgetId git_stage_all_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 23);
}

fn ui::WidgetId git_unstage_all_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 24);
}

fn ui::WidgetId git_commit_refresh_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 25);
}

fn ui::WidgetId git_error_banner_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_BUTTON_BASE + 26);
}

fn ui::WidgetId git_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.DOCK, GIT_ROW_BASE + (uint)row);
}

fn ui::WidgetId git_branch_modal_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE);
}

fn ui::WidgetId git_branch_switch_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 1);
}

fn ui::WidgetId git_branch_new_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 2);
}

fn ui::WidgetId git_branch_create_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 3);
}

fn ui::WidgetId git_branch_cancel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 4);
}

fn ui::WidgetId git_branch_list_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 5);
}

fn ui::WidgetId git_branch_field_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 6);
}

fn ui::WidgetId git_branch_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_BRANCH_ROW_BASE + (uint)row);
}

fn ui::WidgetId git_error_modal_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 100);
}

fn ui::WidgetId git_confirm_modal_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 200);
}

fn ui::WidgetId git_confirm_discard_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 201);
}

fn ui::WidgetId git_confirm_cancel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_MODAL_BASE + 202);
}

fn ui::WidgetId git_diff_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_DIFF_BASE);
}

fn ui::WidgetId git_diff_body_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_DIFF_BASE + 1);
}

fn ui::WidgetId git_diff_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_DIFF_ROW_BASE + (uint)row);
}

fn ui::WidgetId git_conflict_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_CONFLICT_BASE);
}

fn ui::WidgetId git_conflict_button_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_CONFLICT_BASE + 1 + (uint)index);
}

fn ui::WidgetId git_abort_modal_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, GIT_ABORT_MODAL_BASE);
}

fn ui::WidgetId git_history_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_HISTORY_BASE);
}

fn ui::WidgetId git_history_commits_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_HISTORY_BASE + 1);
}

fn ui::WidgetId git_history_files_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_HISTORY_BASE + 2);
}

fn ui::WidgetId git_history_commit_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_HISTORY_COMMIT_BASE + (uint)row);
}

fn ui::WidgetId git_history_file_row_widget(int row)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, GIT_HISTORY_FILE_BASE + (uint)row);
}

fn void git_release_focus_scope(ui::InteractionScope* token)
{
	if (*token == 0) return;
	ui::interaction_focus_release(*token);
	*token = 0;
}

fn bool Panel.consume_error_semantic_action(&self, String message)
{
	if (ui::semantic_pending_action_count() == 0) return false;
	return ui::semantic_take_action_identity(
		git_error_modal_widget(),
		ui::SEMANTIC_ACTION_DISMISS,
		ui::SemanticRole.DIALOG,
		"git.error_modal",
		"Git error",
		message,
		"Dismiss to close the error dialog"
	);
}

fn bool Panel.consume_modal_semantic_actions(&self, State* git, double now)
{
	if (ui::semantic_pending_action_count() == 0) return false;
	if (self.branch_open)
	{
		if (self.branch_create)
		{
			if (ui::semantic_take_action_identity(
				git_branch_create_widget(),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
				ui::SemanticRole.BUTTON,
				"git.branch.create",
				"Create branch",
				self.branch_input_view(),
				"Create the branch from the current HEAD"
			))
			{
				if (self.branch_input_len > 0 && !git.busy_or_refreshing()) self.create_branch_from_input(git);
				return true;
			}
			if (ui::semantic_take_action_identity(
				git_branch_cancel_widget(),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
				ui::SemanticRole.BUTTON,
				"git.branch.cancel",
				"Cancel",
				"",
				"Return to branch list"
			))
			{
				self.branch_create = false;
				self.branch_input_clear();
				ui::interaction_focus_set(git_branch_modal_widget());
				return true;
			}
			return false;
		}
		int count = (int)git.branches.len();
		for (int i = self.branch_scroll; i < count && i < 64; i++)
		{
			GitBranch branch = git.branches.get((sz)i);
			char[64] key_buf = { };
			String key       = ui::semantic_format_index_key("git.branch.row.", i, &key_buf[0], 64);
			uint action;
			if (!ui::semantic_take_action_identity(
				git_branch_row_widget(i),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT,
				ui::SemanticRole.LIST_ITEM,
				key,
				branch.name,
				branch.upstream,
				branch.current ? "Current branch" : "Switch to branch",
				&action
			)) continue;
			self.branch_selected = i;
			if (action != ui::SEMANTIC_ACTION_SELECT) self.switch_selected_branch(git);
			return true;
		}
		String selected_name = "";
		bool can_switch      = false;
		if (self.branch_selected >= 0 && self.branch_selected < count)
		{
			GitBranch selected_branch = git.branches.get((sz)self.branch_selected);
			selected_name = selected_branch.name;
			can_switch = !selected_branch.current && !git.busy;
		}
		if (ui::semantic_take_action_identity(
			git_branch_switch_widget(),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
			ui::SemanticRole.BUTTON,
			"git.branch.switch",
			"Switch branch",
			selected_name,
			"Switch to the selected branch"
		))
		{
			if (can_switch) self.switch_selected_branch(git);
			return true;
		}
		if (ui::semantic_take_action_identity(
			git_branch_new_widget(),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
			ui::SemanticRole.BUTTON,
			"git.branch.new",
			"New branch",
			"",
			"Create a new branch"
		))
		{
			if (!git.busy_or_refreshing())
			{
				self.branch_create = true;
				self.branch_input_clear();
				ui::interaction_focus_set(git_branch_field_widget());
			}
			return true;
		}
		return false;
	}
	if (self.confirm_open)
	{
		if (ui::semantic_take_action_identity(
			git_confirm_discard_widget(),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
			ui::SemanticRole.BUTTON,
			"git.confirm.discard",
			"Discard",
			"",
			"Discard the selected changes"
		))
		{
			self.confirm_discard(git, now);
			return true;
		}
		if (ui::semantic_take_action_identity(
			git_confirm_cancel_widget(),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS,
			ui::SemanticRole.BUTTON,
			"git.confirm.cancel",
			"Cancel",
			"",
			"Keep the selected changes"
		))
		{
			self.close_confirm_modal();
			self.confirm_row = -1;
			return true;
		}
	}
	return false;
}

fn void Panel.unregister_targets(&self)
{
	(void)self;
	ui::interaction_unregister_target_prefix("git.row.");
	ui::interaction_unregister_target_prefix("git.branch");
	ui::interaction_unregister_target_prefix("git.remote.");
	ui::interaction_unregister_target_prefix("git.commit");
	ui::interaction_unregister_target_prefix("git.confirm");
	ui::interaction_unregister_target_prefix("git.error");
	ui::interaction_unregister_target("git.panel");
	ui::interaction_unregister_target("git.refresh");
	ui::interaction_unregister_target("git.amend");
	ui::interaction_unregister_target("git.stage_all");
	ui::interaction_unregister_target("git.unstage_all");
	ui::interaction_unregister_target("git.list");
}

fn void Panel.register_targets(&self, State* git, Canvas* canvas)
{
	self.unregister_targets();
	if (!self.visible) return;
	Rect panel = self.rect(canvas);
	if (self.branch_open)
	{
		Rect modal = self.branch_modal_rect(canvas);
		ui::interaction_register_target(git_branch_modal_widget(), "git.branch_modal", modal);
		if (self.branch_create)
		{
			ui::interaction_register_target(
				git_branch_create_widget(),
				"git.branch.create",
				git_branch_create_rect(modal)
			);
			ui::interaction_register_target(
				git_branch_cancel_widget(),
				"git.branch.cancel",
				git_branch_cancel_rect(modal)
			);
			ui::interaction_register_target(
				git_branch_field_widget(),
				"git.branch.field",
				git_branch_field_rect(modal)
			);
		}
		else
		{
			Rect list_rect = self.branch_list_rect(canvas);
			ui::interaction_register_target(git_branch_list_widget(), "git.branch.list", list_rect);
			ui::interaction_register_target(
				git_branch_switch_widget(),
				"git.branch.switch",
				git_branch_switch_rect(modal)
			);
			ui::interaction_register_target(git_branch_new_widget(), "git.branch.new", git_branch_new_rect(modal));
			ui::ScrollList branches = self.branch_scroll_list(git, canvas);
			int branch_last         = math::min(self.branch_scroll + branches.visible_rows(), (int)git.branches.len());
			for (int i = self.branch_scroll; i < branch_last; i++)
			{
				ui::interaction_register_target_indexed(
					git_branch_row_widget(i),
					"git.branch.row.",
					i,
					branches.row_rect(i)
				);
			}
		}
		return;
	}
	if (self.error_open)
	{
		Rect modal = git_error_modal_rect(panel);
		ui::interaction_register_target(git_error_modal_widget(), "git.error_modal", modal);
		return;
	}
	if (self.confirm_open)
	{
		Rect modal = git_confirm_modal_rect(panel);
		ui::interaction_register_target(git_confirm_modal_widget(), "git.confirm_modal", modal);
		ui::interaction_register_target(
			git_confirm_discard_widget(),
			"git.confirm.discard",
			git_confirm_discard_rect(modal)
		);
		ui::interaction_register_target(
			git_confirm_cancel_widget(),
			"git.confirm.cancel",
			git_confirm_cancel_rect(modal)
		);
		return;
	}
	Rect header = self.header_rect(canvas);
	ui::interaction_register_target(git_panel_widget(), "git.panel", panel);
	ui::interaction_register_target(git_header_refresh_widget(), "git.refresh", git_refresh_button_rect(header));
	ui::interaction_register_target(git_branch_widget(), "git.branch", self.branch_rect(canvas));
	if (git.is_repo)
	{
		Rect remote = self.remote_rect(canvas);
		ui::interaction_register_target(
			git_remote_button_widget(0),
			"git.remote.fetch",
			git_remote_button_rect(remote, 0)
		);
		ui::interaction_register_target(
			git_remote_button_widget(1),
			"git.remote.pull",
			git_remote_button_rect(remote, 1)
		);
		ui::interaction_register_target(
			git_remote_button_widget(2),
			"git.remote.push",
			git_remote_button_rect(remote, 2)
		);
		ui::interaction_register_target(
			git_remote_button_widget(3),
			"git.remote.sync",
			git_remote_button_rect(remote, 3)
		);
	}
	Rect commit = self.commit_rect(canvas);
	ui::interaction_register_target(git_commit_message_widget(), "git.commit_message", git_commit_message_rect(commit));
	ui::interaction_register_target(git_commit_button_widget(), "git.commit", git_commit_button_rect(commit));
	ui::interaction_register_target(git_amend_button_widget(), "git.amend", git_amend_button_rect(commit));
	ui::interaction_register_target(git_stage_all_widget(), "git.stage_all", git_stage_all_rect(commit));
	ui::interaction_register_target(git_unstage_all_widget(), "git.unstage_all", git_unstage_all_rect(commit));
	ui::interaction_register_target(git_commit_refresh_widget(), "git.commit_refresh", git_commit_refresh_rect(commit));
	Rect list = self.list_rect(canvas);
	ui::interaction_register_target(git_list_widget(), "git.list", list);
	ui::ScrollList list_scroll = self.list_scroll(canvas);
	int first                  = self.scroll;
	int last                   = math::min(first + list_scroll.visible_rows(), (int)self.rows.len());
	for (int i = first; i < last; i++)
	{
		if (!row_is_file(self.rows[i].kind)) continue;
		ui::interaction_register_target_indexed(git_row_widget(i), "git.row.", i, list_scroll.row_rect(i));
	}
	if (git.error.kind != GitErrorKind.NONE && git.is_repo)
	{
		ui::interaction_register_target(git_error_banner_widget(), "git.error_banner", git_error_banner_rect(list));
	}
}