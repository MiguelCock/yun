module yun::lsp @test;

import std::collections::list;
import std::collections::object;
import std::encoding::json;

fn void test_lsp_language_detection()
{
	assert(lsp_language_for_path("src/main.c3").compare_to("c3") == 0);
	assert(lsp_language_for_path("lib/foo.c3i").compare_to("c3") == 0);
	assert(lsp_language_for_path("src/main.c").compare_to("c") == 0);
	assert(lsp_language_for_path("include/foo.h").compare_to("c") == 0);
	assert(lsp_language_for_path("src/main.cpp").compare_to("cpp") == 0);
	assert(lsp_language_for_path("src/main.cc").compare_to("cpp") == 0);
	assert(lsp_language_for_path("src/main.cxx").compare_to("cpp") == 0);
	assert(lsp_language_for_path("include/foo.hpp").compare_to("cpp") == 0);
	assert(lsp_language_for_path("include/foo.hh").compare_to("cpp") == 0);
	assert(lsp_language_for_path("include/foo.hxx").compare_to("cpp") == 0);
	assert(lsp_language_for_path("script.py").compare_to("python") == 0);
	assert(lsp_language_for_path("app.js").compare_to("javascript") == 0);
	assert(lsp_language_for_path("app.mjs").compare_to("javascript") == 0);
	assert(lsp_language_for_path("app.cjs").compare_to("javascript") == 0);
	assert(lsp_language_for_path("app.jsx").compare_to("javascript") == 0);
	assert(lsp_language_for_path("app.ts").compare_to("typescript") == 0);
	assert(lsp_language_for_path("app.tsx").compare_to("typescript") == 0);
	assert(lsp_language_for_path("main.go").compare_to("go") == 0);
	assert(lsp_language_for_path("lib.rs").compare_to("rust") == 0);
	assert(lsp_language_for_path("build.zig").compare_to("zig") == 0);
	assert(lsp_language_for_path("build.zon").compare_to("zig") == 0);
	assert(lsp_language_for_path("main.odin").compare_to("odin") == 0);
	assert(lsp_language_for_path("main.v").compare_to("v") == 0);
	assert(lsp_language_for_path("main.nim").compare_to("nim") == 0);
	assert(lsp_language_for_path("main.nims").compare_to("nim") == 0);
	assert(lsp_language_for_path("Main.java").compare_to("java") == 0);
	assert(lsp_language_for_path("Main.kt").compare_to("kotlin") == 0);
	assert(lsp_language_for_path("build.gradle.kts").compare_to("kotlin") == 0);
	assert(lsp_language_for_path("Main.scala").compare_to("scala") == 0);
	assert(lsp_language_for_path("build.sc").compare_to("scala") == 0);
	assert(lsp_language_for_path("build.sbt").compare_to("scala") == 0);
	assert(lsp_language_for_path("Program.cs").compare_to("csharp") == 0);
	assert(lsp_language_for_path("app.ts").compare_to("typescript") == 0);
	assert(lsp_language_for_path("app.mts").compare_to("typescript") == 0);
	assert(lsp_language_for_path("app.cts").compare_to("typescript") == 0);
	assert(lsp_language_for_path("style.css").compare_to("css") == 0);
	assert(lsp_language_for_path("index.html").compare_to("html") == 0);
	assert(lsp_language_for_path("index.htm").compare_to("html") == 0);
	assert(lsp_language_for_path("init.lua").compare_to("lua") == 0);
	assert(lsp_language_for_path("index.php").compare_to("php") == 0);
	assert(lsp_language_for_path("app.rb").compare_to("ruby") == 0);
	assert(lsp_language_for_path("analysis.r").compare_to("r") == 0);
	assert(lsp_language_for_path("analysis.R").compare_to("r") == 0);
	assert(lsp_language_for_path("main.jl").compare_to("julia") == 0);
	assert(lsp_language_for_path("Main.hs").compare_to("haskell") == 0);
	assert(lsp_language_for_path("app.gleam").compare_to("gleam") == 0);
	assert(lsp_language_for_path("server.erl").compare_to("erlang") == 0);
	assert(lsp_language_for_path("server.hrl").compare_to("erlang") == 0);
	assert(lsp_language_for_path("lib.ex").compare_to("elixir") == 0);
	assert(lsp_language_for_path("test.exs").compare_to("elixir") == 0);
	assert(lsp_language_for_path("main.dart").compare_to("dart") == 0);
	assert(lsp_language_for_path("README.md").compare_to("markdown") == 0);
	assert(lsp_language_for_path("doc.markdown").compare_to("markdown") == 0);
	assert(lsp_language_for_path("shader.glsl").compare_to("glsl") == 0);
	assert(lsp_language_for_path("vertex.vert").compare_to("glsl") == 0);
	assert(lsp_language_for_path("fragment.frag").compare_to("glsl") == 0);
	assert(lsp_language_for_path("geometry.geom").compare_to("glsl") == 0);
	assert(lsp_language_for_path("control.tesc").compare_to("glsl") == 0);
	assert(lsp_language_for_path("evaluation.tese").compare_to("glsl") == 0);
	assert(lsp_language_for_path("compute.comp").compare_to("glsl") == 0);
	assert(lsp_language_for_path("shader.hlsl").compare_to("hlsl") == 0);
	assert(lsp_language_for_path("header.hlsli").compare_to("hlsl") == 0);
	assert(lsp_language_for_path("effect.fx").compare_to("hlsl") == 0);
	assert(lsp_language_for_path("effect.fxh").compare_to("hlsl") == 0);
	assert(lsp_language_for_path("shader.wgsl").compare_to("wgsl") == 0);
	assert(lsp_language_for_path("shader.slang").compare_to("slang") == 0);
	assert(lsp_language_for_path("shader.metal").compare_to("metal") == 0);
	assert(lsp_language_for_path("notes.txt").len == 0);
	assert(lsp_language_for_path("Makefile").len == 0);
	assert(lsp_language_for_path("dir.with.dots/file").len == 0);
}

fn void test_lsp_default_commands()
{
	assert(lsp_default_command("c3").compare_to("c3lsp") == 0);
	assert(lsp_default_command("c").compare_to("clangd") == 0);
	assert(lsp_default_command("cpp").compare_to("clangd") == 0);
	assert(lsp_default_command("python").compare_to("pyright-langserver --stdio") == 0);
	assert(lsp_default_command("javascript").compare_to("typescript-language-server --stdio") == 0);
	assert(lsp_default_command("typescript").compare_to("typescript-language-server --stdio") == 0);
	assert(lsp_default_command("go").compare_to("gopls") == 0);
	assert(lsp_default_command("rust").compare_to("rust-analyzer") == 0);
	assert(lsp_default_command("zig").compare_to("zls") == 0);
	assert(lsp_default_command("odin").compare_to("ols") == 0);
	assert(lsp_default_command("v").compare_to("v-analyzer") == 0);
	assert(lsp_default_command("nim").compare_to("nimlangserver") == 0);
	assert(lsp_default_command("java").compare_to("jdtls") == 0);
	assert(lsp_default_command("kotlin").compare_to("kotlin-language-server") == 0);
	assert(lsp_default_command("scala").compare_to("metals") == 0);
	assert(lsp_default_command("csharp").compare_to("csharp-ls") == 0);
	assert(lsp_default_command("css").compare_to("vscode-css-language-server --stdio") == 0);
	assert(lsp_default_command("html").compare_to("vscode-html-language-server --stdio") == 0);
	assert(lsp_default_command("lua").compare_to("lua-language-server") == 0);
	assert(lsp_default_command("php").compare_to("intelephense --stdio") == 0);
	assert(lsp_default_command("ruby").compare_to("ruby-lsp") == 0);
	assert(lsp_default_command("r").compare_to("R --no-echo -e \"languageserver::run()\"") == 0);
	assert(lsp_default_command("julia")
		.compare_to(
			"julia --startup-file=no --history-file=no -e \"using LanguageServer; LanguageServer.runserver()\""
		) == 0);
	assert(lsp_default_command("haskell").compare_to("haskell-language-server-wrapper --lsp") == 0);
	assert(lsp_default_command("gleam").compare_to("gleam lsp") == 0);
	assert(lsp_default_command("erlang").compare_to("elp server") == 0);
	assert(lsp_default_command("elixir").compare_to("elixir-ls") == 0);
	assert(lsp_default_command("dart").compare_to("dart language-server --protocol=lsp") == 0);
	assert(lsp_default_command("markdown").compare_to("marksman server") == 0);
	assert(lsp_default_command("glsl").compare_to("glsl_analyzer") == 0);
	assert(lsp_default_command("hlsl").compare_to("shader-language-server --hlsl --stdio") == 0);
	assert(lsp_default_command("wgsl").compare_to("wgsl-analyzer") == 0);
	assert(lsp_default_command("slang").compare_to("slangd") == 0);
	assert(lsp_default_command("metal").compare_to("metal-analyzer") == 0);
	assert(lsp_default_command("unknown").len == 0);
}

fn void test_did_open_language_id()
{
	@pool()
	{
		Object* params   = lsp_did_open_params(tmem, "file:///proj/a.c3", "c3", 1, "fn int main() {}");
		Object*? doc_opt = params.get("textDocument");
		if (catch err = doc_opt)
		{
			assert(false);
		}
		else
		{
			Object* doc  = doc_opt;
			String? lang = doc.get_string("languageId");
			if (catch lang_excuse = lang)
			{
				assert(false);
			}
			else
			{
				assert(lang.compare_to("c3") == 0);
			}
		}
	};
}
fn void test_split_command()
{
	@pool()
	{
		List{String} out;
		out.init(tmem);

		lsp_split_command(tmem, "c3lsp", &out);
		assert(out.len() == 1 && out[0].compare_to("c3lsp") == 0);
		out.clear();

		lsp_split_command(tmem, "intelephense --stdio", &out);
		assert(out.len() == 2);
		assert(out[0].compare_to("intelephense") == 0 && out[1].compare_to("--stdio") == 0);
		out.clear();

		lsp_split_command(tmem, "R --no-echo -e \"languageserver::run()\"", &out);
		assert(out.len() == 4);
		assert(out[0].compare_to("R") == 0);
		assert(out[3].compare_to("languageserver::run()") == 0);
		out.clear();

		lsp_split_command(tmem, "julia -e 'using LanguageServer; run()'", &out);
		assert(out.len() == 3);
		assert(out[2].compare_to("using LanguageServer; run()") == 0);
		out.clear();

		lsp_split_command(tmem, "sh -c \"echo \\\"hi\\\"\"", &out);
		assert(out.len() == 3);
		assert(out[2].compare_to("echo \"hi\"") == 0);
		out.clear();

		lsp_split_command(tmem, "  a\tb  c  ", &out);
		assert(out.len() == 3);
		assert(out[0].compare_to("a") == 0 && out[2].compare_to("c") == 0);
		out.free();
	};
}
fn void test_extended_capabilities_parse()
{
	@pool()
	{
		String json     = "{\"capabilities\":{\"documentSymbolProvider\":true,\"workspaceSymbolProvider\":true,\"referencesProvider\":true,\"renameProvider\":{\"prepareProvider\":true},\"codeActionProvider\":true,\"signatureHelpProvider\":{\"triggerCharacters\":[\"(\",\",\"]},\"inlayHintProvider\":true,\"semanticTokensProvider\":{\"legend\":{\"tokenTypes\":[\"keyword\",\"type\",\"function\"]}}}}";
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			LspCapabilities caps;
			lsp_capabilities_init(&caps, tmem);
			lsp_parse_capabilities(tmem, parsed, &caps);
			assert(caps.document_symbol);
			assert(caps.workspace_symbol);
			assert(caps.references);
			assert(caps.rename);
			assert(caps.prepare_rename);
			assert(caps.code_action);
			assert(caps.signature_help);
			assert(caps.semantic_tokens);
			assert(caps.inlay_hint);
			assert(caps.semantic_token_types.len() == 3);
			assert(caps.semantic_token_types[1].compare_to("type") == 0);
			lsp_capabilities_free(&caps, tmem);
		}
	};
}

fn void test_workspace_edit_parse()
{
	@pool()
	{
		String json     = "{\"changes\":{\"file:///a%20b.sol\":[{\"range\":{\"start\":{\"line\":1,\"character\":2},\"end\":{\"line\":1,\"character\":5}},\"newText\":\"next\"}]},\"documentChanges\":[{\"textDocument\":{\"uri\":\"file:///c.sol\"},\"edits\":[{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}},\"newText\":\"x\"}]}]}";
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			WorkspaceEdit edit = { };
			assert(lsp_parse_workspace_edit(tmem, parsed, &edit));
			assert(edit.files.len() == 2);
			assert(edit.files[0].path.compare_to("/a b.sol") == 0);
			assert(edit.files[0].edits.len() == 1);
			assert(edit.files[0].edits[0].new_text.compare_to("next") == 0);
			assert(edit.files[1].path.compare_to("/c.sol") == 0);
			lsp_workspace_edit_free(&edit, tmem);
		}
	};
}

fn void test_code_actions_parse()
{
	@pool()
	{
		String json     = "[{\"title\":\"Fix alias\",\"edit\":{\"changes\":{\"file:///a.sol\":[{\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":2}},\"newText\":\"x :=\"}]}}},{\"title\":\"No edit\"}]";
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			List{CodeActionItem} actions;
			actions.init(tmem);
			lsp_parse_code_actions(tmem, parsed, &actions);
			assert(actions.len() == 1);
			assert(actions[0].title.compare_to("Fix alias") == 0);
			assert(actions[0].edit.files.len() == 1);
			lsp_code_action_free(&actions[0], tmem);
			actions.free();
		}
	};
}

fn void test_document_and_workspace_symbols_parse()
{
	@pool()
	{
		String document = "[{\"name\":\"main\",\"detail\":\"() -> ()\",\"kind\":12,\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":2,\"character\":1}},\"selectionRange\":{\"start\":{\"line\":0,\"character\":5},\"end\":{\"line\":0,\"character\":9}}}]";
		Object*? parsed = json::parse(tmem, document);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			List{LspSymbol} symbols;
			symbols.init(tmem);
			lsp_parse_document_symbols(tmem, parsed, "/a.sol", &symbols);
			assert(symbols.len() == 1);
			assert(symbols[0].name.compare_to("main") == 0);
			assert(symbols[0].path.compare_to("/a.sol") == 0);
			assert(symbols[0].line == 0 && symbols[0].character == 5);
			lsp_symbols_free(&symbols, tmem);
		}

		String workspace          = "[{\"name\":\"add\",\"kind\":12,\"location\":{\"uri\":\"file:///b.sol\",\"range\":{\"start\":{\"line\":3,\"character\":4},\"end\":{\"line\":3,\"character\":7}}}}]";
		Object*? workspace_parsed = json::parse(tmem, workspace);
		if (catch workspace_excuse = workspace_parsed)
		{
			assert(false);
		}
		else
		{
			List{LspSymbol} symbols;
			symbols.init(tmem);
			lsp_parse_workspace_symbols(tmem, workspace_parsed, &symbols);
			assert(symbols.len() == 1);
			assert(symbols[0].path.compare_to("/b.sol") == 0);
			assert(symbols[0].line == 3 && symbols[0].character == 4);
			lsp_symbols_free(&symbols, tmem);
		}
	};
}

fn void test_rename_and_signature_parsing()
{
	@pool()
	{
		Object*? rename = json::parse(
			tmem,
			"{\"range\":{\"start\":{\"line\":0,\"character\":1},\"end\":{\"line\":0,\"character\":4}},\"placeholder\":\"old\"}"
		);
		if (catch err = rename)
		{
			assert(false);
		}
		else
		{
			String placeholder = "";
			assert(lsp_parse_prepare_rename(tmem, rename, &placeholder));
			assert(placeholder.compare_to("old") == 0);
			placeholder.free(tmem);
		}

		Object*? signature = json::parse(
			tmem,
			"{\"signatures\":[{\"label\":\"fn (a: i32, b: i32) -> i32\"},{\"label\":\"other\"}],\"activeSignature\":0,\"activeParameter\":1}"
		);
		if (catch signature_excuse = signature)
		{
			assert(false);
		}
		else
		{
			String text = "";
			lsp_parse_signature_help(tmem, signature, &text);
			assert(text.compare_to("fn (a: i32, b: i32) -> i32") == 0);
			text.free(tmem);
		}
	};
}

fn void test_semantic_tokens_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(tmem, "{\"data\":[0,0,7,0,0,0,8,4,2,0,1,0,6,3,0]}");
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			List{SemanticToken} tokens;
			tokens.init(tmem);
			lsp_parse_semantic_tokens(tmem, parsed, &tokens);
			assert(tokens.len() == 3);
			assert(tokens[0].line == 0 && tokens[0].character == 0 && tokens[0].length == 7);
			assert(tokens[1].line == 0 && tokens[1].character == 8 && tokens[1].token_type == 2);
			assert(tokens[2].line == 1 && tokens[2].character == 0 && tokens[2].token_type == 3);
			tokens.free();
		}
	};
}