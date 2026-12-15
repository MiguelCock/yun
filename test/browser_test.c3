module yun::browser @test;

import std::io::path;
import yun::test_support;

fn void test_browser_lists_directories_only()
{
	@pool()
	{
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "browser");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir = tmp.path;
		(void)tmp.make_dir(tmem, "alpha");
		(void)tmp.make_dir(tmem, "beta");
		(void)tmp.write_text(tmem, "note.txt", "x");

		Browser b;
		b.init(tmem);
		defer b.destroy();
		b.open_at((String)dir);
		assert(b.open);
		assert(b.entries.len() == 2);
		assert(b.rows() == 4);
		assert(b.selected == 0);

		b.move_selection(100);
		assert(b.selected == b.rows() - 1);
		b.move_selection(-100);
		assert(b.selected == 0);
	};
}