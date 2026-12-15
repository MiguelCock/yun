module yun::notify @test;

import std::math;
import yun::test_support;

fn void test_init_sets_valid_defaults()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		assert(notifier.ttl == NOTICE_TTL);
		assert(notifier.max_items == MAX_NOTICES);
		assert(notifier.position >= 0 && notifier.position < 4);
		notifier.destroy();
	};
}

fn void test_configure_clamps_invalid_values()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		notifier.configure(0.0f, 0, -1);
		assert(math::is_approx(notifier.ttl, 0.1f, 0.0001f));
		assert(notifier.max_items == 1);
		assert(notifier.position == 2);

		notifier.configure(2.5f, 3, 0);
		assert(notifier.ttl == 2.5f);
		assert(notifier.max_items == 3);
		assert(notifier.position == 0);

		notifier.configure(1.0f, 2, 1);
		assert(notifier.position == 1);
		notifier.configure(1.0f, 2, 3);
		assert(notifier.position == 3);
		notifier.configure(1.0f, 2, 4);
		assert(notifier.position == 2);
	};
}

fn void test_push_copies_text_and_drops_oldest()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		notifier.configure(10.0f, 3, 2);

		@pool()
		{
			String first  = "first";
			String second = "second";
			notifier.push(first);
			notifier.push(second);
		};
		notifier.push("third");
		notifier.push("fourth");

		assert(notifier.items.len() == 3);
		assert(notifier.items[0].text.compare_to("second") == 0);
		assert(notifier.items[1].text.compare_to("third") == 0);
		assert(notifier.items[2].text.compare_to("fourth") == 0);
		assert(notifier.items[2].ttl == 10.0f);
	};
}

fn void test_push_uses_configured_ttl_only_for_new_items()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();

		notifier.configure(2.0f, 5, 0);
		notifier.push("first");
		notifier.configure(5.0f, 5, 0);
		notifier.push("second");
		assert(notifier.items[0].ttl == 2.0f);
		assert(notifier.items[1].ttl == 5.0f);
	};
}

fn void test_update_expires_only_elapsed_items()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		notifier.configure(1.0f, 5, 0);

		notifier.push("short");
		notifier.update(0.4f);
		assert(notifier.items.len() == 1);
		assert(math::is_approx(notifier.items[0].ttl, 0.6f, 0.0001f));

		notifier.push("long");
		assert(notifier.items.len() == 2);
		notifier.update(0.6f);
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.compare_to("long") == 0);
		assert(math::is_approx(notifier.items[0].ttl, 0.4f, 0.0001f));

		notifier.update(0.4f);
		assert(notifier.items.len() == 0);
		notifier.update(1.0f);
		assert(notifier.items.len() == 0);
	};
}

fn void test_repeated_clears_and_reuse_after_empty()
{
	@pool()
	{
		Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		notifier.configure(0.5f, 2, 0);

		notifier.push("a");
		notifier.push("b");
		notifier.push("c");
		assert(notifier.items.len() == 2);
		notifier.update(0.5f);
		assert(notifier.items.len() == 0);
		notifier.push("after");
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.compare_to("after") == 0);
	};
}