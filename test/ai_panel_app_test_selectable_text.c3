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

fn void test_ai_panel_selectable_text_word_line_and_keyboard()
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
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "alpha h\xC3\xA9llo beta");
		panel.focused = true;
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		AiPanelLayout layout = ai_panel_layout(&app);
		RLFont font          = ui::font();
		AiRichBuilder builder;
		ui::SelectableTextLayout text_layout;
		Rect inner           = ai_panel_transcript_build_layout(&builder, &text_layout, &app, &layout, font, session);
		String plain         = ui::selectable_text_layout_text(&text_layout);
		int word_at          = ai_panel_find_substring(plain, "h\xC3\xA9llo");
		assert(word_at >= 0);
		float y_local = 0.0f;
		float h_local = 0.0f;
		float x_local = ui::selectable_text_x_for_offset(&text_layout, (usz)word_at + 1, &y_local, &h_local);
		float scroll  = ai_panel_transcript_scroll_value(&builder, inner, &panel);
		float click_x = inner.x + x_local + ai_panel_pxf(1.0f);
		float click_y = inner.y - scroll + y_local + h_local * 0.5f;
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);

		input::InputState previous;
		input::InputState current;
		previous.reset();
		current.reset();
		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, true, 5.0);
		ai_panel_update_focused(&app, 5.0);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, false, 5.1);
		ai_panel_update_focused(&app, 5.1);
		assert(!panel.transcript_has_selection);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, true, 5.2);
		ai_panel_update_focused(&app, 5.2);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, false, 5.3);
		ai_panel_update_focused(&app, 5.3);
		assert(panel.transcript_has_selection && panel.transcript_text_focused);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("h\xC3\xA9llo") == 0);

		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, true, 5.4);
		ai_panel_update_focused(&app, 5.4);
		ui_test_helpers::virtual_mouse_frame(&previous, &current, click_x, click_y, false, 5.5);
		ai_panel_update_focused(&app, 5.5);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("alpha h\xC3\xA9llo beta") == 0);

		assert(ai_panel_transcript_select_phrase(&app, "alpha"));
		test_support::input_press_key(rl::RLKeyboardKey.END, false, true);
		assert(ai_panel_handle_keyboard(&app, 6.0));
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("alpha h\xC3\xA9llo beta") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.A, true, false);
		assert(ai_panel_handle_keyboard(&app, 6.1));
		assert(ai_panel_transcript_selected_text(&app, tmem).contains("alpha h\xC3\xA9llo beta"));
		panel.clipboard_set("");
		test_support::input_press_key(rl::RLKeyboardKey.C, true, false);
		assert(ai_panel_handle_keyboard(&app, 6.2));
		assert(panel.clipboard.contains("alpha h\xC3\xA9llo beta"));
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 6.3));
		assert(!panel.transcript_has_selection && panel.focused);
	};
}