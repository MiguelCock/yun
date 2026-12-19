module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math::geometry;
import yun::ai;
import yun::card;
import yun::commands;
import yun::editor;
import yun::imports;
import yun::language;
import yun::lsp;
import yun::project;
import yun::settings;
import yun::workspace;

fn void ai_panel_visual_setup(App* app, int which)
{
	if (!app || !app.ai_panel || !app.ai) return;
	ai::AiPanel* panel = app.ai_panel;
	app.config.settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.AI_MODEL, "local-preview", settings::SettingLayer.GLOBAL);
	app.config.settings.set_string(settings::SettingId.AI_AGENT, "opencode", settings::SettingLayer.GLOBAL);
	app.ai.apply_settings(&app.config.settings, (String)app.project.root);
	ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
	int session_index        = panel.new_session(cfg, ai::AiPanelMode.AGENT, "Agent session");
	if (session_index < 0) return;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return;
	session.service_epoch = app.ai.runtime_epoch;
	session.acp_generation = 1;
	ai::ai_panel_session_add_entry(
		panel.allocator,
		session,
		ai::AiPanelEntryKind.USER,
		"Explain the selected function and show a concise patch."
	);
	ai::ai_panel_session_append_delta(
		session,
		panel.allocator,
		ai::AiPanelEntryKind.THOUGHT,
		"Checking imports and call sites.\n"
	);
	ai::ai_panel_session_append_delta(
		session,
		panel.allocator,
		ai::AiPanelEntryKind.ASSISTANT,
		"### Summary\n\nThe `add` helper returns the sum of two values. Here is a safe patch:\n\n```diff\n--- a/src/demo.c3\n+++ b/src/demo.c3\n@@ -1,3 +1,3 @@\n-fn int add(int a, int b) { return a + b; }\n+fn int add(int a, int b)\n+{\n+\treturn a + b;\n+}\n```\n\nApply the patch after reviewing it."
	);
	if (which == 0)
	{
		session.streaming = true;
		ai::ai_str_set(&session.status, panel.allocator, "Streaming");
		session.has_usage = true;
		session.usage.input_tokens = 812;
		session.usage.output_tokens = 196;
		session.usage.total_tokens = 1008;
		session.usage.context_used = 1200;
		session.usage.context_size = 8192;
		session.usage.cost_amount = 0.0042;
		ai::ai_str_set(&session.usage.cost_currency, panel.allocator, "USD");
		session.has_duration = true;
		session.elapsed_ms = 1400.0;
		session.quick_expect_edit = false;
	}
	else if (which == 1)
	{
		ai::AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.rpc_id = {
			.is_string = true,
			.number = 0,
			.text = ai::ai_str_copy(panel.allocator, "perm-preview"),
		};
		ai::ai_str_set(&request.session_id, panel.allocator, "remote-preview");
		ai::ai_str_set(&request.tool_call_id, panel.allocator, "call-preview");
		ai::ai_str_set(&request.title, panel.allocator, "Run tests in the project");
		ai::ai_str_set(&request.kind, panel.allocator, "execute");
		ai::ai_str_set(&request.command, panel.allocator, "c3c test");
		ai::ai_str_set(&request.path, panel.allocator, "src/demo.c3");
		request.classification = ai::AcpPermissionKind.EXECUTE_COMMAND;
		request.options.push(
			{
				.option_id = "allow-once".copy(panel.allocator),
				.name = "Allow once".copy(panel.allocator),
				.kind = ai::AcpPermissionOptionKind.ALLOW_ONCE,
			}
		);
		request.options.push(
			{
				.option_id = "allow-always".copy(panel.allocator),
				.name = "Allow for session".copy(panel.allocator),
				.kind = ai::AcpPermissionOptionKind.ALLOW_ALWAYS,
			}
		);
		request.options.push(
			{
				.option_id = "reject-once".copy(panel.allocator),
				.name = "Deny".copy(panel.allocator),
				.kind = ai::AcpPermissionOptionKind.REJECT_ONCE,
			}
		);
		panel.permissions.push({ .id = 1, .request = request, .session_id = session.id });
		panel.permission_selected = 0;
		AiPanelEntry* tool_entry = ai::ai_panel_session_add_entry(
			panel.allocator,
			session,
			ai::AiPanelEntryKind.TOOL,
			"Requesting permission to run the test suite."
		);
		ai::ai_str_set(&tool_entry.tool_call_id, panel.allocator, "call-preview");
		ai::ai_str_set(&tool_entry.tool_call_key, panel.allocator, "call-preview");
		ai::ai_str_set(&tool_entry.tool_title, panel.allocator, "Run tests");
		ai::ai_str_set(&tool_entry.tool_kind, panel.allocator, "execute");
		ai::ai_str_set(&tool_entry.tool_status, panel.allocator, "waiting");
		ai::ai_str_set(&tool_entry.path, panel.allocator, "src/demo.c3");
		ai::ai_str_set(&tool_entry.command, panel.allocator, "c3c test");
		session.streaming = true;
		ai::ai_str_set(&session.status, panel.allocator, "Waiting for permission");
	}
	else
	{
		ai::AiProposal proposal;
		proposal.init(panel.allocator);
		ai::ai_proposal_add_file(
			panel.allocator,
			&proposal,
			"src/demo.c3",
			"module demo;\n\nfn int add(int a, int b)\n{\n\treturn a + b;\n}\n",
			"module demo;\n\nfn int add(int a, int b)\n{\n\treturn a + b;\n}\n\nfn int subtract(int a, int b)\n{\n\treturn a - b;\n}\n"
		);
		ai::ai_proposal_add_file(
			panel.allocator,
			&proposal,
			"src/util.c3",
			"module util;\n\nfn int double_value(int value)\n{\n\treturn value * 2;\n}\n",
			"module util;\n\nfn int double_value(int value)\n{\n\treturn value + value;\n}\n"
		);
		session.quick_expect_edit = true;
		ai::ai_str_set(&session.quick_title, panel.allocator, "AI Fix");
		int index = panel.add_proposal(session.id, "AI Fix", proposal);
		(void)index;
		panel.transcript_scroll = 0.0f;
	}
	panel.visible = true;
	panel.focused = true;
}

fn void ai_panel_reset_visual(App* app)
{
	if (!app || !app.ai_panel) return;
	ai::AiPanel* panel  = app.ai_panel;
	Allocator allocator = panel.allocator;
	panel.destroy();
	panel.init(allocator);
	if (app.config)
	{
		app.config.settings.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		if (app.ai)
		{
			String root = app.project ? (String)app.project.root : "";
			app.ai.apply_settings(&app.config.settings, root);
		}
	}
}