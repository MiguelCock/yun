module yun::ai @test;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import yun::ai::fake;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_sanitize_untrusted_output()
{
	@pool()
	{
		String input = "hello \x1b[31mred\x1b[0m \x1b]0;title\x07<script>alert('x')</script><img src=x onerror=1>"
			" [click](javascript:alert(1)) [ok](https://example.test/a) ![pic](https://example.test/p.png)"
			"\xE2\x80\xAEevil\xE2\x80\x8B \x01\x7F end\r\nline2";
		String safe = ai_sanitize_display(tmem, input);
		assert(!safe.contains("red\x1b"));
		assert(!safe.contains("[31m"));
		assert(!safe.contains("alert('x')"));
		assert(!safe.contains("<script"));
		assert(!safe.contains("<img"));
		assert(!safe.contains("javascript:"));
		assert(safe.contains("[blocked link]"));
		assert(safe.contains("[ok] (https://example.test/a)"));
		assert(safe.contains("[image: pic]"));
		assert(!safe.contains("\xE2\x80\xAE"));
		assert(!safe.contains("\xE2\x80\x8B"));
		assert(!safe.contains("\x01"));
		assert(!safe.contains("\x7F"));
		assert(safe.contains("line2"));
		assert(!safe.contains("\r"));

		String long_line = "";
		for (int i = 0; i < 3000; i++) long_line = string::format(tmem, "%sa", long_line);
		String capped = ai_sanitize_display(tmem, long_line);
		assert(capped.len <= AI_SANITIZE_MAX_LINE_BYTES + 3);

		AiSanitizer stream;
		stream.init();
		String a      = stream.feed_text(tmem, "abc\x1b[3");
		String b      = stream.feed_text(tmem, "1mdef\x1b]0;ti");
		String c      = stream.feed_text(tmem, "tle\x07ghi<scr");
		String d      = stream.feed_text(tmem, "ipt>bad</script>ok");
		String joined = string::format(tmem, "%s%s%s%s", a, b, c, d);
		assert(joined.compare_to("abc\x1b[31mdefghiok") == 0);

		String control_only = ai_sanitize_controls(tmem, "<b>keep</b>\x1b[2J\n");
		assert(control_only.contains("<b>keep</b>"));
		assert(!control_only.contains("\x1b"));
	};
}

fn void test_ai_panel_rich_sanitize_and_ansi_sgr()
{
	@pool()
	{
		String input = "plain \x1b[1;31mbold red\x1b[0m "
			"\x1b[38;5;196m256\x1b[48;2;10;20;30mtrue\x1b[22;24;27m \x1b[4;7munder\x1b[0m"
			"\x1b[2J\x1b]0;title\x07<script>alert(1)</script>"
			"\xE2\x80\xAE [ok](https://example.test/a) [bad](javascript:alert(1))";
		String rich = ai_sanitize_rich_display(tmem, input);
		assert(rich.contains("\x1b[1;31mbold red\x1b[0m"));
		assert(rich.contains("\x1b[38;5;196m256"));
		assert(rich.contains("\x1b[48;2;10;20;30mtrue"));
		assert(rich.contains("\x1b[4;7munder"));
		assert(!rich.contains("2J") && !rich.contains("title"));
		assert(!rich.contains("<script") && !rich.contains("alert(1)"));
		assert(!rich.contains("\xE2\x80\xAE"));
		assert(rich.contains("[ok](https://example.test/a)"));
		assert(!rich.contains("javascript:"));
		assert(rich.contains("[bad] ([blocked link])"));

		String plain = ai_sanitize_display(tmem, input);
		assert(!plain.contains("\x1b"));
		assert(plain.contains("[ok] (https://example.test/a)"));
		assert(!plain.contains("javascript:"));

		String invalid = ai_sanitize_rich_display(
			tmem,
			"a\x1b[31;999mb\x1b[?25lc\x1b[38;5;300md\x1b[38;2;1;2me\x1b[?1hf\x1b]0;x\x07g"
		);
		assert(!invalid.contains("\x1b"));
		assert(invalid.compare_to("abcdefg") == 0);

		String long_line = "";
		for (int i = 0; i < 2000; i++) long_line = string::format(tmem, "%s\x1b[31ma", long_line);
		String capped = ai_sanitize_rich_display(tmem, long_line);
		assert(capped.len <= AI_SANITIZE_MAX_LINE_BYTES + 3);
		String boundary = "";
		for (int i = 0; i < 2044; i++) boundary = string::format(tmem, "%sa", boundary);
		boundary = string::format(tmem, "%s\x1b[31mred\x1b[0m", boundary);
		String boundary_capped = ai_sanitize_rich_display(tmem, boundary);
		assert(boundary_capped.contains("..."));
		assert(!boundary_capped.contains("\x1b[31mred"));
		AiSanitizer clean;
		clean.init();
		String clean_text = clean.feed_text(tmem, boundary_capped);
		assert(clean_text.len == boundary_capped.len);

		String stripped = ai_sanitize_strip_ansi(tmem, rich);
		assert(!stripped.contains("\x1b"));
		assert(stripped.contains("bold red"));
		assert(stripped.contains("[ok](https://example.test/a)"));

		AiSanitizer stream;
		stream.init();
		String joined = "";
		String[4] chunks = {
			"a\x1b[38;",
			"5;196mred\x1b[0m",
			"\x1b[31;9",
			"99mbad\x1b[?25l\x1b]0;x\x07!",
		};
		for (int i = 0; i < 4; i++)
		{
			String part = stream.feed_text(tmem, chunks[i]);
			joined = string::format(tmem, "%s%s", joined, part);
		}
		assert(joined.compare_to("a\x1b[38;5;196mred\x1b[0mbad!") == 0);

		AiAnsiStyle st;
		ai_ansi_style_reset(&st);
		ai_ansi_apply_codes(&st, "1;2;4;7;31;44");
		assert(st.bold && st.dim && st.underline && st.inverse);
		assert(st.fg.set && !st.fg.rgb && st.fg.value == 1);
		assert(st.bg.set && !st.bg.rgb && st.bg.value == 4);
		ai_ansi_apply_codes(&st, "22;24;27;39;49");
		assert(!st.bold && !st.dim && !st.underline && !st.inverse && !st.fg.set && !st.bg.set);
		ai_ansi_apply_codes(&st, "38;5;123;48;2;1;2;3");
		assert(st.fg.set && !st.fg.rgb && st.fg.value == 123);
		assert(st.bg.set && st.bg.rgb && st.bg.r == 1 && st.bg.g == 2 && st.bg.b == 3);
		ai_ansi_apply_codes(&st, "0");
		assert(!st.fg.set && !st.bg.set && !st.bold);
	};
}

fn void test_ai_panel_proposal_parse_and_diff_apply()
{
	@pool()
	{
		String full = "Explain done.\n```c3 path=src/demo.c3\nmodule demo;\nfn int x() { return 2; }\n```\n";
		List{AiProposalDraftFile} drafts;
		drafts.init(tmem);
		defer ai_proposal_draft_files_destroy(&drafts, tmem);
		String error = "";
		assert(ai_proposal_parse_response(tmem, full, &drafts, &error));
		assert(drafts.len() == 1);
		assert(drafts.get(0).kind == AiProposalDraftKind.FULL_FILE);
		assert(drafts.get(0).path.compare_to("src/demo.c3") == 0);
		assert(drafts.get(0).content.contains("return 2;"));
		String base        = "module demo;\nfn int x() { return 1; }\n";
		String new_text    = "";
		String apply_error = "";
		assert(ai_proposal_draft_apply(tmem, drafts.get_ref(0), base, &new_text, &apply_error));
		assert(new_text.contains("return 2;"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String json = "```json\n{\"edits\":[{\"path\":\"src/a.c3\",\"oldText\":\"old\",\"newText\":\"new\"}]}\n```\n";
		drafts.init(tmem);
		assert(ai_proposal_parse_response(tmem, json, &drafts, &error));
		assert(drafts.len() == 1 && drafts.get(0).kind == AiProposalDraftKind.EDITS);
		String edited = "";
		assert(ai_proposal_draft_apply(tmem, drafts.get_ref(0), "one old two", &edited, &apply_error));
		assert(edited.compare_to("one new two") == 0);
		assert(!ai_proposal_draft_apply(tmem, drafts.get_ref(0), "old old", &edited, &apply_error));
		assert(apply_error.contains("not unique"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String patch = "```diff\n--- a/src/demo.c3\n+++ b/src/demo.c3\n@@ -1,2 +1,2 @@\n module demo;\n-fn int x() { return 1; }\n+fn int x() { return 2; }\n```\n";
		drafts.init(tmem);
		assert(ai_proposal_parse_response(tmem, patch, &drafts, &error));
		assert(drafts.get(0).kind == AiProposalDraftKind.PATCH);
		String patched = "";
		assert(ai_proposal_draft_apply(
			tmem,
			drafts.get_ref(0),
			"module demo;\nfn int x() { return 1; }\n",
			&patched,
			&apply_error
		));
		assert(patched.compare_to("module demo;\nfn int x() { return 2; }\n") == 0);
		assert(!ai_proposal_draft_apply(
			tmem,
			drafts.get_ref(0),
			"module demo;\nfn int x() { return 9; }\n",
			&patched,
			&apply_error
		));
		assert(apply_error.contains("patch"));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String bad_path = "```c3 path=../escape.c3\nbad\n```\n";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, bad_path, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String bad_json = "```json\n{\"files\":[\n```\n";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, bad_json, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		String no_proposal = "Here is an explanation with no fenced edits.";
		drafts.init(tmem);
		assert(!ai_proposal_parse_response(tmem, no_proposal, &drafts, &error));
		ai_proposal_draft_files_destroy(&drafts, tmem);

		List{AiDiffLine} diff;
		diff.init(tmem);
		defer diff.free();
		ai_diff_compute(tmem, "a\nb\nc\n", "a\nB\nc\nd\n", &diff);
		bool has_remove_b = false;
		bool has_add_b    = false;
		bool has_add_d    = false;
		for (sz i = 0; i < diff.len(); i++)
		{
			if (diff.get(i).kind == AiDiffLineKind.REMOVE && diff.get(i).text.compare_to("b") == 0) has_remove_b = true;
			if (diff.get(i).kind == AiDiffLineKind.ADD && diff.get(i).text.compare_to("B") == 0) has_add_b = true;
			if (diff.get(i).kind == AiDiffLineKind.ADD && diff.get(i).text.compare_to("d") == 0) has_add_d = true;
		}
		assert(has_remove_b && has_add_b && has_add_d);
		for (sz i = 0; i < diff.len(); i++) ai_str_clear(&diff.get_ref(i).text, tmem);
	};
}

fn void test_ai_panel_state_prompt_chips_history_and_redaction()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "m", settings::SettingLayer.GLOBAL);
		AiRegistry registry;
		registry.init(tmem);
		defer registry.destroy();
		registry.register_defaults();
		AiRuntimeConfig cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		AiError cfg_error = { };
		assert(cfg.load(&s, &registry, &cfg_error));
		cfg_error.destroy(tmem);
		int first = panel.new_session(&cfg, AiPanelMode.AGENT, "");
		assert(first == 0);
		int second = panel.new_session(&cfg, AiPanelMode.MODEL, "Model chat");
		assert(second == 1);
		assert(panel.sessions.len() == 2);
		assert(panel.active_session().mode == AiPanelMode.MODEL);
		assert(panel.active_session().title.compare_to("Model chat") == 0);
		panel.select_session(0);
		assert(panel.active_session().mode == AiPanelMode.AGENT);
		assert(panel.active_session().agent_id.compare_to("custom") == 0);

		panel.prompt_set("hello");
		panel.prompt_insert_text(" world");
		assert(panel.prompt.compare_to("hello world") == 0);
		panel.prompt_select_all();
		panel.prompt_insert_text("abc");
		assert(panel.prompt.compare_to("abc") == 0);
		panel.prompt_backspace();
		assert(panel.prompt.compare_to("ab") == 0);
		panel.prompt_insert_text("\xE2\x82\xAC");
		assert(panel.prompt.len == 5);
		panel.prompt_backspace();
		assert(panel.prompt.compare_to("ab") == 0);
		panel.prompt_move_left(true);
		panel.prompt_move_left(true);
		String selected = panel.prompt_selected_text(tmem);
		assert(selected.compare_to("ab") == 0);
		panel.prompt_insert_text("xy");
		assert(panel.prompt.compare_to("xy") == 0);

		panel.add_history(panel.active_session(), "first prompt");
		panel.add_history(panel.active_session(), "second prompt");
		panel.prompt_set("draft");
		assert(panel.prompt_history_previous());
		assert(panel.prompt.compare_to("second prompt") == 0);
		assert(panel.prompt_history_previous());
		assert(panel.prompt.compare_to("first prompt") == 0);
		assert(panel.prompt_history_next());
		assert(panel.prompt.compare_to("second prompt") == 0);
		assert(panel.prompt_history_next());
		assert(panel.prompt.compare_to("draft") == 0);
		assert(!panel.prompt_history_next());

		AiContextItem item = {
			.kind = AiContextKind.FILE,
			.path = "src/a.c3".copy(tmem),
			.content = "module a;".copy(tmem),
			.start_line = 0,
			.end_line = 0,
		};
		panel.add_chip(panel.active_session(), "File: a.c3", item);
		assert(panel.active_session().chips.len() == 1);
		panel.remove_chip(panel.active_session(), 0);
		assert(panel.active_session().chips.len() == 0);

		AiPanelSession* session = panel.active_session();
		ai_panel_session_add_entry(tmem, session, AiPanelEntryKind.USER, "token sk-secret-1234567890");
		assert(session.entries.get(0).text.contains("[REDACTED]"));
		assert(!session.entries.get(0).text.contains("sk-secret"));
		ai_panel_session_append_delta(session, tmem, AiPanelEntryKind.ASSISTANT, "hi \x1b[31mred");
		ai_panel_session_append_delta(session, tmem, AiPanelEntryKind.ASSISTANT, "\x1b[0m ok");
		AiPanelEntry* last = session.entries.get_ref(session.entries.len() - 1);
		assert(last.kind == AiPanelEntryKind.ASSISTANT);
		assert(last.text.compare_to("hi \x1b[31mred\x1b[0m ok") == 0);
		String copied = panel.transcript_copy_text(tmem, false);
		assert(copied.contains("hi red ok") && !copied.contains("\x1b"));
		ai_panel_session_finalize_streaming(session, tmem);
		AiUsage usage = {
			.input_tokens = 10,
			.output_tokens = 5,
			.total_tokens = 15,
			.context_used = 100,
			.context_size = 200,
			.cost_amount = 0.25,
			.cost_currency = "token=sk-secret-xyz".copy(tmem),
		};
		ai_panel_session_set_usage(session, tmem, &usage);
		String usage_text = ai_panel_session_usage_text(tmem, session);
		assert(usage_text.contains("tokens 10/5"));
		assert(usage_text.contains("context 100/200"));
		assert(usage_text.contains("[REDACTED]"));
		assert(!usage_text.contains("sk-secret"));
	};
}

fn void test_ai_panel_permissions_and_acp_events_fake()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));

		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		AiRuntimeConfig* cfg = service.runtime_config();
		int session_index    = panel.new_session(cfg, AiPanelMode.AGENT, "");
		assert(session_index == 0);
		List{AiContextItem} context;
		context.init(tmem);
		context.push(
			{
				.kind = AiContextKind.SELECTION,
				.path = "src/demo.c3".copy(tmem),
				.content = "return 1;".copy(tmem),
				.start_line = 2,
				.end_line = 2,
			}
		);
		AiContextItem[] ctx_slice = context.entries[0:context.len()];
		AiError error             = { };
		assert(panel.begin_agent_prompt(&service, 0, "fix it", &context, 1000, &error));
		error.destroy(mem);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init);
		assert(session.has_pending_prompt);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true,\"promptCapabilities\":{\"embeddedContext\":true}}}}"
			);
		panel.pump_and_consume(&service, 1001);
		assert(session.remote_session_id.len == 0);
		assert(session.awaiting_session);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 1);

		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(session.remote_session_id.compare_to("sess-1") == 0);
		assert(session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/prompt\"") == 1);
		assert(fake::fake_written_count(&transport, "return 1;") == 1);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_thought_chunk\",\"content\":{\"type\":\"text\",\"text\":\"thinking\"}}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello \\u001b[31mredworld\"}}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Write file\",\"kind\":\"edit\",\"status\":\"pending\",\"content\":[{\"type\":\"diff\",\"path\":\"src/demo.c3\",\"oldText\":\"return 1;\",\"newText\":\"return 2;\"}]}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Edit\",\"status\":\"in_progress\"}]}}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":100,\"size\":200,\"cost\":{\"amount\":0.5,\"currency\":\"USD\"}}}}"
			);
		panel.pump_and_consume(&service, 1003);
		bool saw_thought = false;
		bool saw_text    = false;
		bool saw_tool    = false;
		bool saw_plan    = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry entry = session.entries.get(i);
			if (entry.kind == AiPanelEntryKind.THOUGHT && entry.text.contains("thinking")) saw_thought = true;
			if (entry.kind == AiPanelEntryKind.ASSISTANT)
			{
				String plain = ai_sanitize_strip_ansi(tmem, entry.text);
				if (plain.contains("hello redworld")) saw_text = true;
				assert(entry.text.contains("\x1b[31m"));
			}
			if (entry.kind == AiPanelEntryKind.TOOL && entry.has_diff && entry.diff_new.len > 0) saw_tool = true;
			if (entry.kind == AiPanelEntryKind.PLAN && entry.text.contains("Edit")) saw_plan = true;
		}
		if (!saw_thought) test_support::fail("missing thought");
		if (!saw_text) test_support::fail(
			string::format(
				tmem,
				"missing text entries=%d last=%s",
				(long)session.entries.len(),
				session.entries.get(session.entries.len() - 1).text
			)
		);
		if (!saw_tool) test_support::fail("missing tool diff");
		if (!saw_plan) test_support::fail("missing plan");
		assert(saw_thought && saw_text && saw_tool && saw_plan);
		assert(session.has_usage);
		assert(session.usage.context_used == 100 && session.usage.context_size == 200);
		assert(session.usage.cost_currency.compare_to("USD") == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-1\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Write file\",\"kind\":\"edit\",\"rawInput\":{\"path\":\"src/demo.c3\"},\"content\":[{\"type\":\"diff\",\"path\":\"src/demo.c3\",\"oldText\":\"return 1;\",\"newText\":\"return 2;\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-always\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1004);
		assert(panel.permissions.len() == 1);
		AiPendingPermission pending = panel.permissions.get(0);
		assert(pending.request.rpc_id.is_string);
		assert(pending.request.rpc_id.text.compare_to("perm-1") == 0);
		assert(pending.request.has_diff);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_ONCE, 1005));
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-1\"") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-once\"") == 1);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":42,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-2\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"c3c test\"}},\"options\":[{\"optionId\":\"yes-once\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"yes-session\",\"name\":\"Yes session\",\"kind\":\"allow_always\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1006);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_SESSION, 1007));
		assert(fake::fake_written_count(&transport, "\"id\":42") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"yes-session\"") == 1);
		assert(panel.allowed_rules.len() == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-3\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-3\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"c3c test\"}},\"options\":[{\"optionId\":\"yes-once\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"yes-session\",\"name\":\"Yes session\",\"kind\":\"allow_always\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1008);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-3\"") == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"yes-session\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-4\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-4\",\"title\":\"Unknown action\",\"kind\":\"other\"},\"options\":[{\"optionId\":\"mystery\",\"name\":\"Mystery\",\"kind\":\"unknown_option_kind\"}]}}"
			);
		panel.pump_and_consume(&service, 1009);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.ALLOW_ONCE, 1010));
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-4\"") == 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 1011);
		assert(!session.streaming);
		assert(session.has_duration);
		assert(session.entries.get(session.entries.len() - 1).kind != AiPanelEntryKind.USER);

		assert(panel.begin_agent_prompt(&service, 0, "next", &context, 2000, &error));
		assert(session.streaming);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 2001));
		assert(!session.streaming);
		assert(fake::fake_written_count(&transport, "\"session/cancel\"") == 1);
		assert(session.status.compare_to("Stopped") == 0);

		for (sz i = 0; i < context.len(); i++) context.get_ref(i).destroy(tmem);
		context.free();
	};
}

fn void test_ai_panel_session_switch_load_deny_and_permission_cleanup()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "First") == 0);
		List{AiContextItem} no_context;
		no_context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "one", &no_context, 1000, &error));
		error.destroy(mem);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		AiPanelSession* first = panel.active_session();
		assert(first.streaming);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-a\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c1\",\"title\":\"Edit\",\"kind\":\"edit\",\"rawInput\":{\"path\":\"a.c3\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c2\",\"title\":\"Run\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo hi\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1003);
		assert(panel.permissions.len() == 2);
		fake::fake_clear_written(&transport);
		assert(panel.respond_permission(&service, 0, AiPermissionChoice.DENY, 1004));
		assert(panel.permissions.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"reject-once\"") == 1);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-a\"") == 1);
		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 1005);
		assert(!first.streaming);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);

		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "Second") == 1);
		assert(panel.begin_agent_prompt(&service, 1, "two", &no_context, 2000, &error));
		error.destroy(mem);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":4,\"result\":{\"sessionId\":\"sess-2\"}}");
		panel.pump_and_consume(&service, 2001);
		AiPanelSession* second = panel.active_session();
		assert(second.remote_session_id.compare_to("sess-2") == 0);
		assert(second.streaming);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{\"stopReason\":\"end_turn\"}}");
		panel.pump_and_consume(&service, 2002);
		assert(!second.streaming);

		panel.select_session(0);
		assert(panel.begin_agent_prompt(&service, 0, "again", &no_context, 3000, &error));
		error.destroy(mem);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/load\"") == 1);
		assert(fake::fake_written_count(&transport, "\"sessionId\":\"sess-1\"") >= 1);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":6,\"result\":{}}");
		panel.pump_and_consume(&service, 3001);
		assert(first.streaming);
		assert(service.acp_client().session_id.compare_to("sess-1") == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-b\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"c3\",\"title\":\"Delete\",\"kind\":\"delete\",\"rawInput\":{\"path\":\"a.c3\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 3002);
		assert(panel.permissions.len() == 1);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 3003));
		assert(panel.permissions.len() == 0);
		assert(!first.streaming);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "\"id\":\"perm-b\"") == 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
		no_context.free();
	};
}

fn void test_ai_panel_prompt_and_stream_terminal_sequences()
{
	@pool()
	{
		AiSanitizer stream;
		stream.init();
		String part   = stream.feed_text(tmem, "a\xE2");
		String joined = part;
		part = stream.feed_text(tmem, "\x82");
		joined = string::format(tmem, "%s%s", joined, part);
		part = stream.feed_text(tmem, "\xACb");
		joined = string::format(tmem, "%s%s", joined, part);
		assert(joined.compare_to("a\xE2\x82\xACb") == 0);

		stream.init();
		joined = "";
		String[6] chunks = {
			"x\x1b[3",
			"1mred\x1b]0;ti",
			"tle\x07y\x1b]8;;https://ex",
			"ample.test\x07link\x1b]8;;",
			"\x07z\x1b]0;st\x1b",
			"\\q",
		};
		for (int i = 0; i < 6; i++)
		{
			part = stream.feed_text(tmem, chunks[i]);
			joined = string::format(tmem, "%s%s", joined, part);
		}
		assert(joined.compare_to("x\x1b[31mredylinkzq") == 0);

		stream.init();
		joined = "";
		String[5] string_chunks = {
			"\x1bPabc",
			"def\x1b\\1\x1b_ap",
			"c\x1b\\2\x1b^pm",
			"\x1b\\3\x1bXs",
			"os\x1b\\4",
		};
		for (int i = 0; i < 5; i++)
		{
			part = stream.feed_text(tmem, string_chunks[i]);
			joined = string::format(tmem, "%s%s", joined, part);
		}
		assert(joined.compare_to("1234") == 0);

		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.prompt_set("");
		panel.prompt_insert_text("A\x1b[31mred\x1b[0mB");
		assert(panel.prompt.compare_to("AredB") == 0);
		panel.prompt_set("");
		panel.prompt_insert_text("X\x1b]8;;https://example.test\x07link\x1b]8;;\x07Y");
		assert(panel.prompt.compare_to("XlinkY") == 0);
		panel.prompt_set("");
		panel.prompt_insert_text(
			"1\x1b]0;title\x1b\\2\x1bPqdata\x1b\\3\x1b_apc\x1b\\4\x1b^pm\x1b\\5\x1bXsos\x1b\\6\x1b(B7"
		);
		assert(panel.prompt.compare_to("1234567") == 0);
		panel.prompt_set("");
		panel.prompt_insert_text("raw\xE2\x80\xAE\x01ok");
		assert(panel.prompt.compare_to("rawok") == 0);
	};
}

fn void test_ai_panel_proposal_paths_and_untrusted_fields()
{
	@pool()
	{
		String[8] bad_paths = {
			"./",
			"a:b",
			"a\x01b",
			"a\xE2\x80\xAEb",
			"..",
			"a\\..\\b",
			"../escape.c3",
			"a/../../b",
		};
		String out = "";
		for (int i = 0; i < 8; i++)
		{
			assert(!ai_proposal_path_normalize(tmem, bad_paths[i], &out));
			assert(out.len == 0);
		}
		assert(ai_proposal_path_normalize(tmem, "src/ok.c3", &out));
		assert(out.compare_to("src/ok.c3") == 0);

		AiProposal proposal;
		proposal.init(tmem);
		defer proposal.destroy(tmem);
		ai_proposal_add_file(tmem, &proposal, "a\x1b[31m<b>.c3", "old", "new");
		assert(proposal.files.len() == 1);
		String proposal_path = proposal.files.get(0).path;
		assert(!proposal_path.contains("\x1b"));
		assert(!proposal_path.contains("<b>"));

		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.MODEL, "") == 0);
		AiPanelSession* session = panel.active_session();
		AiUsage usage = {
			.cost_amount = 1.0,
			.cost_currency = "\x1b[31m<b>USD</b>\x1b]0;x\x07sk-secret-1234567890",
		};
		ai_panel_session_set_usage(session, panel.allocator, &usage);
		String usage_text = ai_panel_session_usage_text(tmem, session);
		assert(!usage_text.contains("\x1b"));
		assert(!usage_text.contains("<b>"));
		assert(!usage_text.contains("sk-secret"));
		assert(usage_text.contains("[REDACTED]"));
	};
}

fn void test_ai_panel_tool_bounds_accounting_eviction_and_underflow()
{
	@pool()
	{
		DString big_builder;
		big_builder.init(tmem, 20000);
		for (int i = 0; i < 800; i++)
		{
			big_builder.append_string(
				"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz"
			);
			big_builder.append_char('\n');
		}
		String big = big_builder.str_view();
		assert(big.len >= 50000);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "tool") == 0);
		AiPanelSession* session = panel.active_session();
		AiEvent ev              = ai_event_make(AiEventKind.TOOL_CALL);
		ev.tool_call_id = "call-1".copy(mem);
		ev.tool_title = string::format(mem, "\x1b[31m<b>evil</b>\x1b]0;x\x07\xE2\x80\xAE%s", big);
		ev.tool_kind = big.copy(mem);
		ev.tool_status = big.copy(mem);
		ev.path = big.copy(mem);
		ev.command = big.copy(mem);
		ev.text = big.copy(mem);
		ev.has_diff = true;
		ev.diff_path = big.copy(mem);
		ev.diff_old_text = big.copy(mem);
		ev.diff_new_text = big.copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &ev);
		ev.destroy(mem);
		assert(session.entries.len() == 1);
		AiPanelEntry* entry = session.entries.get_ref(0);
		assert(entry.tool_call_id.len <= AI_PANEL_TOOL_ID_BYTES);
		assert(entry.tool_title.len <= AI_PANEL_TOOL_TITLE_BYTES);
		assert(entry.tool_kind.len <= AI_PANEL_TOOL_KIND_BYTES);
		assert(entry.tool_status.len <= AI_PANEL_TOOL_STATUS_BYTES);
		assert(entry.path.len <= AI_PANEL_TOOL_PATH_BYTES);
		assert(entry.command.len <= AI_PANEL_TOOL_COMMAND_BYTES);
		assert(entry.text.len <= AI_PANEL_TOOL_TEXT_BYTES);
		assert(entry.diff_path.len <= AI_PANEL_TOOL_DIFF_PATH_BYTES);
		assert(entry.diff_old.len <= AI_PANEL_TOOL_DIFF_TEXT_BYTES);
		assert(entry.diff_new.len <= AI_PANEL_TOOL_DIFF_TEXT_BYTES);
		assert(entry.counted_bytes == ai_panel_entry_byte_total(entry));
		assert(entry.counted_bytes <= AI_PANEL_MAX_ENTRY_BYTES);
		assert(session.transcript_bytes == entry.counted_bytes);
		assert(!entry.tool_title.contains("\x1b"));
		assert(!entry.tool_title.contains("<b>"));
		assert(!entry.tool_title.contains("\xE2\x80\xAE"));
		assert(entry.tool_title.contains("evil"));

		AiEvent update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		update.tool_call_id = "call-1".copy(mem);
		update.tool_status = "done".copy(mem);
		update.has_diff = true;
		update.diff_new_text = big.copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &update);
		update.destroy(mem);
		assert(session.entries.len() == 1);
		entry = session.entries.get_ref(0);
		assert(entry.tool_status.compare_to("done") == 0);
		assert(entry.counted_bytes == ai_panel_entry_byte_total(entry));
		assert(session.transcript_bytes == entry.counted_bytes);
		assert(entry.diff_new.len <= AI_PANEL_TOOL_DIFF_TEXT_BYTES);

		assert(panel.new_session(null, AiPanelMode.AGENT, "evict") == 1);
		AiPanelSession* evict = panel.active_session();
		for (int i = 0; i < 40; i++)
		{
			AiEvent tool = ai_event_make(AiEventKind.TOOL_CALL);
			tool.tool_call_id = string::format(mem, "call-%d", (long)i);
			tool.tool_title = string::format(mem, "Tool %d", (long)i);
			tool.command = big.copy(mem);
			tool.text = big.copy(mem);
			tool.has_diff = true;
			tool.diff_old_text = big.copy(mem);
			tool.diff_new_text = big.copy(mem);
			ai_panel_session_tool_event(evict, panel.allocator, &tool);
			tool.destroy(mem);
		}
		assert(evict.entries.len() <= (sz)AI_PANEL_MAX_ENTRIES);
		assert(evict.entries.len() < 40);
		assert(evict.transcript_bytes <= AI_PANEL_MAX_TRANSCRIPT_BYTES);
		usz counted_sum = 0;
		for (sz i = 0; i < evict.entries.len(); i++)
		{
			AiPanelEntry* item = evict.entries.get_ref(i);
			assert(item.counted_bytes == ai_panel_entry_byte_total(item));
			assert(item.counted_bytes <= AI_PANEL_MAX_ENTRY_BYTES);
			counted_sum += item.counted_bytes;
		}
		assert(counted_sum == evict.transcript_bytes);

		assert(panel.new_session(null, AiPanelMode.AGENT, "underflow") == 2);
		AiPanelSession* under = panel.active_session();
		(void)ai_panel_session_add_entry(panel.allocator, under, AiPanelEntryKind.STATUS, "hello");
		assert(under.entries.len() == 1);
		assert(under.transcript_bytes > 0);
		under.transcript_bytes = 0;
		ai_panel_entry_clear_from_session(under, panel.allocator, 0);
		assert(under.entries.len() == 0);
		assert(under.transcript_bytes == 0);
	};
}

fn void test_ai_panel_permissions_sanitized_and_key_collision()
{
	@pool()
	{
		AcpPermissionRequest* req_a = acp_permission_new(tmem);
		defer acp_permission_destroy(req_a);
		AcpPermissionRequest* req_b = acp_permission_new(tmem);
		defer acp_permission_destroy(req_b);
		req_a.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_a.session_id = "s".copy(tmem);
		req_a.tool_name = "bash".copy(tmem);
		req_a.title = "tests".copy(tmem);
		req_a.path = "foo".copy(tmem);
		req_a.command = "ls|rm".copy(tmem);
		req_b.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_b.session_id = "s".copy(tmem);
		req_b.tool_name = "bash|tests".copy(tmem);
		req_b.title = "foo".copy(tmem);
		req_b.path = "ls".copy(tmem);
		req_b.command = "rm".copy(tmem);
		String key_a = ai_permission_rule_key(tmem, req_a);
		String key_b = ai_permission_rule_key(tmem, req_b);
		assert(key_a.compare_to(key_b) != 0);
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.remember_rule(key_a);
		assert(panel.rule_allowed(key_a));
		assert(!panel.rule_allowed(key_b));

		AcpPermissionRequest* req = acp_permission_new(mem);
		defer acp_permission_destroy(req);
		String bad = "\x1b[31m<b>Title</b></script>\x1b]0;x\x07\xE2\x80\xAE javascript:alert(1) sk-secret-1234567890";
		ai_str_set(&req.title, mem, bad);
		ai_str_set(&req.kind, mem, bad);
		ai_str_set(&req.tool_name, mem, bad);
		ai_str_set(&req.path, mem, bad);
		ai_str_set(&req.command, mem, bad);
		ai_str_set(&req.diff_path, mem, bad);
		ai_str_set(&req.diff_old_text, mem, bad);
		ai_str_set(&req.diff_new_text, mem, bad);
		AcpPermissionOption option = {
			.option_id = "allow|once".copy(mem),
			.name = bad.copy(mem),
			.kind = AcpPermissionOptionKind.ALLOW_ONCE,
		};
		req.options.push(option);
		AcpPermissionLocation location = { .path = bad.copy(mem), .line = 3 };
		req.locations.push(location);
		ai_panel_permission_sanitize_request(mem, req);
		String[8] fields = {
			req.title,
			req.kind,
			req.tool_name,
			req.path,
			req.command,
			req.diff_path,
			req.diff_old_text,
			req.diff_new_text,
		};
		for (int i = 0; i < 8; i++)
		{
			assert(!fields[i].contains("\x1b"));
			assert(!fields[i].contains("<b>"));
			assert(!fields[i].contains("</script>"));
			assert(!fields[i].contains("\xE2\x80\xAE"));
			assert(!fields[i].contains("javascript:"));
			assert(!fields[i].contains("sk-secret"));
		}
		assert(req.options.get(0).option_id.compare_to("allow|once") == 0);
		assert(!req.options.get(0).name.contains("\x1b"));
		assert(!req.options.get(0).name.contains("<b>"));
		assert(!req.locations.get(0).path.contains("\x1b"));
		assert(!req.locations.get(0).path.contains("sk-secret"));
	};
}

fn void test_ai_panel_pending_cleared_and_idle_sessions_inactive()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		context.push(
			{
				.kind = AiContextKind.SELECTION,
				.path = "a.c3".copy(tmem),
				.content = "return 1;".copy(tmem),
				.start_line = 1,
				.end_line = 1,
			}
		);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("hello") == 0);
		assert(session.pending_context.len() == 1);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		assert(session.awaiting_session && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("hello") == 0);
		assert(session.pending_context.len() == 1);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0);
		assert(session.pending_context.len() == 0);
		long prompt_id = session.request.id;
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					prompt_id
				)
			);
		panel.pump_and_consume(&service, 1003);
		assert(!session.streaming);
		assert(!panel.has_active_work());
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"late\"}}}}"
			);
		assert(!panel.has_active_work());
		panel.pump_and_consume(&service, 1004);
		AiEvent queued = { };
		assert(service.take_acp_event(&queued));
		assert(queued.kind == AiEventKind.TEXT_DELTA);
		assert(queued.text.compare_to("late") == 0);
		queued.destroy(mem);

		assert(panel.begin_agent_prompt(&service, 0, "again", &context, 2000, &error));
		error.destroy(mem);
		session = panel.active_session();
		assert(session.streaming && session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(panel.cancel_active(&service, 2001));
		assert(!session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(session.status.compare_to("Stopped") == 0);
		assert(!panel.has_active_work());

		assert(panel.begin_agent_prompt(&service, 0, "err", &context, 3000, &error));
		error.destroy(mem);
		session = panel.active_session();
		assert(session.streaming && session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"error\":{\"code\":-32603,\"message\":\"boom\"}}",
					session.request.id
				)
			);
		panel.pump_and_consume(&service, 3001);
		assert(!session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("boom"));
		assert(!panel.mark_all_stopped(&service, 4000));
		for (sz i = 0; i < context.len(); i++) context.get_ref(i).destroy(tmem);
		context.free();
	};
}

fn void test_ai_panel_strict_event_routing_and_generations()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "a") == 0);
		assert(panel.new_session(null, AiPanelMode.AGENT, "b") == 1);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		a.remote_session_id = "sess-a".copy(mem);
		a.acp_generation = 5;
		a.streaming = true;
		a.request = { .id = 10, .generation = 7 };
		b.remote_session_id = "sess-b".copy(mem);
		b.acp_generation = 5;
		b.streaming = true;
		b.request = { .id = 11, .generation = 7 };
		panel.selected_session = 0;

		AiEvent ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.generation = 5;
		assert(panel.session_index_for_event(&ev) == 0);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "missing".copy(mem);
		ev.generation = 5;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.generation = 4;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 11;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == 1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 11;
		ev.generation = 6;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.request_id = 99;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);
		ev = ai_event_make(AiEventKind.TEXT_DELTA);
		ev.session_id = "sess-a".copy(mem);
		ev.request_id = 11;
		ev.generation = 7;
		assert(panel.session_index_for_event(&ev) == -1);
		ev.destroy(mem);

		ev = ai_event_make(AiEventKind.ERROR);
		ev.request_id = 99;
		ev.generation = 7;
		ev.error.set(mem, AiErrorKind.TRANSPORT, 0, false, "late");
		panel.handle_event(null, &ev, 1000);
		assert(a.streaming && a.request.id == 10);
		assert(a.error.len == 0);
		ev.destroy(mem);

		AiPanel p2;
		p2.init(tmem);
		defer p2.destroy();
		assert(p2.new_session(null, AiPanelMode.AGENT, "w") == 0);
		AiPanelSession* w = p2.session_at(0);
		w.awaiting_session = true;
		w.session_request = { .id = 20, .generation = 3 };
		w.has_pending_prompt = true;
		w.pending_prompt = "pending".copy(tmem);
		ev = ai_event_make(AiEventKind.SESSION_READY);
		ev.request_id = 21;
		ev.generation = 3;
		ev.session_id = "wrong".copy(tmem);
		p2.handle_event(null, &ev, 0);
		ev.destroy(tmem);
		assert(w.awaiting_session && w.remote_session_id.len == 0 && w.pending_prompt.compare_to("pending") == 0);
		ev = ai_event_make(AiEventKind.SESSION_READY);
		ev.request_id = 20;
		ev.generation = 2;
		ev.session_id = "wrong".copy(tmem);
		p2.handle_event(null, &ev, 0);
		ev.destroy(tmem);
		assert(w.awaiting_session && w.remote_session_id.len == 0 && w.pending_prompt.compare_to("pending") == 0);
	};
}

fn void test_ai_panel_cancel_isolated_events_and_scoped_permissions()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiEvent event = { };
		while (service.take_acp_event(&event)) event.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "a") == 0);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "b") == 1);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		long gen          = service.acp_client().generation;
		a.remote_session_id = "sess-a".copy(mem);
		a.acp_generation = gen;
		a.streaming = true;
		a.service_epoch = service.runtime_epoch;
		b.remote_session_id = "sess-b".copy(mem);
		b.acp_generation = gen;
		b.streaming = true;
		b.service_epoch = service.runtime_epoch;

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-a\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-a\",\"toolCall\":{\"toolCallId\":\"ca\",\"title\":\"Run A\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo a\"}},\"options\":[{\"optionId\":\"yes\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-b\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-b\",\"toolCall\":{\"toolCallId\":\"cb\",\"title\":\"Run B\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo b\"}},\"options\":[{\"optionId\":\"yes\",\"name\":\"Yes\",\"kind\":\"allow_once\"},{\"optionId\":\"no\",\"name\":\"No\",\"kind\":\"reject_once\"}]}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(panel.permissions.len() == 2);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-b\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"keep\"}}}}"
			);
		panel.select_session(0);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 2000));
		assert(!a.streaming && a.status.compare_to("Stopped") == 0);
		assert(b.streaming);
		assert(panel.permissions.len() == 1);
		assert(panel.permissions.get(0).session_id == b.id);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "sess-a") >= 1);
		assert(fake::fake_written_count(&transport, "sess-b") == 0);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
		AiEvent queued = { };
		assert(service.take_acp_event(&queued));
		assert(queued.session_id.compare_to("sess-b") == 0);
		assert(queued.text.compare_to("keep") == 0);
		queued.destroy(mem);

		panel.select_session(1);
		fake::fake_clear_written(&transport);
		assert(panel.cancel_active(&service, 3000));
		assert(!b.streaming && b.status.compare_to("Stopped") == 0);
		assert(panel.permissions.len() == 0);
		assert(fake::fake_written_count(&transport, "\"method\":\"session/cancel\"") == 1);
		assert(fake::fake_written_count(&transport, "sess-b") >= 1);
		assert(fake::fake_written_count(&transport, "\"outcome\":\"cancelled\"") == 1);
	};
}

fn void test_ai_panel_acp_create_failure_clears_state()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		transport.fail_write = true;
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		AiPanelSession* session = panel.active_session();
		assert(!session.awaiting_acp_init && !session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		bool saw_error = false;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			if (session.entries.get(
				i
			).kind == AiPanelEntryKind.ERROR && session.entries.get(i).text.contains("failed to write"))
			{
				saw_error = true;
			}
		}
		assert(saw_error);
		context.free();
	};
}

fn void test_ai_panel_acp_prompt_send_disconnect_and_load_failures()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "hello", &context, 1000, &error));
		error.destroy(mem);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1001);
		AiPanelSession* session = panel.active_session();
		assert(session.awaiting_session && session.pending_prompt.compare_to("hello") == 0);
		transport.fail_write = true;
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}");
		panel.pump_and_consume(&service, 1002);
		assert(!session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		context.free();

		FakeTransport transport2;
		fake::fake_init(&transport2, mem);
		defer fake::fake_free(&transport2);
		AiService service2;
		service2.init(mem);
		defer service2.destroy();
		service2.apply_settings(&s, "/workspace");
		assert(service2.attach_acp(fake::fake_transport(&transport2)));
		AiPanel panel2;
		panel2.init(mem);
		defer panel2.destroy();
		panel2.open();
		assert(panel2.new_session(service2.runtime_config(), AiPanelMode.AGENT, "B") == 0);
		List{AiContextItem} context2;
		context2.init(tmem);
		AiError error2 = { };
		assert(panel2.begin_agent_prompt(&service2, 0, "hello", &context2, 2000, &error2));
		error2.destroy(mem);
		service2.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel2.pump_and_consume(&service2, 2001);
		service2.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-2\"}}");
		panel2.pump_and_consume(&service2, 2002);
		session = panel2.active_session();
		assert(session.streaming);
		transport2.alive = false;
		panel2.pump_and_consume(&service2, 2003);
		assert(!session.streaming && !session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel2.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("exited"));
		context2.free();

		FakeTransport transport3;
		fake::fake_init(&transport3, mem);
		defer fake::fake_free(&transport3);
		AiService service3;
		service3.init(mem);
		defer service3.destroy();
		service3.apply_settings(&s, "/workspace");
		assert(service3.attach_acp(fake::fake_transport(&transport3)));
		service3.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiLimits limits = ai_default_limits();
		limits.max_pending_requests = 1;
		service3.acp_client().set_limits(limits);
		AiRequestRef extra = service3.acp_create_session();
		assert(extra.active());
		AiPanel panel3;
		panel3.init(mem);
		defer panel3.destroy();
		panel3.open();
		assert(panel3.new_session(service3.runtime_config(), AiPanelMode.AGENT, "C") == 0);
		List{AiContextItem} context3;
		context3.init(tmem);
		AiError error3 = { };
		assert(!panel3.begin_agent_prompt(&service3, 0, "hello", &context3, 3000, &error3));
		error3.destroy(mem);
		session = panel3.active_session();
		assert(!session.awaiting_acp_init && !session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel3.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("too many pending"));
		context3.free();

		FakeTransport transport4;
		fake::fake_init(&transport4, mem);
		defer fake::fake_free(&transport4);
		AiService service4;
		service4.init(mem);
		defer service4.destroy();
		service4.apply_settings(&s, "/workspace");
		assert(service4.attach_acp(fake::fake_transport(&transport4)));
		service4.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiPanel panel4;
		panel4.init(mem);
		defer panel4.destroy();
		panel4.open();
		assert(panel4.new_session(service4.runtime_config(), AiPanelMode.AGENT, "D") == 0);
		session = panel4.active_session();
		session.remote_session_id = "sess-old".copy(mem);
		transport4.fail_write = true;
		List{AiContextItem} context4;
		context4.init(tmem);
		AiError error4 = { };
		assert(!panel4.begin_agent_prompt(&service4, 0, "hello", &context4, 4000, &error4));
		error4.destroy(mem);
		assert(!session.awaiting_session && !session.streaming);
		assert(!session.has_pending_prompt);
		assert(session.pending_prompt.len == 0 && session.pending_context.len() == 0);
		assert(!panel4.has_active_work());
		assert(session.status.compare_to("Error") == 0);
		assert(session.error.contains("failed to write"));
		context4.free();
	};
}

fn void test_ai_panel_permission_event_ingest_sanitizes_and_fails_closed()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "remote-1".copy(mem);
		session.acp_generation = 9;
		session.service_epoch = 0;
		AcpPermissionRequest* request = acp_permission_new(mem);
		request.rpc_id = { .is_string = true, .number = 0, .text = "perm-bad".copy(mem) };
		request.session_id = "remote-1".copy(mem);
		String bad = "\x1b[31m<b>Title</b>\x1b]0;x\x07\xE2\x80\xAE javascript:alert(1) sk-secret-1234567890";
		ai_str_set(&request.title, mem, bad);
		ai_str_set(&request.kind, mem, "execute");
		ai_str_set(&request.command, mem, bad);
		request.options.push(
			{
				.option_id = "allow|once".copy(mem),
				.name = bad.copy(mem),
				.kind = AcpPermissionOptionKind.ALLOW_ONCE,
			}
		);
		AiEvent event = ai_event_make(AiEventKind.PERMISSION_REQUEST);
		event.generation = 9;
		event.permission = request;
		panel.handle_event(null, &event, 1000);
		event.destroy(mem);
		assert(panel.permissions.len() == 1);
		AiPendingPermission pending = panel.permissions.get(0);
		assert(pending.session_id == session.id);
		AcpPermissionRequest* queued = pending.request;
		assert(!queued.title.contains("\x1b"));
		assert(!queued.title.contains("<b>"));
		assert(!queued.title.contains("\xE2\x80\xAE"));
		assert(!queued.title.contains("javascript:"));
		assert(!queued.title.contains("sk-secret"));
		assert(queued.title.contains("[REDACTED]"));
		assert(!queued.command.contains("\x1b"));
		assert(queued.options.get(0).option_id.compare_to("allow|once") == 0);
		assert(!queued.options.get(0).name.contains("\x1b"));
		assert(!queued.options.get(0).name.contains("sk-secret"));

		AcpPermissionRequest* stale = acp_permission_new(mem);
		stale.rpc_id = { .is_string = true, .number = 0, .text = "perm-stale".copy(mem) };
		stale.session_id = "remote-1".copy(mem);
		ai_str_set(&stale.title, mem, "Stale request");
		AiEvent stale_event = ai_event_make(AiEventKind.PERMISSION_REQUEST);
		stale_event.generation = 8;
		stale_event.permission = stale;
		panel.handle_event(null, &stale_event, 1001);
		stale_event.destroy(mem);
		assert(panel.permissions.len() == 1);
	};
}
fn void test_ai_panel_multi_session_create_and_out_of_order_prompts()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "B") == 1);
		List{AiContextItem} context;
		context.init(tmem);
		AiError error = { };
		assert(panel.begin_agent_prompt(&service, 0, "for-A", &context, 1000, &error));
		error.destroy(mem);
		assert(panel.begin_agent_prompt(&service, 1, "for-B", &context, 1001, &error));
		error.destroy(mem);
		AiPanelSession* a = panel.session_at(0);
		AiPanelSession* b = panel.session_at(1);
		assert(a.awaiting_acp_init && b.awaiting_acp_init);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		panel.pump_and_consume(&service, 1002);
		assert(a.awaiting_session && b.awaiting_session);
		assert(fake::fake_written_count(&transport, "\"session/new\"") == 2);
		fake::fake_clear_written(&transport);
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-A\"}}");
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"sessionId\":\"sess-B\"}}");
		panel.pump_and_consume(&service, 1003);
		assert(a.remote_session_id.compare_to("sess-A") == 0);
		assert(b.remote_session_id.compare_to("sess-B") == 0);
		assert(a.streaming && b.streaming);
		assert(service.acp_client().session_id.compare_to("sess-B") == 0);
		bool saw_a = false;
		bool saw_b = false;
		@pool()
		{
			for (sz i = 0; i < transport.written.len(); i++)
			{
				String frame = transport.written[i];
				if (!frame.contains("\"session/prompt\"")) continue;
				Object*? parsed = json::parse(tmem, frame, JsonFlavor.JSON);
				if (catch err = parsed)
				{
					assert(false);
					continue;
				}
				Object* params = acp_obj_map(parsed, "params");
				String session = "";
				assert(params != null && acp_obj_string(params, "sessionId", &session));
				if (session.compare_to("sess-A") == 0 && frame.contains("for-A")) saw_a = true;
				if (session.compare_to("sess-B") == 0 && frame.contains("for-B")) saw_b = true;
			}
		};
		assert(saw_a && saw_b);

		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					b.request.id
				)
			);
		panel.pump_and_consume(&service, 1004);
		assert(!b.streaming && a.streaming);
		service.acp_client()
			.handle_line(
				string::format(
					tmem,
					"{\"jsonrpc\":\"2.0\",\"id\":%d,\"result\":{\"stopReason\":\"end_turn\"}}",
					a.request.id
				)
			);
		panel.pump_and_consume(&service, 1005);
		assert(!a.streaming && !b.streaming);
		assert(!panel.has_active_work());
		context.free();
	};
}

fn void test_ai_panel_stale_initialized_event_ignored()
{
	@pool()
	{
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "a") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.awaiting_acp_init = true;
		session.acp_generation = 5;
		session.init_request_id = 7;
		session.has_pending_prompt = true;
		session.pending_prompt = "pending".copy(tmem);
		AiEvent stale_id = ai_event_make(AiEventKind.INITIALIZED);
		stale_id.request_id = 8;
		stale_id.generation = 5;
		panel.handle_event(null, &stale_id, 1000);
		stale_id.destroy(tmem);
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("pending") == 0);
		AiEvent stale_gen = ai_event_make(AiEventKind.INITIALIZED);
		stale_gen.request_id = 7;
		stale_gen.generation = 4;
		panel.handle_event(null, &stale_gen, 1001);
		stale_gen.destroy(tmem);
		assert(session.awaiting_acp_init && session.has_pending_prompt);
		assert(session.pending_prompt.compare_to("pending") == 0);
	};
}
fn void test_ai_panel_tool_call_key_correlates_sanitized_ids()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "tools") == 0);
		AiPanelSession* session = panel.active_session();
		DString builder;
		builder.init(mem, 600);
		builder.append_string("sk-secret-1234567890-<b>\x1b[31m\xE2\x80\xAE-");
		for (int i = 0; i < 320; i++) builder.append_char('x');
		String prefix = builder.str_view().copy(mem);
		builder.free();
		String raw1 = string::format(mem, "%s-one", prefix);
		String raw2 = string::format(mem, "%s-two", prefix);
		assert(raw1.len > AI_PANEL_TOOL_ID_BYTES && raw2.len > AI_PANEL_TOOL_ID_BYTES);

		AiEvent first = ai_event_make(AiEventKind.TOOL_CALL);
		first.tool_call_id = raw1.copy(mem);
		first.tool_title = "First".copy(mem);
		first.tool_kind = "execute".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &first);
		first.destroy(mem);
		assert(session.entries.len() == 1);
		AiPanelEntry* entry = session.entries.get_ref(0);
		assert(entry.tool_call_id.len <= AI_PANEL_TOOL_ID_BYTES);
		assert(!entry.tool_call_id.contains("sk-secret"));
		assert(!entry.tool_call_id.contains("<b>"));
		assert(!entry.tool_call_id.contains("\x1b"));
		assert(!entry.tool_call_id.contains("\xE2\x80\xAE"));
		assert(entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw1)) == 0);

		AiEvent update1 = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		update1.tool_call_id = raw1.copy(mem);
		update1.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &update1);
		update1.destroy(mem);
		assert(session.entries.len() == 1);
		entry = session.entries.get_ref(0);
		assert(entry.tool_status.compare_to("done") == 0);
		assert(entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw1)) == 0);

		AiEvent second = ai_event_make(AiEventKind.TOOL_CALL);
		second.tool_call_id = raw2.copy(mem);
		second.tool_title = "Second".copy(mem);
		second.tool_kind = "execute".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &second);
		second.destroy(mem);
		assert(session.entries.len() == 2);
		AiPanelEntry* second_entry = session.entries.get_ref(1);
		assert(second_entry.tool_call_key.compare_to(string::format(tmem, "raw:%s", raw2)) == 0);
		AiEvent update2 = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		update2.tool_call_id = raw2.copy(mem);
		update2.tool_status = "completed".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &update2);
		update2.destroy(mem);
		assert(session.entries.len() == 2);
		assert(session.entries.get_ref(1).tool_status.compare_to("completed") == 0);
		assert(session.entries.get_ref(0).tool_status.compare_to("done") == 0);

		AiEvent secret_a = ai_event_make(AiEventKind.TOOL_CALL);
		secret_a.tool_call_id = "sk-secret-1111111111".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_a);
		secret_a.destroy(mem);
		AiEvent secret_b = ai_event_make(AiEventKind.TOOL_CALL);
		secret_b.tool_call_id = "sk-secret-2222222222".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_b);
		secret_b.destroy(mem);
		assert(session.entries.len() == 4);
		AiEvent secret_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		secret_update.tool_call_id = "sk-secret-2222222222".copy(mem);
		secret_update.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(session, panel.allocator, &secret_update);
		secret_update.destroy(mem);
		assert(session.entries.len() == 4);
		assert(session.entries.get_ref(3).tool_status.compare_to("done") == 0);
		assert(session.entries.get_ref(2).tool_status.len == 0);
		assert(!session.entries.get_ref(2).tool_call_id.contains("sk-secret"));
		assert(!session.entries.get_ref(3).tool_call_id.contains("sk-secret"));
		usz total = 0;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry* item = session.entries.get_ref(i);
			assert(item.counted_bytes == ai_panel_entry_byte_total(item));
			total += item.counted_bytes;
		}
		assert(total == session.transcript_bytes);
		assert(panel.new_session(null, AiPanelMode.AGENT, "huge") == 1);
		AiPanelSession* huge = panel.active_session();
		DString huge_builder;
		huge_builder.init(mem, 5200);
		for (int i = 0; i < 5000; i++) huge_builder.append_char('h');
		String huge_prefix = huge_builder.str_view().copy(mem);
		huge_builder.free();
		String huge1       = string::format(mem, "%s-one", huge_prefix);
		String huge2       = string::format(mem, "%s-two", huge_prefix);
		AiEvent huge_first = ai_event_make(AiEventKind.TOOL_CALL);
		huge_first.tool_call_id = huge1.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_first);
		huge_first.destroy(mem);
		assert(huge.entries.len() == 1);
		assert(huge.entries.get_ref(0).tool_call_key.len == 66);
		assert(huge.entries.get_ref(0).tool_call_key.starts_with("h:"));
		AiEvent huge_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		huge_update.tool_call_id = huge1.copy(mem);
		huge_update.tool_status = "done".copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_update);
		huge_update.destroy(mem);
		assert(huge.entries.len() == 1);
		assert(huge.entries.get_ref(0).tool_status.compare_to("done") == 0);
		AiEvent huge_second = ai_event_make(AiEventKind.TOOL_CALL);
		huge_second.tool_call_id = huge2.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &huge_second);
		huge_second.destroy(mem);
		assert(huge.entries.len() == 2);
		assert(huge.entries.get_ref(0).tool_call_key.compare_to(huge.entries.get_ref(1).tool_call_key) != 0);
		String hashed_key = huge.entries.get_ref(0).tool_call_key.copy(mem);
		AiEvent crafted   = ai_event_make(AiEventKind.TOOL_CALL);
		crafted.tool_call_id = hashed_key.copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &crafted);
		crafted.destroy(mem);
		assert(huge.entries.len() == 3);
		assert(huge.entries.get_ref(0).tool_call_key.compare_to(huge.entries.get_ref(2).tool_call_key) != 0);
		assert(huge.entries.get_ref(2).tool_call_key.compare_to(string::format(tmem, "raw:%s", hashed_key)) == 0);
		AiEvent crafted_update = ai_event_make(AiEventKind.TOOL_CALL_UPDATE);
		crafted_update.tool_call_id = hashed_key.copy(mem);
		crafted_update.tool_status = "crafted".copy(mem);
		ai_panel_session_tool_event(huge, panel.allocator, &crafted_update);
		crafted_update.destroy(mem);
		assert(huge.entries.len() == 3);
		assert(huge.entries.get_ref(2).tool_status.compare_to("crafted") == 0);
		assert(huge.entries.get_ref(0).tool_status.compare_to("done") == 0);
		hashed_key.free(mem);
		prefix.free(mem);
		raw1.free(mem);
		raw2.free(mem);
		huge_prefix.free(mem);
		huge1.free(mem);
		huge2.free(mem);
	};
}

fn void test_ai_panel_permission_rule_full_raw_key_and_display()
{
	@pool()
	{
		DString big;
		big.init(tmem, 5200);
		for (int i = 0; i < 5000; i++) big.append_char('a');
		String long_suffix_a = string::format(tmem, "%s-A", big.str_view());
		String long_suffix_b = string::format(tmem, "%s-B", big.str_view());
		DString title_big;
		title_big.init(tmem, 700);
		for (int i = 0; i < 650; i++) title_big.append_char('t');
		String title_a = string::format(tmem, "%s-A", title_big.str_view());
		String title_b = string::format(tmem, "%s-B", title_big.str_view());
		title_big.free();

		AcpPermissionRequest* req_a = acp_permission_new(mem);
		defer acp_permission_destroy(req_a);
		AcpPermissionRequest* req_b = acp_permission_new(mem);
		defer acp_permission_destroy(req_b);
		req_a.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_a.session_id = "sess-1".copy(mem);
		req_a.tool_name = "bash".copy(mem);
		req_a.title = string::format(mem, "sk-secret-1234567890 %s", title_a);
		req_a.command = string::format(mem, "echo sk-secret-1234567890 %s", long_suffix_a);
		req_b.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_b.session_id = "sess-1".copy(mem);
		req_b.tool_name = "bash".copy(mem);
		req_b.title = string::format(mem, "sk-secret-1234567890 %s", title_b);
		req_b.command = string::format(mem, "echo sk-secret-1234567890 %s", long_suffix_b);
		String raw_key_a = ai_permission_rule_key(tmem, req_a);
		String raw_key_b = ai_permission_rule_key(tmem, req_b);
		assert(raw_key_a.len == 64 && raw_key_b.len == 64);
		assert(raw_key_a.compare_to(raw_key_b) != 0);
		ai_panel_permission_sanitize_request(mem, req_a);
		ai_panel_permission_sanitize_request(mem, req_b);
		assert(req_a.title.len <= 512 && req_b.title.len <= 512);
		assert(req_a.command.len <= 4096 && req_b.command.len <= 4096);
		assert(!req_a.title.contains("sk-secret") && !req_a.command.contains("sk-secret"));
		assert(req_a.title.contains("[REDACTED]") && req_a.command.contains("[REDACTED]"));
		String key_a = ai_permission_rule_key(tmem, req_a);
		String key_b = ai_permission_rule_key(tmem, req_b);
		assert(key_a.compare_to(raw_key_a) == 0);
		assert(key_b.compare_to(raw_key_b) == 0);
		assert(key_a.compare_to(key_b) != 0);

		AcpPermissionRequest* req_c = acp_permission_new(mem);
		defer acp_permission_destroy(req_c);
		AcpPermissionRequest* req_d = acp_permission_new(mem);
		defer acp_permission_destroy(req_d);
		req_c.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_c.session_id = "sess-1".copy(mem);
		req_c.title = "\x1b[31m<b>Build</b>\x1b[0m".copy(mem);
		req_c.command = "echo <b>same</b>".copy(mem);
		req_d.classification = AcpPermissionKind.EXECUTE_COMMAND;
		req_d.session_id = "sess-1".copy(mem);
		req_d.title = "<i>Build</i>".copy(mem);
		req_d.command = "echo <i>same</i>".copy(mem);
		String raw_key_c = ai_permission_rule_key(tmem, req_c);
		String raw_key_d = ai_permission_rule_key(tmem, req_d);
		assert(raw_key_c.compare_to(raw_key_d) != 0);
		ai_panel_permission_sanitize_request(mem, req_c);
		ai_panel_permission_sanitize_request(mem, req_d);
		assert(req_c.title.compare_to("Build") == 0);
		assert(req_d.title.compare_to("Build") == 0);
		assert(req_c.title.compare_to(req_d.title) == 0);
		String key_c = ai_permission_rule_key(tmem, req_c);
		String key_d = ai_permission_rule_key(tmem, req_d);
		assert(key_c.compare_to(raw_key_c) == 0 && key_d.compare_to(raw_key_d) == 0);
		assert(key_c.compare_to(key_d) != 0);
	};
}

fn void test_ai_panel_permission_event_long_raw_keys_prompt_again()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent ignored = { };
		assert(service.take_acp_event(&ignored));
		ignored.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "sess-1".copy(mem);
		session.acp_generation = service.acp_client().generation;
		session.service_epoch = service.runtime_epoch;
		session.streaming = true;

		DString big;
		big.init(tmem, 5200);
		for (int i = 0; i < 5000; i++) big.append_char('a');
		String long_a = string::format(tmem, "%s-A", big.str_view());
		String long_b = string::format(tmem, "%s-B", big.str_view());
		DString title_big;
		title_big.init(tmem, 700);
		for (int i = 0; i < 650; i++) title_big.append_char('t');
		String title_a = string::format(tmem, "%s-A", title_big.str_view());
		String title_b = string::format(tmem, "%s-B", title_big.str_view());
		title_big.free();
		big.free();

		String first_request = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-10\",\"title\":\"sk-secret-1234567890 %s\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-secret-1234567890 %s\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}",
			title_a,
			long_a
		);
		service.acp_client().handle_line(first_request);
		panel.pump_and_consume(&service, 1000);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* shown = panel.permissions.get(0).request;
		assert(shown.title.len <= 512 && shown.command.len <= 4096);
		assert(!shown.title.contains("sk-secret") && !shown.command.contains("sk-secret"));
		assert(shown.title.contains("[REDACTED]") && shown.command.contains("[REDACTED]"));
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1001));
		assert(panel.permissions.len() == 0);
		assert(panel.allowed_rules.len() == 1);
		assert(panel.allowed_rules.get(0).len == 64);
		assert(!panel.allowed_rules.get(0).contains("sk-secret"));
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		String second_request = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-11\",\"title\":\"sk-secret-1234567890 %s\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-secret-1234567890 %s\"}},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]}}",
			title_b,
			long_b
		);
		service.acp_client().handle_line(second_request);
		panel.pump_and_consume(&service, 1002);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_shown = panel.permissions.get(0).request;
		assert(second_shown.title.len <= 512 && second_shown.command.len <= 4096);
		assert(!second_shown.title.contains("sk-secret") && !second_shown.command.contains("sk-secret"));
	};
}

fn void test_ai_panel_finalize_streaming_keeps_transcript_bounded()
{
	@pool()
	{
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		assert(panel.new_session(null, AiPanelMode.AGENT, "stream") == 0);
		AiPanelSession* session = panel.active_session();
		DString chunk_builder;
		chunk_builder.init(tmem, 31 * 1024);
		while (chunk_builder.len() < (sz)(30 * 1024))
		{
			chunk_builder.append_string("![x](u)\n");
		}
		String chunk = chunk_builder.str_view();
		for (int i = 0; i < 20; i++)
		{
			AiPanelEntryKind kind = i % 2 == 0 ? AiPanelEntryKind.ASSISTANT : AiPanelEntryKind.THOUGHT;
			ai_panel_session_append_delta(session, panel.allocator, kind, chunk);
		}
		assert(session.entries.len() >= 2);
		assert(session.transcript_bytes <= AI_PANEL_MAX_TRANSCRIPT_BYTES);
		usz before_entries = (usz)session.entries.len();
		ai_panel_session_finalize_streaming(session, panel.allocator);
		assert((usz)session.entries.len() <= before_entries);
		assert(session.transcript_bytes <= AI_PANEL_MAX_TRANSCRIPT_BYTES);
		usz total = 0;
		for (sz i = 0; i < session.entries.len(); i++)
		{
			AiPanelEntry* entry = session.entries.get_ref(i);
			assert(!entry.streaming);
			assert(entry.counted_bytes == ai_panel_entry_byte_total(entry));
			assert(entry.counted_bytes <= AI_PANEL_MAX_ENTRY_BYTES);
			total += entry.counted_bytes;
		}
		assert(total == session.transcript_bytes);
		chunk_builder.free();
	};
}

fn void test_ai_panel_permission_cache_enrichment_raw_keys_prompt_again()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent ignored = { };
		assert(service.take_acp_event(&ignored));
		ignored.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "sess-1".copy(mem);
		session.acp_generation = service.acp_client().generation;
		session.service_epoch = service.runtime_epoch;
		session.streaming = true;

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-a\",\"title\":\"Run sk-title1111111111\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-aaaa1111111111\"}}}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(service.acp_client().tool_cache.len() == 1);
		AcpToolCacheEntry* cached = service.acp_client().tool_cache_find("sess-1", "call-cache-a");
		assert(cached != null);
		assert(cached.raw_title.contains("sk-title1111111111"));
		assert(cached.raw_command.contains("sk-aaaa1111111111"));
		assert(!cached.title.contains("sk-title1111111111"));
		assert(cached.title.contains("[REDACTED]"));
		assert(!cached.command.contains("sk-aaaa1111111111"));
		assert(cached.command.contains("[REDACTED]"));

		String options = "\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]";
		String first = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":20,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-a\",\"rawInput\":{\"command\":\"echo sk-aaaa1111111111\"}},%s}}",
			options
		);
		service.acp_client().handle_line(first);
		panel.pump_and_consume(&service, 1001);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* first_req = panel.permissions.get(0).request;
		assert(!first_req.title.contains("sk-title1111111111"));
		assert(first_req.title.contains("[REDACTED]"));
		assert(!first_req.command.contains("sk-aaaa1111111111"));
		assert(first_req.command.contains("[REDACTED]"));
		assert(first_req.classification == AcpPermissionKind.EXECUTE_COMMAND);
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1002));
		assert(panel.permissions.len() == 0);
		assert(panel.allowed_rules.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		String second = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":21,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-a\",\"rawInput\":{\"command\":\"echo sk-bbbb2222222222\"}},%s}}",
			options
		);
		service.acp_client().handle_line(second);
		panel.pump_and_consume(&service, 1003);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_req = panel.permissions.get(0).request;
		assert(!second_req.command.contains("sk-bbbb2222222222"));
		assert(second_req.command.contains("[REDACTED]"));
		assert(second_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.DENY, 1004));

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-c\",\"title\":\"Tool C sk-title3333333333\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-cccc3333333333\"}}}}"
			);
		panel.pump_and_consume(&service, 1005);
		String cached_third = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":22,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-c\"},%s}}",
			options
		);
		service.acp_client().handle_line(cached_third);
		panel.pump_and_consume(&service, 1006);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* third_req = panel.permissions.get(0).request;
		assert(!third_req.title.contains("sk-title3333333333"));
		assert(third_req.title.contains("[REDACTED]"));
		assert(!third_req.command.contains("sk-cccc3333333333"));
		assert(third_req.command.contains("[REDACTED]"));
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1007));
		assert(panel.allowed_rules.len() == 2);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-cache-d\",\"title\":\"Tool D sk-title4444444444\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"echo sk-dddd4444444444\"}}}}"
			);
		panel.pump_and_consume(&service, 1008);
		String cached_fourth = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":23,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-cache-d\"},%s}}",
			options
		);
		service.acp_client().handle_line(cached_fourth);
		panel.pump_and_consume(&service, 1009);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 2);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* fourth_req = panel.permissions.get(0).request;
		assert(!fourth_req.title.contains("sk-title4444444444"));
		assert(fourth_req.title.contains("[REDACTED]"));
		assert(!fourth_req.command.contains("sk-dddd4444444444"));
		assert(fourth_req.command.contains("[REDACTED]"));
		assert(fourth_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
		assert(fourth_req.rule_key.compare_to(panel.allowed_rules.get(1)) != 0);
	};
}
fn void test_ai_panel_permission_cache_diff_path_enrichment()
{
	@pool()
	{
		FakeTransport transport;
		fake::fake_init(&transport, mem);
		defer fake::fake_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/workspace");
		assert(service.attach_acp(fake::fake_transport(&transport)));
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent ignored = { };
		assert(service.take_acp_event(&ignored));
		ignored.destroy(mem);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		assert(panel.new_session(service.runtime_config(), AiPanelMode.AGENT, "A") == 0);
		AiPanelSession* session = panel.session_at(0);
		session.remote_session_id = "sess-1".copy(mem);
		session.acp_generation = service.acp_client().generation;
		session.service_epoch = service.runtime_epoch;
		session.streaming = true;

		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-diff-a\",\"title\":\"Diff sk-title1111111111\",\"kind\":\"edit\",\"content\":[{\"type\":\"diff\"},{\"type\":\"diff\",\"path\":\"/workspace/sk-diffpath1111111111\"}]}}}"
			);
		panel.pump_and_consume(&service, 1000);
		assert(service.acp_client().tool_cache.len() == 1);
		AcpToolCacheEntry* cached = service.acp_client().tool_cache_find("sess-1", "call-diff-a");
		assert(cached != null);
		assert(cached.raw_path.compare_to("/workspace/sk-diffpath1111111111") == 0);
		assert(!cached.path.contains("sk-diffpath1111111111"));
		assert(cached.path.contains("[REDACTED]"));
		assert(session.entries.len() >= 1);
		assert(session.entries.get(session.entries.len() - 1).path.compare_to(cached.path) == 0);

		String options = "\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"allow-session\",\"name\":\"Allow session\",\"kind\":\"allow_always\"},{\"optionId\":\"deny\",\"name\":\"Deny\",\"kind\":\"reject_once\"}]";
		String first = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":30,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-diff-a\"},%s}}",
			options
		);
		service.acp_client().handle_line(first);
		panel.pump_and_consume(&service, 1001);
		assert(panel.permissions.len() == 1);
		AcpPermissionRequest* first_req = panel.permissions.get(0).request;
		assert(first_req.classification == AcpPermissionKind.WRITE_FILE);
		assert(!first_req.path.contains("sk-diffpath1111111111"));
		assert(first_req.path.contains("[REDACTED]"));
		assert(first_req.path.compare_to(cached.path) == 0);
		fake::fake_clear_written(&transport);
		assert(panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_SESSION, 1002));
		assert(panel.allowed_rules.len() == 1);
		assert(fake::fake_written_count(&transport, "\"optionId\":\"allow-session\"") == 1);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-diff-b\",\"title\":\"Diff sk-title2222222222\",\"kind\":\"edit\",\"content\":[{\"type\":\"diff\"},{\"type\":\"diff\",\"path\":\"/workspace/sk-diffpath2222222222\"}]}}}"
			);
		panel.pump_and_consume(&service, 1003);
		AcpToolCacheEntry* cached_b = service.acp_client().tool_cache_find("sess-1", "call-diff-b");
		assert(cached_b != null);
		assert(cached_b.raw_path.compare_to("/workspace/sk-diffpath2222222222") == 0);
		assert(session.entries.get(session.entries.len() - 1).path.compare_to(cached_b.path) == 0);
		String second = string::format(
			tmem,
			"{\"jsonrpc\":\"2.0\",\"id\":31,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-diff-b\"},%s}}",
			options
		);
		service.acp_client().handle_line(second);
		panel.pump_and_consume(&service, 1004);
		assert(panel.permissions.len() == 1);
		assert(panel.allowed_rules.len() == 1);
		assert(transport.written.len() == 0);
		AcpPermissionRequest* second_req = panel.permissions.get(0).request;
		assert(!second_req.path.contains("sk-diffpath2222222222"));
		assert(second_req.path.compare_to(cached_b.path) == 0);
		assert(second_req.rule_key.compare_to(panel.allowed_rules.get(0)) != 0);
	};
}