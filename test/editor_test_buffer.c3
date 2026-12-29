module yun::editor @test;

import std::io::file;
import std::io::path;
import yun::card;
import yun::highlight;
import yun::markdown;
import yun::test_support;
import yun::text;

fn void test_ensure_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-ensure");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "x.txt", "hello");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.buffer != null);
		assert(card.buffer.length() == 5);
		assert(line_text(card.buffer, 0, tmem).compare_to("hello") == 0);

		PieceTable* first = card.buffer;
		ensure_buffer(&card, tmem);
		assert(card.buffer == first);
	};
}

fn void test_file_changed()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-changed");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "f.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		stamp_file(&card);
		assert(!card.missing);
		assert(!file_changed(&card));

		(void)dir.write_text(tmem, "f.txt", "abcdef");
		assert(file_changed(&card));

		stamp_file(&card);
		assert(!file_changed(&card));
	};
}

fn void test_reload_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "g.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.buffer.length() == 3);

		usz cursor = card.history.insert(card.buffer, 3, "X", 1.0);
		assert(cursor == 4 && card.buffer.length() == 4);
		card.dirty = true;
		card.cursor = 4;

		assert(reload_buffer(&card, tmem));
		assert(card.buffer.length() == 3);
		assert(line_text(card.buffer, 0, tmem).compare_to("abc") == 0);
		assert(card.history.commands.len() == 0);
		assert(!card.dirty);
		assert(card.cursor == 0);
	};
}

fn void test_reload_buffer_failure_preserves_state()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload-fail");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "r.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		usz cursor = card.history.insert(card.buffer, 3, "X", 1.0);
		assert(cursor == 4);
		card.dirty = true;
		card.cursor = 4;
		card.selection_anchor = 1;
		card.scroll = 12.0f;
		usz history_memory = card.history.memory;

		if (catch err = file::delete((String)f))
		{
			test_support::fail("test setup: could not remove file before reload failure");
			return;
		}
		assert(!reload_buffer(&card, tmem));
		assert(card.buffer.length() == 4);
		assert(line_text(card.buffer, 0, tmem).compare_to("abcX") == 0);
		assert(card.history.commands.len() == 1);
		assert(card.history.memory == history_memory);
		assert(card.dirty);
		assert(card.cursor == 4);
		assert(card.selection_anchor == 1);
		assert(card.scroll == 12.0f);

		(void)dir.write_text(tmem, "r.txt", "new\ntext");
		assert(reload_buffer(&card, tmem));
		assert(card.buffer.length() == 8);
		assert(line_text(card.buffer, 0, tmem).compare_to("new") == 0);
		assert(card.history.commands.len() == 0);
		assert(!card.dirty);
		assert(card.cursor == 0);
		assert(card.selection_anchor == 0);
		assert(card.scroll == 0.0f);
	};
}

fn void test_unload_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-unload");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "h.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.dirty = true;
		assert(!unload_buffer(&card, tmem));
		assert(card.buffer != null);

		card.dirty = false;
		assert(unload_buffer(&card, tmem));
		assert(card.buffer == null && card.history == null);
		assert(card.cursor == 0 && card.scroll == 0.0f);

		ensure_buffer(&card, tmem);
		assert(card.buffer != null);
		assert(line_text(card.buffer, 0, tmem).compare_to("abc") == 0);
	};
}

fn void test_save_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-save");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "s.txt", "one");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.buffer.insert(card.buffer.length(), " two");
		card.dirty = true;
		assert(save_buffer(&card, tmem));
		assert(card.dirty == false);

		PieceTable check;
		assert(check.init_from_file(tmem, (String)f));
		assert(check.slice(0, check.length(), tmem).compare_to("one two") == 0);
		check.destroy();

		FileCard empty;
		assert(!save_buffer(&empty, tmem));
	};
}

fn void test_destroy_buffer()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-destroy");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "d.txt", "abc");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		card.dirty = true;
		assert(card.buffer != null && card.history != null);

		destroy_buffer(&card, tmem);
		assert(card.buffer == null && card.history == null);
		assert(card.dirty == false && card.cursor == 0 && card.scroll == 0.0f);
	};
}

fn void test_reload_buffer_invalidates_caches()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "editor-reload-cache");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "doc.md", "# One\n");

		FileCard card = { .path = (Path)((String)f).copy(tmem) };
		ensure_buffer(&card, tmem);
		assert(card.highlight != null && card.view != null);
		markdown::view_ensure(card.view, card.buffer, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(card.view.doc.blocks.len() == 1);
		assert(card.view.doc.blocks[0].text.compare_to("One") == 0);
		card.highlight.ensure_parsed();
		assert(card.highlight.source.compare_to("# One\n") == 0);

		(void)dir.write_text(tmem, "doc.md", "# Two\n");
		assert(reload_buffer(&card, tmem));
		markdown::view_ensure(card.view, card.buffer, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(card.view.doc.blocks.len() == 1);
		assert(card.view.doc.blocks[0].text.compare_to("Two") == 0);
		card.highlight.ensure_parsed();
		assert(card.highlight.source.compare_to("# Two\n") == 0);

		destroy_buffer(&card, tmem);
	};
}