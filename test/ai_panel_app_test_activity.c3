module yun @test;

import raylib6::rl;
import std::math::geometry;
import yun::ai;
import yun::config;
import yun::input;
import yun::notify;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_app_inline_prompt_actions_layout()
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
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app         = { .config = &config, .notifier = &notifier, .ai_panel = &panel };
		AiPanelLayout l = ai_panel_layout(&app);
		assert(l.input.width > 0.0f && l.input.height > 0.0f);
		assert(ui::pointer_in(l.input, { l.send_button.x, l.send_button.y }));
		assert(ui::pointer_in(l.input, { l.stop_button.x, l.stop_button.y }));
		assert(ui::pointer_in(l.input, { l.retry_button.x, l.retry_button.y }));
		assert(l.send_button.x + l.send_button.width <= l.input.x + l.input.width + 0.5f);
		assert(l.retry_button.x + l.retry_button.width <= l.input.x + l.input.width + 0.5f);
		assert(l.send_button.y >= l.input_text.y + l.input_text.height - 0.5f);
		assert(l.input_text.height < l.input.height);
		assert(l.retry_button.x > l.stop_button.x && l.stop_button.x > l.send_button.x);
		assert(l.selector_a.width > 0.0f && l.selector_b.width > 0.0f);
		RLVector2 selector_a_center = {
			l.selector_a.x + l.selector_a.width * 0.5f,
			l.selector_a.y + l.selector_a.height * 0.5f
		};
		RLVector2 selector_b_center = {
			l.selector_b.x + l.selector_b.width * 0.5f,
			l.selector_b.y + l.selector_b.height * 0.5f
		};
		assert(ui::pointer_in(l.input, selector_a_center));
		assert(ui::pointer_in(l.input, selector_b_center));
		assert(l.selector_a.y == l.selector_b.y);
		assert(l.selector_a.y == l.send_button.y);
		assert(l.selector_b.x >= l.selector_a.x + l.selector_a.width - 0.5f);
		assert(l.selector_b.x + l.selector_b.width <= l.send_button.x + 0.5f);
		assert(l.selector.y == l.send_button.y);
		assert(l.selector.y + l.selector.height <= l.input.y + l.input.height + 0.5f);
		Rect text_rect = ai_panel_prompt_text_rect(&l);
		assert(text_rect.y + text_rect.height <= l.send_button.y + 0.5f);
	};
}

fn void test_ai_panel_app_activity_collapse_state_and_controls()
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
		AiPanelEntry* user = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.USER,
			"Question"
		);
		AiPanelEntry* thought = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.THOUGHT,
			"Checking details\nmore text"
		);
		AiPanelEntry* assistant = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.ASSISTANT,
			"Answer"
		);
		AiPanelEntry* status = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.STATUS,
			"Stopped"
		);
		AiPanelEntry* error = ai::ai_panel_session_add_entry(panel.allocator, session, AiPanelEntryKind.ERROR, "Boom");
		assert(!user.collapsed && !assistant.collapsed && !error.collapsed);
		assert(thought.collapsed && status.collapsed);
		assert(ai_panel_session_has_collapsible(session));

		panel.toggle_activity_expanded(session);
		assert(!thought.collapsed && !status.collapsed);
		panel.toggle_activity_expanded(session);
		assert(thought.collapsed && status.collapsed);

		assert(ai_panel_context_menu_activate(&app, 7, 1.0) == false);
		panel.context_menu_target = ai::AiPanelMenuTarget.TRANSCRIPT;
		panel.context_menu_session_index = 0;
		panel.context_menu_open = true;
		assert(ai_panel_context_menu_activate(&app, 8, 1.1));
		assert(!thought.collapsed && !status.collapsed);
		panel.context_menu_target = ai::AiPanelMenuTarget.TRANSCRIPT;
		panel.context_menu_session_index = 0;
		panel.context_menu_open = true;
		assert(ai_panel_context_menu_activate(&app, 8, 1.2));
		assert(thought.collapsed && status.collapsed);

		test_support::input_press_key(rl::RLKeyboardKey.R, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(!thought.collapsed && !status.collapsed);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(thought.collapsed && status.collapsed);

		AiRichBuilder b;
		ai_rich_init(&b, tmem, theme::current(), 220.0f, 13.0f, 8.0f);
		ai_panel_build_rich_transcript(&b, &app, session);
		bool saw_thinking = false;
		bool saw_checking = false;
		bool saw_body     = false;
		for (sz i = 0; i < b.lines.len(); i++)
		{
			AiRichLine line = b.lines.get(i);
			for (usz s = 0; s < line.span_count; s++)
			{
				AiRichSpan sp = b.spans.get((sz)(line.first_span + s));
				if (sp.text.contains("Thinking")) saw_thinking = true;
				if (sp.text.contains("Checking")) saw_checking = true;
				if (sp.text.contains("more text")) saw_body = true;
			}
		}
		assert(saw_thinking && saw_checking && !saw_body);
		ai_rich_free(&b);

		thought.streaming = true;
		ai_rich_init(&b, tmem, theme::current(), 220.0f, 13.0f, 8.0f);
		ai_panel_build_rich_transcript(&b, &app, session);
		bool saw_streaming = false;
		for (sz i = 0; i < b.lines.len(); i++)
		{
			AiRichLine line = b.lines.get(i);
			for (usz s = 0; s < line.span_count; s++)
			{
				AiRichSpan sp = b.spans.get((sz)(line.first_span + s));
				if (sp.text.contains("streaming")) saw_streaming = true;
			}
		}
		assert(saw_streaming);
		ai_rich_free(&b);
		thought.streaming = false;
	};
}

fn void test_ai_panel_app_collapse_click_and_loading_indicator()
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
		Rect inner = ai_inset_rect(
			layout.body,
			ai_panel_pxf(5.0f),
			ai_panel_pxf(4.0f),
			ai_panel_pxf(8.0f),
			ai_panel_pxf(4.0f)
		);
		RLVector2 mouse = { inner.x + ai_panel_pxf(8.0f), inner.y + ai_panel_pxf(5.0f) };
		assert(ai_panel_toggle_entry_at(&app, &layout, ui::font(), mouse));
		assert(!thought.collapsed);
		assert(panel.persist_dirty);
		panel.transcript_scroll = 0.0f;
		layout = ai_panel_layout(&app);
		inner = ai_inset_rect(
			layout.body,
			ai_panel_pxf(5.0f),
			ai_panel_pxf(4.0f),
			ai_panel_pxf(8.0f),
			ai_panel_pxf(4.0f)
		);
		mouse = { inner.x + ai_panel_pxf(8.0f), inner.y + ai_panel_pxf(5.0f) };
		assert(ai_panel_toggle_entry_at(&app, &layout, ui::font(), mouse));
		assert(thought.collapsed);

		assert(ai_panel_loading_glyph(0.0, true).compare_to("...") == 0);
		assert(ai_panel_loading_glyph(0.0, false).compare_to("|") == 0);
		assert(ai_panel_loading_glyph(0.2, false).compare_to("/") == 0);
		assert(ai_panel_loading_glyph(2.0, false).compare_to("|") == 0);
		session.streaming = true;
		assert(ai_panel_status_visible(session, true));
		session.streaming = false;
		session.awaiting_session = true;
		assert(ai_panel_status_visible(session, true));
	};
}