module yun::keymap @test;

import yun::commands;
import yun::config;
import yun::settings;

fn void test_defaults()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+S") == 0);
		assert(k.shortcut(commands::CommandId.OPEN).compare_to("Ctrl+O") == 0);
		assert(k.shortcut(commands::CommandId.SHOW_PALETTE).compare_to("Ctrl+Shift+P") == 0);
		assert(k.shortcut(commands::CommandId.FOCUS_TOP_BAR).compare_to("F6") == 0);
		assert(k.shortcut(commands::CommandId.CYCLE_FOCUS).compare_to("Tab") == 0);
		assert(k.shortcut(commands::CommandId.NEW_FOLDER).len == 0);
		assert(k.warnings.len() == 0);
	};
}

fn void test_override()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+Alt+S\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+Alt+S") == 0);
		assert(k.warnings.len() == 0);
	};
}

fn void test_unknown_command_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"nope\":\"Ctrl+K\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Unknown command in keymap: nope") == 0);
	};
}

fn void test_invalid_chord_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Invalid shortcut for save: Ctrl+") == 0);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+S") == 0);
	};
}

fn void test_conflict_warns()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"Ctrl+N\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+N is bound to both New and Save") == 0);
	};
}

fn void test_eligible_exact()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		int save = (int)commands::CommandId.SAVE;
		int pan  = (int)commands::CommandId.PAN_LEFT;

		assert(k.eligible(save, commands::CTX_GLOBAL, false));
		assert(!k.eligible(save, commands::CTX_MOVE, true));
		assert(k.eligible(save, commands::CTX_MOVE, false));
		assert(k.eligible(pan, commands::CTX_MOVE, true));
		assert(!k.eligible(pan, commands::CTX_TOP_BAR, true));
	};
}

fn void test_active_by_context()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		int save = (int)commands::CommandId.SAVE;
		assert(k.active(save, commands::CTX_MOVE));
		assert(k.active(save, commands::CTX_SETTINGS));
		k.unbind(save);
		assert(!k.active(save, commands::CTX_MOVE));
		assert(k.shortcut(commands::CommandId.SAVE).len == 0);
	};
}

fn void test_unbind_via_config()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		assert(c.apply_json("{\"keymap\":{\"save\":\"\"}}", "", settings::SettingLayer.GLOBAL));

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);

		assert(k.shortcut(commands::CommandId.SAVE).len == 0);
		assert(k.shortcut(commands::CommandId.OPEN).compare_to("Ctrl+O") == 0);
		assert(k.warnings.len() == 0);
	};
}

fn void test_build_project_override()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.set_key_binding("save", "", settings::SettingLayer.GLOBAL);
		c.set_key_binding("save", "Ctrl+J", settings::SettingLayer.PROJECT);

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+J") == 0);
	};
}

fn void test_conflicts()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(!k.conflicts((int)commands::CommandId.SAVE));

		c.set_key_binding("open", "Ctrl+S", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.OPEN));
	};
}

fn void test_alias_conflicts_and_display()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();

		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(!k.conflicts((int)commands::CommandId.REDO));
		assert(!k.conflicts((int)commands::CommandId.SAVE));

		c.set_key_binding("save", "Ctrl+Shift+Z", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.shortcut(commands::CommandId.SAVE).compare_to("Ctrl+Shift+Z") == 0);
		assert(k.shortcut(commands::CommandId.REDO).compare_to("Ctrl+Y / Ctrl+Shift+Z") == 0);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.REDO));
		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+Shift+Z is bound to both Save and Redo") == 0);
	};
}

fn void test_ai_commands_shortcuts_and_conflicts()
{
	@pool()
	{
		config::Config c;
		c.init(tmem);
		defer c.destroy();
		c.reset();
		Keymap k;
		k.init(tmem);
		defer k.destroy();
		k.build(&c);
		assert(k.warnings.len() == 0);
		assert(k.shortcut(commands::CommandId.AI_TOGGLE_PANEL).compare_to("Ctrl+Alt+A") == 0);
		assert(!k.conflicts((int)commands::CommandId.AI_TOGGLE_PANEL));
		assert(k.shortcut(commands::CommandId.AI_CYCLE_MODE).compare_to("Ctrl+Shift+B") == 0);
		assert(!k.conflicts((int)commands::CommandId.AI_CYCLE_MODE));
		commands::CommandId[] ids = {
			commands::CommandId.AI_INLINE_TRIGGER,
			commands::CommandId.AI_INLINE_ACCEPT,
			commands::CommandId.AI_INLINE_ACCEPT_WORD,
			commands::CommandId.AI_INLINE_REJECT,
			commands::CommandId.AI_STOP,
			commands::CommandId.AI_NEW_SESSION,
			commands::CommandId.AI_RESUME_SESSION,
			commands::CommandId.AI_QUICK_EXPLAIN,
			commands::CommandId.AI_QUICK_FIX,
			commands::CommandId.AI_QUICK_REFACTOR,
			commands::CommandId.AI_QUICK_ADD_TESTS,
			commands::CommandId.AI_QUICK_DOCUMENT,
		};
		foreach (commands::CommandId id : ids)
		{
			assert(k.shortcut(id).len == 0);
			assert(!k.conflicts((int)id));
		}
		c.set_key_binding("ai_cycle_mode", "Ctrl+Alt+M", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.shortcut(commands::CommandId.AI_CYCLE_MODE).compare_to("Ctrl+Alt+M") == 0);
		assert(k.warnings.len() == 0);
		c.set_key_binding("save", "Ctrl+Alt+A", settings::SettingLayer.GLOBAL);
		k.build(&c);
		assert(k.conflicts((int)commands::CommandId.SAVE));
		assert(k.conflicts((int)commands::CommandId.AI_TOGGLE_PANEL));
		assert(k.warnings.len() == 1);
		assert(k.warnings[0].compare_to("Shortcut Ctrl+Alt+A is bound to both Save and Toggle AI Panel") == 0);

		c.reset();
		assert(c.apply_json("{\"keymap\":{\"ai_toggle_panel\":\"Ctrl+Alt+I\"}}", "", settings::SettingLayer.GLOBAL));
		k.build(&c);
		assert(k.shortcut(commands::CommandId.AI_TOGGLE_PANEL).compare_to("Ctrl+Alt+I") == 0);
		assert(k.warnings.len() == 0);
	};
}