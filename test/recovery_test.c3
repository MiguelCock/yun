module yun::recovery @test;

import std::io::path;
import yun::canvas;
import yun::editor;
import yun::project;
import yun::test_support;

fn void test_recovery_roundtrip()
{
	@pool()
	{
		test_support::reset_workspace();
		defer test_support::reset_workspace();
		test_support::reset_canvas();
		defer test_support::reset_canvas();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "recovery");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		Path f   = tmp.write_text(tmem, "a.c3", "fn int main() { return 0; }\n");

		project::Project p;
		test_support::init_project(&p, mem, dir);
		defer p.destroy();
		(void)p.append_card((String)f, { 0.0f, 0.0f });
		editor::restore_buffer(&p.cards[0], "recovered text\n", mem);

		canvas::Canvas canvas;
		canvas.init();
		assert(!available(&p));
		assert(begin(&p));
		assert(journal(&p, &canvas, null));
		assert(available(&p));

		project::Project restored;
		test_support::init_project(&restored, mem, dir);
		defer restored.destroy();
		(void)restored.append_card((String)f, { 0.0f, 0.0f });

		RecoveryResult result;
		assert(restore(&restored, &canvas, null, &result));
		assert(result.restored == 1);
		assert(result.layout);
		assert(restored.cards[0].buffer != null);
		assert(restored.cards[0].buffer.length() == 15);
		assert(restored.cards[0].dirty);
		clear(&restored);
		assert(!available(&restored));
	};
}