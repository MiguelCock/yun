module yun::text @test;

import libc;
import std::io::path;
import std::os::posix;
import yun::test_support;

fn void test_insert_delete_slice()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "hello world");
		assert(t.length() == 11);
		assert(t.slice(0, 5, tmem).compare_to("hello") == 0);
		assert(t.slice(6, 5, tmem).compare_to("world") == 0);

		t.insert(5, ", brave");
		assert(t.slice(0, t.length(), tmem).compare_to("hello, brave world") == 0);

		t.delete(5, 7);
		assert(t.slice(0, t.length(), tmem).compare_to("hello world") == 0);
		t.destroy();
	};
}

fn void test_edit_offsets()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "abc");
		Edit ins = t.insert(1, "XY");
		assert(ins.start_byte == 1 && ins.old_end_byte == 1 && ins.new_end_byte == 3);

		Edit del = t.delete(1, 2);
		assert(del.start_byte == 1 && del.old_end_byte == 3 && del.new_end_byte == 1);
		t.destroy();
	};
}

fn void test_piece_count_bounded()
{
	@pool()
	{
		PieceTable t;
		t.init_empty(tmem);
		for (int i = 0; i < 100; i++)
		{
			t.insert(t.length(), "a");
		}
		assert(t.length() == 100);
		assert(t.pieces.len() <= 2);
		assert(t.char_at(0) == 'a');
		assert(t.char_at(99) == 'a');
		t.destroy();
	};
}

fn void test_line_index()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "one\ntwo\nthree");
		assert(t.line_count() == 3);
		assert(t.line_of(0) == 0);
		assert(t.line_of(4) == 1);
		assert(t.line_of(8) == 2);
		assert(t.offset_of(1, 0) == 4);
		assert(t.offset_of(2, 2) == 10);

		t.insert(3, "\nX");
		assert(t.line_count() == 4);
		assert(t.line_of(4) == 1);
		assert(t.line_of(6) == 2);
		t.destroy();
	};
}

fn void test_utf8_boundaries()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "aé b");
		assert(t.length() == 5);
		assert(t.next_boundary(1) == 3);
		assert(t.prev_boundary(2) == 1);
		assert(t.slice(1, 2, tmem).compare_to("é") == 0);
		t.destroy();
	};
}

fn void test_mmap_file()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "text-mmap");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "text.txt", "line1\nline2");

		PieceTable t;
		assert(t.init_from_file(tmem, (String)f));
		assert(t.length() == 11);
		assert(t.line_count() == 2);
		t.insert(5, "!");
		assert(t.slice(0, t.length(), tmem).compare_to("line1!\nline2") == 0);
		t.destroy();
	};
}
fn void test_save_to_file()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "text-save");
		defer test_support::temp_dir_cleanup(&dir);
		Path f = dir.write_text(tmem, "save.txt", "abc");

		PieceTable t;
		assert(t.init_from_file(tmem, (String)f));
		t.insert(3, "def");
		assert(t.save_to_file((String)f, tmem));
		assert(t.slice(0, t.length(), tmem).compare_to("abcdef") == 0);
		t.destroy();

		PieceTable check;
		assert(check.init_from_file(tmem, (String)f));
		assert(check.slice(0, check.length(), tmem).compare_to("abcdef") == 0);
		check.destroy();
	};
}

fn void test_save_preserves_permissions()
{
	$if env::POSIX:
		@pool()
		{
			test_support::TempDir dir = test_support::temp_dir(tmem, "text-save-perm");
			defer test_support::temp_dir_cleanup(&dir);
			Path f      = dir.write_text(tmem, "perm.txt", "abc");
			String path = (String)f;
			assert(posix::chmod(path.zstr_tcopy(), 0o751) == 0);

			PieceTable t;
			assert(t.init_from_file(tmem, path));
			t.insert(3, "def");
			assert(t.save_to_file(path, tmem));
			t.destroy();

			libc::Stat st;
			assert(libc::stat(path.zstr_tcopy(), &st) == 0);
			assert(((uint)st.st_mode & 0o7777) == 0o751);

			PieceTable check;
			assert(check.init_from_file(tmem, path));
			assert(check.slice(0, check.length(), tmem).compare_to("abcdef") == 0);
			check.destroy();
		};
	$else
		test_support::skip("save permission preservation test requires POSIX");
		return;
	$endif
}

fn void test_save_preserves_symlink_target()
{
	$if env::POSIX:
		@pool()
		{
			test_support::TempDir dir = test_support::temp_dir(tmem, "text-save-symlink");
			defer test_support::temp_dir_cleanup(&dir);
			Path target        = dir.write_text(tmem, "target.txt", "abc");
			String target_path = (String)target;
			assert(posix::chmod(target_path.zstr_tcopy(), 0o640) == 0);
			Path link = dir.child(tmem, "link.txt");
			if (catch err = path::symlink("target.txt", link))
			{
				test_support::fail("test setup: could not create symlink");
				return;
			}
			assert(path::is_link(link));
			String link_path = (String)link;

			PieceTable t;
			assert(t.init_from_file(tmem, link_path));
			t.insert(3, "def");
			assert(t.save_to_file(link_path, tmem));
			t.destroy();

			assert(path::is_link(link));
			String? target_name = path::readlink(tmem, link);
			if (catch err = target_name)
			{
				test_support::fail("test setup: could not read symlink");
				return;
			}
			assert(((String)target_name).compare_to("target.txt") == 0);

			char[] on_disk = test_support::read_file(tmem, target);
			assert(((String)on_disk).compare_to("abcdef") == 0);

			PieceTable check;
			assert(check.init_from_file(tmem, link_path));
			assert(check.slice(0, check.length(), tmem).compare_to("abcdef") == 0);
			check.destroy();

			libc::Stat st;
			assert(libc::stat(target_path.zstr_tcopy(), &st) == 0);
			assert(((uint)st.st_mode & 0o7777) == 0o640);
		};
	$else
		test_support::skip("save symlink target preservation test requires POSIX");
		return;
	$endif
}