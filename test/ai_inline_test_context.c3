module yun @test;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import yun::ai;
import yun::ai_inline_test_helpers;
import yun::card;
import yun::commands;
import yun::imports;
import yun::lsp;
import yun::settings;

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