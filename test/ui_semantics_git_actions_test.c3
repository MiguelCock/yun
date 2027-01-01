module yun @test;

import std::math::geometry;
import yun::canvas;
import yun::git;
import yun::test_semantics_helpers;
import yun::test_support;
import yun::ui;

macro void semantics_git_reset()
{
	test_support::reset_ui();
	test_support::reset_theme();
	test_support::reset_topbar();
	ui::interaction_begin_frame(ui::interaction_input({ -100.0f, -100.0f }, 1.0));
}

macro void register_git_modal_test_targets(panel, git_state)
{
	if (panel.branch_open)
	{
		ui::interaction_register_target(
			git::git_branch_modal_widget(),
			"git.branch_modal",
			{ 20.0f, 20.0f, 240.0f, 220.0f }
		);
		if (panel.branch_create)
		{
			ui::interaction_register_target(
				git::git_branch_field_widget(),
				"git.branch.field",
				{ 30.0f, 60.0f, 220.0f, 24.0f }
			);
			ui::interaction_register_target(
				git::git_branch_create_widget(),
				"git.branch.create",
				{ 30.0f, 200.0f, 100.0f, 24.0f }
			);
			ui::interaction_register_target(
				git::git_branch_cancel_widget(),
				"git.branch.cancel",
				{ 140.0f, 200.0f, 100.0f, 24.0f }
			);
		}
		else
		{
			ui::interaction_register_target(
				git::git_branch_list_widget(),
				"git.branch.list",
				{ 30.0f, 70.0f, 220.0f, 100.0f }
			);
			int count = (int)git_state.branches.len();
			if (count > 4) count = 4;
			for (int i = 0; i < count; i++)
			{
				ui::interaction_register_target(
					git::git_branch_row_widget(i),
					string::format(tmem, "git.branch.row.%d", (long)i),
					{ 30.0f, 70.0f + (float)i * 22.0f, 220.0f, 22.0f }
				);
			}
			ui::interaction_register_target(
				git::git_branch_switch_widget(),
				"git.branch.switch",
				{ 30.0f, 200.0f, 90.0f, 24.0f }
			);
			ui::interaction_register_target(
				git::git_branch_new_widget(),
				"git.branch.new",
				{ 130.0f, 200.0f, 110.0f, 24.0f }
			);
		}
	}
	else if (panel.confirm_open)
	{
		ui::interaction_register_target(
			git::git_confirm_modal_widget(),
			"git.confirm_modal",
			{ 20.0f, 20.0f, 220.0f, 120.0f }
		);
		ui::interaction_register_target(
			git::git_confirm_discard_widget(),
			"git.confirm.discard",
			{ 30.0f, 100.0f, 90.0f, 24.0f }
		);
		ui::interaction_register_target(
			git::git_confirm_cancel_widget(),
			"git.confirm.cancel",
			{ 130.0f, 100.0f, 90.0f, 24.0f }
		);
	}
	else if (panel.error_open)
	{
		ui::interaction_register_target(
			git::git_error_modal_widget(),
			"git.error_modal",
			{ 20.0f, 20.0f, 240.0f, 120.0f }
		);
	}
}

fn void test_semantics_git_modal_controls_are_actionable_and_dispatchable()
{
	@pool()
	{
		semantics_git_reset();
		defer test_support::reset_ui();
		canvas::Canvas canvas = { };
		git::State git_state;
		git_state.init(tmem);
		defer git_state.destroy();
		git_state.branches.push({ .name = "main".copy(tmem), .upstream = "", .current = true });
		git_state.branches.push(
			{
				.name = "feature".copy(tmem),
				.upstream = "origin/feature".copy(tmem),
				.current = false,
			}
		);
		git::Panel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.visible = true;
		panel.branch_open = true;
		panel.branch_selected = 0;
		UiMode mode = UiMode.MOVE;
		App app = {
			.canvas = &canvas,
			.git = &git_state,
			.git_panel = &panel,
			.ui_mode = &mode,
		};
		register_git_modal_test_targets(&panel, &git_state);
		semantics_collect_app(&app);
		ui::SemanticNode node;
		assert(ui::semantic_find_key("git.branch.list", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert(node.role == ui::SemanticRole.LIST);
		assert(ui::semantic_find_key("git.branch.row.1", &node));
		assert(node.parent == git::git_branch_list_widget());
		assert(node.role == ui::SemanticRole.LIST_ITEM);
		assert(ui::semantic_node_actionable(&node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		assert((node.states & ui::SEMANTIC_STATE_INERT) == 0);
		assert(ui::semantic_find_key("git.branch.switch", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert(!ui::semantic_node_actionable(&node));
		assert((node.states & ui::SEMANTIC_STATE_DISABLED) != 0);
		assert(ui::semantic_find_key("git.branch.new", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert(ui::semantic_node_actionable(&node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		test_semantics_helpers::assert_unique_semantic_keys(tmem);

		assert(ui::semantic_perform_action_key("git.branch.row.1", ui::SEMANTIC_ACTION_SELECT));
		ui::interaction_begin_frame_parked(2.0);
		panel.update(&git_state, &canvas, 2.0, false, false);
		assert(panel.branch_selected == 1);
		assert(ui::semantic_pending_action_count() == 0);

		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(3.0);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("git.branch.switch", &node));
		assert(ui::semantic_node_actionable(&node));
		assert(ui::semantic_node_text(&node.value[0], node.value_len).compare_to("feature") == 0);
		assert(ui::semantic_perform_action_key("git.branch.switch", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(4.0);
		panel.update(&git_state, &canvas, 4.0, false, true);
		assert(panel.branch_warning.len > 0);
		assert(ui::semantic_pending_action_count() == 0);

		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(5.0);
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("git.branch.new", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(6.0);
		panel.update(&git_state, &canvas, 6.0, false, false);
		assert(panel.branch_create);
		assert(ui::semantic_pending_action_count() == 0);

		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(7.0);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("git.branch.field", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		assert(ui::semantic_find_key("git.branch.create", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert(!ui::semantic_node_actionable(&node));
		assert((node.states & ui::SEMANTIC_STATE_DISABLED) != 0);
		assert(ui::semantic_find_key("git.branch.cancel", &node));
		assert(node.parent == git::git_branch_modal_widget());
		assert(ui::semantic_node_actionable(&node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		assert(ui::semantic_perform_action_key("git.branch.cancel", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(8.0);
		panel.update(&git_state, &canvas, 8.0, false, false);
		assert(!panel.branch_create);
		assert(ui::semantic_pending_action_count() == 0);

		panel.branch_create = true;
		panel.branch_input_append('x');
		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(9.0);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("git.branch.create", &node));
		assert(ui::semantic_node_actionable(&node));
		assert(ui::semantic_perform_action_key("git.branch.create", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(10.0);
		panel.update(&git_state, &canvas, 10.0, false, false);
		assert(panel.branch_create);
		assert(ui::semantic_pending_action_count() == 0);

		panel.branch_open = false;
		panel.branch_create = false;
		panel.confirm_open = true;
		panel.confirm_row = -1;
		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(11.0);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("git.confirm.discard", &node));
		assert(node.parent == git::git_confirm_modal_widget());
		assert(ui::semantic_node_actionable(&node));
		assert((node.actions & ui::SEMANTIC_ACTION_FOCUS) != 0);
		assert(ui::semantic_find_key("git.confirm.cancel", &node));
		assert(node.parent == git::git_confirm_modal_widget());
		assert(ui::semantic_node_actionable(&node));
		assert(ui::semantic_perform_action_key("git.confirm.cancel", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(12.0);
		panel.update(&git_state, &canvas, 12.0, false, false);
		assert(!panel.confirm_open);
		assert(ui::semantic_pending_action_count() == 0);

		panel.confirm_open = true;
		panel.confirm_row = -1;
		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(13.0);
		semantics_collect_app(&app);
		assert(ui::semantic_perform_action_key("git.confirm.discard", ui::SEMANTIC_ACTION_ACTIVATE));
		ui::interaction_begin_frame_parked(14.0);
		panel.update(&git_state, &canvas, 14.0, false, false);
		assert(!panel.confirm_open);
		assert(ui::semantic_pending_action_count() == 0);

		panel.error_open = true;
		git_state.set_error(git::GitErrorKind.COMMAND_FAILED, "boom", "detail");
		register_git_modal_test_targets(&panel, &git_state);
		ui::interaction_begin_frame_parked(15.0);
		semantics_collect_app(&app);
		assert(ui::semantic_find_key("git.error_modal", &node));
		assert(node.role == ui::SemanticRole.DIALOG);
		assert((node.actions & ui::SEMANTIC_ACTION_DISMISS) != 0);
		assert(ui::semantic_node_actionable(&node));
		assert(ui::semantic_perform_action_key("git.error_modal", ui::SEMANTIC_ACTION_DISMISS));
		ui::interaction_begin_frame_parked(16.0);
		panel.update(&git_state, &canvas, 16.0, false, false);
		assert(!panel.error_open);
		assert(ui::semantic_pending_action_count() == 0);
	};
}