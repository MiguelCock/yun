module yun;

import raylib6::rl;
import std::math;
import yun::ai;
import yun::input;

fn void ai_panel_focus_proposal(ai::AiPanel* panel, int chosen)
{
	if (!panel || chosen < 0 || chosen >= (int)panel.proposals.len()) return;
	panel.selected_proposal = chosen;
	panel.selected_file = 0;
	panel.show_diff = true;
	panel.transcript_scroll = 0.0f;
	panel.transcript_pinned = true;
}

fn void ai_panel_open_latest_proposal(ai::AiPanel* panel)
{
	if (!panel || panel.proposals.len() == 0) return;
	int active_id              = -1;
	ai::AiPanelSession* active =  panel.active_session();
	if (active != null) active_id = active.id;
	bool use_active = false;
	if (active_id >= 0)
	{
		for (sz i = 0; i < panel.proposals.len(); i++)
		{
			ai::AiProposal* proposal = panel.proposals.get_ref(i);
			if (proposal.status == ai::AiProposalStatus.PENDING && proposal.session_id == active_id)
			{
				use_active = true;
				break;
			}
		}
	}
	int pending_count      =  0;
	int current_pending_at = -1;
	int last_pending       = -1;
	for (sz i = 0; i < panel.proposals.len(); i++)
	{
		ai::AiProposal* proposal = panel.proposals.get_ref(i);
		if (proposal.status != ai::AiProposalStatus.PENDING) continue;
		if (use_active && proposal.session_id != active_id) continue;
		if ((int)i == panel.selected_proposal) current_pending_at = pending_count;
		pending_count++;
		last_pending = (int)i;
	}
	int chosen = -1;
	if (pending_count > 0)
	{
		if (panel.show_diff && current_pending_at >= 0 && pending_count > 1)
		{
			int target = (current_pending_at + 1) % pending_count;
			int seen   = 0;
			for (sz i = 0; i < panel.proposals.len(); i++)
			{
				ai::AiProposal* proposal = panel.proposals.get_ref(i);
				if (proposal.status != ai::AiProposalStatus.PENDING) continue;
				if (use_active && proposal.session_id != active_id) continue;
				if (seen == target)
				{
					chosen = (int)i;
					break;
				}
				seen++;
			}
		}
		if (chosen < 0) chosen = last_pending;
	}
	else
	{
		if (active != null)
		{
			for (sz i = panel.proposals.len(); i > 0; i--)
			{
				if (panel.proposals.get(i - 1).session_id == active.id)
				{
					chosen = (int)(i - 1);
					break;
				}
			}
		}
		if (chosen < 0) chosen = (int)panel.proposals.len() - 1;
	}
	ai_panel_focus_proposal(panel, chosen);
}

fn bool ai_panel_handle_diff_key(App* app, double now)
{
	ai::AiPanel* panel       = app.ai_panel;
	ai::AiProposal* proposal = panel.active_proposal();
	if (!proposal)
	{
		panel.show_diff = false;
		return false;
	}
	bool handled = false;
	if (ai_panel_ctrl_down() && ai_panel_shift_down() && input::key_pressed(rl::RLKeyboardKey.D))
	{
		ai_panel_open_latest_proposal(panel);
		ai_panel_drain_chars();
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.show_diff = false;
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		(void)ai_panel_apply_proposal(app, panel.selected_proposal, now);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.R))
	{
		(void)ai_panel_reject_proposal(app, panel.selected_proposal);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.U))
	{
		(void)ai_panel_undo_proposal(app, panel.selected_proposal, now);
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.TAB) || input::key_pressed(rl::RLKeyboardKey.RIGHT))
	{
		if (proposal.files.len() > 0)
		{
			panel.selected_file = (panel.selected_file + 1) % (int)proposal.files.len();
		}
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.LEFT))
	{
		if (proposal.files.len() > 0)
		{
			panel.selected_file = (panel.selected_file + (int)proposal.files.len() - 1) % (int)proposal.files.len();
		}
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.UP) || input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - ai_panel_scroll_step());
		handled = true;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.DOWN) || input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		panel.transcript_scroll += ai_panel_scroll_step();
		handled = true;
	}
	ai_panel_drain_chars();
	return true;
}