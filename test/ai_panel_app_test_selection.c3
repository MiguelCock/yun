module yun @test;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::config;
import yun::input;
import yun::notify;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_paste_uses_authoritative_host_clipboard()
{
	@pool()
	{
		defer test_support::reset_ui();
		input::clipboard_reset();
		input::virtual_activate(false);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(null, AiPanelMode.MODEL, "Host paste") == 0);
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		App app = { .notifier = &notifier, .ai_panel = &panel };
		input::clipboard_host_test_set(true, true, true, "host prompt");
		panel.clipboard_set("panel stale");
		panel.prompt_clear();
		ai_panel_paste_binding(&app);
		assert(panel.prompt.compare_to("host prompt") == 0);

		input::clipboard_host_test_set(true, true, false, "");
		panel.prompt_clear();
		assert(ai_panel_clipboard_read(tmem, &panel).len == 0);
		ai_panel_paste_binding(&app);
		assert(panel.prompt.len == 0);

		input::clipboard_host_test_set(false, false, false, "");
		assert(ai_panel_clipboard_read(tmem, &panel).compare_to("panel stale") == 0);
		ai_panel_paste_binding(&app);
		assert(panel.prompt.compare_to("panel stale") == 0);
	};
}

fn void test_ai_panel_app_selection_copy_and_clear()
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
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		assert(ai_panel_transcript_select_phrase(&app, "beta"));
		assert(panel.transcript_has_selection);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("beta") == 0);
		panel.clipboard_set("");
		test_support::input_press_key(rl::RLKeyboardKey.C, true, false, false);
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(panel.clipboard.compare_to("beta") == 0);

		ai_panel_open_context_menu(&app, ai::AiPanelMenuTarget.TRANSCRIPT, 0, 100.0f, 100.0f);
		AiPanelMenuSpec spec = ai_panel_context_menu_spec(&app, &panel);
		assert(spec.count == 9);
		assert(spec.enabled[0] && spec.labels[0].compare_to("Copy selection") == 0);
		panel.clipboard_set("");
		assert(ai_panel_context_menu_activate(&app, 0, 1.1));
		assert(panel.clipboard.compare_to("beta") == 0);

		panel.transcript_scroll = 120.0f;
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("beta") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(!panel.transcript_has_selection);
		assert(panel.focused);

		assert(ai_panel_transcript_select_phrase(&app, "gamma"));
		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.USER, "next");
		AiPanelLayout layout = ai_panel_layout(&app);
		AiRichBuilder builder;
		ai_panel_transcript_build(&builder, &app, &layout, ui::font(), session);
		ai_panel_transcript_sync_selection(&panel, &builder);
		assert(!panel.transcript_has_selection);
		ai_rich_free(&builder);

		assert(ai_panel_transcript_select_phrase(&app, "alpha"));
		assert(panel.new_session(null, AiPanelMode.MODEL, "Other") == 1);
		panel.select_session(0);
		assert(!panel.transcript_has_selection);
	};
}

fn void test_ai_panel_app_selection_mouse_drag_geometry()
{
	@pool()
	{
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
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		AiPanelLayout layout = ai_panel_layout(&app);
		RLFont font          = ui::font();
		AiRichBuilder builder;
		ui::SelectableTextLayout text_layout;
		Rect inner           = ai_panel_transcript_build_layout(&builder, &text_layout, &app, &layout, font, session);
		assert(builder.lines.len() > 0);
		String plain  = ui::selectable_text_layout_text(&text_layout);
		int phrase_at = ai_panel_find_substring(plain, "beta");
		assert(phrase_at >= 0);
		float y_local       = 0.0f;
		float h_local       = 0.0f;
		float x_start_local = ui::selectable_text_x_for_offset(&text_layout, (usz)phrase_at, &y_local, &h_local);
		float y_end_local   = 0.0f;
		float h_end_local   = 0.0f;
		float x_end_local = ui::selectable_text_x_for_offset(
			&text_layout,
			(usz)phrase_at + 4,
			&y_end_local,
			&h_end_local
		);
		float scroll  = ai_panel_transcript_scroll_value(&builder, inner, &panel);
		float x_start = inner.x + x_start_local;
		float x_end   = inner.x + x_end_local;
		float mouse_y = inner.y - scroll + y_local + h_local * 0.5f;
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		input::InputState previous;
		previous.reset();
		input::InputState pressed;
		pressed.reset();
		assert(pressed.move_mouse(x_start, mouse_y));
		assert(pressed.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot snapshot = input::input_snapshot_from_state(&pressed, &previous);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.0);
		ui::SelectableTextPointerResult result = ai_panel_transcript_pointer_update(&app, &layout, font, 1.0);
		assert(result.handled && result.started_drag);
		assert(panel.transcript_selecting && !panel.transcript_has_selection);
		input::InputState dragged;
		dragged.reset();
		assert(dragged.move_mouse(x_end, mouse_y));
		assert(dragged.set_mouse_button(rl::RLMouseButton.LEFT, true));
		snapshot = input::input_snapshot_from_state(&dragged, &pressed);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.1);
		result = ai_panel_transcript_pointer_update(&app, &layout, font, 1.1);
		assert(result.handled && result.selection_changed);
		assert(panel.transcript_selection_dragging && panel.transcript_has_selection);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("beta") == 0);
		input::InputState released;
		released.reset();
		assert(released.move_mouse(x_end, mouse_y));
		snapshot = input::input_snapshot_from_state(&released, &dragged);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.2);
		result = ai_panel_transcript_pointer_update(&app, &layout, font, 1.2);
		assert(result.handled && !result.clicked);
		assert(!panel.transcript_selecting && panel.transcript_has_selection);
		assert(ai_panel_transcript_selected_text(&app, tmem).compare_to("beta") == 0);
		panel.clear_transcript_selection();
	};
}

fn void test_ai_panel_app_selection_click_toggle_and_prompt_clear()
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
		AiPanelEntry* thought = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.THOUGHT,
			"Streaming thought"
		);
		assert(thought.collapsed);
		panel.transcript_pinned = false;
		panel.transcript_scroll = 0.0f;
		AiPanelLayout layout = ai_panel_layout(&app);
		Rect inner           = ai_panel_transcript_inner(&layout);
		RLVector2 mouse      = { inner.x + ai_panel_pxf(8.0f), inner.y + ai_panel_pxf(5.0f) };
		input::InputState previous;
		previous.reset();
		input::InputState pressed;
		pressed.reset();
		assert(pressed.move_mouse(mouse[0], mouse[1]));
		assert(pressed.set_mouse_button(rl::RLMouseButton.LEFT, true));
		input::InputSnapshot snapshot = input::input_snapshot_from_state(&pressed, &previous);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.0);
		ai_panel_update_focused(&app, 1.0);
		assert(panel.transcript_selecting && !panel.transcript_has_selection);
		input::InputState released;
		released.reset();
		assert(released.move_mouse(mouse[0], mouse[1]));
		snapshot = input::input_snapshot_from_state(&released, &pressed);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.1);
		ai_panel_update_focused(&app, 1.1);
		assert(!thought.collapsed);
		assert(!panel.transcript_selecting && !panel.transcript_has_selection);

		ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ASSISTANT, "alpha beta");
		assert(ai_panel_transcript_select_phrase(&app, "beta"));
		AiPanelLayout after    = ai_panel_layout(&app);
		Rect prompt            = ai_panel_prompt_text_rect(&after);
		RLVector2 prompt_point = { prompt.x + ai_panel_pxf(4.0f), prompt.y + ai_panel_pxf(4.0f) };
		input::InputState before_click;
		before_click.reset();
		input::InputState prompt_pressed;
		prompt_pressed.reset();
		assert(prompt_pressed.move_mouse(prompt_point[0], prompt_point[1]));
		assert(prompt_pressed.set_mouse_button(rl::RLMouseButton.LEFT, true));
		snapshot = input::input_snapshot_from_state(&prompt_pressed, &before_click);
		input::virtual_begin_frame(snapshot);
		ui::interaction_begin_frame_from_input(1.2);
		ai_panel_update_focused(&app, 1.2);
		assert(!panel.transcript_has_selection);
	};
}