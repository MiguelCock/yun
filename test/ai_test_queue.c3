module yun::ai @test;

import std::core::mem::alloc;

fn void test_ai_event_queue_bounded_and_cleanup()
{
	AiEventQueue queue;
	queue.init(mem, 2);
	AiEvent first = ai_event_make(AiEventKind.TEXT_DELTA);
	first.text = "one".copy(mem);
	assert(queue.push(first));
	AiEvent second = ai_event_make(AiEventKind.THOUGHT_DELTA);
	second.text = "two".copy(mem);
	assert(queue.push(second));
	AiEvent third = ai_event_make(AiEventKind.TEXT_DELTA);
	third.text = "three".copy(mem);
	assert(!queue.push(third));
	assert(queue.dropped == 1);
	assert(queue.len() == 2);

	AiEvent out;
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.TEXT_DELTA);
	assert(out.text.compare_to("one") == 0);
	out.destroy(mem);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.THOUGHT_DELTA);
	assert(out.text.compare_to("two") == 0);
	out.destroy(mem);
	assert(!queue.pop(&out));

	AiEvent fourth = ai_event_make(AiEventKind.TEXT_DELTA);
	fourth.text = "four".copy(mem);
	assert(queue.push(fourth));
	AiEvent fifth = ai_event_make(AiEventKind.THOUGHT_DELTA);
	fifth.text = "five".copy(mem);
	assert(queue.push(fifth));
	AiEvent terminal = ai_event_make(AiEventKind.ERROR);
	terminal.error.set(mem, AiErrorKind.LIMIT, 0, false, "queue terminal");
	assert(queue.push(terminal));
	assert(queue.dropped == 2);
	assert(queue.len() == 2);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.THOUGHT_DELTA);
	assert(out.text.compare_to("five") == 0);
	out.destroy(mem);
	assert(queue.pop(&out));
	assert(out.kind == AiEventKind.ERROR);
	assert(out.error.kind == AiErrorKind.LIMIT);
	assert(out.error.message.compare_to("queue terminal") == 0);
	out.destroy(mem);
	assert(!queue.pop(&out));
	queue.destroy();
}

fn void test_ai_event_queue_terminal_overflow_stays_bounded_and_frees_evicted()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator tracked = &tracker;
		{
			AiEventQueue queue;
			queue.init(tracked, 1);
			assert(queue.capacity == 1);
			AiEvent first = ai_event_make(AiEventKind.ERROR);
			first.request_id = 1;
			first.error.set(tracked, AiErrorKind.LIMIT, 0, false, "first terminal");
			assert(queue.push(first));
			assert(queue.len() == 1);
			assert(queue.dropped == 0);
			AiEvent second = ai_event_make(AiEventKind.PROMPT_DONE);
			second.request_id = 2;
			second.stop_reason = "stop".copy(tracked);
			assert(queue.push(second));
			assert(queue.len() == 1);
			assert(queue.dropped == 1);
			AiEvent out = { };
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.PROMPT_DONE);
			assert(out.request_id == 2);
			assert(out.stop_reason.compare_to("stop") == 0);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			assert(queue.len() == 0);

			AiEvent third = ai_event_make(AiEventKind.ERROR);
			third.request_id = 3;
			third.error.set(tracked, AiErrorKind.RPC, 0, true, "third terminal");
			assert(queue.push(third));
			AiEvent fourth = ai_event_make(AiEventKind.ERROR);
			fourth.request_id = 4;
			fourth.error.set(tracked, AiErrorKind.LIMIT, 0, false, "newest terminal");
			assert(queue.push(fourth));
			assert(queue.len() == 1);
			assert(queue.dropped == 2);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR);
			assert(out.request_id == 4);
			assert(out.error.message.compare_to("newest terminal") == 0);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			queue.destroy();
		}
		{
			AiEventQueue queue;
			queue.init(tracked, 3);
			for (int i = 0; i < 3; i++)
			{
				AiEvent event = ai_event_make(AiEventKind.ERROR);
				event.request_id = (long)(10 + i);
				String message = string::format(tracked, "terminal %d", i);
				event.error.set(tracked, AiErrorKind.LIMIT, 0, false, message);
				message.free(tracked);
				assert(queue.push(event));
			}
			assert(queue.len() == 3);
			assert(queue.dropped == 0);
			AiEvent fourth = ai_event_make(AiEventKind.ERROR);
			fourth.request_id = 13;
			fourth.error.set(tracked, AiErrorKind.LIMIT, 0, false, "terminal 3");
			assert(queue.push(fourth));
			assert(queue.len() == 3);
			assert(queue.dropped == 1);
			AiEvent done = ai_event_make(AiEventKind.PROMPT_DONE);
			done.request_id = 14;
			assert(queue.push(done));
			assert(queue.len() == 3);
			assert(queue.dropped == 2);
			AiEvent out = { };
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR && out.request_id == 12);
			assert(out.error.message.compare_to("terminal 2") == 0);
			out.destroy(tracked);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.ERROR && out.request_id == 13);
			assert(out.error.message.compare_to("terminal 3") == 0);
			out.destroy(tracked);
			assert(queue.pop(&out));
			assert(out.kind == AiEventKind.PROMPT_DONE && out.request_id == 14);
			out.destroy(tracked);
			assert(!queue.pop(&out));
			queue.destroy();
		}
		assert(tracker.allocation_count() == 0);
	};
}