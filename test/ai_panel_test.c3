module yun::ai @test;

import std::collections::list;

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

fn void test_ai_panel_unicode_glyph_fallback()
{
	@pool()
	{
		String input   = "em\xE2\x80\x94dash \xE2\x86\x92 arrow \xE2\x80\x9Cquote\xE2\x80\x9D \xE2\x80\xA6 emoji \xF0\x9F\x98\x80 cjk \xE4\xB8\xAD";
		String display = ai_sanitize_display(tmem, input);
		assert(display.contains("em\xE2\x80\x94dash"));
		assert(display.contains("\xE2\x86\x92 arrow"));
		assert(display.contains("\xE2\x80\x9Cquote\xE2\x80\x9D"));
		assert(display.contains("\xE2\x80\xA6"));
		assert(display.contains("\xEF\xBF\xBD"));
		assert(!display.contains("\xF0\x9F\x98\x80"));
		assert(!display.contains("\xE4\xB8\xAD"));
		assert(!display.contains("?"));
		String rich = ai_sanitize_rich_display(tmem, input);
		assert(rich.contains("\xE2\x80\x94dash"));
		assert(rich.contains("\xEF\xBF\xBD"));
		assert(!rich.contains("\xF0\x9F\x98\x80"));
		assert(!rich.contains("?"));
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