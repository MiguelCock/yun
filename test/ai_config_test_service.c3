module yun::ai @test;

import std::core::mem;
import yun::ai::http_fake;
import yun::ai::http_helpers;
import yun::settings;

fn void test_ai_service_disabled_lazy_no_work()
{
	AiService service;
	service.init(mem);
	settings::Settings s;
	s.init(mem);
	defer s.destroy();
	defer service.destroy();
	service.apply_settings(&s, "");
	assert(!service.enabled());
	assert(!service.registry_initialized);
	assert(!service.config_loaded);
	assert(!service.http_initialized);
	assert(!service.curl_initialized);
	assert(!service.acp_initialized);
	assert(service.http_requests_started == 0);
	assert(service.acp_start_attempts == 0);
	assert(service.config_resolve_count == 0);
	assert(service.runtime_config() == null);
	assert(service.http_client() == null);
	assert(service.acp_client() == null);
	assert(service.last_error() == null);
	assert(!service.needs_pump());
	assert(service.pump(1000) == 0);
	AiEvent event = { };
	assert(!service.take_event(&event));
	s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
	s.set_string(settings::SettingId.AI_AGENT_COMMAND, "evil-agent", settings::SettingLayer.GLOBAL);
	service.apply_settings(&s, "/tmp/workspace");
	assert(!service.enabled());
	assert(!service.registry_initialized && !service.config_loaded);
	assert(service.pump(2000) == 0);
	AiError error = { };
	assert(!service.start_acp(&error));
	assert(error.kind == AiErrorKind.CONFIG);
	assert(error.message.contains("AI is disabled"));
	error.destroy(mem);
	AiMessage[1] messages;
	messages[0] = ai_message_make(mem, AiRole.USER, "hi");
	defer messages[0].destroy(mem);
	AiContextItem[] context = { };
	AiRequestRef ref        = service.start_http_request(messages[0:1], context, AiCapability.CHAT, 0, 3000, &error);
	assert(!ref.active());
	assert(error.kind == AiErrorKind.CONFIG);
	assert(error.message.contains("AI is disabled"));
	error.destroy(mem);
	assert(service.http_requests_started == 0);
	assert(service.http_client() == null);
	service.cancel();
	service.stop();
	service.destroy();
	assert(!service.initialized);
	service.destroy();
}

fn void test_ai_service_idle_zero_allocations()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator ai_alloc = &tracker;
		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		AiService service;
		service.init(ai_alloc);
		defer service.destroy();
		assert(tracker.total_allocation_count() == 0);
		assert(tracker.allocation_count() == 0);

		service.apply_settings(&s, "");
		assert(!service.enabled());
		assert(!service.needs_pump());
		assert(service.pump(1000) == 0);
		AiEvent event = { };
		assert(!service.take_event(&event));
		service.cancel();
		service.stop();
		assert(tracker.total_allocation_count() == 0);

		s.set_string(settings::SettingId.AI_PROVIDER, "openai", settings::SettingLayer.GLOBAL);
		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/tmp/workspace");
		assert(!service.enabled());
		assert(service.pump(2000) == 0);
		assert(tracker.total_allocation_count() == 0);

		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-idle", settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/tmp/workspace");
		assert(service.enabled());
		assert(service.registry_initialized && service.config_loaded);
		assert(!service.http_initialized && !service.curl_initialized && !service.acp_initialized);
		assert(service.http_client() == null && service.acp_client() == null);
		assert(!service.needs_pump());
		sz allocations = tracker.total_allocation_count();
		assert(allocations > 0);
		for (int i = 0; i < 5; i++)
		{
			service.apply_settings(&s, "/tmp/workspace");
			assert(service.pump((long)(3000 + i)) == 0);
			assert(!service.needs_pump());
			assert(!service.take_event(&event));
		}
		assert(tracker.total_allocation_count() == allocations);
		service.destroy();
		assert(tracker.allocation_count() == 0);
		assert(!service.initialized);
	};
}

fn void test_ai_service_http_fake_request_cancel_cleanup()
{
	@pool()
	{
		FakeHttpTransport transport;
		http_fake::fake_http_init(&transport, mem);
		defer http_fake::fake_http_free(&transport);
		AiService service;
		service.init(mem);
		defer service.destroy();

		settings::Settings s;
		s.init(tmem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test-571", settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_CHAT_MAX_TOKENS, 1024, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 256, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(service.enabled());
		assert(service.registry_initialized && service.config_loaded);
		assert(!service.http_initialized && !service.curl_initialized && !service.acp_initialized);
		assert(service.runtime_config() != null);
		assert(service.runtime_config().chat_max_tokens == 1024);
		assert(!service.needs_pump());
		assert(service.pump(500) == 0);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		assert(service.http_initialized && service.http_custom_transport && !service.curl_initialized);
		assert(service.pump(500) == 0);

		AiMessage[1] messages;
		messages[0] = ai_message_make(mem, AiRole.USER, "Hello");
		defer messages[0].destroy(mem);
		AiContextItem[] context = { };
		String body = "data: {\"choices\":[{\"delta\":{\"content\":\"Hello back\"}}]}\n\n"
			"data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
			"data: [DONE]\n\n";
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, body));
		AiError error    = { };
		AiRequestRef ref = service.start_http_request(messages[0:1], context, AiCapability.CHAT, 0, 1000, &error);
		assert(ref.active());
		assert(error.kind == AiErrorKind.NONE);
		assert(service.http_requests_started == 1);
		assert(transport.start_count == 1);
		assert(transport.last_request.url.compare_to("http://127.0.0.1:11434/v1/chat/completions") == 0);
		assert(transport.last_request.body.contains("\"max_tokens\":1024"));
		assert(http_fake::request_header(&transport.last_request, "authorization").len == 0);
		assert(service.needs_pump());
		assert(service.pump(1000) > 0);
		assert(!service.needs_pump());
		assert(transport.close_count == 1);
		int text_events = 0;
		int done_events = 0;
		AiEvent event   = { };
		while (service.take_event(&event))
		{
			if (event.kind == AiEventKind.TEXT_DELTA && event.text.compare_to("Hello back") == 0) text_events++;
			if (event.kind == AiEventKind.PROMPT_DONE) done_events++;
			event.destroy(mem);
		}
		assert(text_events == 1);
		assert(done_events == 1);
		assert(service.pump(1001) == 0);
		ulong resolves = service.config_resolve_count;
		service.apply_settings(&s, "/test/workspace");
		assert(service.config_resolve_count == resolves);
		assert(service.http_initialized && service.acp_initialized == false);

		AiRequestRef inline_ref = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.INLINE_COMPLETION,
			0,
			2000,
			&error
		);
		assert(!inline_ref.active());
		assert(error.kind == AiErrorKind.CONFIG);
		assert(error.message.contains("inline completion is disabled"));
		error.destroy(mem);
		assert(transport.start_count == 1);

		s.set_bool(settings::SettingId.AI_INLINE_COMPLETION, true, settings::SettingLayer.GLOBAL);
		s.set_int(settings::SettingId.AI_INLINE_MAX_TOKENS, 300, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, "/test/workspace");
		assert(!service.http_initialized && !service.acp_initialized);
		assert(service.set_http_transport(http_fake::fake_http_transport(&transport)));
		http_fake::fake_http_push_chunk(&transport, http_helpers::http_response_sse(tmem, body));
		AiError inline_error = { };
		AiRequestRef inline_ok = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.INLINE_COMPLETION,
			0,
			3000,
			&inline_error
		);
		assert(inline_ok.active());
		assert(inline_error.kind == AiErrorKind.NONE);
		assert(transport.last_request.body.contains("\"max_tokens\":300"));
		assert(service.pump(3000) > 0);
		while (service.take_event(&event)) event.destroy(mem);
		assert(!service.needs_pump());

		AiRequestRef cancel_ref = service.start_http_request(
			messages[0:1],
			context,
			AiCapability.CHAT,
			0,
			4000,
			&inline_error
		);
		assert(cancel_ref.active());
		assert(service.needs_pump());
		service.cancel_http();
		assert(!service.needs_pump());
		bool saw_cancelled = false;
		while (service.take_event(&event))
		{
			if (event.kind == AiEventKind.ERROR && event.error.kind == AiErrorKind.CANCELLED)
			{
				saw_cancelled = true;
			}
			event.destroy(mem);
		}
		assert(saw_cancelled);
		assert(transport.cancel_count >= 1);
		service.stop();
		service.destroy();
		assert(!service.initialized);
	};
}