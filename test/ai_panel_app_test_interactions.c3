module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::input;
import yun::ai;
import yun::ai::fake;
import yun::notify;
import yun::settings;
import yun::test_support;
import yun::ui;

fn void test_ai_panel_app_slash_autocomplete_and_builtin_actions()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "hello");
		assert(ai::acp_available_commands_add(
			&session.available_commands,
			"compact",
			"Compact context",
			"[focus]"
		) != null);
		panel.prompt_set("/co");
		panel.caret = 3;
		panel.anchor = 3;
		int count = 0;
		usz start = 0;
		usz end   = 0;
		assert(ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, &count, &start, &end));
		assert(count == 2 && start == 0 && end == 3);
		AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
		assert(ai_panel_slash_matches(
			&app,
			&panel,
			session,
			panel.prompt,
			panel.caret,
			&matches[0],
			AI_PANEL_SLASH_MAX_MATCHES
		) == 2);
		assert(matches[0].builtin && matches[0].name.compare_to("context") == 0);
		assert(!matches[1].builtin && matches[1].name.compare_to("compact") == 0);
		assert(matches[1].input_hint.compare_to("[focus]") == 0);
		assert(matches[1].description.compare_to("Compact context") == 0);

		test_support::input_press_key(rl::RLKeyboardKey.DOWN);
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(panel.slash_selected == 1);
		assert(panel.prompt.compare_to("/co") == 0);
		assert(session.entries.len() == 1);
		test_support::input_press_key(rl::RLKeyboardKey.UP);
		assert(ai_panel_handle_keyboard(&app, 1.1));
		assert(panel.slash_selected == 0);

		panel.slash_selected = 1;
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(panel.prompt.compare_to("/compact ") == 0);
		assert(panel.caret == panel.prompt.len);
		assert(session.entries.len() == 1 && session.last_prompt.len == 0);
		assert(!ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, &count, &start, &end));

		panel.prompt_set("/cl");
		panel.caret = 3;
		panel.anchor = 3;
		test_support::input_press_key(rl::RLKeyboardKey.TAB);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(panel.prompt.compare_to("/clear") == 0);
		assert(panel.slash_dismissed);
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(panel.prompt.len == 0);
		assert(session.entries.len() == 0);
		assert(session.transcript_bytes == 0);

		panel.prompt_set("/he");
		panel.caret = 3;
		panel.anchor = 3;
		assert(ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, &count, &start, &end));
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 1.5));
		assert(panel.focused);
		assert(panel.prompt.compare_to("/he") == 0);
		assert(panel.slash_dismissed);
		assert(!ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, &count, &start, &end));

		panel.prompt_clear();
		panel.prompt_set("/help");
		panel.caret = 5;
		panel.anchor = 5;
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 1.6));
		assert(panel.prompt.len == 0);
		assert(session.entries.len() == 1);
		assert(session.entries.get(0).kind == AiPanelEntryKind.STATUS);
		assert(session.entries.get(0).text.contains("Slash commands"));
		assert(session.entries.get(0).text.contains("/compact"));
	};
}

fn void test_ai_panel_app_context_menus_clipboard_rename_and_actions()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat A") == 0);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat B") == 1);
		panel.select_session(0);
		AiPanelSession* session = panel.active_session();

		panel.prompt_set("alpha beta");
		panel.caret = 5;
		panel.anchor = 0;
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(panel.context_menu_open);
		AiPanelMenuSpec spec = ai_panel_context_menu_spec(&app, &panel);
		assert(spec.count == 6);
		assert(spec.labels[0].compare_to("Cut") == 0 && spec.labels[5].compare_to("Add context items") == 0);
		assert(ai_panel_context_menu_activate(&app, 0, 2.0));
		assert(panel.clipboard.compare_to("alpha") == 0);
		assert(panel.prompt.compare_to(" beta") == 0);
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 2, 2.1));
		assert(panel.prompt.compare_to("alpha beta") == 0);

		panel.prompt_set("h\xC3\xA9llo world");
		panel.anchor = 0;
		panel.caret = 6;
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 1, 2.2));
		assert(panel.clipboard.compare_to("h\xC3\xA9llo") == 0);
		panel.prompt_clear();
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 2, 2.3));
		assert(panel.prompt.compare_to("h\xC3\xA9llo") == 0);
		ai_panel_clipboard_store(&panel, "A\x1b[31mB\x1b[0mC");
		panel.prompt_clear();
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 2, 2.4));
		assert(panel.prompt.compare_to("ABC") == 0);
		panel.prompt_set("select me");
		panel.caret = 0;
		panel.anchor = 0;
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 3, 2.5));
		assert(panel.prompt_has_selection());
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 4, 2.6));
		assert(panel.prompt.len == 0);
		String big = "";
		for (int i = 0; i < 300; i++) big = string::format(
			tmem,
			"%s%s",
			big,
			"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
		);
		ai_panel_clipboard_store(&panel, big);
		panel.prompt_set("x");
		panel.caret = 1;
		panel.anchor = 1;
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 2, 2.7));
		assert(panel.prompt.len <= ai::AI_PANEL_MAX_PROMPT_BYTES);
		assert(panel.prompt.len > 1000 && panel.prompt[0] == 'x');
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.PROMPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 5, 2.8));
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.CONTEXT);
		assert(ai_panel_chooser_count(&app, &panel, panel.active_session(), panel.chooser_kind) == 4);
		panel.chooser_open = false;
		panel.chooser_kind = ai::AiPanelChooserKind.NONE;

		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "Question");
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "Final answer");
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		AiPanelMenuSpec transcript_spec = ai_panel_context_menu_spec(&app, &panel);
		assert(transcript_spec.count == 9);
		assert(!transcript_spec.enabled[0] && transcript_spec.enabled[1] && transcript_spec.enabled[2]
			&& transcript_spec.enabled[5]);
		assert(ai_panel_context_menu_activate(&app, 1, 3.0));
		assert(panel.clipboard.contains("You: Question"));
		assert(panel.clipboard.contains("AI: Final answer"));
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 2, 3.1));
		assert(panel.clipboard.compare_to("Final answer") == 0);
		panel.transcript_scroll = 4.0f;
		panel.transcript_pinned = false;
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 6, 3.2));
		assert(panel.transcript_scroll == 0.0f && !panel.transcript_pinned);
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 7, 3.3));
		assert(panel.transcript_scroll == 0.0f && panel.transcript_pinned);
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 5, 3.4));
		assert(session.entries.len() == 0 && session.transcript_bytes == 0);
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "Again");
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 5, 3.5));
		assert(session.entries.len() == 0);

		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.SESSION, 0, 100.0f, 100.0f);
		AiPanelMenuSpec session_spec = ai_panel_context_menu_spec(&app, &panel);
		assert(session_spec.count == 5);
		assert(session_spec.enabled[0] && session_spec.enabled[1] && session_spec.enabled[2]
			&& session_spec.enabled[4]);
		assert(ai_panel_context_menu_activate(&app, 1, 4.0));
		assert(panel.renaming && panel.rename_session_index == 0);
		assert(panel.rename_text.compare_to("Chat A") == 0);
		test_support::input_type_text(" 2");
		assert(ai_panel_handle_keyboard(&app, 4.1));
		assert(panel.rename_text.compare_to("Chat A 2") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(ai_panel_handle_keyboard(&app, 4.2));
		assert(!panel.renaming);
		assert(session.title.compare_to("Chat A 2") == 0);
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.SESSION, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 1, 4.3));
		test_support::input_type_text("X");
		assert(ai_panel_handle_keyboard(&app, 4.4));
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 4.5));
		assert(!panel.renaming && session.title.compare_to("Chat A 2") == 0);
		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.SESSION, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 0, 4.6));
		assert(panel.sessions.len() == 3 && panel.selected_session == 2);

		panel.visible = true;
		panel.focused = false;
		panel.selected_session = 0;
		AiPanelLayout layout = ai_panel_layout(&app);
		Rect prompt_text     = ai_panel_prompt_text_rect(&layout);
		RLVector2 prompt_point = {
			prompt_text.x + prompt_text.width * 0.5f,
			prompt_text.y + prompt_text.height * 0.5f,
		};
		assert(ai_panel_handle_right_click(&app, &layout, prompt_point));
		assert(panel.context_menu_open && panel.context_menu_target == ai::AiPanelMenuTarget.PROMPT);
		panel.focused = true;
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 5.1));
		assert(panel.focused && !panel.context_menu_open);

		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.SESSION, 0, 100.0f, 100.0f);
		assert(ai_panel_context_menu_activate(&app, 4, 5.2));
		assert(!panel.visible && !panel.focused);
	};
}

fn void test_ai_panel_app_eager_agent_new_thread_menu_and_mode()
{
	@pool()
	{
		ai::fake::FakeTransport transport;
		ai::fake::fake_init(&transport, mem);
		defer ai::fake::fake_free(&transport);
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiEvent init_event;
		assert(service.take_acp_event(&init_event));
		init_event.destroy(service.allocator);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		ai_panel_open_chooser(&app, ai::AiPanelChooserKind.NEW_THREAD);
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.NEW_THREAD);
		assert(ai_panel_chooser_count(&app, &panel, null, ai::AiPanelChooserKind.NEW_THREAD) == 7);
		String label       = "";
		String description = "";
		String value       = "";
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			null,
			ai::AiPanelChooserKind.NEW_THREAD,
			0,
			&label,
			&description,
			&value
		));
		assert(label.compare_to("OpenCode") == 0 && value.compare_to("opencode") == 0);
		assert(ai_panel_chooser_option(
			tmem,
			&app,
			&panel,
			null,
			ai::AiPanelChooserKind.NEW_THREAD,
			6,
			&label,
			&description,
			&value
		));
		assert(label.compare_to("Built-in model") == 0 && value.compare_to("__builtin__") == 0);
		panel.close_popups();

		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Agent") == 0);
		AiPanelSession* session = panel.active_session();
		fake::fake_clear_written(&transport);
		ai_panel_pump_events(&app, 1.0);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 1);
		assert(session.awaiting_session && session.remote_session_id.len == 0);
		assert(ai_panel_submit_text(&app, 0, "hello", null, false, -1, "", 1.1));
		assert(session.has_pending_prompt && session.pending_prompt.compare_to("hello") == 0);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 1);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"eager-1\",\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"model-a\",\"options\":[{\"value\":\"model-a\",\"name\":\"Model A\"},{\"value\":\"model-b\",\"name\":\"Model B\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"low\",\"name\":\"Low\"},{\"value\":\"high\",\"name\":\"High\"}]},{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"build\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}"
			);
		ai_panel_pump_events(&app, 2.0);
		assert(session.remote_session_id.compare_to("eager-1") == 0);
		assert(!session.awaiting_session);
		assert(session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 1);
		assert(ai_session_selector_b(session).contains("Model A"));
		assert(ai_session_selector_c(session).compare_to("Build") == 0);
		assert(ai_session_selector_d(session).compare_to("High") == 0);
		AiPanelLayout layout = ai_panel_layout(&app);
		assert(layout.selector_c.width > 0.0f && layout.selector_d.width > 0.0f);

		fake::fake_clear_written(&transport);
		ai_panel_open_chooser(&app, ai::AiPanelChooserKind.ACP_MODE);
		assert(panel.chooser_open && panel.chooser_kind == ai::AiPanelChooserKind.ACP_MODE);
		assert(panel.chooser_selected == 0);
		assert(ai_panel_chooser_apply(&app, 1, 3.0));
		assert(fake::fake_last_written(&transport).contains("\"configId\":\"mode\""));
		assert(fake::fake_last_written(&transport).contains("\"value\":\"plan\""));
		assert(session.config_request.active());
		long config_id = session.config_request.id;
		@pool()
		{
			String response = string::format(
				tmem,
				"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"configOptions\":[{\"id\":\"model\",\"name\":\"Model\",\"category\":\"model\",\"type\":\"select\",\"currentValue\":\"model-a\",\"options\":[{\"value\":\"model-a\",\"name\":\"Model A\"}]},{\"id\":\"effort\",\"name\":\"Effort\",\"category\":\"reasoning\",\"type\":\"select\",\"currentValue\":\"high\",\"options\":[{\"value\":\"high\",\"name\":\"High\"}]},{\"id\":\"mode\",\"name\":\"Mode\",\"category\":\"mode\",\"type\":\"select\",\"currentValue\":\"plan\",\"options\":[{\"value\":\"build\",\"name\":\"Build\"},{\"value\":\"plan\",\"name\":\"Plan\"}]}]}}",
				config_id
			);
			service.acp_client().handle_line(response);
		};
		ai_panel_pump_events(&app, 4.0);
		assert(!session.config_request.active());
		assert(ai_session_selector_c(session).compare_to("Plan") == 0);
	};
}
fn void test_ai_panel_app_slash_popup_wheel_scroll()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/workspace");
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai = &service, .ai_panel = &panel };
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		panel.prompt_set("/");
		panel.caret = 1;
		panel.anchor = 1;
		panel.focused = true;
		int count = 0;
		usz start = 0;
		usz end   = 0;
		assert(ai_panel_slash_visible(&app, &panel, session, panel.prompt, panel.caret, &count, &start, &end));
		assert(count > AI_PANEL_SLASH_MAX_VISIBLE);
		ai_panel_slash_sync_scroll(&panel, count);
		assert(panel.slash_selected == 0 && panel.slash_scroll == 0);
		ai_panel_slash_scroll_by(&panel, count, 1);
		assert(panel.slash_scroll == 1);
		ai_panel_slash_scroll_by(&panel, count, -10);
		assert(panel.slash_scroll == 0);
		ai_panel_slash_scroll_by(&panel, count, 100);
		assert(panel.slash_scroll == count - AI_PANEL_SLASH_MAX_VISIBLE);
		panel.slash_scroll = 0;
		panel.transcript_scroll = 0.0f;

		AiPanelLayout layout = { };
		layout.panel = { .x = 0.0f, .y = 0.0f, .width = 800.0f, .height = 600.0f };
		layout.input = { .x = 100.0f, .y = 500.0f, .width = 300.0f, .height = 64.0f };
		Rect popup        = ai_panel_slash_popup_rect(&layout, count);
		RLVector2 pointer = { popup.x + popup.width * 0.5f, popup.y + popup.height * 0.5f };
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.move_mouse(pointer.x, pointer.y));
		assert(current.add_wheel(0.0f, -1.0f));
		InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		assert(ai_panel_handle_slash_mouse(&app, &layout, pointer, 1.0));
		assert(panel.slash_scroll == 1);
		assert(panel.transcript_scroll == 0.0f);

		panel.slash_selected = count - 1;
		ai_panel_slash_sync_scroll(&panel, count);
		assert(panel.slash_scroll == count - AI_PANEL_SLASH_MAX_VISIBLE);
		panel.prompt_replace_range(1, 1, "x");
		assert(panel.slash_scroll == 0 && panel.slash_selected == 0);
	};
}