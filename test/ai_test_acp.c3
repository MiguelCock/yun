module yun::ai @test;

import std::collections::object;
import std::encoding::json;
import std::core::mem::alloc;

fn void test_ai_acp_frame_roundtrip_and_errors()
{
	@pool()
	{
		String? encoded = acp_frame_encode(tmem, "{\"a\":1}", 100);
		if (catch err = encoded)
		{
			assert(false);
		}
		else
		{
			String frame = encoded;
			assert(frame.compare_to("{\"a\":1}\n") == 0);
			AcpFrame parsed = acp_frame_next(frame.ptr[0:frame.len], 100);
			assert(parsed.status == AcpFrameStatus.OK);
			assert(parsed.body.compare_to("{\"a\":1}") == 0);
			assert(parsed.consumed == frame.len);
			AcpFrame crlf = acp_frame_next("{\"a\":1}\r\n".ptr[0:9], 100);
			assert(crlf.status == AcpFrameStatus.OK);
			assert(crlf.body.compare_to("{\"a\":1}") == 0);
			assert(crlf.consumed == 9);
		}

		String two     = "{\"a\":1}\n{\"b\":2}\n";
		AcpFrame first = acp_frame_next(two.ptr[0:two.len], 100);
		assert(first.status == AcpFrameStatus.OK);
		assert(first.consumed == 8);
		AcpFrame second = acp_frame_next(two.ptr[first.consumed:two.len - first.consumed], 100);
		assert(second.status == AcpFrameStatus.OK);
		assert(second.body.compare_to("{\"b\":2}") == 0);
		assert(second.consumed == 8);

		AcpFrame partial = acp_frame_next("{\"a\"".ptr[0:4], 100);
		assert(partial.status == AcpFrameStatus.NEED_MORE);
		assert(partial.consumed == 0);

		AcpFrame empty = acp_frame_next("\n".ptr[0:1], 100);
		assert(empty.status == AcpFrameStatus.MALFORMED);
		assert(empty.consumed == 1);

		char[3] bad      = { '{', (char)0xC3, '\n' };
		AcpFrame invalid = acp_frame_next(bad[0:3], 100);
		assert(invalid.status == AcpFrameStatus.MALFORMED);
		assert(invalid.consumed == 3);

		char[4] overlong        = { (char)0xC0, (char)0xAF, '\n', 0 };
		AcpFrame overlong_frame = acp_frame_next(overlong[0:3], 100);
		assert(overlong_frame.status == AcpFrameStatus.MALFORMED);

		AcpFrame too_long = acp_frame_next("12345\n".ptr[0:6], 4);
		assert(too_long.status == AcpFrameStatus.TOO_LARGE);
		assert(too_long.consumed == 6);
		AcpFrame too_long_partial = acp_frame_next("123456789".ptr[0:9], 4);
		assert(too_long_partial.status == AcpFrameStatus.TOO_LARGE);
		assert(too_long_partial.consumed == 0);
		assert(acp_discard_until_newline("abc\ndef".ptr[0:7]) == 4);
		assert(acp_discard_until_newline("abcdef".ptr[0:6]) == 0);

		assert(acp_valid_utf8("héllo 😀".ptr[0:"héllo 😀".len]));
		assert(!acp_valid_utf8(bad[0:2]));
		char[3] surrogate = { (char)0xED, (char)0xA0, (char)0x80 };
		assert(!acp_valid_utf8(surrogate[0:3]));
		char[4] too_high = { (char)0xF4, (char)0x90, (char)0x80, (char)0x80 };
		assert(!acp_valid_utf8(too_high[0:4]));

		String? too_big      = acp_frame_encode(tmem, "{\"a\":1}", 3);
		bool too_big_faulted = false;
		if (catch err = too_big) too_big_faulted = true;
		assert(too_big_faulted);
		String? newline      = acp_frame_encode(tmem, "a\nb", 100);
		bool newline_faulted = false;
		if (catch err = newline) newline_faulted = true;
		assert(newline_faulted);
	};
}

fn void test_ai_acp_protocol_builders()
{
	@pool()
	{
		Object* init = acp_initialize_params(tmem);
		assert(init.is_map());
		long version = 0;
		assert(acp_obj_long(init, "protocolVersion", &version));
		assert(version == ACP_PROTOCOL_VERSION);
		Object* caps = acp_obj_map(init, "clientCapabilities");
		assert(caps != null);
		bool flag = true;
		assert(acp_obj_bool(caps, "terminal", &flag));
		assert(!flag);
		Object* fs = acp_obj_map(caps, "fs");
		assert(fs != null);
		bool read_flag  = true;
		bool write_flag = true;
		assert(acp_obj_bool(fs, "readTextFile", &read_flag));
		assert(acp_obj_bool(fs, "writeTextFile", &write_flag));
		assert(!read_flag && !write_flag);
		Object* info = acp_obj_map(init, "clientInfo");
		assert(info != null);
		String client_name    = "";
		String client_version = "";
		assert(acp_obj_string(info, "name", &client_name));
		assert(client_name.compare_to("Yun") == 0);
		assert(acp_obj_string(info, "version", &client_version));
		assert(client_version.len > 0);

		Object* new_params = acp_new_session_params(tmem, "/workspace");
		String cwd         = "";
		assert(acp_obj_string(new_params, "cwd", &cwd));
		assert(cwd.compare_to("/workspace") == 0);
		Object* mcp = acp_obj_array(new_params, "mcpServers");
		assert(mcp != null && mcp.get_len() == 0);

		Object* load_params = acp_load_session_params(tmem, "sess-9", "/workspace");
		String session_id   = "";
		assert(acp_obj_string(load_params, "sessionId", &session_id));
		assert(session_id.compare_to("sess-9") == 0);
		assert(acp_obj_string(load_params, "cwd", &cwd));
		assert(cwd.compare_to("/workspace") == 0);
		Object* load_mcp = acp_obj_array(load_params, "mcpServers");
		assert(load_mcp != null && load_mcp.get_len() == 0);

		Object* cancel_params = acp_cancel_params(tmem, "sess-9");
		assert(acp_obj_string(cancel_params, "sessionId", &session_id));
		assert(session_id.compare_to("sess-9") == 0);

		AiContextItem[4] context;
		context[0].init();
		context[1].init();
		context[2].init();
		context[3].init();
		context[0].kind = AiContextKind.FILE;
		context[0].path = "/workspace/a b.c3";
		context[0].content = "file body";
		context[1].kind = AiContextKind.SELECTION;
		context[1].path = "/workspace/a b.c3";
		context[1].content = "selected";
		context[2].kind = AiContextKind.DIAGNOSTICS;
		context[2].content = "diag text";
		context[3].kind = AiContextKind.FILE;
		context[3].path = "/workspace/empty.c3";

		AcpAgentCapabilities agent_caps;
		agent_caps.init();
		agent_caps.prompt_embedded_context = true;
		Object* embedded = acp_prompt_params(tmem, "sess-9", "hello", context[0:2], &agent_caps);
		assert(acp_obj_string(embedded, "sessionId", &session_id));
		Object* prompt = acp_obj_array(embedded, "prompt");
		assert(prompt != null && prompt.get_len() == 3);
		Object* block0 = prompt.get_at(0);
		String type    = "";
		String text    = "";
		assert(acp_obj_string(block0, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(block0, "text", &text) && text.compare_to("hello") == 0);
		Object* block1 = prompt.get_at(1);
		assert(acp_obj_string(block1, "type", &type) && type.compare_to("resource") == 0);
		Object* resource = acp_obj_map(block1, "resource");
		assert(resource != null);
		String uri = "";
		assert(acp_obj_string(resource, "uri", &uri));
		assert(uri.contains("file:///workspace/a%20b.c3"));
		assert(acp_obj_string(resource, "text", &text) && text.compare_to("file body") == 0);
		Object* block2 = prompt.get_at(2);
		assert(acp_obj_string(block2, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(block2, "text", &text) && text.compare_to("selected") == 0);

		agent_caps.prompt_embedded_context = false;
		Object* linked        = acp_prompt_params(tmem, "sess-9", "hello", context[0:4], &agent_caps);
		Object* linked_prompt = acp_obj_array(linked, "prompt");
		assert(linked_prompt != null && linked_prompt.get_len() == 5);
		Object* link_block = linked_prompt.get_at(1);
		assert(acp_obj_string(link_block, "type", &type) && type.compare_to("resource_link") == 0);
		assert(acp_obj_string(link_block, "uri", &uri));
		assert(uri.contains("%20"));
		String name = "";
		assert(acp_obj_string(link_block, "name", &name) && name.compare_to("a b.c3") == 0);
		assert(acp_obj_string(link_block, "uri", &uri));

		Object* selection_block = linked_prompt.get_at(2);
		assert(acp_obj_string(selection_block, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(selection_block, "text", &text) && text.compare_to("selected") == 0);
		Object* diag_block = linked_prompt.get_at(3);
		assert(acp_obj_string(diag_block, "type", &type) && type.compare_to("text") == 0);
		assert(acp_obj_string(diag_block, "text", &text) && text.compare_to("diag text") == 0);
		Object* empty_link = linked_prompt.get_at(4);
		assert(acp_obj_string(empty_link, "type", &type) && type.compare_to("resource_link") == 0);
		assert(acp_obj_string(empty_link, "name", &name) && name.compare_to("empty.c3") == 0);

		AiContextItem[] no_context = { };
		Object* text_only          = acp_prompt_params(tmem, "sess-9", "text", no_context, null);
		Object* text_prompt        = acp_obj_array(text_only, "prompt");
		assert(text_prompt != null && text_prompt.get_len() == 1);
		agent_caps.destroy(tmem);

		String marshal_init = json::marshal(tmem, acp_initialize_params(tmem), JsonIndent.NONE);
		assert(marshal_init.contains("\"protocolVersion\":1"));
	};
}

fn void test_ai_acp_initialize_caps_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true,\"promptCapabilities\":{\"image\":true,\"audio\":true,\"embeddedContext\":true},\"mcpCapabilities\":{\"http\":true,\"sse\":true},\"sessionCapabilities\":{\"resume\":{},\"close\":{},\"list\":{},\"delete\":{}}},\"agentInfo\":{\"name\":\"fake-agent\",\"title\":\"Fake Agent\",\"version\":\"1.2.3\"},\"authMethods\":[{\"id\":\"api\"}]}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(acp_parse_initialize_result(tmem, parsed, &caps));
			assert(caps.protocol_version == 1);
			assert(caps.load_session);
			assert(caps.prompt_image && caps.prompt_audio && caps.prompt_embedded_context);
			assert(caps.mcp_http && caps.mcp_sse);
			assert(caps.session_resume && caps.session_close && caps.session_list && caps.session_delete);
			assert(caps.agent_name.compare_to("fake-agent") == 0);
			assert(caps.agent_title.compare_to("Fake Agent") == 0);
			assert(caps.agent_version.compare_to("1.2.3") == 0);
			assert(caps.auth_method_count == 1);
			assert(caps.has_auth_methods);
			caps.destroy(tmem);
		}

		Object*? empty = json::parse(tmem, "{}", JsonFlavor.JSON);
		if (try empty_obj = empty)
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(!acp_parse_initialize_result(tmem, empty_obj, &caps));
			caps.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? v2 = json::parse(tmem, "{\"protocolVersion\":2}", JsonFlavor.JSON);
		if (try v2_obj = v2)
		{
			AcpAgentCapabilities caps;
			caps.init();
			assert(acp_parse_initialize_result(tmem, v2_obj, &caps));
			assert(caps.protocol_version == 2);
			assert(!caps.load_session);
			caps.destroy(tmem);
		}
		else
		{
			assert(false);
		}
	};
}

fn void test_ai_acp_permission_parse()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"sess-1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Run tests\",\"kind\":\"execute\",\"rawInput\":{\"command\":\"cargo test\"},\"locations\":[{\"path\":\"/workspace/src/lib.rs\",\"line\":12}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/src/lib.rs\",\"oldText\":\"old\",\"newText\":\"new\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"},{\"optionId\":\"reject-once\",\"name\":\"Reject\",\"kind\":\"reject_once\"}]}",
			JsonFlavor.JSON
		);
		if (catch err = parsed)
		{
			assert(false);
		}
		else
		{
			AcpPermissionRequest*? permission_opt = acp_permission_parse(tmem, acp_rpc_id_number(7), parsed);
			if (catch permission_err = permission_opt)
			{
				assert(false);
			}
			else
			{
				AcpPermissionRequest* request = permission_opt;
				assert(request.rpc_id.number == 7);
				assert(!request.rpc_id.is_string);
				assert(request.session_id.compare_to("sess-1") == 0);
				assert(request.tool_call_id.compare_to("call-1") == 0);
				assert(request.title.compare_to("Run tests") == 0);
				assert(request.kind.compare_to("execute") == 0);
				assert(request.path.compare_to("/workspace/src/lib.rs") == 0);
				assert(request.command.compare_to("cargo test") == 0);
				assert(request.classification == AcpPermissionKind.EXECUTE_COMMAND);
				assert(request.has_diff);
				assert(request.diff_path.compare_to("/workspace/src/lib.rs") == 0);
				assert(request.diff_old_text.compare_to("old") == 0);
				assert(request.diff_new_text.compare_to("new") == 0);
				assert(request.locations.len() == 1);
				assert(request.locations[0].line == 12);
				assert(request.options.len() == 2);
				assert(request.options[0].option_id.compare_to("allow-once") == 0);
				assert(request.options[0].kind == AcpPermissionOptionKind.ALLOW_ONCE);
				assert(request.options[1].kind == AcpPermissionOptionKind.REJECT_ONCE);
				acp_permission_destroy(request);
			}
		}

		Object*? write_req = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"c2\",\"title\":\"Write file\",\"rawInput\":{\"path\":\"/workspace/a.c3\"}},\"options\":[]}",
			JsonFlavor.JSON
		);
		if (try write_obj = write_req)
		{
			AcpPermissionRequest*? write_opt = acp_permission_parse(tmem, acp_rpc_id_number(8), write_obj);
			if (catch err = write_opt)
			{
				assert(false);
			}
			else
			{
				AcpPermissionRequest* request = write_opt;
				assert(request.classification == AcpPermissionKind.WRITE_FILE);
				assert(request.path.compare_to("/workspace/a.c3") == 0);
				acp_permission_destroy(request);
			}
		}
		else
		{
			assert(false);
		}

		Object*? malformed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"title\":\"No id\"},\"options\":[]}",
			JsonFlavor.JSON
		);
		if (try malformed_obj = malformed)
		{
			AcpPermissionRequest*? malformed_opt = acp_permission_parse(tmem, acp_rpc_id_number(9), malformed_obj);
			bool faulted                         = false;
			if (catch err = malformed_opt) faulted = true;
			assert(faulted);
		}
		else
		{
			assert(false);
		}

		Object*? no_options = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"c3\"}}",
			JsonFlavor.JSON
		);
		if (try no_options_obj = no_options)
		{
			AcpPermissionRequest*? no_options_opt = acp_permission_parse(tmem, acp_rpc_id_number(10), no_options_obj);
			bool faulted                          = false;
			if (catch err = no_options_opt) faulted = true;
			assert(faulted);
		}
		else
		{
			assert(false);
		}

		Object* id_obj     = object::new_string(tmem, "req-abc");
		AcpRpcId string_id = acp_rpc_id_number(0);
		assert(acp_rpc_id_parse(tmem, id_obj, &string_id));
		assert(string_id.is_string && string_id.text.compare_to("req-abc") == 0);
		AcpRpcId same = acp_rpc_id_number(0);
		same.is_string = true;
		same.text = "req-abc".copy(tmem);
		assert(acp_rpc_id_equals(string_id, same));
		same.clear(tmem);
		string_id.clear(tmem);
	};
}