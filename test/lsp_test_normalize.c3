module yun::lsp @test;

import std::collections::list;
import std::collections::object;
import std::encoding::json;

fn void test_normalize_hover()
{
	@pool()
	{
		Object*? markup = json::parse(tmem, "{\"contents\":{\"kind\":\"markdown\",\"value\":\"**hi**\"}}");
		if (try obj = markup)
		{
			String? text = lsp_normalize_hover(tmem, obj);
			if (catch err = text)
			{
				assert(false);
			}
			else
			{
				assert(text.compare_to("**hi**") == 0);
			}
		}

		Object*? marked = json::parse(tmem, "{\"contents\":{\"language\":\"c\",\"value\":\"int x;\"}}");
		if (try obj = marked)
		{
			String? text = lsp_normalize_hover(tmem, obj);
			if (catch err = text)
			{
				assert(false);
			}
			else
			{
				assert(text.compare_to("```c\nint x;\n```") == 0);
			}
		}

		Object*? array = json::parse(tmem, "{\"contents\":[\"plain\",\"two\"]}");
		if (try obj = array)
		{
			String? text = lsp_normalize_hover(tmem, obj);
			if (catch err = text)
			{
				assert(false);
			}
			else
			{
				assert(text.compare_to("plain\n\ntwo") == 0);
			}
		}

		Object*? empty = json::parse(tmem, "{\"contents\":null}");
		if (try obj = empty)
		{
			String? text = lsp_normalize_hover(tmem, obj);
			bool faulted = false;
			if (catch err = text) faulted = true;
			assert(faulted);
		}

		// A null hover result (e.g. clangd hovering whitespace) must not crash.
		Object*? null_result = json::parse(tmem, "{\"result\":null}");
		if (try message = null_result)
		{
			Object*? null_result_opt = message.get("result");
			if (catch null_excuse = null_result_opt)
			{
				assert(false);
			}
			else
			{
				String? text = lsp_normalize_hover(tmem, null_result_opt);
				bool faulted = false;
				if (catch null_text_excuse = text) faulted = true;
				assert(faulted);
			}
		}

		// A non-map result (array) must also be treated as no hover.
		Object*? array_result = json::parse(tmem, "{\"result\":[\"x\"]}");
		if (try message = array_result)
		{
			Object*? array_result_opt = message.get("result");
			if (catch array_excuse = array_result_opt)
			{
				assert(false);
			}
			else
			{
				String? text = lsp_normalize_hover(tmem, array_result_opt);
				bool faulted = false;
				if (catch array_text_excuse = text) faulted = true;
				assert(faulted);
			}
		}
	};
}
fn void test_normalize_definition()
{
	@pool()
	{
		List{DefinitionTarget} out;
		out.init(tmem);

		Object*? loc = json::parse(
			tmem,
			"{\"uri\":\"file:///a.c\",\"range\":{\"start\":{\"line\":1,\"character\":2},\"end\":{\"line\":1,\"character\":5}}}"
		);
		if (try obj = loc) lsp_normalize_definition(tmem, obj, &out);
		assert(out.len() == 1);
		assert(out[0].path.compare_to("/a.c") == 0);
		assert(out[0].line == 1 && out[0].character == 2);
		out.clear();

		Object*? arr = json::parse(
			tmem,
			"[{\"uri\":\"file:///a.c\",\"range\":{\"start\":{\"line\":0,\"character\":0},\"end\":{\"line\":0,\"character\":1}}},{\"targetUri\":\"file:///b.c\",\"targetSelectionRange\":{\"start\":{\"line\":3,\"character\":4},\"end\":{\"line\":3,\"character\":5}}}]"
		);
		if (try obj = arr) lsp_normalize_definition(tmem, obj, &out);
		assert(out.len() == 2);
		assert(out[1].path.compare_to("/b.c") == 0);
		assert(out[1].line == 3 && out[1].character == 4);
		out.clear();

		Object*? msg = json::parse(tmem, "{\"result\":null}");
		if (try obj = msg)
		{
			Object*? result_opt = obj.get("result");
			if (catch def_excuse = result_opt)
			{
				assert(false);
			}
			else
			{
				lsp_normalize_definition(tmem, result_opt, &out);
			}
		}
		assert(out.len() == 0);

		out.free();
	};
}
fn void test_normalize_completion()
{
	@pool()
	{
		List{CompletionItem} out;
		out.init(tmem);
		bool incomplete = false;

		Object*? arr = json::parse(
			tmem,
			"[{\"label\":\"foo\",\"kind\":3,\"filterText\":\"fooF\"},{\"label\":\"bar\",\"insertText\":\"bar()\"}]"
		);
		if (try obj = arr) lsp_normalize_completion(tmem, obj, &out, &incomplete);
		assert(out.len() == 2);
		assert(out[0].label.compare_to("foo") == 0);
		assert(out[0].kind == 3);
		assert(out[0].filter_text.compare_to("fooF") == 0);
		assert(out[1].insert_text.compare_to("bar()") == 0);
		assert(!incomplete);
		out.clear();

		Object*? list = json::parse(
			tmem,
			"{\"isIncomplete\":true,\"items\":[{\"label\":\"baz\",\"textEdit\":{\"newText\":\"baz!\",\"range\":{\"start\":{\"line\":0,\"character\":2},\"end\":{\"line\":0,\"character\":5}}}}]}"
		);
		if (try obj = list) lsp_normalize_completion(tmem, obj, &out, &incomplete);
		assert(out.len() == 1);
		assert(out[0].has_text_edit);
		assert(out[0].insert_text.compare_to("baz!") == 0);
		assert(out[0].edit_start_character == 2);
		assert(out[0].edit_end_character == 5);
		assert(incomplete);
		out.free();
	};
}

fn void test_formatting_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"[{\"newText\":\"one\",\"range\":{\"start\":{\"line\":1,\"character\":2},\"end\":{\"line\":1,\"character\":5}}},{\"newText\":\"two\",\"range\":{\"start\":{\"line\":3,\"character\":0},\"end\":{\"line\":4,\"character\":1}}}]"
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			List{FormattingEdit} edits;
			edits.init(tmem);
			lsp_parse_formatting(tmem, parsed, &edits);
			assert(edits.len() == 2);
			assert(edits[0].new_text.compare_to("one") == 0);
			assert(edits[0].start_line == 1 && edits[0].start_character == 2);
			assert(edits[0].end_line == 1 && edits[0].end_character == 5);
			assert(edits[1].new_text.compare_to("two") == 0);
			assert(edits[1].start_line == 3 && edits[1].end_line == 4);
			edits.free();
		}
	};
}