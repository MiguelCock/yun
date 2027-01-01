module yun @test;

import yun::test_support;

fn void test_panel_targets_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/panel_targets.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		bool saw_explorer    = false;
		bool saw_connections = false;
		bool saw_git         = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand cmd = parsed.script.commands[i];
			if (cmd.kind != InputScriptCommandKind.MOUSE_MOVE_WIDGET) continue;
			if (cmd.name.compare_to("explorer.row.0") == 0) saw_explorer = true;
			if (cmd.name.compare_to("connections.list") == 0) saw_connections = true;
			if (cmd.name.compare_to("git.branch") == 0) saw_git = true;
		}
		assert(saw_explorer && saw_connections && saw_git);
	};
}