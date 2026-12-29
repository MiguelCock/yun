module yun @test;

import std::core::mem;
import yun::ai::http_fake;
import yun::ai_inline_test_helpers;
import yun::card;
import yun::commands;
import yun::settings;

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