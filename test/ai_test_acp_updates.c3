module yun::ai @test;

import std::collections::object;
import std::encoding::json;
import std::core::mem::alloc;

fn void test_ai_acp_session_update_parse()
{
	@pool()
	{
		Object*? text_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello\"}}}",
			JsonFlavor.JSON
		);
		if (catch err = text_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, text_parsed, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TEXT_DELTA);
			assert(event.session_id.compare_to("s1") == 0);
			assert(event.text.compare_to("hello") == 0);
			event.destroy(tmem);
		}

		Object*? thought = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_thought_chunk\",\"content\":{\"type\":\"text\",\"text\":\"thinking\"}}}",
			JsonFlavor.JSON
		);
		if (try thought_obj = thought)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, thought_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.THOUGHT_DELTA);
			assert(event.text.compare_to("thinking") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? user = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"user_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"question\"}}}",
			JsonFlavor.JSON
		);
		if (try user_obj = user)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, user_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.USER_DELTA);
			assert(event.text.compare_to("question") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? image = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"image\",\"mimeType\":\"image/png\",\"data\":\"AAAA\"}}}",
			JsonFlavor.JSON
		);
		if (try image_obj = image)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, image_obj, &event) == AcpUpdateStatus.IGNORED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? unknown = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"mystery_update\"}}",
			JsonFlavor.JSON
		);
		if (try unknown_obj = unknown)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, unknown_obj, &event) == AcpUpdateStatus.IGNORED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? tool = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"call-1\",\"title\":\"Run tests\",\"kind\":\"execute\",\"status\":\"pending\",\"rawInput\":{\"command\":\"cargo test\"},\"locations\":[{\"path\":\"/workspace/src/lib.rs\"}]}}",
			JsonFlavor.JSON
		);
		if (try tool_obj = tool)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL);
			assert(event.tool_call_id.compare_to("call-1") == 0);
			assert(event.tool_title.compare_to("Run tests") == 0);
			assert(event.tool_kind.compare_to("execute") == 0);
			assert(event.tool_status.compare_to("pending") == 0);
			assert(event.path.compare_to("/workspace/src/lib.rs") == 0);
			assert(event.command.compare_to("cargo test") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? tool_update = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"call-1\",\"status\":\"completed\",\"content\":[{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"done\"}}]}}",
			JsonFlavor.JSON
		);
		if (try tool_update_obj = tool_update)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_update_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL_UPDATE);
			assert(event.tool_status.compare_to("completed") == 0);
			assert(event.text.compare_to("done") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? plan = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Check\",\"priority\":\"high\",\"status\":\"pending\"},{\"content\":\"Finish\",\"priority\":\"low\",\"status\":\"completed\"}]}}",
			JsonFlavor.JSON
		);
		if (try plan_obj = plan)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, plan_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.PLAN);
			assert(event.text.contains("[pending] Check"));
			assert(event.text.contains("[completed] Finish"));
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? usage = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":53000,\"size\":200000,\"cost\":{\"amount\":0.045,\"currency\":\"USD\"}}}",
			JsonFlavor.JSON
		);
		if (try usage_obj = usage)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, usage_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.USAGE);
			assert(event.has_usage);
			assert(event.usage.context_used == 53000);
			assert(event.usage.context_size == 200000);
			assert(event.usage.cost_amount > 0.044 && event.usage.cost_amount < 0.046);
			assert(event.usage.cost_currency.compare_to("USD") == 0);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_session = json::parse(
			tmem,
			"{\"update\":{\"sessionUpdate\":\"agent_message_chunk\"}}",
			JsonFlavor.JSON
		);
		if (try bad_session_obj = bad_session)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_session_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_tool = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call\",\"title\":\"missing id\"}}",
			JsonFlavor.JSON
		);
		if (try bad_tool_obj = bad_tool)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_tool_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}

		Object*? bad_usage = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"usage_update\",\"used\":10}}",
			JsonFlavor.JSON
		);
		if (try bad_usage_obj = bad_usage)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, bad_usage_obj, &event) == AcpUpdateStatus.MALFORMED);
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}
	};
}

fn void test_ai_acp_update_redaction_and_diff_capture()
{
	@pool()
	{
		Object*? text_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"token OPENAI_API_KEY=supersecret111\"}}}",
			JsonFlavor.JSON
		);
		if (catch err = text_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, text_parsed, &event) == AcpUpdateStatus.OK);
			assert(!event.text.contains("supersecret111"));
			assert(event.text.contains("[REDACTED]"));
			event.destroy(tmem);
		}

		Object*? tool_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"call-1\",\"title\":\"Run sk-title111\",\"kind\":\"execute\",\"status\":\"completed\",\"rawInput\":{\"command\":\"echo sk-command222\"},\"locations\":[{\"path\":\"/workspace/sk-path333\"}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/sk-diff444\",\"oldText\":\"OLD sk-old555\",\"newText\":\"NEW OPENAI_API_KEY=new666\"},{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"result sk-result777\"}}]}}",
			JsonFlavor.JSON
		);
		if (catch err = tool_parsed)
		{
			assert(false);
		}
		else
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, tool_parsed, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.TOOL_CALL_UPDATE);
			assert(!event.tool_title.contains("sk-title111"));
			assert(event.tool_title.contains("[REDACTED]"));
			assert(!event.path.contains("sk-path333"));
			assert(event.path.contains("[REDACTED]"));
			assert(!event.command.contains("sk-command222"));
			assert(event.command.contains("[REDACTED]"));
			assert(!event.text.contains("sk-result777"));
			assert(event.text.contains("[REDACTED]"));
			assert(event.has_diff);
			assert(!event.diff_path.contains("sk-diff444"));
			assert(event.diff_path.contains("[REDACTED]"));
			assert(!event.diff_old_text.contains("sk-old555"));
			assert(event.diff_old_text.contains("[REDACTED]"));
			assert(!event.diff_new_text.contains("new666"));
			assert(event.diff_new_text.contains("[REDACTED]"));
			event.destroy(tmem);
		}

		Object*? plan_parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"update\":{\"sessionUpdate\":\"plan\",\"entries\":[{\"content\":\"Use sk-plan888\",\"priority\":\"high\",\"status\":\"pending\"}]}}",
			JsonFlavor.JSON
		);
		if (try plan_obj = plan_parsed)
		{
			AiEvent event = ai_event_make(AiEventKind.NONE);
			assert(acp_parse_session_update(tmem, plan_obj, &event) == AcpUpdateStatus.OK);
			assert(event.kind == AiEventKind.PLAN);
			assert(!event.text.contains("sk-plan888"));
			assert(event.text.contains("[REDACTED]"));
			event.destroy(tmem);
		}
		else
		{
			assert(false);
		}
	};
}

fn void test_ai_acp_permission_parse_redacts_display_fields()
{
	@pool()
	{
		Object*? parsed = json::parse(
			tmem,
			"{\"sessionId\":\"s1\",\"toolCall\":{\"toolCallId\":\"call-1\",\"title\":\"Run sk-ptitle111\",\"kind\":\"execute\",\"name\":\"tool sk-pname222\",\"rawInput\":{\"command\":\"echo sk-pcommand333\"},\"locations\":[{\"path\":\"/workspace/sk-ppath444\"}],\"content\":[{\"type\":\"diff\",\"path\":\"/workspace/sk-pdiff555\",\"oldText\":\"OLD sk-pold666\",\"newText\":\"NEW OPENAI_API_KEY=pnew777\"}]},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow sk-poption888\",\"kind\":\"allow_once\"}]}",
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
				assert(request.classification == AcpPermissionKind.EXECUTE_COMMAND);
				assert(!request.title.contains("sk-ptitle111"));
				assert(request.title.contains("[REDACTED]"));
				assert(!request.tool_name.contains("sk-pname222"));
				assert(request.tool_name.contains("[REDACTED]"));
				assert(!request.command.contains("sk-pcommand333"));
				assert(request.command.contains("[REDACTED]"));
				assert(!request.path.contains("sk-ppath444"));
				assert(request.path.contains("[REDACTED]"));
				assert(!request.diff_path.contains("sk-pdiff555"));
				assert(request.diff_path.contains("[REDACTED]"));
				assert(!request.diff_old_text.contains("sk-pold666"));
				assert(request.diff_old_text.contains("[REDACTED]"));
				assert(!request.diff_new_text.contains("pnew777"));
				assert(request.diff_new_text.contains("[REDACTED]"));
				assert(request.locations.len() == 1);
				assert(!request.locations[0].path.contains("sk-ppath444"));
				assert(request.options.len() == 1);
				assert(request.options[0].option_id.compare_to("allow-once") == 0);
				assert(!request.options[0].name.contains("sk-poption888"));
				assert(request.options[0].name.contains("[REDACTED]"));
				acp_permission_destroy(request);
			}
		}
	};
}