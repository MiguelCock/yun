module yun::ai @test;

import std::core::dstring;
import yun::settings;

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