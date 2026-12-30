module yun @test;

import yun::ai;
import yun::commands;
import yun::notify;
import yun::settings;

fn void test_ai_toggle_panel_works_without_notifier_and_restores_mode()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		UiMode mode = UiMode.EDIT;
		App app     = { .ai_panel = &panel, .ui_mode = &mode };
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible && panel.focused);
		assert(panel.sessions.len() == 0);
		assert(mode == UiMode.EDIT);
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(!panel.visible && !panel.focused);
		assert(mode == UiMode.EDIT);
	};
}

fn void test_ai_command_handlers_disabled_and_enabled()
{
	@pool()
	{
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		App app = { .notifier = &notifier, .ai_panel = &panel };
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &app);
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_QUICK_FIX, &app);
		assert(notifier.items.len() == 2);
		assert(notifier.items[1].text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible && panel.focused);
		assert(panel.sessions.len() == 0);
		run_command(commands::CommandId.AI_NEW_SESSION, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(panel.sessions.len() == 0);
		run_command(commands::CommandId.AI_STOP, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_RESUME_SESSION, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(!panel.visible && !panel.focused);

		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		ai::AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, "/test/workspace");
		app.ai = &service;
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("inline completion"));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(panel.visible);
		assert(panel.sessions.len() == 1);
		run_command(commands::CommandId.AI_NEW_SESSION, &app);
		assert(panel.sessions.len() == 2);
		run_command(commands::CommandId.AI_QUICK_REFACTOR, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("Focus a file first"));
		run_command(commands::CommandId.AI_STOP, &app);
		assert(notifier.items.get(notifier.items.len() - 1).text.contains("AI stopped"));
		assert(service.enabled());
		assert(!service.http_initialized && !service.acp_initialized);
		assert(service.http_requests_started == 0 && service.acp_start_attempts == 0);
	};
}