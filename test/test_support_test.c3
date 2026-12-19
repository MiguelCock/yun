module yun::test_support_test @test;

import raylib6::rl;
import std::io::path;
import yun::canvas;
import yun::console;
import yun::editor;
import yun::git;
import yun::image;
import yun::imports;
import yun::lsp;
import yun::minimap;
import yun::mods;
import yun::notify;
import yun::project;
import yun::search;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::topbar;
import yun::ui;

fn void test_temp_dir_unique_and_cleanup()
{
	@pool()
	{
		Path? base_opt = path::temp_directory(tmem);
		if (catch err = base_opt) assert(false, "temp base missing");
		Path base                   = base_opt;
		test_support::TempDir first = test_support::temp_dir(tmem, "support");
		defer test_support::temp_dir_cleanup(&first);
		test_support::TempDir second = test_support::temp_dir(tmem, "support");
		defer test_support::temp_dir_cleanup(&second);
		assert(first.active && second.active);
		assert(((String)first.path).compare_to((String)second.path) != 0);
		assert(((String)first.path).starts_with((String)base));
		assert(!((String)first.path).contains("/tmp/opencode"));
		assert(((String)first.path).contains("support"));
		assert(path::is_dir(first.path));
		assert(path::is_dir(second.path));

		Path file = first.write_text(tmem, "nested/file.txt", "payload");
		assert(path::is_file(file));
		char[] read = test_support::read_file(tmem, file);
		assert(((String)read).compare_to("payload") == 0);

		String removed = ((String)first.path).copy(tmem);
		test_support::temp_dir_cleanup(&first);
		assert(!path::exists((Path)removed));
		assert(!first.active);
		assert(first.path.len == 0);
		test_support::temp_dir_cleanup(&first);
	};
}

fn void test_temp_dir_child_and_make_dir()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "support-child");
		defer test_support::temp_dir_cleanup(&dir);
		Path child = dir.child(tmem, "a/b.txt");
		assert(((String)child).starts_with((String)dir.path));
		Path made = dir.make_dir(tmem, "deep/er");
		assert(path::is_dir(made));
		Path again = dir.make_dir(tmem, "deep/er");
		assert(path::is_dir(again));
		Path written = dir.write_text(tmem, "deep/er/x.c3", "module x;\n");
		assert(path::is_file(written));
	};
}

fn void test_check_and_process_helpers()
{
	test_support::require(true, "no failure expected");
	String[] git_probe = { "git", "--version" };
	assert(test_support::command_ok(git_probe));
	String[] missing = { "yun-definitely-missing-tool", "--version" };
	assert(!test_support::command_ok(missing));
	test_support::require_tool("git");
}

fn void test_small_image_fixtures()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "support-image");
		defer test_support::temp_dir_cleanup(&dir);
		Path png = dir.write_small_png(tmem);
		Path jpg = dir.write_small_jpeg(tmem);
		assert(path::is_file(png));
		assert(path::is_file(jpg));

		image::DecodedImage? png_loaded = image::load_still((String)png);
		if (catch err = png_loaded) assert(false, "small PNG fixture did not decode");
		image::DecodedImage png_image = png_loaded;
		assert(png_image.image.width == 2 && png_image.image.height == 2);
		assert(!png_image.fallback);
		png_image.free();

		image::DecodedImage? jpg_loaded = image::load_still((String)jpg);
		if (catch err = jpg_loaded) assert(false, "small JPEG fixture did not decode");
		image::DecodedImage jpg_image = jpg_loaded;
		assert(jpg_image.image.width == 2 && jpg_image.image.height == 2);
		assert(jpg_image.fallback);
		jpg_image.free();
	};
}

fn void test_project_fixture()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "support-project");
		defer test_support::temp_dir_cleanup(&dir);
		project::Project p;
		test_support::init_project(&p, mem, dir.path);
		defer p.destroy();
		int main_index = test_support::project_add_file(&p, &dir, "src/main.c3", "module app;\n");
		int test_index = test_support::project_add_file(&p, &dir, "test/main_test.c3", "module app @test;\n");
		assert(main_index == 0 && test_index == 1);
		assert(p.cards.len() == 2);
		assert(((String)p.root).compare_to((String)dir.path) == 0);
		assert(path::is_file(p.cards[0].path));
		assert(path::is_file(p.cards[1].path));
		assert(p.cards[0].name.compare_to("main.c3") == 0);
	};
}

fn void test_mods_fixture()
{
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "support-mods");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::write_mod(&dir, "hello.lua", "yun.on_startup(function() yun.notify('from mod') end)\n");
		project::Project p;
		test_support::init_project(&p, mem, dir.path);
		defer p.destroy();
		notify::Notifier notifier;
		notifier.init(tmem);
		defer notifier.destroy();
		bool project_open = true;
		mods::Mods registry;
		test_support::init_mods(&registry, &p, &notifier, &project_open);
		defer registry.destroy();
		registry.load_project((String)p.root);
		assert(registry.mods.len() == 1);
		registry.dispatch_startup();
		assert(notifier.items.len() == 1);
		assert(notifier.items[0].text.compare_to("from mod") == 0);
	};
}

fn void test_git_fixture()
{
	test_support::require_tool("git");
	@pool()
	{
		test_support::TempDir dir = test_support::temp_dir(tmem, "support-git");
		defer test_support::temp_dir_cleanup(&dir);
		test_support::git_init_repo(dir.path);
		(void)dir.write_text(tmem, "file.c3", "module test;\n");
		test_support::git_commit_all(dir.path, "init");
		String[] status_args = { "status", "--porcelain" };
		assert(test_support::git_output(tmem, dir.path, status_args).len == 0);
		String[] branch_args = { "branch", "--show-current" };
		assert(test_support::git_output(tmem, dir.path, branch_args).trim().compare_to("main") == 0);
		String[] log_args = { "log", "-1", "--pretty=%s" };
		assert(test_support::git_output(tmem, dir.path, log_args).trim().compare_to("init") == 0);
	};
}

fn void test_reset_ui_theme_topbar()
{
	ui::set_ui_scale(2.0f);
	ui::set_dpi(2.0f, 2.0f);
	ui::set_font((RLFont) { }, 24);
	ui::set_corner_radius(12.0f);
	ui::set_animations(false);
	ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	test_support::reset_ui();
	assert(ui::ui_scale() == 1.0f);
	assert(ui::font_scale() == 1.0f);
	assert(ui::layout_scale() == 1.0f);
	assert(ui::size() == ui::BASE_SIZE);
	assert(ui::corner_radius() == 6.0f);
	assert(ui::animations());
	assert(ui::cursor_requested() == rl::RLMouseCursor.DEFAULT);

	assert(theme::set_by_name("dracula"));
	test_support::reset_theme();
	assert(theme::current_name().compare_to(theme::name(0)) == 0);

	topbar::set_position(topbar::TopBarPosition.LEFT);
	test_support::reset_topbar();
	assert(topbar::position() == topbar::TopBarPosition.TOP);
}

fn void test_reset_settings_and_subsystems()
{
	@pool()
	{
		String[] opts = { "Custom Font" };
		settings::set_font_options(opts);
		assert(settings::setting_options(settings::SettingId.EDITOR_FONT_FAMILY).len == 1);
		test_support::reset_settings();
		assert(settings::setting_options(settings::SettingId.EDITOR_FONT_FAMILY)[0].compare_to("JetBrains Mono") == 0);

		canvas::CanvasSettings cs = canvas::settings();
		cs.grid = false;
		cs.zoom_step = 1.5f;
		canvas::set_settings(cs);
		test_support::reset_canvas();
		assert(canvas::settings().grid);
		assert(canvas::settings().zoom_step == canvas::ZOOM_STEP);

		imports::ImportSettings is = imports::settings();
		is.enabled = false;
		imports::set_draw_on_top(true);
		imports::set_settings(is);
		test_support::reset_imports();
		assert(imports::settings().enabled);
		assert(!imports::draw_on_top());

		editor::EditorSettings es = editor::settings();
		es.vim_mode = true;
		editor::set_font_size(24.0f);
		editor::set_settings(es);
		test_support::reset_editor();
		assert(!editor::settings().vim_mode);
		assert(editor::text_scale() == 1.0f);

		console::ConsoleSettings con = console::settings();
		con.pty = !console::PTY_SUPPORTED;
		console::set_settings(con);
		test_support::reset_console();
		assert(console::settings().pty == console::PTY_SUPPORTED);

		git::GitSettings gs = git::settings();
		gs.debounce_ms = 0;
		gs.auto_refresh = false;
		git::set_settings(gs);
		test_support::reset_git();
		assert(git::settings().debounce_ms == 250);
		assert(git::settings().auto_refresh);

		search::SearchSettings ss = search::settings();
		ss.max_results = 7;
		search::set_settings(ss);
		test_support::reset_search();
		assert(search::settings().max_results == 2000);

		minimap::MinimapSettings ms = minimap::settings();
		ms.enabled = false;
		minimap::set_settings(ms);
		test_support::reset_minimap();
		assert(minimap::settings().enabled);
	};
}

fn void test_reset_skin_lsp_and_all()
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.GLOBAL);
		assert(skin::preset().compare_to("paper") == 0);
		test_support::reset_skin(tmem);
		assert(skin::preset().compare_to("classic") == 0);
		assert(skin::surface(skin::SurfaceId.CARD).image.len == 0);

		lsp::Lsp lsp_state;
		lsp_state.init(tmem, null);
		defer lsp_state.destroy();
		lsp::lsp_set_active(&lsp_state);
		assert(lsp::active_lsp != null);
		test_support::reset_lsp();
		assert(lsp::active_lsp == null);

		test_support::reset_mods();
		theme::set_by_name("dracula");
		ui::set_ui_scale(2.0f);
		topbar::set_position(topbar::TopBarPosition.LEFT);
		skin::set_preset("paper", settings::SettingLayer.GLOBAL);
		test_support::reset_all(tmem);
		assert(theme::current_name().compare_to(theme::name(0)) == 0);
		assert(ui::ui_scale() == 1.0f);
		assert(topbar::position() == topbar::TopBarPosition.TOP);
		assert(skin::preset().compare_to("classic") == 0);
	};
}