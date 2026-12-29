module yun @test;

import raylib6::rl;
import std::core::dstring;
import std::math::geometry;
import yun::ai;
import yun::editor;
import yun::lsp;
import yun::test_support;
import yun::text;
import yun::theme;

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