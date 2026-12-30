module yun::ai @test;

import std::collections::list;
import std::core::dstring;
import std::io::path;
import yun::test_support;

fn void test_ai_panel_persist_roundtrip_redaction_and_metadata()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-persist-roundtrip");
		defer test_support::temp_dir_cleanup(&tmp);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "Thread one") == 0);
		AiPanelSession* session = panel.session_at(0);
		ai_str_set(&session.agent_id, panel.allocator, "custom");
		ai_str_set(&session.agent_name, panel.allocator, "Custom Agent");
		ai_str_set(&session.provider_id, panel.allocator, "openai-compatible");
		ai_str_set(&session.provider_name, panel.allocator, "Local");
		ai_str_set(&session.model_id, panel.allocator, "local-test");
		ai_str_set(&session.remote_session_id, panel.allocator, "sess-remote-1");
		ai_str_set(&session.last_prompt, panel.allocator, "Explain the file token=sk-secret-prompt123");
		session.quick_expect_edit = true;
		session.quick_action_id = 7;
		ai_str_set(&session.quick_title, panel.allocator, "AI Fix");
		session.has_usage = true;
		session.usage.input_tokens = 11;
		session.usage.output_tokens = 7;
		session.usage.total_tokens = 18;
		session.usage.context_used = 3;
		session.usage.context_size = 100;
		session.usage.cost_amount = 0.0123;
		ai_str_set(&session.usage.cost_currency, panel.allocator, "USD");
		session.has_duration = true;
		session.elapsed_ms = 1234.0;

		AcpConfigOption* model = acp_config_options_add(
			&session.config_options,
			"model",
			"Model",
			"Active model",
			"model",
			"select",
			"model-b"
		);
		acp_config_option_add_value(model, panel.allocator, "model-a", "Model A", "First");
		acp_config_option_add_value(model, panel.allocator, "model-b", "Model B sk-secret-option123", "Second");
		AcpConfigOption* mode = acp_config_options_add(
			&session.config_options,
			"mode",
			"Mode",
			"Agent mode",
			"mode",
			"select",
			"plan"
		);
		acp_config_option_add_value(mode, panel.allocator, "plan", "Plan", "");
		AcpConfigOption* effort = acp_config_options_add(
			&session.config_options,
			"effort",
			"Effort",
			"Reasoning effort",
			"effort",
			"select",
			"high"
		);
		acp_config_option_add_value(effort, panel.allocator, "high", "High", "");

		(void)ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.USER,
			"Change data token=sk-secret-entry123"
		);
		(void)ai_panel_session_add_entry(
			panel.allocator,
			session,
			AiPanelEntryKind.ASSISTANT,
			"Done **bold** token=sk-secret-entry123\n```c3\nfn int x() { return 1; }\n```"
		);
		AiPanelEntry tool;
		tool.init(panel.allocator, AiPanelEntryKind.TOOL);
		tool.text = ai_panel_bounded_rich_safe_copy(panel.allocator, "tool result", AI_PANEL_TOOL_TEXT_BYTES);
		tool.tool_call_id = ai_panel_safe_copy(panel.allocator, "call-1");
		tool.tool_call_key = ai_panel_safe_copy(panel.allocator, "raw:call-1");
		tool.tool_title = ai_panel_safe_copy(panel.allocator, "Run command");
		tool.tool_kind = ai_panel_safe_copy(panel.allocator, "execute");
		tool.tool_status = ai_panel_safe_copy(panel.allocator, "completed");
		tool.path = ai_panel_safe_copy(panel.allocator, "a.c3");
		tool.command = ai_panel_safe_copy(panel.allocator, "echo token=sk-secret-command123");
		tool.collapsed = false;
		tool.has_diff = true;
		tool.diff_path = ai_panel_safe_copy(panel.allocator, "a.c3");
		tool.diff_old = ai_panel_safe_copy(panel.allocator, "OLD_PROPOSAL_CONTENT");
		tool.diff_new = ai_panel_safe_copy(panel.allocator, "NEW_PROPOSAL_CONTENT");
		tool.counted_bytes = ai_panel_entry_byte_total(&tool);
		session.entries.push(tool);
		session.transcript_bytes += tool.counted_bytes;
		panel.add_history(session, "first prompt");
		panel.add_history(session, "second prompt token=sk-secret-history123");
		AiContextItem chip_item = {
			.kind = AiContextKind.FILE,
			.path = ai_panel_safe_copy(panel.allocator, "a.c3"),
			.content = ai_panel_safe_copy(panel.allocator, "SECRET_FILE_CONTENT"),
			.start_line = 1,
			.end_line = 2,
		};
		panel.add_chip(session, "a.c3 lines 1-2", chip_item);
		panel.add_error(0, "ACP request timed out: session/prompt (1000 ms without activity)");
		panel.transcript_scroll = 42.5f;
		panel.transcript_pinned = false;

		AiProposal proposal;
		proposal.init(panel.allocator);
		ai_proposal_add_file(panel.allocator, &proposal, "a.c3", "PROPOSAL_OLD_RAW", "PROPOSAL_NEW_RAW");
		assert(panel.add_proposal(session.id, "Fix a.c3", proposal) == 0);
		panel.transcript_scroll = 42.5f;
		panel.transcript_pinned = false;

		assert(panel.save_sessions((String)tmp.path));
		assert(!panel.persist_dirty);
		Path saved_path = tmp.child(tmem, ".yun/ai-sessions.json");
		String saved    = (String)test_support::read_file(tmem, saved_path);
		assert(saved.contains("\"version\": \"1\""));
		assert(saved.contains("Thread one"));
		assert(saved.contains("Fix a.c3"));
		assert(saved.contains("\"current_value\": \"model-b\""));
		assert(saved.contains("\"id\": \"model\""));
		assert(saved.contains("\"start_line\": 1"));
		assert(!saved.contains("sk-secret-prompt123"));
		assert(!saved.contains("sk-secret-entry123"));
		assert(!saved.contains("sk-secret-option123"));
		assert(!saved.contains("sk-secret-command123"));
		assert(!saved.contains("sk-secret-history123"));
		assert(!saved.contains("SECRET_FILE_CONTENT"));
		assert(!saved.contains("PROPOSAL_OLD_RAW"));
		assert(!saved.contains("PROPOSAL_NEW_RAW"));
		assert(saved.contains("[REDACTED]"));

		AiPanel restored;
		restored.init(mem);
		defer restored.destroy();
		assert(restored.load_sessions((String)tmp.path));
		assert(restored.sessions.len() == 1);
		assert(restored.selected_session == 0);
		assert(restored.transcript_scroll == 42.5f);
		assert(!restored.transcript_pinned);
		AiPanelSession* got = restored.session_at(0);
		assert(got.title.compare_to("Thread one") == 0);
		assert(got.mode == AiPanelMode.AGENT);
		assert(got.agent_id.compare_to("custom") == 0);
		assert(got.agent_name.compare_to("Custom Agent") == 0);
		assert(got.provider_id.compare_to("openai-compatible") == 0);
		assert(got.provider_name.compare_to("Local") == 0);
		assert(got.model_id.compare_to("local-test") == 0);
		assert(got.remote_session_id.compare_to("sess-remote-1") == 0);
		assert(got.last_prompt.contains("[REDACTED]"));
		assert(got.quick_expect_edit && got.quick_action_id == 7 && got.quick_title.compare_to("AI Fix") == 0);
		assert(got.has_usage && got.usage.input_tokens == 11 && got.usage.output_tokens == 7);
		assert(got.usage.context_used == 3 && got.usage.context_size == 100);
		assert(got.usage.cost_amount == 0.0123 && got.usage.cost_currency.compare_to("USD") == 0);
		assert(got.has_duration && got.elapsed_ms == 1234.0);
		assert(got.status.compare_to("Error") == 0);
		assert(got.error.contains("timed out"));
		assert(got.history.len() == 2);
		assert(got.history.get(0).compare_to("first prompt") == 0);
		assert(got.history.get(1).contains("[REDACTED]"));
		assert(got.chips.len() == 1);
		assert(got.chips.get(0).label.compare_to("a.c3 lines 1-2") == 0);
		assert(got.chips.get(0).item.kind == AiContextKind.FILE);
		assert(got.chips.get(0).item.path.compare_to("a.c3") == 0);
		assert(got.chips.get(0).item.content.len == 0);
		assert(got.chips.get(0).item.start_line == 1 && got.chips.get(0).item.end_line == 2);
		AcpConfigOption* got_model = acp_config_options_find(&got.config_options, "model");
		assert(got_model != null && got_model.current_value.compare_to("model-b") == 0);
		assert(got_model.values.len() == 2);
		assert(got_model.values.get(1).name.contains("[REDACTED]"));
		AcpConfigOption* got_mode = acp_config_options_find(&got.config_options, "mode");
		assert(got_mode != null && got_mode.current_value.compare_to("plan") == 0);
		AcpConfigOption* got_effort = acp_config_options_find(&got.config_options, "effort");
		assert(got_effort != null && got_effort.current_value.compare_to("high") == 0);
		bool saw_user          = false;
		bool saw_assistant     = false;
		bool saw_tool          = false;
		bool saw_proposal_note = false;
		for (sz i = 0; i < got.entries.len(); i++)
		{
			AiPanelEntry* entry = got.entries.get_ref(i);
			if (entry.kind == AiPanelEntryKind.USER && entry.text.contains("[REDACTED]")) saw_user = true;
			if (entry.kind == AiPanelEntryKind.ASSISTANT && entry.text.contains("**bold**"))
			{
				saw_assistant = true;
			}
			if (entry.kind == AiPanelEntryKind.TOOL && entry.tool_call_id.compare_to(
				"call-1"
			) == 0 && entry.tool_title.compare_to(
				"Run command"
			) == 0 && entry.has_diff && entry.diff_old.compare_to("OLD_PROPOSAL_CONTENT") == 0)
			{
				saw_tool = true;
				assert(!entry.collapsed);
				assert(entry.command.contains("[REDACTED]"));
			}
			if (entry.kind == AiPanelEntryKind.STATUS && entry.text.contains("not restored"))
			{
				saw_proposal_note = true;
				assert(entry.collapsed);
			}
		}
		assert(saw_user && saw_assistant && saw_tool && saw_proposal_note);
		assert(restored.proposals.len() == 0);
	};
}

fn void test_ai_panel_persist_corrupt_version_tamper_and_caps()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-persist-invalid");
		defer test_support::temp_dir_cleanup(&tmp);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		(void)tmp.write_text(tmem, ".yun/ai-sessions.json", "{\"version\":\"999\",\"sessions\":[]}");
		assert(!panel.load_sessions((String)tmp.path));
		(void)tmp.write_text(tmem, ".yun/ai-sessions.json", "{not json");
		assert(!panel.load_sessions((String)tmp.path));
		(void)tmp.write_text(tmem, ".yun/ai-sessions.json", "{\"version\":\"1\",\"sessions\":5}");
		assert(!panel.load_sessions((String)tmp.path));
		DString huge;
		huge.init(tmem, (sz)AI_SESSIONS_MAX_FILE_BYTES + 16);
		for (usz i = 0; i < AI_SESSIONS_MAX_FILE_BYTES + 1; i++) huge.append_char(' ');
		(void)tmp.write_text(tmem, ".yun/ai-sessions.json", huge.str_view());
		huge.free();
		assert(!panel.load_sessions((String)tmp.path));

		String tampered = "{\"version\":\"1\",\"selected_session\":0,\"transcript_scroll\":-5.0,"
			"\"transcript_pinned\":true,\"sessions\":[{\"id\":1,\"title\":\"Title token=sk-loadsecret123\","
			"\"mode\":\"AGENT\",\"agent_id\":\"custom\",\"agent_name\":\"\",\"provider_id\":\"\","
			"\"provider_name\":\"\",\"model_id\":\"\",\"remote_session_id\":\"sess-1\",\"active\":false,"
			"\"last_prompt\":\"use token=sk-loadsecret123\",\"quick_expect_edit\":false,"
			"\"quick_action_id\":-1,\"quick_title\":\"\",\"status\":\"Error\","
			"\"error\":\"token=sk-loadsecret123\",\"has_usage\":false,\"usage\":{\"input_tokens\":0,"
			"\"output_tokens\":0,\"total_tokens\":0,\"context_used\":0,\"context_size\":0,"
			"\"cost_amount\":0.0,\"cost_currency\":\"\"},\"has_duration\":false,\"elapsed_ms\":0.0,"
			"\"history\":[\"token=sk-loadsecret123\"],\"chips\":[{\"label\":\"file\",\"kind\":\"FILE\","
			"\"path\":\"a.c3\",\"start_line\":0,\"end_line\":0}],\"entries\":[{\"kind\":\"USER\","
			"\"text\":\"token=sk-loadsecret123\",\"tool_call_id\":\"\",\"tool_call_key\":\"\","
			"\"tool_title\":\"\",\"tool_kind\":\"\",\"tool_status\":\"\",\"path\":\"\",\"command\":\"\","
			"\"has_diff\":false,\"diff_path\":\"\",\"diff_old\":\"\",\"diff_new\":\"\"}],"
			"\"config_options\":[],\"proposals\":[]}]}";
		(void)tmp.write_text(tmem, ".yun/ai-sessions.json", tampered);
		assert(panel.load_sessions((String)tmp.path));
		AiPanelSession* s = panel.session_at(0);
		assert(s.title.contains("[REDACTED]") && !s.title.contains("sk-loadsecret"));
		assert(s.error.contains("[REDACTED]") && !s.error.contains("sk-loadsecret"));
		assert(s.last_prompt.contains("[REDACTED]"));
		assert(s.history.get(0).contains("[REDACTED]"));
		assert(s.entries.get(0).text.contains("[REDACTED]"));
		assert(s.chips.len() == 1 && s.chips.get(0).item.content.len == 0);
		assert(panel.transcript_scroll == 0.0f);

		panel.clear_all_sessions();
		String chunk = "";
		@pool()
		{
			DString c;
			c.init(tmem, 2048);
			for (int n = 0; n < 128; n++) c.append_string("0123456789abcdef");
			chunk = c.str_view().copy(panel.allocator);
		};
		for (int si = 0; si < 5; si++)
		{
			assert(panel.new_session(null, AiPanelMode.AGENT, string::format(tmem, "Big %d", (long)si)) == si);
			AiPanelSession* big = panel.session_at((sz)si);
			ai_str_set(&big.agent_id, panel.allocator, "custom");
			ai_str_set(&big.remote_session_id, panel.allocator, string::format(tmem, "big-%d", (long)si));
			for (int i = 0; i < 300; i++)
			{
				(void)ai_panel_session_add_entry(panel.allocator, big, AiPanelEntryKind.ASSISTANT, chunk);
			}
			assert(big.entries.len() <= AI_PANEL_MAX_ENTRIES);
		}
		chunk.free(panel.allocator);
		assert(panel.save_sessions((String)tmp.path));
		String saved = (String)test_support::read_file(tmem, tmp.child(tmem, ".yun/ai-sessions.json"));
		assert(saved.len <= AI_SESSIONS_MAX_FILE_BYTES);
		AiPanel caps;
		caps.init(mem);
		defer caps.destroy();
		assert(caps.load_sessions((String)tmp.path));
		assert(caps.sessions.len() < 5 && caps.sessions.len() > 0);
		assert(caps.session_at(caps.selected_session).remote_session_id.compare_to("big-4") == 0);
		for (sz ci = 0; ci < caps.sessions.len(); ci++)
		{
			assert(caps.session_at((int)ci).entries.len() <= AI_PANEL_MAX_ENTRIES);
		}

		// Saving an empty panel removes the project session file.
		caps.clear_all_sessions();
		caps.persist_dirty = true;
		assert(caps.save_sessions((String)tmp.path));
		assert(!path::exists(tmp.child(tmem, ".yun/ai-sessions.json")));
	};
}

fn void test_ai_panel_persist_active_and_missing_agent()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-persist-active");
		defer test_support::temp_dir_cleanup(&tmp);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "Running") == 0);
		AiPanelSession* s = panel.session_at(0);
		s.streaming = true;
		(void)ai_panel_session_add_entry(panel.allocator, s, AiPanelEntryKind.ASSISTANT, "partial answer");
		assert(panel.save_sessions((String)tmp.path));

		AiPanel restored;
		restored.init(mem);
		defer restored.destroy();
		assert(restored.load_sessions((String)tmp.path));
		AiPanelSession* got = restored.session_at(0);
		assert(!got.streaming && !got.has_pending_prompt);
		assert(got.status.compare_to("Interrupted") == 0);
		bool saw_interrupted = false;
		for (sz i = 0; i < got.entries.len(); i++)
		{
			if (got.entries.get(i).text.contains("interrupted")) saw_interrupted = true;
		}
		assert(saw_interrupted);

		restored.clear_all_sessions();
		assert(restored.new_session(null, AiPanelMode.AGENT, "Missing agent") == 0);
		AiPanelSession* missing = restored.session_at(0);
		ai_str_set(&missing.remote_session_id, restored.allocator, "orphan-session");
		(void)ai_panel_session_add_entry(restored.allocator, missing, AiPanelEntryKind.USER, "old prompt");
		assert(restored.save_sessions((String)tmp.path));

		AiPanel reloaded;
		reloaded.init(mem);
		defer reloaded.destroy();
		assert(reloaded.load_sessions((String)tmp.path));
		AiPanelSession* broken = reloaded.session_at(0);
		assert(broken.status.compare_to("Error") == 0);
		assert(broken.error.contains("missing its agent id"));
		assert(!broken.streaming);
		reloaded.remove_session(0);
		assert(reloaded.sessions.len() == 0);
	};
}