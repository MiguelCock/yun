module yun::icons @test;

import raylib6::rl;
import std::math::geometry;
import yun::test_support;
import yun::ui;

fn void test_icon_size_and_box()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	assert(icon_size(16) == 16.0f);
	assert(codicon_name(IconKind.GIT).compare_to("source-control") == 0);
	assert(codicon_name(IconKind.CONSOLE).compare_to("console") == 0);
	assert(codicon_name(IconKind.AI).compare_to("sparkle") == 0);
	assert(IconKind.AI != IconKind.COUNT);

	Rect button = { .x = 10.0f, .y = 10.0f, .width = 100.0f, .height = 40.0f };
	Rect box    = icon_box(button, 16);
	assert(box.x == 52.0f);
	assert(box.y == 22.0f);
	assert(box.width == 16.0f);
	assert(box.height == 16.0f);
}
fn void test_icon_optical_size_and_stroke()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	ui::set_ui_scale(0.85f);
	ui::set_dpi(1.0f, 1.0f);
	float px = icon_size(ui::ICON_BODY);
	assert(px >= 15.0f);
	assert(icon_size(ui::ICON_ACTION) >= 15.0f);
	assert(icon_size(ui::ICON_ACTION) > px);
	assert(icon_size(ui::ICON_INLINE) > 0.0f && icon_size(ui::ICON_INLINE) < px);
	assert(icon_size(ui::ICON_CHEVRON) < icon_size(ui::ICON_INLINE));
	assert(icon_stroke(14.0f) >= 1.5f);
	assert(icon_stroke(20.0f) > icon_stroke(14.0f));
	ui::set_ui_scale(1.0f);
	assert(icon_size(ui::ICON_BODY) == 16.0f);
	assert(icon_size(ui::ICON_ACTION) == 18.0f);
	assert(icon_size(ui::ICON_INLINE) == 14.0f);
	assert(icon_stroke(16.0f) >= 1.5f);
}

fn void test_language_icon_names()
{
	assert(file_icon_theme_name(FileIconTheme.MATERIAL).compare_to("material") == 0);
	assert(file_icon_theme_name(FileIconTheme.VSCODE).compare_to("vscode") == 0);
	assert(file_icon_name(FileIconTheme.MATERIAL, "src/main.c3").compare_to("c3") == 0);
	assert(file_icon_name(FileIconTheme.VSCODE, "src/main.c3").compare_to("file_type_c3") == 0);
	assert(file_icon_name(FileIconTheme.MATERIAL, "src/main.py").compare_to("python") == 0);
	assert(file_icon_name(FileIconTheme.VSCODE, "src/main.py").compare_to("file_type_python") == 0);
	assert(file_icon_name(FileIconTheme.MATERIAL, "unknown.xyz").compare_to("file") == 0);
	assert(file_icon_name(FileIconTheme.VSCODE, "unknown.xyz").compare_to("default_file") == 0);
}
fn void test_folder_icon_names()
{
	assert(folder_icon_name(FileIconTheme.NONE, false).len == 0);
	assert(folder_icon_name(FileIconTheme.MATERIAL, false).compare_to("folder") == 0);
	assert(folder_icon_name(FileIconTheme.MATERIAL, true).compare_to("folder-open") == 0);
	assert(folder_icon_name(FileIconTheme.VSCODE, false).compare_to("default_folder") == 0);
	assert(folder_icon_name(FileIconTheme.VSCODE, true).compare_to("default_folder_opened") == 0);
}