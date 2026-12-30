module yun;

import raylib6::rl;
import std::math::geometry;
import yun::ai;
import yun::input;
import yun::ui;

fn void ai_panel_clipboard_store(ai::AiPanel* panel, String text)
{
	if (!panel || text.len == 0) return;
	panel.clipboard_set(text);
	if (rl::is_window_ready())
	{
		@pool()
		{
			rl::set_clipboard_text(panel.clipboard.zstr_tcopy());
		};
	}
}

fn String ai_panel_clipboard_read(Allocator allocator, ai::AiPanel* panel)
{
	if (panel && rl::is_window_ready())
	{
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			String view = clip.str_view();
			if (view.len > 0) return view.copy(allocator);
		}
	}
	if (panel && panel.clipboard.len > 0) return panel.clipboard.copy(allocator);
	return "";
}

fn void ai_panel_copy_prompt(App* app, bool cut)
{
	ai::AiPanel* panel = app.ai_panel;
	String text        = "";
	if (panel.prompt_has_selection())
	{
		text = panel.prompt_selected_text(tmem);
	}
	else
	{
		text = panel.prompt;
	}
	if (text.len > 0)
	{
		ai_panel_clipboard_store(panel, text);
	}
	if (cut)
	{
		if (panel.prompt_has_selection())
		{
			panel.prompt_replace_selection("");
		}
		else
		{
			panel.prompt_clear();
		}
	}
}

fn void ai_panel_paste_binding(App* app)
{
	ai::AiPanel* panel = app.ai_panel;
	String text        = ai_panel_clipboard_read(tmem, panel);
	if (text.len > 0) panel.prompt_insert_text(text);
}

fn void ai_panel_open_context_menu(App* app, ai::AiPanelMenuTarget target, int session_index, float x, float y)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel = app.ai_panel;
	if (panel.renaming) (void)panel.commit_rename_session();
	panel.chooser_open = false;
	panel.chooser_kind = ai::AiPanelChooserKind.NONE;
	panel.context_menu_target = target;
	panel.context_menu_session_index = session_index;
	panel.context_menu_x = x;
	panel.context_menu_y = y;
	panel.context_menu_open = true;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	panel.context_menu_selected = ai_panel_menu_first_enabled(&spec, 0);
}

fn bool ai_panel_context_menu_activate(App* app, int index, double now)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel   = app.ai_panel;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (index < 0 || index >= spec.count || !spec.enabled[index]) return false;
	ai::AiPanelMenuTarget target = panel.context_menu_target;
	int session_index            = panel.context_menu_session_index;
	if (session_index < 0 || session_index >= (int)panel.sessions.len())
	{
		session_index = panel.selected_session;
	}
	panel.context_menu_open = false;
	panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
	panel.context_menu_selected = 0;
	switch (target)
	{
		case ai::AiPanelMenuTarget.SESSION:
			switch (index)
			{
				case 0:
					ai_panel_command_new_session(app, now);
					return true;
				case 1:
					if (panel.session_at(session_index) != null) panel.begin_rename_session(session_index);
					return true;
				case 2:
					{
						ai::AiPanelSession* doomed = panel.session_at(session_index);
						if (doomed != null) ai_panel_catalog_record_session(app, doomed, now);
						return panel.delete_session(session_index, app.ai, (long)(now * 1000.0));
					}
				case 3:
					panel.clear_transcript_session(session_index);
					return true;
				case 4:
					panel.close();
					focus_layout_sync(app);
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.TRANSCRIPT:
			ai::AiPanelSession* session = panel.session_at(session_index);
			switch (index)
			{
				case 0:
					return ai_panel_copy_transcript_selection(app);
				case 1:
					{
						String text = panel.transcript_copy_text(tmem, false);
						if (text.len > 0) ai_panel_clipboard_store(panel, text);
						return true;
					}
				case 2:
					{
						String text = panel.transcript_copy_text(tmem, true);
						if (text.len > 0) ai_panel_clipboard_store(panel, text);
						return true;
					}
				case 3:
					return ai_panel_retry_last(app, now);
				case 4:
					if (session != null) return panel.cancel_active(app.ai, (long)(now * 1000.0));
					return false;
				case 5:
					panel.clear_transcript_session(session_index);
					return true;
				case 6:
					panel.transcript_scroll = 0.0f;
					panel.transcript_pinned = false;
					return true;
				case 7:
					panel.transcript_scroll = 0.0f;
					panel.transcript_pinned = true;
					return true;
				case 8:
					panel.toggle_activity_expanded(session);
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.PROMPT:
			switch (index)
			{
				case 0:
					ai_panel_copy_prompt(app, true);
					return true;
				case 1:
					ai_panel_copy_prompt(app, false);
					return true;
				case 2:
					ai_panel_paste_binding(app);
					return true;
				case 3:
					panel.prompt_select_all();
					return true;
				case 4:
					panel.prompt_clear();
					return true;
				case 5:
					ai_panel_open_chooser(app, ai::AiPanelChooserKind.CONTEXT);
					return true;
				default:
					return false;
			}
		case ai::AiPanelMenuTarget.NONE:
			return false;
	}
}

fn bool ai_panel_handle_context_menu_key(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.context_menu_open) return false;
	AiPanelMenuSpec spec = ai_panel_context_menu_spec(app, panel);
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		ai_panel_menu_move(panel, &spec, -1);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		ai_panel_menu_move(panel, &spec, 1);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.context_menu_open = false;
		panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
		panel.context_menu_selected = 0;
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		int chosen = panel.context_menu_selected;
		if (chosen >= 0 && chosen < spec.count && spec.enabled[chosen])
		{
			(void)ai_panel_context_menu_activate(app, chosen, now);
		}
	}
	ai_panel_drain_chars();
	return true;
}

fn bool ai_panel_handle_context_menu_mouse(App* app, AiPanelLayout* layout, RLVector2 mouse, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	AiPanelMenuSpec spec;
	Rect menu          = ai_panel_context_menu_rect(app, panel, layout, &spec);
	if (spec.count <= 0)
	{
		panel.context_menu_open = false;
		return true;
	}
	if (!ui::pointer_in(menu, mouse))
	{
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			panel.context_menu_open = false;
			panel.context_menu_target = ai::AiPanelMenuTarget.NONE;
			panel.context_menu_selected = 0;
			return true;
		}
		return false;
	}
	for (int i = 0; i < spec.count; i++)
	{
		Rect row = ai_panel_menu_row_rect(menu, i);
		if (!ui::pointer_in(row, mouse)) continue;
		if (spec.enabled[i]) panel.context_menu_selected = i;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			if (spec.enabled[i]) (void)ai_panel_context_menu_activate(app, i, now);
			return true;
		}
		return false;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
	return false;
}

fn bool ai_panel_handle_right_click(App* app, AiPanelLayout* layout, RLVector2 mouse)
{
	ai::AiPanel* panel = app.ai_panel;
	if (ui::pointer_in(layout.input, mouse)) panel.clear_transcript_selection();
	if (ai_panel_open_selector_chooser_at(app, layout, mouse)) return true;
	if (ui::pointer_in(layout.tabs, mouse))
	{
		int count = (int)panel.sessions.len();
		ai_panel_tabs_update_scroll(panel, layout);
		int visible = ai_panel_tab_visible_count(layout.tabs, layout.tab_new, count);
		for (int i = panel.tabs_scroll; i < count && i < panel.tabs_scroll + visible; i++)
		{
			Rect tab = ai_panel_tab_rect(layout.tabs, layout.tab_new, i, count, panel.tabs_scroll);
			if (tab.width <= 0.0f) break;
			if (ui::pointer_in(tab, mouse))
			{
				panel.select_session(i);
				ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.SESSION, i, mouse[0], mouse[1]);
				return true;
			}
		}
		return true;
	}
	bool show_diff = panel.show_diff && panel.active_proposal() != null;
	if (!show_diff && ui::pointer_in(layout.input, mouse))
	{
		ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.PROMPT, panel.selected_session, mouse[0], mouse[1]);
		return true;
	}
	if (ui::pointer_in(layout.body, mouse) || (show_diff && ui::pointer_in(layout.diff, mouse)))
	{
		ai_panel_open_context_menu(app, ai::AiPanelMenuTarget.TRANSCRIPT, panel.selected_session, mouse[0], mouse[1]);
		return true;
	}
	return false;
}