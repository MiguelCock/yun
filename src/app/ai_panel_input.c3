module yun;

import raylib6::rl;
import std::math;
import yun::ai;
import yun::input;
import yun::ui;

fn bool ai_panel_ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool ai_panel_shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn bool ai_panel_alt_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_ALT) || input::key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn bool ai_panel_super_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SUPER) || input::key_down(rl::RLKeyboardKey.RIGHT_SUPER);
}

fn void ai_panel_drain_chars()
{
	while (input::char_pressed() != 0)
	{
	}
}

fn void ai_panel_notify(App* app, String message)
{
	if (app && app.notifier) app.notifier.push(message);
}

fn bool ai_panel_handle_keyboard(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	bool enabled       = app.ai != null && app.ai.enabled();
	if (panel.renaming) return ai_panel_handle_rename_key(app, now);
	if (panel.chooser_open) return ai_panel_handle_chooser_key(app, now);
	if (panel.context_menu_open) return ai_panel_handle_context_menu_key(app, now);
	if (panel.show_diff && panel.active_proposal() == null) panel.show_diff = false;
	if (panel.show_diff && panel.active_proposal() != null)
	{
		if (!enabled)
		{
			panel.show_diff = false;
			return false;
		}
		(void)ai_panel_handle_diff_key(app, now);
		return true;
	}
	return ai_panel_handle_prompt_key(app, now);
}

fn bool ai_panel_handle_mouse(App* app, double now)
{
	if (!app || !app.ai_panel || !app.ai_panel.visible) return false;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	RLVector2 mouse      = input::mouse_position();
	bool inside_panel    = ui::pointer_in(layout.panel, mouse);
	bool handled         = false;
	if (panel.prompt_drag)
	{
		if (input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			if (ui::pointer_in(layout.input, mouse))
			{
				usz offset = ai_panel_prompt_offset_at(app, &layout, font, mouse);
				panel.prompt_caret_to(offset, true);
				handled = true;
			}
		}
		else
		{
			panel.prompt_drag = false;
		}
	}
	if (panel.transcript_selecting)
	{
		ui::SelectableTextPointerResult sel = ai_panel_transcript_pointer_update(app, &layout, font, now);
		if (sel.handled)
		{
			if (sel.clicked && inside_panel)
			{
				(void)ai_panel_toggle_entry_at(app, &layout, font, mouse);
			}
			return true;
		}
	}
	if (!inside_panel)
	{
		if (panel.context_menu_open && (input::mouse_button_pressed(
			rl::RLMouseButton.LEFT
		) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT)))
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
			return true;
		}
		if (panel.chooser_open && (input::mouse_button_pressed(
			rl::RLMouseButton.LEFT
		) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT)))
		{
			panel.chooser_open = false;
			panel.chooser_kind = ai::AiPanelChooserKind.NONE;
			return true;
		}
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT) && panel.focused)
		{
			panel.transcript_text_focused = false;
			panel.leave_focus();
			return false;
		}
		return false;
	}
	bool enabled = app.ai != null && app.ai.enabled();
	if (input::mouse_button_pressed(rl::RLMouseButton.RIGHT))
	{
		if (panel.context_menu_open)
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
		}
		if (ai_panel_handle_right_click(app, &layout, mouse)) return true;
		if (panel.chooser_open)
		{
			panel.chooser_open = false;
			panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		}
		return true;
	}
	if (panel.chooser_open)
	{
		if (ai_panel_handle_chooser_mouse(app, &layout, mouse, now)) return true;
	}
	if (panel.context_menu_open)
	{
		if (ai_panel_handle_context_menu_mouse(app, &layout, mouse, now)) return true;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
	}
	if (panel.renaming && input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		(void)panel.commit_rename_session();
		return true;
	}
	if (ai_panel_handle_slash_mouse(app, &layout, mouse, now)) return true;
	if (input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) && !panel.show_diff && ui::pointer_in(ai_panel_transcript_inner(&layout), mouse))
	{
		int slash_count = 0;
		usz slash_start = 0;
		usz slash_end   = 0;
		if (ai_panel_slash_visible(
			app,
			panel,
			panel.active_session(),
			panel.prompt,
			panel.caret,
			&slash_count,
			&slash_start,
			&slash_end
		))
		{
			panel.slash_dismissed = true;
			panel.slash_dismissed_start = slash_start;
			panel.slash_selected = 0;
			panel.slash_scroll = 0;
			panel.slash_wheel_accum = 0.0f;
			return true;
		}
	}
	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		if (ui::pointer_in(layout.tabs, mouse))
		{
			panel.cycle_session(wheel > 0.0f ? -1 : 1);
		}
		else
		{
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f * ai_panel_scroll_step());
			if (wheel > 0.0f) panel.transcript_pinned = false;
		}
		handled = true;
	}
	if (!input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return handled;
	panel.transcript_text_focused = false;
	ai::AiPanelSession* session = panel.active_session();
	if (ui::pointer_in(layout.close_button, mouse))
	{
		panel.close();
		focus_layout_sync(app);
		return true;
	}
	if (ui::pointer_in(layout.diff_button, mouse))
	{
		if (enabled && panel.proposals.len() > 0) ai_panel_open_latest_proposal(panel);
		return true;
	}
	if (ui::pointer_in(layout.input, mouse)) panel.clear_transcript_selection();
	if (session != null && enabled)
	{
		if (ai_panel_open_selector_chooser_at(app, &layout, mouse))
		{
			ai_panel_drain_chars();
			return true;
		}
	}
	int tab_count = (int)panel.sessions.len();
	ai_panel_tabs_update_scroll(panel, &layout);
	int tab_visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, tab_count);
	for (int i = panel.tabs_scroll; i < tab_count && i < panel.tabs_scroll + tab_visible; i++)
	{
		Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, tab_count, panel.tabs_scroll);
		if (tab.width <= 0.0f) break;
		if (ui::pointer_in(tab, mouse))
		{
			panel.select_session(i);
			return true;
		}
	}
	if (ui::pointer_in(layout.tab_new, mouse))
	{
		if (enabled)
		{
			ai_panel_open_chooser(app, ai::AiPanelChooserKind.NEW_THREAD);
			if (!panel.chooser_open) ai_panel_command_new_session(app, now);
		}
		return true;
	}
	if (session != null && enabled)
	{
		for (int i = 0; i < (int)session.chips.len(); i++)
		{
			Rect chip = ai_panel_chip_rect(layout.chips, font, session, i);
			if (chip.x >= layout.chips.x + layout.chips.width) break;
			if (ui::pointer_in(chip, mouse))
			{
				panel.remove_chip(session, i);
				return true;
			}
		}
		for (int i = 0; i < 4; i++)
		{
			Rect add = ai_panel_chip_add_rect(layout.chips, i);
			if (!ui::pointer_in(add, mouse)) continue;
			if (i == 0)
			{
				ai_panel_chip_add_file(app);
			}
			else if (i == 1)
			{
				ai_panel_chip_add_selection(app);
			}
			else if (i == 2)
			{
				ai_panel_chip_add_diagnostics(app);
			}
			else
			{
				ai_panel_chip_add_open(app);
			}
			return true;
		}
	}
	if (enabled && panel.permissions.len() > 0 && layout.permission.height > 0.0f)
	{
		if (ui::pointer_in(layout.perm_allow_once, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_ONCE, (long)(now * 1000.0));
			return true;
		}
		if (ui::pointer_in(layout.perm_allow_session, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.ALLOW_SESSION, (long)(now * 1000.0));
			return true;
		}
		if (ui::pointer_in(layout.perm_deny, mouse))
		{
			(void)panel.respond_selected_permission(app.ai, ai::AiPermissionChoice.DENY, (long)(now * 1000.0));
			return true;
		}
	}
	if (enabled && panel.show_diff && panel.active_proposal() != null)
	{
		ai::AiProposal* proposal = panel.active_proposal();
		int file_count           = (int)proposal.files.len();
		for (int i = 0; i < file_count; i++)
		{
			Rect tab = ai_panel_diff_file_rect(layout.diff, i, file_count);
			if (tab.x + tab.width > layout.diff.x + layout.diff.width) break;
			if (ui::pointer_in(tab, mouse))
			{
				panel.selected_file = i;
				panel.transcript_scroll = 0.0f;
				return true;
			}
		}
		if (ui::pointer_in(layout.diff_apply, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.PENDING)
			{
				(void)ai_panel_apply_proposal(app, panel.selected_proposal, now);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_reject, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.PENDING)
			{
				(void)ai_panel_reject_proposal(app, panel.selected_proposal);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_undo, mouse))
		{
			if (proposal.status == ai::AiProposalStatus.APPLIED)
			{
				(void)ai_panel_undo_proposal(app, panel.selected_proposal, now);
			}
			return true;
		}
		if (ui::pointer_in(layout.diff_close, mouse))
		{
			panel.show_diff = false;
			return true;
		}
		return true;
	}
	if (!enabled) return true;
	if (!panel.show_diff)
	{
		ui::SelectableTextPointerResult sel = ai_panel_transcript_pointer_update(app, &layout, font, now);
		if (sel.handled)
		{
			if (sel.clicked && inside_panel)
			{
				(void)ai_panel_toggle_entry_at(app, &layout, font, mouse);
			}
			return true;
		}
	}
	if (!panel.show_diff && ai_panel_toggle_entry_at(app, &layout, font, mouse)) return true;
	if (ui::pointer_in(layout.send_button, mouse))
	{
		(void)ai_panel_send_input(app, now);
		return true;
	}
	if (ui::pointer_in(layout.stop_button, mouse))
	{
		if (session != null)
		{
			(void)panel.cancel_active(app.ai, (long)(now * 1000.0));
		}
		return true;
	}
	if (ui::pointer_in(layout.retry_button, mouse))
	{
		(void)ai_panel_retry_last(app, now);
		return true;
	}
	if (ui::pointer_in(layout.input, mouse))
	{
		usz offset = ai_panel_prompt_offset_at(app, &layout, font, mouse);
		panel.prompt_caret_to(offset, ai_panel_shift_down());
		panel.prompt_drag = true;
		return true;
	}
	return true;
}

fn ui::WidgetId ai_panel_close_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 7601);
}

fn void ai_panel_clear_interaction_targets()
{
	ui::interaction_unregister_target_prefix("ai.");
}

fn void ai_panel_sync_interaction_targets(App* app)
{
	ai_panel_clear_interaction_targets();
	if (!app || !app.ai_panel || !app.ai_panel.visible) return;
	AiPanelLayout layout = ai_panel_layout(app);
	if (layout.panel.width <= 1.0f || layout.panel.height <= 1.0f) return;
	ui::interaction_push_layer(ai_panel_close_widget(), (int)ui::InteractionLayer.DOCK);
	defer ui::interaction_pop_layer();
	ui::interaction_register_target(ai_panel_close_widget(), "ai.close", layout.close_button);
	(void)ui::interaction_hover(ai_panel_close_widget(), layout.close_button);
}

fn void ai_panel_update_dock(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	ai_panel_sync_interaction_targets(app);
	if (!panel.visible) return;
	RLVector2 mouse = input::mouse_position();
	if (!ai_panel_contains_screen(app, mouse)) return;
	bool pressed = input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) || input::mouse_button_pressed(rl::RLMouseButton.RIGHT);
	float wheel  = input::mouse_wheel_move();
	if (pressed)
	{
		panel.focused = true;
		panel.consumed = true;
		(void)ai_panel_handle_mouse(app, now);
	}
	else if (wheel != 0.0f)
	{
		AiPanelLayout layout = ai_panel_layout(app);
		if (ui::pointer_in(layout.panel, mouse))
		{
			panel.transcript_scroll = math::max(0.0f, panel.transcript_scroll - wheel * 3.0f * ai_panel_scroll_step());
			if (wheel > 0.0f) panel.transcript_pinned = false;
			panel.consumed = true;
		}
	}
}

fn void ai_panel_update_focused_keyboard(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	if (!panel.visible || !panel.focused) return;
	panel.consumed = ai_panel_handle_keyboard(app, now);
}

fn void ai_panel_update_focused(App* app, double now)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	panel.consumed = false;
	if (!panel.visible || !panel.focused)
	{
		ai_panel_clear_interaction_targets();
		return;
	}
	ai_panel_sync_interaction_targets(app);
	if (ai_panel_handle_mouse(app, now)) panel.consumed = true;
	if (!panel.visible || !panel.focused) return;
	if (ai_panel_handle_keyboard(app, now)) panel.consumed = true;
}