module yun @test;

import raylib6::rl;
import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem;
import std::encoding::json;
import std::math::geometry;
import std::os::env;
import yun::ai;
import yun::ai::http_fake;
import yun::ai_inline_test_helpers;
import yun::card;
import yun::commands;
import yun::config;
import yun::editor;
import yun::findbar;
import yun::imports;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;
import yun::text;
import yun::theme;
import yun::vim;

fn void test_ai_inline_skip_paths_and_utf8_helpers()
{
	@pool()
	{
		assert(ai::ai_inline_is_secret_path(".git/config"));
		assert(ai::ai_inline_is_secret_path("/proj/.yun/workspace.json"));
		assert(ai::ai_inline_is_secret_path(".env"));
		assert(ai::ai_inline_is_secret_path("src/.env.local"));
		assert(ai::ai_inline_is_secret_path("/proj/.env.production"));
		assert(ai::ai_inline_is_secret_path("keys/server.pem"));
		assert(ai::ai_inline_is_secret_path("/home/u/.ssh/id_ed25519"));
		assert(ai::ai_inline_is_secret_path("id_rsa"));
		assert(ai::ai_inline_is_secret_path("id_ed25519.pub"));
		assert(ai::ai_inline_is_secret_path("credentials.json"));
		assert(ai::ai_inline_is_secret_path("api_token.txt"));
		assert(ai::ai_inline_is_secret_path("passwords.txt"));
		assert(ai::ai_inline_is_secret_path("private_key.p12"));
		assert(ai::ai_inline_is_secret_path("auth.json"));
		assert(ai::ai_inline_is_secret_path("client.crt"));
		assert(ai::ai_inline_is_secret_path("deploy.ppk"));
		assert(!ai::ai_inline_is_secret_path("src/main.c3"));
		assert(!ai::ai_inline_is_secret_path("src/tokenizer.c3"));
		assert(!ai::ai_inline_is_secret_path("src/keyword.c3"));
		assert(!ai::ai_inline_is_secret_path("src/auth.c3"));
		assert(ai::ai_inline_path_within_root("/proj", "/proj/src/a.c3"));
		assert(ai::ai_inline_path_within_root("/proj/", "/proj/a.c3"));
		assert(ai::ai_inline_path_within_root("/", "/etc/a"));
		assert(!ai::ai_inline_path_within_root("/proj", "/project2/a.c3"));
		assert(!ai::ai_inline_path_within_root("/proj", "/proj/../etc/passwd"));
		assert(!ai::ai_inline_path_within_root("", "/proj/a.c3"));

		String unicode = "aé😀z";
		assert(unicode.len == 8);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 0) == 0);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 1) == 1);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 2) == 1);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 3) == 3);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 4) == 3);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 6) == 3);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 7) == 7);
		assert(ai::ai_inline_utf8_prefix_len(unicode, 8) == 8);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 0) == 8);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 1) == 7);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 2) == 7);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 3) == 7);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 4) == 7);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 5) == 3);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 6) == 3);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 7) == 1);
		assert(ai::ai_inline_utf8_suffix_start(unicode, 8) == 0);
		String prefix = ai::ai_inline_truncate_utf8(tmem, "hé😀llo", 4);
		assert(prefix.len == 3);
		assert(ai::ai_http_valid_utf8(prefix));
		assert(ai::ai_inline_estimated_tokens(0) == 0);
		assert(ai::ai_inline_estimated_tokens(1) == 1);
		assert(ai::ai_inline_estimated_tokens(4) == 1);
		assert(ai::ai_inline_estimated_tokens(5) == 2);
	};
}

fn void test_ai_inline_normalize_completion()
{
	@pool()
	{
		String out = "";
		assert(ai::ai_inline_normalize_completion(tmem, "    foo\n\tbar  \n", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("    foo\n\tbar  \n") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "a\r\nb\rc", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("a\nb\nc") == 0);
		assert(ai::ai_inline_normalize_completion(
			tmem,
			"```c3\n\tfn x()\n```",
			&out
		) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("\tfn x()") == 0);
		assert(ai::ai_inline_normalize_completion(
			tmem,
			"```\nfoo\nbar\n```\n",
			&out
		) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("foo\nbar") == 0);
		assert(ai::ai_inline_normalize_completion(
			tmem,
			"  ~~~\nvalue\n  ~~~  ",
			&out
		) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("value") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "```\nfoo\n\n```", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("foo\n") == 0);
		assert(ai::ai_inline_normalize_completion(
			tmem,
			"code with `inline` ticks",
			&out
		) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("code with `inline` ticks") == 0);
		assert(ai::ai_inline_normalize_completion(
			tmem,
			"prefix\n```\ncode\n```",
			&out
		) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("prefix\n```\ncode\n```") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "```\nunterminated", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("```\nunterminated") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "````\ncode\n```", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("````\ncode\n```") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "````\ncode\n````", &out) == ai::AiInlineCompletionStatus.OK);
		assert(out.compare_to("code") == 0);
		assert(ai::ai_inline_normalize_completion(tmem, "", &out) == ai::AiInlineCompletionStatus.EMPTY);
		assert(ai::ai_inline_normalize_completion(tmem, "  \n\t\n", &out) == ai::AiInlineCompletionStatus.EMPTY);
		assert(ai::ai_inline_normalize_completion(tmem, "```\n  \n```", &out) == ai::AiInlineCompletionStatus.EMPTY);
		char[3] nul_text = { 'a', 0, 'b' };
		assert(ai::ai_inline_normalize_completion(
			tmem,
			(String)nul_text[0:3],
			&out
		) == ai::AiInlineCompletionStatus.INVALID);
		char[2] bad_utf8 = { 'a', (char)0xFF };
		assert(ai::ai_inline_normalize_completion(
			tmem,
			(String)bad_utf8[0:2],
			&out
		) == ai::AiInlineCompletionStatus.INVALID);
		char[3] control = { 'a', 7, 'b' };
		assert(ai::ai_inline_normalize_completion(
			tmem,
			(String)control[0:3],
			&out
		) == ai::AiInlineCompletionStatus.INVALID);
		char[3] del = { 'a', 127, 'b' };
		assert(ai::ai_inline_normalize_completion(
			tmem,
			(String)del[0:3],
			&out
		) == ai::AiInlineCompletionStatus.INVALID);
		DString huge;
		huge.init(tmem, 9000);
		for (int i = 0; i < 9000; i++) huge.append_char('x');
		assert(ai::ai_inline_normalize_completion(
			tmem,
			huge.str_view(),
			&out
		) == ai::AiInlineCompletionStatus.OVERSIZED);
		huge.free();
		DString lines;
		lines.init(tmem, 200);
		for (int i = 0; i < 70; i++) lines.append_string("a\n");
		assert(ai::ai_inline_normalize_completion(
			tmem,
			lines.str_view(),
			&out
		) == ai::AiInlineCompletionStatus.OVERSIZED);
		lines.free();
		assert(ai::ai_inline_accept_word_len("print_value(x)") == 11);
		assert(ai::ai_inline_accept_word_len("  foo bar") == 5);
		assert(ai::ai_inline_accept_word_len("\tbar baz") == 4);
		assert(ai::ai_inline_accept_word_len("!!!") == 3);
		assert(ai::ai_inline_accept_word_len("") == 0);
		assert(ai::ai_inline_accept_word_len("héllo x") == 6);
	};
}

fn void test_ai_inline_context_builder_privacy_toggles_budget()
{
	@pool()
	{
		ai::AiInlineOpenFile[] files = {
			{
				.path = "/proj/src/other.c3",
				.content = "other_content_marker",
				.attached = false,
			},
			{
				.path = "/proj/.env",
				.content = "SECRET_ENV_CONTENT",
				.attached = false,
			},
			{
				.path = "/proj/.git/config",
				.content = "GIT_CONFIG_CONTENT",
				.attached = false,
			},
			{
				.path = "/outside/not_attached.c3",
				.content = "OUTSIDE_SECRET_CONTENT",
				.attached = false,
			},
			{
				.path = "/outside/attached.c3",
				.content = "attached_content_marker",
				.attached = true,
			},
		};
		ai::AiInlineDiagnostic[] diags = {
			{
				.line = 4,
				.column = 2,
				.severity = 1,
				.message = "diagnostic_marker",
			},
		};
		ai::AiInlineContextInput input = {
			.language_id = "c3",
			.path = "/proj/src/main.c3",
			.project_root = "/proj",
			.cursor_line = 12,
			.cursor_column = 7,
			.prefix = "prefix_marker",
			.suffix = "suffix_marker",
			.head = "head_marker\n",
			.imports = "import_marker",
			.has_selection = false,
			.diagnostics = diags[0:1],
			.open_files = files[0:5],
			.include_open_files = false,
			.include_diagnostics = false,
			.include_imports = false,
			.byte_budget = 4096,
		};
		ai::AiInlinePrompt prompt = { };
		ai::AiError error         = { };
		assert(ai::ai_inline_build_prompt(tmem, &input, &prompt, &error));
		assert(error.kind == ai::AiErrorKind.NONE);
		assert(prompt.messages.len() == 2);
		assert(prompt.messages.get(0).role == ai::AiRole.SYSTEM);
		assert(prompt.messages.get(0).content.contains("inline code completion"));
		ai::AiMessage user = prompt.messages.get(1);
		assert(user.role == ai::AiRole.USER);
		assert(user.content.contains("Language: c3"));
		assert(user.content.contains("\nPath: src/main.c3"));
		assert(user.content.contains("Cursor: line 12, column 7"));
		assert(user.content.contains("Before cursor:\nprefix_marker"));
		assert(user.content.contains("After cursor:\nsuffix_marker"));
		assert(user.content.contains("File head:\nhead_marker"));
		assert(!user.content.contains("Imports:"));
		assert(!user.content.contains("import_marker"));
		assert(!user.content.contains("diagnostic_marker"));
		assert(prompt.context.len() == 0);
		assert(prompt.bytes_used <= 4096);
		assert(prompt.token_estimate == ai::ai_inline_estimated_tokens(prompt.bytes_used));
		prompt.destroy(tmem);

		input.include_open_files = true;
		input.include_diagnostics = true;
		input.include_imports = true;
		assert(ai::ai_inline_build_prompt(tmem, &input, &prompt, &error));
		ai::AiMessage user2 = prompt.messages.get(1);
		assert(user2.content.contains("Imports:\nimport_marker"));
		String combined = "";
		DString all;
		all.init(tmem, 512);
		all.append_string(user2.content);
		for (sz i = 0; i < prompt.context.len(); i++)
		{
			ai::AiContextItem item = prompt.context.get(i);
			all.append_string("\n");
			all.append_string(item.path);
			all.append_string("\n");
			all.append_string(item.content);
		}
		combined = all.str_view();
		assert(combined.contains("other_content_marker"));
		assert(combined.contains("attached_content_marker"));
		assert(combined.contains("diagnostic_marker"));
		assert(!combined.contains("SECRET_ENV_CONTENT"));
		assert(!combined.contains("GIT_CONFIG_CONTENT"));
		assert(!combined.contains("OUTSIDE_SECRET_CONTENT"));
		assert(!combined.contains(".env"));
		assert(!combined.contains(".git"));
		assert(prompt.context.len() == 3);
		all.free();
		prompt.destroy(tmem);

		ai::AiInlineContextInput secret_input = input;
		secret_input.path = "/proj/.env";
		ai::AiError secret_error = { };
		assert(!ai::ai_inline_build_prompt(tmem, &secret_input, &prompt, &secret_error));
		assert(secret_error.kind == ai::AiErrorKind.CONFIG);
		assert(secret_error.message.contains("sensitive or excluded"));
		secret_error.destroy(tmem);

		ai::AiInlineContextInput tiny = input;
		tiny.byte_budget = 256;
		String huge_text = "";
		DString d;
		d.init(tmem, 12000);
		for (int i = 0; i < 400; i++) d.append_string("héllo😀 ");
		huge_text = d.str_view().copy(tmem);
		d.free();
		tiny.prefix = huge_text;
		tiny.suffix = huge_text;
		tiny.head = huge_text;
		tiny.imports = huge_text;
		tiny.selection = huge_text;
		tiny.has_selection = true;
		tiny.selection_start_line = 2;
		tiny.selection_end_line = 8;
		ai::AiInlineOpenFile[] huge_files = {
			{
				.path = "/proj/src/huge.c3",
				.content = huge_text,
				.attached = false,
			},
		};
		tiny.open_files = huge_files[0:1];
		ai::AiError tiny_error = { };
		assert(ai::ai_inline_build_prompt(tmem, &tiny, &prompt, &tiny_error));
		assert(prompt.bytes_used <= 256);
		for (sz mi = 0; mi < prompt.messages.len(); mi++)
		{
			if (prompt.messages.get(mi).role == ai::AiRole.SYSTEM) continue;
			assert(prompt.messages.get(mi).content.len <= 256);
		}
		assert(ai::ai_http_valid_utf8(prompt.messages.get(1).content));
		for (sz ci = 0; ci < prompt.context.len(); ci++)
		{
			ai::AiContextItem item = prompt.context.get(ci);
			assert(item.content.len <= 256);
			assert(ai::ai_http_valid_utf8(item.content));
		}
		ai::AiInlinePrompt again = { };
		ai::AiError again_error  = { };
		assert(ai::ai_inline_build_prompt(tmem, &tiny, &again, &again_error));
		assert(again.bytes_used == prompt.bytes_used);
		assert(again.messages.get(1).content.compare_to(prompt.messages.get(1).content) == 0);
		assert(again.context.len() == prompt.context.len());
		again.destroy(tmem);
		prompt.destroy(tmem);
	};
}

fn void test_ai_inline_ghost_geometry_and_theme_token()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "abc\ndef\nghi");
		defer table.destroy();
		editor::EditorMetrics metrics = {
			.char_width = 8.0f,
			.line_height = 16.0f,
			.padding_x = 8.0f,
			.padding_y = 6.0f,
			.font_size = 16.0f,
		};
		Rect area                        = { .x = 100.0f, .y = 50.0f, .width = 300.0f, .height = 200.0f };
		lsp::InlayHint[] hints           = { };
		editor::InlineGhostOrigin origin = editor::inline_ghost_origin(&table, area, 10.0f, 4.0f, metrics, 5, hints);
		assert(origin.x == 104.0f);
		assert(origin.y == 56.0f);
		assert(editor::inline_ghost_line_count("") == 0);
		assert(editor::inline_ghost_line_count("one") == 1);
		assert(editor::inline_ghost_line_count("one\ntwo\n") == 3);
		String line1 = editor::inline_ghost_line_text("one\ntwo", 1, tmem);
		assert(line1.compare_to("two") == 0);
		usz start = 99;
		usz len   = 99;
		editor::inline_ghost_line_span("one\ntwo", 0, &start, &len);
		assert(start == 0 && len == 3);
		Rect clip = editor::inline_ghost_clip_rect(
			{ .x = 10.0f, .y = 20.0f, .width = 400.0f, .height = 300.0f },
			metrics,
			3
		);
		Rect expected = editor::text_rect({ .x = 10.0f, .y = 20.0f, .width = 400.0f, .height = 300.0f }, metrics, 3);
		assert(clip.x == expected.x && clip.y == expected.y && clip.width == expected.width
			&& clip.height == expected.height);
		test_support::reset_theme();
		defer test_support::reset_theme();
		for (int i = 0; i < theme::count(); i++)
		{
			theme::set_index(i);
			Theme* t      = theme::current();
			RLColor ghost = t.editor_ghost;
			assert(theme::contrast(ghost, t.window_bg) >= 2.0f);
			assert(ghost[3] != (char)0);
			assert(theme::contrast(ghost, t.editor_text) > 0.1f);
		}
	};
}

fn void test_ai_inline_trigger_streams_accept_undo_redo()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		int index = ai_inline_test_helpers::inline_env_add_card(&env, "src/demo.c3", "abc\n");
		assert(index == 0);
		ai_inline_test_helpers::inline_env_go_to(&env, 1);
		ai_inline_test_helpers::inline_env_observe(&env);
		String sse = "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"hidden thought\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{\"content\":\"X\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{\"content\":\"Y\"}}]}\n\n"
			"data: {\"choices\":[],\"usage\":{\"prompt_tokens\":5,\"completion_tokens\":2,\"total_tokens\":7}}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n";
		ai_inline_test_helpers::inline_env_respond_sse(&env, sse);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.request_active);
		assert(env.service.http_requests_started == 1);
		ai_inline_test_helpers::inline_env_run(&env, 1100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("XY") == 0);
		assert(env.inline_state.completions_shown == 1);
		assert(env.notifier.items.len() == 0);
		assert(ai_inline_ghost_visible(&env.app));
		assert(env.project.focused_card().buffer.slice(0, 4, tmem).compare_to("abc\n") == 0);

		run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.inline_state.ghost_text.len == 0);
		assert(env.content_changed);
		FileCard* card = env.project.focused_card();
		assert(card.dirty);
		assert(card.highlight != null && card.highlight.dirty);
		assert(card.cursor == 3 && card.selection_anchor == 3 && card.preferred_column == 3);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("aXYbc\n") == 0);
		assert(env.service.http_requests_started == 1);
		assert(env.notifier.items.len() == 0);

		env.content_changed = false;
		run_command(commands::CommandId.UNDO, &env.app);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc\n") == 0);
		run_command(commands::CommandId.REDO, &env.app);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("aXYbc\n") == 0);
		assert(env.service.http_requests_started == 1);
	};
}

fn void test_ai_inline_selection_replacement_and_cancel_on_changes()
{
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "sel.c3", "hello world\n");
			FileCard* card = env.project.focused_card();
			card.cursor = 5;
			card.selection_anchor = 0;
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "HI");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("HI world\n") == 0);
			assert(card.cursor == 2 && card.selection_anchor == 2);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "cancel.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "ZZ");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			FileCard* card = env.project.focused_card();
			card.cursor = 1;
			card.selection_anchor = 1;
			ai_inline_after_update(&env.app, 1.2);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc\n") == 0);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			int first = ai_inline_test_helpers::inline_env_add_card(&env, "a.c3", "one\n");
			ai_inline_test_helpers::inline_env_add_card(&env, "b.c3", "two\n");
			env.project.focus(first);
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "AA");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			env.project.focus(first + 1);
			ai_inline_tick(&env.app, 1.2);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
		}
	};
}

fn void test_ai_inline_debounce_auto_immediate_and_explicit()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_set_setting_int(&env, settings::SettingId.AI_INLINE_DEBOUNCE_MS, 200);
		ai_inline_test_helpers::inline_env_add_card(&env, "debounce.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "Z");
		ai_inline_test_helpers::inline_env_type(&env, "x", 1.0);
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.debounce_scheduled);
		assert(env.inline_state.debounce_due_ms == 1200);
		assert(env.inline_state.requests_started == 0);
		ai_inline_tick(&env.app, 1.1);
		assert(env.inline_state.requests_started == 0);
		assert(env.inline_state.debounce_scheduled);
		ai_inline_tick(&env.app, 1.2);
		assert(env.inline_state.requests_started == 1);
		assert(env.inline_state.request_active);
		assert(!env.inline_state.debounce_scheduled);
		ai_inline_test_helpers::inline_env_run(&env, 1250);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("Z") == 0);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("xabc\n") == 0);

		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		ai_inline_tick(&env.app, 2.0);
		assert(env.inline_state.requests_started == 1);

		ai_inline_test_helpers::inline_env_type(&env, "y", 3.0);
		assert(env.inline_state.debounce_scheduled);
		assert(env.inline_state.debounce_due_ms == 3200);
		ai_inline_test_helpers::inline_env_respond_content(&env, "B");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 3050));
		assert(env.inline_state.request_active);
		assert(!env.inline_state.debounce_scheduled);
		assert(env.inline_state.requests_started == 2);
		ai_inline_test_helpers::inline_env_run(&env, 3100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("B") == 0);
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);

		{
			ai_inline_test_helpers::InlineEnv zero;
			ai_inline_test_helpers::inline_env_init(&zero, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&zero);
			ai_inline_test_helpers::inline_env_add_card(&zero, "zero.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&zero);
			ai_inline_test_helpers::inline_env_respond_content(&zero, "!");
			ai_inline_test_helpers::inline_env_type(&zero, "q", 2.0);
			assert(zero.inline_state.requests_started == 1);
			assert(zero.inline_state.request_active);
			assert(zero.inline_state.phase == InlineGhostPhase.PENDING);
			ai_inline_test_helpers::inline_env_run(&zero, 2100);
			assert(zero.inline_state.phase == InlineGhostPhase.VISIBLE);
			assert(zero.inline_state.ghost_text.compare_to("!") == 0);
		}
	};
}

fn void test_ai_inline_no_ghost_editor_parity_and_input_paths()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		defer input::virtual_activate(false);
		ai_inline_test_helpers::inline_env_add_card(&env, "parity.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
		assert(!ai_inline_handle_input(&env.app, env.metrics, 0.0));
		bool changed = false;
		env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
		assert(changed);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("\tabc\n") == 0);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);

		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
		assert(!ai_inline_handle_input(&env.app, env.metrics, 0.0));
		env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
		assert(env.project.focused == -1);
	};
}

fn void test_ai_inline_errors_retry_timeout_limits_stale()
{
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "err.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_http(
				&env,
				500,
				"{\"error\":{\"message\":\"server boom\",\"type\":\"server_error\"}}"
			);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.errors == 1);
			assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.RPC);
			assert(env.inline_state.last_error_retryable);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("AI inline completion failed"));
			assert(env.notifier.items.get(0).text.contains("server boom"));
			assert(env.notifier.items.get(0).text.contains("retryable"));
			assert(env.service.http_requests_started == 1);
			ai_inline_test_helpers::inline_env_run(&env, 2000);
			assert(env.service.http_requests_started == 1);
			assert(env.inline_state.errors == 1);

			ai_inline_test_helpers::inline_env_respond_content(&env, "OK");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 3000));
			ai_inline_test_helpers::inline_env_run(&env, 3100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			assert(env.inline_state.ghost_text.compare_to("OK") == 0);
			assert(env.service.http_requests_started == 2);
			assert(env.notifier.items.len() == 1);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "auth.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_http(
				&env,
				401,
				"{\"error\":{\"message\":\"bad key sk-live-secret-547\",\"type\":\"authentication_error\"}}"
			);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.AUTH);
			assert(!env.inline_state.last_error_retryable);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("AI inline completion failed"));
			assert(!env.notifier.items.get(0).text.contains("sk-live-secret-547"));
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "empty.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_sse(
				&env,
				"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
			);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.errors == 1);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("no text"));
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "big.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			DString big;
			big.init(tmem, 9000);
			for (int i = 0; i < 9000; i++) big.append_char('x');
			String sse = string::format(
				tmem,
				"data: {\"choices\":[{\"delta\":{\"content\":\"%s\"}}]}\n\n",
				big.str_view()
			);
			ai_inline_test_helpers::inline_env_push_sse_body(&env, sse);
			ai::http_fake::fake_http_set_stall(&env.transport, true);
			big.free();
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_pump(&env, 1050);
			assert(env.inline_state.request_active);
			ai_inline_test_helpers::inline_env_tick(&env, 1.05);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.errors == 1);
			assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.LIMIT);
			assert(env.inline_state.cancellations >= 1);
			assert(env.transport.cancel_count >= 1);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("size limit"));
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "timeout.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai::AiLimits limits = ai::ai_default_limits();
			limits.request_timeout_ms = 50;
			env.service.http_client().set_limits(limits);
			ai::http_fake::fake_http_set_stall(&env.transport, true);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 2000);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.errors == 1);
			assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.TIMEOUT);
			assert(env.inline_state.last_error_retryable);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("timed out"));
			assert(env.notifier.items.get(0).text.contains("retryable"));
			assert(env.transport.cancel_count >= 1);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "stop.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai::http_fake::fake_http_set_stall(&env.transport, true);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			assert(env.inline_state.request_active);
			run_command(commands::CommandId.AI_STOP, &env.app);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(!env.inline_state.request_active);
			assert(env.inline_state.cancellations >= 1);
			assert(env.notifier.items.len() == 1);
			assert(env.notifier.items.get(0).text.contains("AI stopped"));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_add_card(&env, "stale.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "AAA");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_pump(&env, 1050);
			assert(env.inline_state.request_active);
			run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			ai_inline_test_helpers::inline_env_respond_content(&env, "BBB");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 2000));
			ai_inline_test_helpers::inline_env_run(&env, 2100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			assert(env.inline_state.ghost_text.compare_to("BBB") == 0);
			assert(env.inline_state.stale_events > 0);
			assert(env.service.http_requests_started == 2);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			ai_inline_test_helpers::inline_env_set_setting_int(&env, settings::SettingId.AI_INLINE_DEBOUNCE_MS, 200);
			ai_inline_test_helpers::inline_env_add_card(&env, "type-cancel.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai::http_fake::fake_http_set_stall(&env.transport, true);
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			assert(env.inline_state.request_active);
			ai_inline_test_helpers::inline_env_type(&env, "x", 1.1);
			assert(env.inline_state.phase == InlineGhostPhase.PENDING);
			assert(env.inline_state.debounce_scheduled);
			assert(env.inline_state.cancellations >= 1);
			assert(env.transport.cancel_count >= 1);
			assert(env.service.http_requests_started == 1);
			run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(!env.inline_state.debounce_scheduled);
		}
	};
}

fn void test_ai_inline_disabled_inline_off_unconfigured_rebind()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "off.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_INLINE_COMPLETION, false);
		assert(!ai_inline_trigger_explicit(&env.app, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.len() == 1);
		assert(env.notifier.items.get(0).text.contains("disabled"));
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &env.app);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion"));
		run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion is disabled"));
		run_command(commands::CommandId.AI_INLINE_ACCEPT_WORD, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("inline completion is disabled"));
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("No AI inline completion to reject"));

		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_ENABLED, false);
		assert(!env.service.enabled());
		run_command(commands::CommandId.AI_INLINE_TRIGGER, &env.app);
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("AI is disabled"));
		assert(env.service.http_requests_started == 0);

		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_ENABLED, true);
		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_INLINE_COMPLETION, true);
		env.settings.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_MODEL, "model-x", settings::SettingLayer.GLOBAL);
		env.settings.set_string(
			settings::SettingId.AI_SECRET_ENV,
			"YUN_INLINE_MISSING_KEY_547",
			settings::SettingLayer.GLOBAL
		);
		ai_inline_test_helpers::inline_env_reload_settings(&env);
		assert(env.service.enabled());
		assert(!ai_inline_trigger_explicit(&env.app, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.service.http_requests_started == 0);
		assert(env.notifier.items.get(
			env.notifier.items.len() - 1
		).text.contains("missing AI credential environment variable"));
		assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("YUN_INLINE_MISSING_KEY_547"));

		sz notice_count = env.notifier.items.len();
		ai_inline_test_helpers::inline_env_observe(&env);
		(void)env.project.editor_type_text("q", env.metrics);
		ai_inline_after_update(&env.app, 2.0);
		assert(env.service.http_requests_started == 0);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.notifier.items.len() == notice_count);
	};
}

fn void test_ai_inline_command_rebinding_and_input_dispatch()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		defer input::virtual_activate(false);
		ai_inline_test_helpers::inline_env_add_card(&env, "rebind.c3", "abc");
		ai_inline_test_helpers::inline_env_observe(&env);
		assert(env.config.apply_json(
			"{\"keymap\":{\"ai_inline_trigger\":\"Ctrl+Alt+I\",\"ai_inline_accept\":\"Ctrl+Alt+E\",\"ai_inline_accept_word\":\"Ctrl+Alt+W\",\"ai_inline_reject\":\"Ctrl+Alt+R\"}}",
			"",
			settings::SettingLayer.GLOBAL
		));
		env.keymap.build(&env.config);
		assert(env.keymap.warnings.len() == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_TRIGGER).compare_to("Ctrl+Alt+I") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_ACCEPT).compare_to("Ctrl+Alt+E") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_ACCEPT_WORD).compare_to("Ctrl+Alt+W") == 0);
		assert(env.keymap.shortcut(commands::CommandId.AI_INLINE_REJECT).compare_to("Ctrl+Alt+R") == 0);

		ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.I, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.0));
		assert(env.inline_state.request_active);
		long pump_now = (long)(rl::get_time() * 1000.0) + 1000;
		ai_inline_test_helpers::inline_env_run(&env, pump_now);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.E, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, (double)pump_now / 1000.0));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);

		ai_inline_test_helpers::inline_env_respond_content(&env, "foo bar");
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.I, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.5));
		long pump_now2 = (long)(rl::get_time() * 1000.0) + 1000;
		ai_inline_test_helpers::inline_env_run(&env, pump_now2);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.W, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, (double)pump_now2 / 1000.0));
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to(" bar") == 0);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYfooabc") == 0);
		ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.R, true, false, true);
		assert(ai_inline_handle_input(&env.app, env.metrics, 1.6));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(env.inline_state.ghost_text.len == 0);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYfooabc") == 0);
	};
}

fn void test_ai_inline_context_request_body_toggles_and_diagnostics()
{
	@pool()
	{
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);
		defer lsp::reset_globals();
		imports::ImportIndex import_index;
		import_index.init(tmem);
		defer import_index.destroy();

		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		env.app.import_index = &import_index;
		int main_index = ai_inline_test_helpers::inline_env_add_card(
			&env,
			"main.c3",
			"import util;\nbefore_markerCURSORafter_marker\n"
		);
		FileCard* card = env.project.focused_card();
		usz cursor     = (usz)"import util;\nbefore_marker".len;
		ai_inline_test_helpers::inline_env_go_to(&env, cursor);
		ai_inline_test_helpers::inline_env_observe(&env);
		List{imports::ImportRef} refs;
		refs.init(tmem, 2);
		refs.push(
			{
				.specifier = "import_marker_spec".copy(tmem),
				.target_path = "target_marker.c3".copy(tmem),
				.kind = "module".copy(tmem),
				.resolved = true,
				.line = 1,
			}
		);
		import_index.store((String)card.path, &refs, "", false);

		String uri = lsp::path_to_uri(tmem, (String)card.path);
		String diag_json = string::format(
			tmem,
			"{\"uri\":\"%s\",\"diagnostics\":[{\"range\":{\"start\":{\"line\":1,\"character\":2},\"end\":{\"line\":1,\"character\":4}},\"severity\":1,\"message\":\"diagnostic_marker_547\"}]}",
			uri
		);
		Object*? parsed = json::parse(tmem, diag_json);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			lsp_state.handle_notification("textDocument/publishDiagnostics", parsed);
		}
		assert(lsp::lsp_diagnostics_for((String)card.path).len == 1);
		ai_inline_test_helpers::inline_env_add_card(&env, "other.c3", "other_open_marker_547\n");
		ai_inline_test_helpers::inline_env_add_card(&env, ".env", "SECRET_CARD_MARKER_547\n");
		env.project.focus(main_index);
		card = env.project.focused_card();
		card.cursor = cursor;
		card.selection_anchor = cursor;
		ai_inline_test_helpers::inline_env_observe(&env);

		ai_inline_test_helpers::inline_env_respond_content(&env, "A");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		String body_off = env.transport.last_request.body;
		assert(body_off.contains("Language: c3"));
		assert(body_off.contains("Path: main.c3"));
		assert(body_off.contains("before_marker"));
		assert(body_off.contains("after_marker"));
		assert(body_off.contains("File head:"));
		assert(!body_off.contains("other_open_marker_547"));
		assert(!body_off.contains("SECRET_CARD_MARKER_547"));
		assert(!body_off.contains("import_marker_spec"));
		assert(!body_off.contains("diagnostic_marker_547"));
		assert(body_off.contains("\"max_tokens\":128"));
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);

		env.settings.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		env.settings.set_bool(settings::SettingId.AI_CONTEXT_DIAGNOSTICS, true, settings::SettingLayer.GLOBAL);
		env.settings.set_bool(settings::SettingId.AI_CONTEXT_IMPORTS, true, settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "B");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 2000));
		String body_on = env.transport.last_request.body;
		assert(body_on.contains("other_open_marker_547"));
		assert(body_on.contains("import_marker_spec"));
		assert(body_on.contains("target_marker.c3"));
		assert(body_on.contains("Imports:"));
		assert(body_on.contains("diagnostic_marker_547"));
		assert(!body_on.contains("SECRET_CARD_MARKER_547"));
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
	};
}

fn void test_ai_inline_vim_insert_normal_reject_and_dot()
{
	editor::reset_settings();
	defer editor::reset_settings();
	editor::EditorSettings es = editor::settings();
	es.vim_mode = true;
	editor::set_settings(es);
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_insert.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			assert(card.cursor == 2);
			bool typed = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = '!' }, 1.3);
			assert(typed);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XY!abc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.4));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			bool undone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'u' }, 1.5);
			assert(undone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			bool redone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CTRL_R, .codepoint = 0 }, 1.6);
			assert(redone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XY!abc") == 0);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_dot.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.3));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			assert(env.project.vim_state.repeat_valid);
			usz before    = card.buffer.length();
			bool repeated = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = '.' }, 2.0);
			assert(repeated);
			assert(card.buffer.length() == before + 2);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).contains("XY"));
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_esc.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			(void)env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'i' }, 0.0);
			ai_inline_test_helpers::inline_env_respond_content(&env, "ZZ");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
			assert(env.project.vim_state.mode == vim::Mode.INSERT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(!ai_inline_handle_input(&env.app, env.metrics, 1.3));
			bool changed = false;
			env.project.handle_keyboard(&env.keymap, false, env.metrics, &changed);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "vim_normal.c3", "abc");
			ai_inline_test_helpers::inline_env_observe(&env);
			FileCard* card = env.project.focused_card();
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.project.vim_state.mode == vim::Mode.NORMAL);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc") == 0);
			bool undone = env.project.vim_send_key(card, { .kind = vim::KeyKind.CHAR, .codepoint = 'u' }, 1.5);
			assert(undone);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc") == 0);
			env.project.vim_state.mode = vim::Mode.REPLACE;
			ulong requests = env.service.http_requests_started;
			assert(!ai_inline_trigger_explicit(&env.app, 3000));
			assert(env.service.http_requests_started == requests);
			assert(env.notifier.items.get(env.notifier.items.len() - 1).text.contains("Vim mode"));
		}
	};
}

fn void test_ai_inline_accept_commits_lsp_highlight_and_findbar()
{
	@pool()
	{
		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);
		defer lsp::reset_globals();
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "lsp_accept.c3", "abc\n");
		FileCard* card =  env.project.focused_card();
		int doc_index  = -1;
		long version   =  0;
		for (sz i = 0; i < lsp_state.docs.len(); i++)
		{
			if (lsp_state.docs.get(i).path.compare_to((String)card.path) == 0)
			{
				doc_index = (int)i;
				version = lsp_state.docs.get(i).version;
				break;
			}
		}
		assert(doc_index >= 0);
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "XY");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		ai_inline_test_helpers::inline_env_run(&env, 1100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		run_command(commands::CommandId.AI_INLINE_ACCEPT, &env.app);
		assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("XYabc\n") == 0);
		assert(lsp_state.docs.get(doc_index).version == version + 1);
		assert(lsp_state.docs.get(doc_index).table == card.buffer);
		assert(card.dirty);
		assert(card.highlight != null && card.highlight.dirty);
		assert(env.content_changed);
		assert(env.find_bar.needs_search);
	};
}

fn void test_ai_inline_input_script_snapshot_keys()
{
	@pool()
	{
		VisualSnapshot snap = { .name = "ghost", .index = 0, .ui_mode = "edit" };
		snap.ai_ghost_visible = true;
		snap.ai_ghost_cursor = 12;
		String ghost = "ghost";
		for (usz i = 0; i < ghost.len; i++) snap.ai_ghost_text[i] = ghost[i];
		snap.ai_ghost_text_len = (int)ghost.len;
		String source = "assert state ai_ghost on\n"
			"assert state ai_ghost off\n"
			"assert state ai_ghost_cursor 12\n"
			"assert state ai_ghost_text \"ghost\"\n"
			"assert state ai_ghost_text \"nope\"\n";
		InputScriptParseResult parsed = input_script_parse(tmem, source);
		defer parsed.script.destroy();
		assert(parsed.ok);
		assert(parsed.script.commands.len() == 5);
		for (sz i = 0; i < 4; i++)
		{
			String error = "";
			bool matched = input_script_assert_matches(tmem, &snap, &parsed.script.commands[i], &error);
			if (i == 1)
			{
				assert(!matched);
				assert(error.contains("ai_ghost"));
			}
			else
			{
				if (!matched) test_support::fail(error);
			}
		}
		String error = "";
		assert(!input_script_assert_matches(tmem, &snap, &parsed.script.commands[4], &error));
		assert(error.contains("ai_ghost_text"));
		InputScriptParseResult bad_bool = input_script_parse(tmem, "assert state ai_ghost maybe\n");
		assert(!bad_bool.ok);
		assert(bad_bool.error.contains("on or off"));
		InputScriptParseResult bad_int = input_script_parse(tmem, "assert state ai_ghost_cursor nope\n");
		assert(!bad_int.ok);
		assert(bad_int.error.contains("integer"));
		String json_text     = visual_snapshot_json(tmem, &snap);
		Object*? parsed_json = json::parse(tmem, json_text);
		if (catch parse_err = parsed_json)
		{
			assert(false);
		}
		else
		{
			Object*? ghost_obj = parsed_json.get("ai_ghost");
			if (catch ghost_err = ghost_obj)
			{
				assert(false);
			}
			else
			{
				bool? visible = ghost_obj.get_bool("visible");
				String? text  = ghost_obj.get_string("text");
				int? cursor   = ghost_obj.get_int("cursor");
				if (catch err_visible = visible) assert(false);
				if (catch err_text = text) assert(false);
				if (catch err_cursor = cursor) assert(false);
				assert(visible);
				assert(text.compare_to("ghost") == 0);
				assert(cursor == 12);
			}
		}
		VisualSnapshot hidden = snap;
		hidden.ai_ghost_visible = false;
		String hidden_json = visual_snapshot_json(tmem, &hidden);
		assert(!hidden_json.contains("ai_ghost"));
	};
}

fn void test_ai_inline_chunked_streaming_between_pumps()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "chunked.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_clear_chunks(&env);
		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		ai_inline_test_helpers::inline_env_push_chunk(
			&env,
			"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n"
				"data: {\"choices\":[{\"delta\":{\"content\":\"he\"}}]}\n\n"
		);
		ai_inline_test_helpers::inline_env_pump(&env, 1050);
		ai_inline_test_helpers::inline_env_tick(&env, 1.05);
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.request_active);
		assert(env.inline_state.ghost_text.len == 0);
		ai_inline_test_helpers::inline_env_push_chunk(
			&env,
			"data: {\"choices\":[{\"delta\":{\"content\":\"llo\"}}]}\n\n"
		);
		ai_inline_test_helpers::inline_env_pump(&env, 1060);
		ai_inline_test_helpers::inline_env_tick(&env, 1.06);
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.request_active);
		assert(env.inline_state.ghost_text.len == 0);
		ai_inline_test_helpers::inline_env_push_chunk(
			&env,
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
		);
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_pump(&env, 1070);
		ai_inline_test_helpers::inline_env_tick(&env, 1.07);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("hello") == 0);
		assert(env.service.http_requests_started == 1);
	};
}

fn void test_ai_inline_idle_disabled_zero_allocations()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tracked);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "idle.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai_inline_test_helpers::inline_env_set_setting_bool(&env, settings::SettingId.AI_ENABLED, false);
		sz baseline = tracker.total_allocation_count();
		for (int i = 0; i < 10; i++)
		{
			ai_inline_tick(&env.app, (double)i / 60.0);
			ai_inline_after_update(&env.app, (double)i / 60.0);
			assert(!ai_inline_ghost_visible(&env.app));
			assert(!ai_inline_handle_input(&env.app, env.metrics, (double)i / 60.0));
		}
		assert(tracker.total_allocation_count() == baseline);
		assert(env.service.http_requests_started == 0);
	};
}

fn void test_ai_inline_input_script_asset_parses()
{
	@pool()
	{
		InputScriptParseResult parsed = input_script_load(tmem, "test/input/ai_inline.input");
		if (!parsed.ok)
		{
			test_support::fail(parsed.error);
			return;
		}
		defer parsed.script.destroy();
		int snapshots     = 0;
		bool saw_ghost    = false;
		bool saw_accepted = false;
		bool saw_word     = false;
		for (sz i = 0; i < parsed.script.commands.len(); i++)
		{
			InputScriptCommand command = parsed.script.commands.get(i);
			if (command.kind != InputScriptCommandKind.SNAPSHOT) continue;
			snapshots++;
			if (command.name.compare_to("ghost-visible") == 0) saw_ghost = true;
			if (command.name.compare_to("accepted") == 0) saw_accepted = true;
			if (command.name.compare_to("word-accepted") == 0) saw_word = true;
		}
		assert(snapshots == 3);
		assert(saw_ghost && saw_accepted && saw_word);
	};
}

fn void test_ai_inline_tab_esc_ctrl_right_input()
{
	@pool()
	{
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "tab.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "foo bar");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(ai_inline_test_helpers::inline_env_press_tab_accept(&env));
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("foo barabc\n") == 0);
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			FileCard* card = env.project.focused_card();
			assert(card.cursor == 7 && card.selection_anchor == 7);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "esc.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "ZZ");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.ESCAPE, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(env.inline_state.ghost_text.len == 0);
			assert(env.ui_mode == UiMode.EDIT);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("abc\n") == 0);
			assert(env.notifier.items.len() == 0);
		}
		{
			ai_inline_test_helpers::InlineEnv env;
			ai_inline_test_helpers::inline_env_init(&env, tmem);
			defer ai_inline_test_helpers::inline_env_destroy(&env);
			defer input::virtual_activate(false);
			ai_inline_test_helpers::inline_env_add_card(&env, "word.c3", "abc\n");
			ai_inline_test_helpers::inline_env_observe(&env);
			ai_inline_test_helpers::inline_env_respond_content(&env, "print_value(x)");
			assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
			ai_inline_test_helpers::inline_env_run(&env, 1100);
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.RIGHT, true, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.2));
			assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
			assert(env.inline_state.ghost_text.compare_to("(x)") == 0);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("print_valueabc\n") == 0);
			FileCard* card = env.project.focused_card();
			assert(card.cursor == 11 && env.inline_state.target_cursor == 11);
			ai_inline_test_helpers::inline_env_press_key(&env, rl::RLKeyboardKey.TAB, false, false, false);
			assert(ai_inline_handle_input(&env.app, env.metrics, 1.3));
			assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
			assert(ai_inline_test_helpers::inline_env_buffer(&env, tmem).compare_to("print_value(x)abc\n") == 0);
		}
	};
}
fn void test_ai_inline_settings_reload_clears_pending_request()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "reload.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);

		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		assert(env.inline_state.phase == InlineGhostPhase.PENDING);
		assert(env.inline_state.request_active);
		env.settings.set_string(settings::SettingId.AI_MODEL, "inline-model-2", settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		assert(!env.service.needs_pump());
		ai_inline_test_helpers::inline_env_tick(&env, 1.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.request_generation == 0);
		assert(env.inline_state.request_dropped_base == 0);
		assert(env.inline_state.config_resolve_base == 0);
		assert(env.inline_state.target_card == -1);
		assert(!env.inline_state.debounce_scheduled);
		assert(env.inline_state.cancellations >= 1);
		assert(env.inline_state.errors == 0);
		assert(env.notifier.items.len() == 0);
		assert(env.service.runtime_config() != null);
		assert(env.service.runtime_config().model_id.compare_to("inline-model-2") == 0);

		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M1");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 2000));
		ai_inline_test_helpers::inline_env_run(&env, 2100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M1") == 0);
		assert(env.service.http_requests_started == 2);
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);

		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 3000));
		assert(env.inline_state.request_active);
		env.settings.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 321, settings::SettingLayer.GLOBAL);
		env.settings.set_bool(settings::SettingId.AI_CONTEXT_OPEN_FILES, true, settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		ai_inline_test_helpers::inline_env_tick(&env, 3.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.errors == 0);
		assert(env.service.runtime_config().inline_max_tokens == 321);
		assert(env.service.runtime_config().context_open_files);
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M2");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 4000));
		ai_inline_test_helpers::inline_env_run(&env, 4100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M2") == 0);
		run_command(commands::CommandId.AI_INLINE_REJECT, &env.app);

		const String KEY_ENV = "YUN_AI_INLINE_TEST_OPENAI_KEY_547";
		(void)env::clear_var(KEY_ENV);
		defer (void)env::clear_var(KEY_ENV);
		assert(env::set_var(KEY_ENV, "test-key"));
		ai::http_fake::fake_http_set_stall(&env.transport, true);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 5000));
		assert(env.inline_state.request_active);
		env.settings.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_MODEL, "gpt-4o-mini", settings::SettingLayer.GLOBAL);
		env.settings.set_string(settings::SettingId.AI_SECRET_ENV, KEY_ENV, settings::SettingLayer.GLOBAL);
		ai_inline_test_helpers::inline_env_reload_settings_raw(&env);
		assert(env.service.http_client() == null);
		ai_inline_test_helpers::inline_env_tick(&env, 5.1);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.service.runtime_config().provider_id.compare_to("openai") == 0);
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_restore_http(&env);
		ai_inline_test_helpers::inline_env_respond_content(&env, "M3");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 6000));
		ai_inline_test_helpers::inline_env_run(&env, 6100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("M3") == 0);
		assert(env.service.http_requests_started == 6);
	};
}

fn void test_ai_inline_event_queue_overflow_clears_with_limit_error()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "overflow.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		DString body;
		body.init(tmem, 70 * 1024);
		for (int i = 0; i < 1100; i++)
		{
			body.append_string("data: {\"choices\":[{\"delta\":{\"content\":\"a\"}}]}\n\n");
		}
		body.append_string("data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n");
		body.append_string("data: [DONE]\n\n");
		ai_inline_test_helpers::inline_env_respond_sse(&env, body.str_view());
		body.free();
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		ai_inline_test_helpers::inline_env_pump(&env, 1050);
		assert(env.inline_state.request_active);
		assert(env.service.http_client() != null);
		assert(env.service.http_client().dropped_events() > 0);
		ai_inline_test_helpers::inline_env_tick(&env, 1.05);
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.errors == 1);
		assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.LIMIT);
		assert(env.inline_state.completions_shown == 0);
		assert(env.inline_state.ghost_text.len == 0);
		assert(env.service.http_client().queued_events() == 0);
		assert(env.notifier.items.len() == 1);
		assert(env.notifier.items.get(0).text.contains("AI inline completion failed"));
		assert(env.notifier.items.get(0).text.contains("queue"));

		ai_inline_test_helpers::inline_env_respond_content(&env, "OK");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 2000));
		ai_inline_test_helpers::inline_env_run(&env, 2100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("OK") == 0);
		assert(env.service.http_requests_started == 2);
		assert(env.service.http_client().queued_events() == 0);
	};
}

fn void test_ai_inline_start_failure_reports_real_error_and_preserves_events()
{
	@pool()
	{
		ai_inline_test_helpers::InlineEnv env;
		ai_inline_test_helpers::inline_env_init(&env, tmem);
		defer ai_inline_test_helpers::inline_env_destroy(&env);
		ai_inline_test_helpers::inline_env_add_card(&env, "start-fail.c3", "abc\n");
		ai_inline_test_helpers::inline_env_observe(&env);
		ai::http_fake::fake_http_set_stall(&env.transport, true);
		ai_inline_test_helpers::inline_env_respond_sse(
			&env,
			"data: {\"choices\":[{\"delta\":{\"content\":\"partial\"}}]}\n\n"
		);
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 1000));
		assert(env.inline_state.request_active);
		ai_inline_test_helpers::inline_env_pump(&env, 1050);
		assert(env.inline_state.request_active);
		assert(env.service.http_client().queued_events() == 1);
		ai::http_fake::fake_http_fail_start(&env.transport, "real start failure boom", ai::AiErrorKind.CONFIG);
		assert(!ai_inline_test_helpers::inline_env_trigger(&env, 2000));
		assert(env.inline_state.phase == InlineGhostPhase.HIDDEN);
		assert(!env.inline_state.request_active);
		assert(env.inline_state.request_id == -1);
		assert(env.inline_state.request_generation == 0);
		assert(env.inline_state.errors == 1);
		assert(env.inline_state.last_error_kind == (int)ai::AiErrorKind.CONFIG);
		assert(env.notifier.items.len() == 1);
		assert(env.notifier.items.get(0).text.contains("AI inline completion failed"));
		assert(env.notifier.items.get(0).text.contains("real start failure boom"));
		assert(!env.notifier.items.get(0).text.contains("cancelled"));
		assert(env.service.http_client().queued_events() == 2);

		env.transport.fail_start = false;
		ai::http_fake::fake_http_set_stall(&env.transport, false);
		ai_inline_test_helpers::inline_env_respond_content(&env, "OK");
		assert(ai_inline_test_helpers::inline_env_trigger(&env, 3000));
		ai_inline_test_helpers::inline_env_run(&env, 3100);
		assert(env.inline_state.phase == InlineGhostPhase.VISIBLE);
		assert(env.inline_state.ghost_text.compare_to("OK") == 0);
		assert(env.inline_state.stale_events >= 2);
		assert(env.inline_state.errors == 1);
		assert(env.service.http_requests_started == 3);
		assert(env.service.http_client().queued_events() == 0);
	};
}