module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::ai;
import yun::config;
import yun::input;
import yun::notify;
import yun::settings;
import yun::test_support;
import yun::ui_test_helpers;

fn void test_ai_panel_selection_popup_routing_and_dismiss()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		defer test_support::reset_topbar();
		config::Config config;
		config.init(tmem);
		defer config.destroy();
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(null, AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = { .config = &config, .notifier = &notifier, .ai_panel = &panel };
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "alpha beta gamma");
		panel.focused = true;
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		assert(ai_panel_transcript_select_phrase(&app, "beta"));
		AiPanelLayout layout = ai_panel_layout(&app);
		RLVector2 inner = {
			.x = ai_panel_transcript_inner(&layout).x,
			.y = ai_panel_transcript_inner(&layout).y,
		};
		Rect inner_rect = ai_panel_transcript_inner(&layout);

		panel.context_menu_x = inner[0] + ai_panel_pxf(20.0f);
		panel.context_menu_y = inner[1] + ai_panel_pxf(20.0f);
		ai_panel_open_context_menu(
			&app,
			ai::AiPanelMenuTarget.TRANSCRIPT,
			0,
			panel.context_menu_x,
			panel.context_menu_y
		);
		AiPanelMenuSpec spec;
		Rect menu        = ai_panel_context_menu_rect(&app, &panel, &layout, &spec);
		Rect row         = ai_panel_menu_row_rect(menu, 0);
		RLVector2 row_pt = { row.x + row.width * 0.5f, row.y + row.height * 0.5f };
		assert(ui::pointer_in(inner_rect, row_pt));
		input::InputState previous;
		input::InputState current;
		previous.reset();
		current.reset();
		panel.clipboard_set("");
		ui_test_helpers::virtual_mouse_frame(&previous, &current, row_pt[0], row_pt[1], true, 10.0);
		ai_panel_update_focused(&app, 10.0);
		assert(!panel.context_menu_open);
		assert(panel.clipboard.compare_to("beta") == 0);
		assert(panel.transcript_has_selection);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("beta") == 0);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, row_pt[0], row_pt[1], false, 10.1);
		ai_panel_update_focused(&app, 10.1);
		assert(!panel.transcript_selecting);

		panel.clear_transcript_selection();
		panel.context_menu_x = inner[0] + ai_panel_pxf(20.0f);
		panel.context_menu_y = inner[1] + ai_panel_pxf(20.0f);
		ai_panel_open_context_menu(
			&app,
			ai::AiPanelMenuTarget.TRANSCRIPT,
			0,
			panel.context_menu_x,
			panel.context_menu_y
		);
		menu = ai_panel_context_menu_rect(&app, &panel, &layout, &spec);
		RLVector2 outside_pt = {
			inner_rect.x + ai_panel_pxf(5.0f),
			inner_rect.y + inner_rect.height - ai_panel_pxf(5.0f),
		};
		assert(!ui::pointer_in(menu, outside_pt));
		ui_test_helpers::virtual_mouse_frame(&previous, &current, outside_pt[0], outside_pt[1], true, 11.0);
		ai_panel_update_focused(&app, 11.0);
		assert(!panel.context_menu_open);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, outside_pt[0], outside_pt[1], false, 11.1);
		ai_panel_update_focused(&app, 11.1);

		panel.chooser_open = true;
		panel.chooser_kind = ai::AiPanelChooserKind.CONTEXT;
		panel.chooser_session_index = 0;
		panel.chooser_selected = 0;
		panel.chooser_scroll = 0;
		int chooser_count = ai_panel_chooser_count(&app, &panel, session, ai::AiPanelChooserKind.CONTEXT);
		assert(chooser_count == 4);
		Rect chooser         = ai_panel_chooser_rect(&app, &layout, chooser_count);
		RLVector2 chooser_pt = { chooser.x + ai_panel_pxf(8.0f), chooser.y + ai_panel_pxf(8.0f) };
		assert(ui::pointer_in(inner_rect, chooser_pt));
		ui_test_helpers::virtual_mouse_frame(&previous, &current, chooser_pt[0], chooser_pt[1], true, 12.0);
		ai_panel_update_focused(&app, 12.0);
		assert(panel.chooser_open);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, chooser_pt[0], chooser_pt[1], false, 12.1);
		ai_panel_update_focused(&app, 12.1);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, outside_pt[0], outside_pt[1], true, 13.0);
		ai_panel_update_focused(&app, 13.0);
		assert(!panel.chooser_open);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, outside_pt[0], outside_pt[1], false, 13.1);
		ai_panel_update_focused(&app, 13.1);
	};
}

fn void test_ai_panel_selection_slash_focus_and_disabled_prompt_keys()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		defer test_support::reset_topbar();
		config::Config config;
		config.init(tmem);
		defer config.destroy();
		settings::Settings settings;
		settings.init(tmem);
		defer settings.destroy();
		settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		settings.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		settings.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(tmem);
		defer service.destroy();
		service.apply_settings(&settings, "/workspace");
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = {
			.config = &config,
			.notifier = &notifier,
			.ai = &service,
			.ai_panel = &panel,
		};
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "alpha beta gamma");
		panel.focused = true;
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		panel.prompt_set("/");
		AiPanelLayout layout = ai_panel_layout(&app);
		int slash_count      = 0;
		usz slash_start      = 0;
		usz slash_end        = 0;
		assert(ai_panel_slash_visible(
			&app,
			&panel,
			session,
			panel.prompt,
			panel.caret,
			&slash_count,
			&slash_start,
			&slash_end
		));
		Rect slash_popup = ai_panel_slash_popup_rect(&layout, slash_count);
		RLVector2 slash_pt = {
			slash_popup.x + ai_panel_pxf(6.0f),
			slash_popup.y + ai_panel_pxf(1.0f),
		};
		assert(ui::pointer_in(ai_panel_transcript_inner(&layout), slash_pt));
		input::InputState previous;
		input::InputState current;
		previous.reset();
		current.reset();
		ui_test_helpers::virtual_mouse_frame(&previous, &current, slash_pt[0], slash_pt[1], true, 20.0);
		ai_panel_update_focused(&app, 20.0);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		assert(ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, null, null, null));
		ui_test_helpers::virtual_mouse_frame(&previous, &current, slash_pt[0], slash_pt[1], false, 20.1);
		ai_panel_update_focused(&app, 20.1);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		Rect inner_rect = ai_panel_transcript_inner(&layout);
		RLVector2 slash_out = {
			inner_rect.x + ai_panel_pxf(5.0f),
			inner_rect.y + ai_panel_pxf(5.0f),
		};
		assert(!ui::pointer_in(slash_popup, slash_out));
		ui_test_helpers::virtual_mouse_frame(&previous, &current, slash_out[0], slash_out[1], true, 20.2);
		ai_panel_update_focused(&app, 20.2);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);
		assert(panel.slash_dismissed);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, slash_out[0], slash_out[1], false, 20.3);
		ai_panel_update_focused(&app, 20.3);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);

		panel.prompt_set("hello");
		panel.caret = 0;
		panel.anchor = 0;
		assert(ai_panel_transcript_select_phrase(&app, "alpha"));
		panel.transcript_text_focused = true;
		layout = ai_panel_layout(&app);
		RLVector2 chrome_pt = {
			layout.diff_button.x + layout.diff_button.width * 0.5f,
			layout.diff_button.y + layout.diff_button.height * 0.5f,
		};
		ui_test_helpers::virtual_mouse_frame(&previous, &current, chrome_pt[0], chrome_pt[1], true, 21.0);
		ai_panel_update_focused(&app, 21.0);
		assert(!panel.transcript_text_focused);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, chrome_pt[0], chrome_pt[1], false, 21.1);
		ai_panel_update_focused(&app, 21.1);
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT);
		assert(ai_panel_handle_keyboard(&app, 21.2));
		assert(panel.caret == 1);
		test_support::input_press_key(rl::RLKeyboardKey.A, true, false);
		assert(ai_panel_handle_keyboard(&app, 21.3));
		assert(panel.prompt_has_selection());
		test_support::input_press_key(rl::RLKeyboardKey.C, true, false);
		assert(ai_panel_handle_keyboard(&app, 21.4));
		assert(panel.clipboard.compare_to("hello") == 0);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("alpha") == 0);

		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "next");
		panel.transcript_text_focused = true;
		test_support::input_type_text("");
		assert(ai_panel_transcript_handle_keyboard(&app) == false);
		assert(!panel.transcript_has_selection);
		assert(!panel.transcript_text_focused);
		panel.prompt_set("abc");
		panel.caret = 3;
		panel.anchor = 3;
		test_support::input_press_key(rl::RLKeyboardKey.BACKSPACE);
		assert(ai_panel_handle_keyboard(&app, 21.5));
		assert(!panel.transcript_text_focused);
		assert(panel.prompt.compare_to("ab") == 0);

		settings.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&settings, "/workspace");
		panel.prompt_set("abc");
		panel.caret = 0;
		panel.anchor = 0;
		panel.transcript_text_focused = true;
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT);
		assert(!ai_panel_handle_keyboard(&app, 22.0));
		assert(!panel.transcript_text_focused);
		assert(panel.caret == 0);
		panel.transcript_text_focused = true;
		assert(!ai_panel_transcript_handle_keyboard(&app));
		assert(!panel.transcript_text_focused);
	};
}