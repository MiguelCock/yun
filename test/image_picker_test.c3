module yun::image_picker @test;

import raylib6::rl;
import std::core::mem;
import std::io::path;
import std::math;
import std::os::env;
import yun::test_support;

fn void test_image_filtering()
{
	assert(image_path_supported("photo.png"));
	assert(image_path_supported("photo.PNG"));
	assert(image_path_supported("photo.jpg"));
	assert(image_path_supported("photo.jpeg"));
	assert(image_path_supported("photo.jfif"));
	assert(image_path_supported("anim.gif"));
	assert(image_path_supported("icon.bmp"));
	assert(image_path_supported("/images/deep/folder/photo.png"));
	assert(!image_path_supported("photo.webp"));
	assert(!image_path_supported("notes.txt"));
	assert(!image_path_supported("archive.png.txt"));
	assert(!image_path_supported("noext"));
}

fn void test_image_picker_scan_and_order()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-scan");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.make_dir(tmem, "pics");
		(void)tmp.make_dir(tmem, "alpha");
		(void)tmp.write_text(tmem, "b.png", "x");
		(void)tmp.write_text(tmem, "a.GIF", "x");
		(void)tmp.write_text(tmem, "note.txt", "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		assert(picker.open);
		assert(picker.entries.len() == 5);
		assert(picker.entries[0].parent);
		assert(file_name(picker.entries[1].path).compare_to("alpha") == 0);
		assert(picker.entries[1].dir);
		assert(file_name(picker.entries[2].path).compare_to("pics") == 0);
		assert(picker.entries[2].dir);
		assert(file_name(picker.entries[3].path).compare_to("a.GIF") == 0);
		assert(!picker.entries[3].dir);
		assert(file_name(picker.entries[4].path).compare_to("b.png") == 0);
		assert(!picker.entries[4].dir);
	};
}

fn void test_image_picker_navigation()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-nav");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.make_dir(tmem, "sub");
		(void)tmp.write_text(tmem, "photo.png", "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		assert(picker.selected == 1);
		assert(file_name(picker.selected_path()).compare_to("sub") == 0);

		picker.move_selection(1);
		assert(picker.selected == 2);
		picker.move_selection(100);
		assert(picker.selected == 2);
		picker.move_selection(-100);
		assert(picker.selected == 0);
		assert(picker.selected_parent());
		picker.move_selection(1);
		assert(picker.selected == 1);

		assert(picker.activate_selected() == PickerAction.NONE);
		assert(file_name(picker.dir).compare_to("sub") == 0);
		assert(picker.entries.len() == 1);
		assert(picker.entries[0].parent);
		assert(picker.selected == 0);

		assert(picker.navigate_parent());
		assert(picker.dir.compare_to((String)root) == 0);
		assert(picker.entries.len() == 3);
		assert(file_name(picker.selected_path()).compare_to("sub") == 0);
	};
}

fn void test_image_picker_selection_and_cancel()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-select");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.write_text(tmem, "photo.png", "x");
		Path gif = tmp.write_text(tmem, "anim.gif", "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		picker.select_path((String)gif);
		assert(file_name(picker.selected_path()).compare_to("anim.gif") == 0);
		assert(picker.activate_selected() == PickerAction.SELECTED);
		assert(!picker.open);
		assert(picker.result.compare_to((String)gif) == 0);

		String taken = picker.take_result(tmem);
		assert(taken.compare_to((String)gif) == 0);
		assert(picker.result.len == 0);

		assert(picker.open_at((String)root));
		picker.move_selection(1);
		assert(file_name(picker.selected_path()).compare_to("photo.png") == 0);
		picker.sync_preview(1.0);
		assert(picker.preview.path.len > 0);
		picker.cancel();
		assert(!picker.open);
		assert(picker.result.len == 0);
		assert(picker.preview.path.len == 0 && picker.preview.kind == PreviewKind.EMPTY);
	};
}

fn void test_contain_rect()
{
	Rect area = { .x = 10.0f, .y = 20.0f, .width = 200.0f, .height = 100.0f };
	Rect wide = contain_rect(400, 100, area);
	assert(math::abs(wide.width - 200.0f) < 0.01f);
	assert(math::abs(wide.height - 50.0f) < 0.01f);
	assert(math::abs(wide.x - 10.0f) < 0.01f);
	assert(math::abs(wide.y - 45.0f) < 0.01f);
	Rect tall = contain_rect(100, 400, area);
	assert(math::abs(tall.width - 25.0f) < 0.01f);
	assert(math::abs(tall.height - 100.0f) < 0.01f);
	assert(math::abs(tall.x - 97.5f) < 0.01f);
	assert(math::abs(tall.y - 20.0f) < 0.01f);
}
fn void test_image_picker_preview_state()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-preview");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.make_dir(tmem, "sub");
		Path png = tmp.write_text(tmem, "photo.png", "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		picker.sync_preview(1.0);
		assert(picker.preview.kind == PreviewKind.FOLDER);
		assert(file_name(picker.preview.path).compare_to("sub") == 0);

		picker.select_path((String)png);
		picker.sync_preview(1.0);
		assert(picker.preview.kind == PreviewKind.LOADING);
		assert(math::abs(picker.preview.due - (1.0 + PREVIEW_DELAY)) < 0.0001);

		picker.selected = 0;
		picker.sync_preview(2.0);
		assert(picker.preview.kind == PreviewKind.PARENT);
	};
}

fn void test_update_closed_is_noop()
{
	@pool()
	{
		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		picker.consumed = true;
		assert(picker.update() == PickerAction.NONE);
		assert(picker.consumed);
		assert(!picker.open);
	};
}

fn void test_update_open_without_input_keeps_picker_and_preview()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-update");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		(void)tmp.make_dir(tmem, "sub");
		(void)tmp.write_text(tmem, "photo.png", "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		assert(picker.selected == 1);
		picker.update();
		assert(picker.open);
		assert(!picker.consumed);
		assert(picker.preview.kind == PreviewKind.FOLDER);
		assert(file_name(picker.preview.path).compare_to("sub") == 0);

		picker.selected = 2;
		picker.update();
		assert(picker.open);
		assert(picker.preview.kind == PreviewKind.LOADING);
		assert(file_name(picker.preview.path).compare_to("photo.png") == 0);
	};
}

fn void test_update_preview_marks_failed_without_gpu_load()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-missing-preview");
		defer test_support::temp_dir_cleanup(&tmp);
		Path missing = tmp.child(tmem, "missing-thumbnail.png");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		picker.preview.path = ((String)missing).copy(tmem);
		picker.preview.kind = PreviewKind.LOADING;
		picker.preview.due = 0.0;
		picker.update_preview(1.0);
		assert(picker.preview.kind == PreviewKind.FAILED);
		assert(!picker.preview.texture.is_valid());
	};
}

fn void test_image_picker_scan_does_not_leak_rejected_entries()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-leak");
		defer test_support::temp_dir_cleanup(&tmp);
		for (int i = 0; i < 48; i++)
		{
			(void)tmp.write_text(tmem, string::format(tmem, "skip_%02d.txt", i), "x");
		}
		Path kept = tmp.write_text(tmem, "keep.png", "x");

		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator alloc = &tracker;
		ImagePicker picker;
		picker.init(alloc);
		assert(picker.open_at((String)tmp.path));
		assert(picker.navigate((String)tmp.path));
		assert(picker.navigate((String)tmp.path));
		assert(picker.entries.len() == 2);
		bool found_kept = false;
		for (sz i = 0; i < picker.entries.len(); i++)
		{
			if (picker.entries[i].path.compare_to((String)kept) == 0) found_kept = true;
		}
		assert(found_kept);
		picker.destroy();
		assert(tracker.allocation_count() == 0);
	};
}

fn void test_move_selection_scrolls_long_lists()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-scroll");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		for (int i = 0; i < 20; i++) (void)tmp.write_text(tmem, string::format(tmem, "img_%02d.png", i), "x");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)root));
		assert(picker.entries.len() == 21);
		assert(picker.selected == 1);
		assert(picker.scroll == 0);

		picker.move_selection(VISIBLE_ROWS + 10);
		assert(picker.selected == 20);
		assert(picker.scroll == 5);
		picker.move_selection(-100);
		assert(picker.selected == 0);
		assert(picker.scroll == 0);

		Path last = tmp.child(tmem, "img_19.png");
		picker.select_path((String)last);
		assert(picker.selected == 20);
		assert(picker.scroll == 5);
		picker.select_path((String)tmp.child(tmem, "missing.png"));
		assert(picker.selected == 20);
	};
}

fn void test_empty_entries_selection_guards()
{
	@pool()
	{
		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		picker.open = true;
		picker.entries.clear();
		picker.selected = 0;
		assert(picker.selected_path().len == 0);
		assert(!picker.selected_parent());
		assert(picker.activate_selected() == PickerAction.NONE);
		picker.move_selection(5);
		assert(picker.selected == 0);
		assert(picker.scroll == 0);
		picker.move_selection(-5);
		assert(picker.selected == 0);
		assert(picker.scroll == 0);
	};
}

fn void test_path_parent_roots_and_separators()
{
	String out;
	assert(!path_parent_style("", &out, false));
	assert(!path_parent_style("/", &out, false));
	assert(path_parent_style("/images", &out, false));
	assert(out.compare_to("/") == 0);
	assert(path_parent_style("/tmp/images", &out, false));
	assert(out.compare_to("/tmp") == 0);
	assert(path_parent_style("/tmp/images/", &out, false));
	assert(out.compare_to("/tmp") == 0);
	assert(!path_parent_style("images", &out, false));
	assert(path_parent_style("images/photo.png", &out, false));
	assert(out.compare_to("images") == 0);
	assert(!path_parent_style("images\\photo.png", &out, false));
	assert(path_parent_style("/tmp/a\\b.png", &out, false));
	assert(out.compare_to("/tmp") == 0);
	assert(path_parent_style("images\\photo.png", &out, true));
	assert(out.compare_to("images") == 0);

	assert(!path_parent_style("C:\\", &out, true));
	assert(!path_parent_style("C:/", &out, true));
	assert(!path_parent_style("C:", &out, true));
	assert(!path_parent_style("C:photo.png", &out, true));
	assert(path_parent_style("C:\\photo.png", &out, true));
	assert(out.compare_to("C:\\") == 0);
	assert(path_parent_style("C:/photo.png", &out, true));
	assert(out.compare_to("C:/") == 0);
	assert(path_parent_style("C:\\Users\\me\\project", &out, true));
	assert(out.compare_to("C:\\Users\\me") == 0);
	assert(path_parent_style("C:\\Users\\me\\project\\", &out, true));
	assert(out.compare_to("C:\\Users\\me") == 0);
	assert(path_parent_style("C:/Users/me/project", &out, true));
	assert(out.compare_to("C:/Users/me") == 0);
	assert(path_parent_style("C:/Users/me/project/", &out, true));
	assert(out.compare_to("C:/Users/me") == 0);
	assert(path_parent_style("C:/Users", &out, true));
	assert(out.compare_to("C:/") == 0);

	assert(!path_parent_style("\\", &out, true));
	assert(path_parent_style("\\photo.png", &out, true));
	assert(out.compare_to("\\") == 0);
	assert(path_parent_style("\\pics\\photo.png", &out, true));
	assert(out.compare_to("\\pics") == 0);
	assert(path_parent_style("\\pics", &out, true));
	assert(out.compare_to("\\") == 0);

	assert(!path_parent_style("\\\\server\\share", &out, true));
	assert(!path_parent_style("\\\\server\\share\\", &out, true));
	assert(path_parent_style("\\\\server\\share\\photo.png", &out, true));
	assert(out.compare_to("\\\\server\\share") == 0);
	assert(path_parent_style("\\\\server\\share\\pics\\photo.png", &out, true));
	assert(out.compare_to("\\\\server\\share\\pics") == 0);
	assert(path_parent_style("\\\\server\\share\\pics", &out, true));
	assert(out.compare_to("\\\\server\\share") == 0);

	assert(!path_parent_style("\\\\?\\C:\\", &out, true));
	assert(!path_parent_style("\\\\?\\C:", &out, true));
	assert(path_parent_style("\\\\?\\C:\\photo.png", &out, true));
	assert(out.compare_to("\\\\?\\C:\\") == 0);
	assert(path_parent_style("\\\\?\\C:\\Users\\me", &out, true));
	assert(out.compare_to("\\\\?\\C:\\Users") == 0);
	assert(path_parent_style("\\\\?\\C:\\Users", &out, true));
	assert(out.compare_to("\\\\?\\C:\\") == 0);
	assert(!path_parent_style("\\\\?\\UNC\\server\\share", &out, true));
	assert(!path_parent_style("\\\\?\\UNC\\server\\share\\", &out, true));
	assert(path_parent_style("\\\\?\\UNC\\server\\share\\photo.png", &out, true));
	assert(out.compare_to("\\\\?\\UNC\\server\\share") == 0);
	assert(path_parent_style("\\\\?\\UNC\\server\\share\\pics\\photo.png", &out, true));
	assert(out.compare_to("\\\\?\\UNC\\server\\share\\pics") == 0);
	assert(path_parent_style("\\\\?\\UNC\\server\\share\\pics", &out, true));
	assert(out.compare_to("\\\\?\\UNC\\server\\share") == 0);
}

fn void test_file_name_platform_separators()
{
	assert(file_name_style("/tmp/a\\b.png", false).compare_to("a\\b.png") == 0);
	assert(file_name_style("C:\\dir\\photo.png", true).compare_to("photo.png") == 0);
	assert(file_name_style("C:/dir/photo.png", true).compare_to("photo.png") == 0);
	assert(file_name_style("\\\\?\\C:\\dir\\photo.png", true).compare_to("photo.png") == 0);
	assert(file_name_style("\\\\?\\UNC\\server\\share\\dir\\photo.png", true).compare_to("photo.png") == 0);
	$if !env::WIN32:
		assert(file_name("/tmp/a\\b.png").compare_to("a\\b.png") == 0);
	$endif
}

fn void test_path_join_windows_and_posix()
{
	@pool()
	{
		PathWin? win = path::for_windows(tmem, "C:/Users/me/project/");
		if (catch err = win)
		{
			test_support::fail("windows path normalisation failed");
			return;
		}
		PathWin? win_images = win.append(tmem, "images");
		if (catch err = win_images)
		{
			test_support::fail("windows images join failed");
			return;
		}
		assert(((String)win_images).compare_to("C:\\Users\\me\\project\\images") == 0);

		PathPosix? posix = path::for_posix(tmem, "/home/me/project/");
		if (catch err = posix)
		{
			test_support::fail("posix path normalisation failed");
			return;
		}
		PathPosix? posix_images = posix.append(tmem, "images");
		if (catch err = posix_images)
		{
			test_support::fail("posix images join failed");
			return;
		}
		assert(((String)posix_images).compare_to("/home/me/project/images") == 0);
	};
}

fn void test_image_picker_roots_relative_and_missing_dirs()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "image-picker-roots");
		defer test_support::temp_dir_cleanup(&tmp);
		Path root = tmp.path;
		Path sub  = tmp.make_dir(tmem, "sub");

		ImagePicker picker;
		picker.init(tmem);
		defer picker.destroy();
		assert(picker.open_at((String)sub));
		assert(picker.navigate_parent());
		assert(picker.dir.compare_to((String)root) == 0);

		String trailing = string::format(tmem, "%s/", (String)root);
		assert(picker.navigate(trailing));
		assert(picker.dir.compare_to((String)root) == 0);

		Path missing = tmp.child(tmem, "missing");
		assert(!picker.navigate((String)missing));
		assert(picker.dir.compare_to((String)root) == 0);

		Path? cwd_opt = path::cwd(tmem);
		if (catch err = cwd_opt)
		{
			test_support::fail("test setup: cwd unavailable");
			return;
		}
		Path cwd_path = cwd_opt;
		assert(picker.open_at((String)missing));
		assert(picker.open);
		assert(picker.dir.compare_to((String)cwd_path) == 0);
		picker.cancel();

		assert(picker.open_at(""));
		assert(picker.open);
		assert(picker.dir.compare_to((String)cwd_path) == 0);
		picker.cancel();

		assert(picker.navigate("."));
		assert(picker.dir.compare_to((String)cwd_path) == 0);

		String root_text = "/";
		$if env::WIN32:
			root_text = ((String)cwd_path).len >= 3 ? ((String)cwd_path)[0:3] : "\\";
		$endif
		assert(picker.open_at(root_text));
		assert(picker.dir.compare_to(root_text) == 0);
		for (sz i = 0; i < picker.entries.len(); i++) assert(!picker.entries[i].parent);
		assert(!picker.navigate_parent());
		assert(picker.dir.compare_to(root_text) == 0);
	};
}