module yun::ai @test;

import std::collections::object;
import std::core::mem;
import std::encoding::json;
import std::io::path;
import std::thread;
import std::time::clock;
import yun::ai::fake;
import yun::settings;
import yun::test_support;

fn void test_ai_service_acp_fake_attach_stop_cleanup()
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
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "fake-agent --acp", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(!service.acp_initialized && service.acp_client() == null);
		assert(!service.needs_pump());
		assert(service.attach_acp(fake::fake_transport(&transport)));
		assert(service.acp_initialized && service.acp_client() != null);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(transport.written.len() == 1);
		assert(service.needs_pump());
		assert(service.pump(1000) == 0);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":true}}}"
			);
		AiEvent event = { };
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.INITIALIZED);
		event.destroy(mem);
		assert(service.acp_client().status == AcpStatus.READY);
		fake::fake_clear_written(&transport);
		AiRequestRef session = service.acp_create_session();
		assert(session.active());
		assert(transport.written.len() == 1);
		assert(fake::fake_last_written(&transport).contains("session/new"));
		service.acp_client().handle_line("{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-571\"}}");
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.SESSION_READY && event.session_id.compare_to("sess-571") == 0);
		event.destroy(mem);
		fake::fake_clear_written(&transport);
		AiRequestRef prompt = service.acp_prompt("hello");
		assert(prompt.active());
		assert(fake::fake_last_written(&transport).contains("session/prompt"));
		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":31,\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-31\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(!event.permission.rpc_id.is_string && event.permission.rpc_id.number == 31);
		assert(service.respond_permission(event.permission.rpc_id, "allow-once", false));
		event.destroy(mem);
		assert(transport.written.len() == 1);
		assert(!service.respond_permission_number(999, "allow-once", false));
		AcpRpcId unknown_string_id = { .is_string = true, .number = 0, .text = "missing-id" };
		assert(!service.respond_permission(unknown_string_id, "allow-once", false));

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-str-invalid\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-str-1\",\"title\":\"Write\",\"kind\":\"write\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(event.permission.rpc_id.is_string);
		assert(event.permission.rpc_id.text.compare_to("perm-str-invalid") == 0);
		assert(service.respond_permission(event.permission.rpc_id, "not-offered", false));
		@pool()
		{
			Object*? parsed = json::parse(tmem, fake::fake_last_written(&transport), JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
			}
			else
			{
				Object*? id_opt = parsed.get("id");
				if (try id_obj = id_opt)
				{
					assert(id_obj.is_string() && id_obj.s.compare_to("perm-str-invalid") == 0);
				}
				else
				{
					assert(false);
				}
				Object* result  = acp_obj_map(parsed, "result");
				Object* outcome = acp_obj_map(result, "outcome");
				String decision = "";
				assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("cancelled") == 0);
				String option_id = "";
				assert(!acp_obj_string(outcome, "optionId", &option_id));
			}
		};
		event.destroy(mem);

		fake::fake_clear_written(&transport);
		service.acp_client()
			.handle_line(
				"{\"jsonrpc\":\"2.0\",\"id\":\"perm-str-valid\",\"method\":\"session/request_permission\",\"params\":{\"sessionId\":\"sess-571\",\"toolCall\":{\"toolCallId\":\"call-str-2\",\"title\":\"Read\",\"kind\":\"read\"},\"options\":[{\"optionId\":\"allow-once\",\"name\":\"Allow once\",\"kind\":\"allow_once\"}]}}"
			);
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.PERMISSION_REQUEST);
		assert(event.permission != null);
		assert(event.permission.rpc_id.is_string);
		assert(event.permission.rpc_id.text.compare_to("perm-str-valid") == 0);
		assert(service.respond_permission(event.permission.rpc_id, "allow-once", false));
		@pool()
		{
			Object*? parsed = json::parse(tmem, fake::fake_last_written(&transport), JsonFlavor.JSON);
			if (catch err = parsed)
			{
				assert(false);
			}
			else
			{
				Object*? id_opt = parsed.get("id");
				if (try id_obj = id_opt)
				{
					assert(id_obj.is_string() && id_obj.s.compare_to("perm-str-valid") == 0);
				}
				else
				{
					assert(false);
				}
				Object* result   = acp_obj_map(parsed, "result");
				Object* outcome  = acp_obj_map(result, "outcome");
				String decision  = "";
				String option_id = "";
				assert(acp_obj_string(outcome, "outcome", &decision) && decision.compare_to("selected") == 0);
				assert(acp_obj_string(outcome, "optionId", &option_id) && option_id.compare_to("allow-once") == 0);
			}
		};
		event.destroy(mem);
		assert(transport.written.len() == 1);
		service.cancel_acp();
		assert(service.needs_pump());
		fake::fake_clear_written(&transport);
		AiError restart_error = { };
		assert(service.restart_acp(&restart_error));
		assert(restart_error.kind == AiErrorKind.NONE);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(service.acp_start_attempts == 1);
		assert(fake::fake_last_written(&transport).contains("initialize"));
		restart_error.destroy(mem);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		assert(service.pump(2000) == 0);
		service.destroy();
		assert(!service.initialized);
	};
}

fn void test_ai_service_acp_attached_empty_command_restart()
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
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(service.runtime_config() != null);
		assert(service.runtime_config().agent_command.len == 0);
		assert(service.attach_acp(fake::fake_transport(&transport)));
		assert(service.acp_initialized && service.acp_client() != null);
		assert(service.acp_client().status == AcpStatus.STARTING);
		service.acp_client()
			.handle_line("{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}");
		AiEvent event = { };
		assert(service.take_event(&event));
		assert(event.kind == AiEventKind.INITIALIZED);
		event.destroy(mem);
		assert(service.acp_client().status == AcpStatus.READY);
		fake::fake_clear_written(&transport);
		AiError error = { };
		assert(service.restart_acp(&error));
		assert(error.kind == AiErrorKind.NONE);
		assert(service.acp_client().status == AcpStatus.STARTING);
		assert(service.acp_start_attempts == 1);
		assert(transport.written.len() == 1);
		assert(fake::fake_last_written(&transport).contains("initialize"));
		error.destroy(mem);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		service.destroy();
		assert(!service.initialized);
	};
}

fn void test_ai_service_start_acp_validation_and_process()
{
	@pool()
	{
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT, "custom", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, "yun-missing-agent-571", settings::SettingLayer.GLOBAL);
		AiService missing;
		missing.init(mem);
		defer missing.destroy();
		missing.apply_settings(&s, "/test/workspace");
		AiError error = { };
		assert(!missing.start_acp(&error));
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("not found"));
		assert(!missing.acp_initialized && missing.acp_client() == null);
		assert(missing.acp_start_attempts == 0);
		assert(missing.last_error() != null);
		assert(missing.last_error().kind == AiErrorKind.CONFIG);
		error.destroy(mem);
		missing.destroy();

		$if env::WIN32:
			test_support::skip("ACP service process test uses POSIX sh");
			return;
		$endif
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-service-acp");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}'\n"
			"while IFS= read -r line; do :; done\n";
		Path script_path = tmp.write_text(tmem, "fake_service_acp.sh", script);
		String command   = string::format(tmem, "sh \"%s\"", (String)script_path);
		s.set_string(settings::SettingId.AI_AGENT_COMMAND, command, settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)tmp.path);
		assert(service.enabled());
		assert(!service.acp_initialized);
		assert(!service.needs_pump());
		assert(service.start_acp(&error));
		assert(error.kind == AiErrorKind.NONE);
		assert(service.acp_initialized);
		assert(service.acp_start_attempts == 1);
		assert(service.needs_pump());
		bool initialized = false;
		long started     = (long)(clock::now() / 1_000_000);
		while (!initialized)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)service.pump(now);
			AiEvent event = { };
			while (service.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				event.destroy(mem);
			}
			if (initialized) break;
			assert(now - started < 5000);
			thread::sleep_ms(5);
		}
		assert(service.acp_client().status == AcpStatus.READY);
		service.stop();
		assert(service.acp_client().status == AcpStatus.STOPPED);
		assert(!service.needs_pump());
		service.destroy();
		assert(!service.initialized);
	};
}