module yun::image_picker @test;

import std::io::path;
import std::os::env;
import yun::test_support;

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