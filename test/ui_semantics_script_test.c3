module yun @test;

import std::io::path;
import std::math::geometry;
import yun::test_support;
import yun::ui;

fn void test_semantic_script_assertions_and_asset()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		ui::WidgetId id = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 900);
		ui::SemanticOptions options = ui::semantic_node_options(
			id,
			ui::SemanticRole.TEXT_FIELD,
			"Command search",
			{ .x = 10.0f, .y = 20.0f, .width = 120.0f, .height = 28.0f }
		);
		options.key = "palette.field";
		options.value = "settings";
		options.hint = "Search commands";
		options.states = ui::SEMANTIC_STATE_EDITABLE;
		options.actions = ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE;
		assert(ui::semantic_register(options));
		ui::interaction_focus_set(id);

		String good = "assert semantic palette.field role text_field\n"
			"assert semantic palette.field name \"Command search\"\n"
			"assert semantic palette.field value settings\n"
			"assert semantic palette.field hint \"Search commands\"\n"
			"assert semantic palette.field focused on\n"
			"assert semantic palette.field editable on\n"
			"assert semantic palette.field actionable on\n"
			"assert semantic palette.field action set_value\n"
			"assert semantic palette.field exists true\n"
			"assert semantic missing exists off\n"
			"assert semantic missing exists false\n"
			"assert semantic - count 1\n"
			"assert semantic - actionable_count 1\n";
		InputScriptParseResult parsed = input_script_parse(tmem, good);
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			VisualSnapshot snap = { };
			String error        = "";
			bool matched        = input_script_assert_matches(tmem, &snap, &parsed.script.commands[i], &error);
			if (!matched) test_support::fail(error);
		}

		String bad = "assert semantic palette.field role button\n"
			"assert semantic palette.field value other\n"
			"assert semantic palette.field focused off\n"
			"assert semantic palette.field action copy\n"
			"assert semantic palette.field bogus x\n"
			"assert semantic missing role text_field\n"
			"assert semantic missing exists on\n";
		InputScriptParseResult bad_parsed = input_script_parse(tmem, bad);
		if (!bad_parsed.ok)
		{
			test_support::fail(bad_parsed.error);
			return;
		}
		defer bad_parsed.script.destroy();
		sz failed = 0;
		for (sz i = 0; i < bad_parsed.script.commands.len(); i++)
		{
			VisualSnapshot snap = { };
			String error        = "";
			if (!input_script_assert_matches(tmem, &snap, &bad_parsed.script.commands[i], &error))
			{
				failed++;
				assert(error.len > 0);
			}
		}
		assert(failed == 7);

		InputScriptParseResult bad_parse = input_script_parse(tmem, "assert semantic palette.field role\n");
		defer bad_parse.script.destroy();
		assert(!bad_parse.ok && bad_parse.error.contains("three arguments"));

		InputScriptParseResult asset = input_script_load(tmem, "test/input/semantics.input");
		if (!asset.ok)
		{
			test_support::fail(asset.error);
			return;
		}
		defer asset.script.destroy();
		sz semantic_asserts = 0;
		bool saw_snapshot   = false;
		for (sz i = 0; i < asset.script.commands.len(); i++)
		{
			if (asset.script.commands[i].kind == InputScriptCommandKind.ASSERT_SEMANTIC) semantic_asserts++;
			if (asset.script.commands[i].kind == InputScriptCommandKind.SNAPSHOT) saw_snapshot = true;
		}
		assert(semantic_asserts >= 8 && saw_snapshot);
	};
}

fn void test_semantic_dump_cli_option_and_file_write()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		Shell shell   = { };
		String[] args = { "yun", "--semantic-dump=/tmp/yun-semantic-dump.json" };
		assert(cli_preparse(args, &shell));
		assert(shell.semantic_dump_path.compare_to("/tmp/yun-semantic-dump.json") == 0);
		test_support::TempDir tmp = test_support::temp_dir(tmem, "semantics-cli-dump");
		defer test_support::temp_dir_cleanup(&tmp);
		String path     = string::format(tmem, "%s/semantic-dump.json", (String)tmp.path);
		ui::WidgetId id = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 950);
		ui::SemanticOptions options = ui::semantic_node_options(
			id,
			ui::SemanticRole.BUTTON,
			"Dump node",
			{ .x = 4.0f, .y = 6.0f, .width = 80.0f, .height = 24.0f }
		);
		options.key = "semantic.dump.node";
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE;
		assert(ui::semantic_register(options));
		assert(semantics_write_dump_file(path));
		String data = (String)test_support::read_file(tmem, (Path)path);
		assert(data.contains("\"platform\""));
		assert(data.contains("\"status\""));
		assert(data.contains("\"tree\""));
		assert(data.contains("semantic.dump.node"));
	};
}