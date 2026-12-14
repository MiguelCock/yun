module yun::notify @test;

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