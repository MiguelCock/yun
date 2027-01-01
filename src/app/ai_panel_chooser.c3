module yun;

import raylib6::rl;
import std::math::geometry;
import yun::ai;
import yun::input;
import yun::ui;

fn void ai_panel_chooser_move(App* app, int delta)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	int count                   = ai_panel_chooser_count(app, panel, session, panel.chooser_kind);
	if (count <= 0) return;
	int next = panel.chooser_selected + delta;
	if (next < 0) next = count - 1;
	if (next >= count) next = 0;
	panel.chooser_selected = next;
	ai_panel_chooser_sync_scroll(panel, count);
}

fn bool ai_panel_handle_chooser_key(App* app, double now)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.chooser_open) return false;
	bool filterable = ai_panel_chooser_filterable(panel.chooser_kind);
	if (filterable)
	{
		bool changed = false;
		if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
		{
			if (panel.chooser_filter.len > 0)
			{
				ai::ai_panel_chooser_filter_backspace(panel, panel.allocator);
				changed = true;
			}
		}
		bool ctrl  = ai_panel_ctrl_down();
		bool alt   = ai_panel_alt_down();
		bool super = ai_panel_super_down();
		if (!ctrl && !alt && !super)
		{
			int codepoint = input::char_pressed();
			while (codepoint != 0)
			{
				if (codepoint >= 32 && codepoint != 127)
				{
					char[4] encoded;
					int count = ui::encode_utf8(codepoint, &encoded[0]);
					if (count > 0)
					{
						ai::ai_panel_chooser_filter_insert_text(panel, panel.allocator, (String)encoded[0:count]);
						changed = true;
					}
				}
				codepoint = input::char_pressed();
			}
		}
		if (changed)
		{
			panel.chooser_selected = 0;
			panel.chooser_scroll = 0;
			panel.chooser_wheel_accum = 0.0f;
			ai_panel_drain_chars();
			return true;
		}
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		ai_panel_chooser_move(app, -1);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		ai_panel_chooser_move(app, 1);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		ai_panel_chooser_move(app, -ai_panel_chooser_visible_rows(count));
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		ai_panel_chooser_move(app, ai_panel_chooser_visible_rows(count));
	}
	else if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		if (count > 0)
		{
			panel.chooser_selected = 0;
			ai_panel_chooser_sync_scroll(panel, count);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		int count = ai_panel_chooser_count(
			app,
			panel,
			panel.session_at(panel.chooser_session_index),
			panel.chooser_kind
		);
		if (count > 0)
		{
			panel.chooser_selected = count - 1;
			ai_panel_chooser_sync_scroll(panel, count);
		}
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		int chosen = panel.chooser_selected;
		(void)ai_panel_chooser_apply(app, chosen, now);
	}
	ai_panel_drain_chars();
	return true;
}

fn bool ai_panel_handle_chooser_mouse(App* app, AiPanelLayout* layout, RLVector2 mouse, double now)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	ai::AiPanelChooserKind kind = panel.chooser_kind;
	int count                   = ai_panel_chooser_count(app, panel, session, kind);
	bool filterable             = ai_panel_chooser_filterable(kind);
	if (count <= 0 && !filterable)
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
		return true;
	}
	ai_panel_chooser_sync_scroll(panel, count);
	Rect popup  = ai_panel_chooser_rect(app, layout, count);
	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f && ui::pointer_in(popup, mouse) && count > 0)
	{
		(void)ai_panel_chooser_wheel(panel, popup, kind, count, mouse, wheel);
		return true;
	}
	if (ui::pointer_in(popup, mouse))
	{
		if (count <= 0)
		{
			if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
			return false;
		}
		ui::OverlayList list = ai_panel_chooser_overlay_list(popup, kind, count);
		list.selected = panel.chooser_selected;
		list.scroll = panel.chooser_scroll;
		int index = list.row_at(mouse, ai_panel_pxf(3.0f));
		if (index >= 0)
		{
			panel.chooser_selected = index;
			if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
			{
				(void)ai_panel_chooser_apply(app, index, now);
				return true;
			}
			return false;
		}
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT)) return true;
		return false;
	}
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;
		ai::ai_panel_chooser_filter_clear(panel, panel.allocator);
		return true;
	}
	return false;
}

fn bool ai_panel_open_selector_chooser_at(App* app, AiPanelLayout* layout, RLVector2 mouse)
{
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	if (ui::pointer_in(layout.selector_a, mouse) && layout.selector_a.width > 0.0f)
	{
		ai_panel_open_chooser(
			app,
			session.mode == ai::AiPanelMode.AGENT ? ai::AiPanelChooserKind.AGENT : ai::AiPanelChooserKind.PROVIDER
		);
		return true;
	}
	if (ui::pointer_in(layout.selector_b, mouse) && layout.selector_b.width > 0.0f)
	{
		ai_panel_open_chooser(
			app,
			session.mode == ai::AiPanelMode.AGENT ? ai::AiPanelChooserKind.ACP_MODEL : ai::AiPanelChooserKind.MODEL
		);
		return true;
	}
	if (session.mode == ai::AiPanelMode.AGENT && layout.selector_c.width > 0.0f && ui::pointer_in(
		layout.selector_c,
		mouse
	))
	{
		ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_MODE);
		return true;
	}
	if (session.mode == ai::AiPanelMode.AGENT && layout.selector_d.width > 0.0f && ui::pointer_in(
		layout.selector_d,
		mouse
	))
	{
		ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_VARIANT);
		return true;
	}
	return false;
}