module yun @test;

import std::core::dstring;
import yun::ai;
import yun::ai::http_fake;
import yun::ai_inline_test_helpers;
import yun::commands;
import yun::settings;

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