module yun @test;

import yun::ai;
import yun::commands;
import yun::notify;
import yun::settings;

fn void test_ai_command_handlers_disabled_and_stubs()
{
	@pool()
	{
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		App app = { .notifier = &notifier };
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &app);
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.contains("AI is disabled"));
		run_command(commands::CommandId.AI_QUICK_FIX, &app);
		assert(notifier.items.len() == 2);
		assert(notifier.items[1].text.contains("AI is disabled"));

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
		assert(notifier.items[notifier.items.len() - 1].text.contains("inline completion"));
		run_command(commands::CommandId.AI_TOGGLE_PANEL, &app);
		assert(notifier.items[notifier.items.len() - 1].text.contains("AI panel"));
		run_command(commands::CommandId.AI_NEW_SESSION, &app);
		assert(notifier.items[notifier.items.len() - 1].text.contains("AI sessions"));
		run_command(commands::CommandId.AI_QUICK_REFACTOR, &app);
		assert(notifier.items[notifier.items.len() - 1].text.contains("quick actions"));
		run_command(commands::CommandId.AI_STOP, &app);
		assert(notifier.items[notifier.items.len() - 1].text.contains("AI stopped"));
		assert(service.enabled());
		assert(!service.http_initialized && !service.acp_initialized);
	};
}