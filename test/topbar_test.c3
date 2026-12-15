module yun::topbar @test;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::icons;
import yun::test_support;
import yun::ui;

fn void test_command_icons()
{
	assert(icon_for_command(commands::CommandId.TOGGLE_SCM) == icons::IconKind.GIT);
	assert(icon_for_command(commands::CommandId.TOGGLE_CONSOLE) == icons::IconKind.CONSOLE);
	assert(icon_for_command(commands::CommandId.TOGGLE_CONNECTIONS) == icons::IconKind.CONNECTIONS);
	assert(icon_for_command(commands::CommandId.TOGGLE_SETTINGS) == icons::IconKind.SETTINGS);
}

fn void test_bar_rects()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	Rect top = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	assert(top.x == 0.0f && top.y == 0.0f && top.width == 1000.0f && top.height == TOP_BAR_HEIGHT);

	Rect bottom = bar_rect_for(TopBarPosition.BOTTOM, 1000.0f, 800.0f);
	assert(bottom.y == 800.0f - TOP_BAR_HEIGHT);
	assert(bottom.height == TOP_BAR_HEIGHT);
	Rect left = bar_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	assert(left.x == 0.0f && left.width == VERTICAL_WIDTH);
	Rect right = bar_rect_for(TopBarPosition.RIGHT, 1000.0f, 800.0f);
	assert(right.x == 1000.0f - VERTICAL_WIDTH);
	Rect content = content_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	assert(content.x == VERTICAL_WIDTH && content.width == 1000.0f - VERTICAL_WIDTH);
	Rect bottom_content = content_rect_for(TopBarPosition.BOTTOM, 1000.0f, 800.0f);
	assert(bottom_content.y == 0.0f && bottom_content.height == 800.0f - TOP_BAR_HEIGHT);
	set_position(TopBarPosition.TOP);
}

fn void test_button_rects()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	Rect a = bar.button_rect_for(TopBarPosition.TOP, 0, 1000.0f, 800.0f);
	Rect b = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f);
	assert(a.x == PADDING_X);
	assert(a.y == PADDING_Y);
	assert(a.width == ICON_BUTTON_WIDTH);
	assert(a.height == BUTTON_HEIGHT);
	assert(b.x == a.x + a.width + BUTTON_GAP);
	bar.expand[0] = 1.0f;
	Rect expanded = bar.button_rect_for(TopBarPosition.TOP, 0, 1000.0f, 800.0f);
	assert(expanded.width == BUTTON_WIDTH);
	Rect settings = bar.button_rect_for(TopBarPosition.TOP, commands::bar_command_count() - 1, 1000.0f, 800.0f);
	assert(settings.width == ICON_BUTTON_WIDTH);
	assert(settings.x > b.x);
}

fn void test_vertical_button_rects()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	TopBar bar;
	bar.init();
	Rect first  = bar.button_rect_for(TopBarPosition.LEFT, 0, 1000.0f, 800.0f);
	Rect second = bar.button_rect_for(TopBarPosition.LEFT, 1, 1000.0f, 800.0f);
	assert(first.x == PADDING_X);
	assert(first.y == PADDING_Y);
	assert(first.width == VERTICAL_WIDTH - PADDING_X * 2.0f);
	assert(first.height == BUTTON_HEIGHT);
	assert(second.y == first.y + BUTTON_HEIGHT + BUTTON_GAP);
	Rect right = bar.button_rect_for(TopBarPosition.RIGHT, 0, 1000.0f, 800.0f);
	assert(right.x == 1000.0f - VERTICAL_WIDTH + PADDING_X);
}

fn void test_hit_button()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	Rect save        = bar.button_rect_for(TopBarPosition.TOP, 2, 1000.0f, 800.0f);
	RLVector2 inside = { save.x + 1.0f, save.y + 1.0f };
	assert(bar.hit_button(inside, true, true) == (int)commands::CommandId.SAVE);
	assert(bar.hit_button(inside, true, false) == -1);

	Rect open         = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f);
	RLVector2 open_in = { open.x + 1.0f, open.y + 1.0f };
	assert(bar.hit_button(open_in, false, false) == (int)commands::CommandId.OPEN);
	assert(bar.hit_button({ 0.0f, 0.0f }, true, true) == -1);

	set_position(TopBarPosition.LEFT);
	Rect vertical = bar.button_rect_for(TopBarPosition.LEFT, 2, 1000.0f, 800.0f);
	assert(bar.hit_button({ vertical.x + 1.0f, vertical.y + 1.0f }, true, true) == (int)commands::CommandId.SAVE);
	set_position(TopBarPosition.TOP);
}
fn void test_keyboard_selection()
{
	TopBar bar;
	bar.init();
	// bar commands: NEW_FILE, OPEN, SAVE, TOGGLE_SCM, TOGGLE_CONSOLE, TOGGLE_SETTINGS
	bar.selected = 0;
	bar.clamp_selection(false, false);
	assert(bar.selected == 1); // NEW_FILE disabled -> OPEN

	bar.move_selection(1, false, false);
	assert(bar.selected == 4); // SAVE/search disabled -> TOGGLE_SCM
	assert(bar.activate(false, false) == (int)commands::CommandId.TOGGLE_SCM);

	bar.selected = 0;
	bar.move_selection(1, true, true);
	assert(bar.selected == 1);
	bar.move_selection(-1, true, true);
	assert(bar.selected == 0);
	bar.move_selection(-1, true, true);
	assert(bar.selected == (int)commands::bar_command_count() - 1);

	bar.selected = 2; // SAVE
	assert(bar.activate(true, false) == -1); // disabled without a buffer
	assert(bar.activate(true, true) == (int)commands::CommandId.SAVE);
}
fn void test_next_utf8()
{
	String text = "aé…";
	assert(ui::next_utf8(text, 0) == 1);
	assert(ui::next_utf8(text, 1) == 3);
	assert(ui::next_utf8(text, 3) == 6);
}
fn void test_animated_button_width()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	float collapsed = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f).width;
	bar.expand[1] = 0.5f;
	float halfway = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f).width;
	bar.expand[1] = 1.0f;
	float expanded = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f).width;
	assert(collapsed == ICON_BUTTON_WIDTH);
	assert(halfway > collapsed && halfway < expanded);
	assert(expanded == BUTTON_WIDTH);
}

fn void test_zoom_control_rects()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);
	TopBar bar;
	bar.init();
	Rect out;
	Rect pct;
	Rect in;
	bar.zoom_rects(bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f), &out, &pct, &in);
	assert(out.x < pct.x && pct.x < in.x);
	assert(out.y == pct.y && pct.y == in.y);
	assert(out.width == ZOOM_BUTTON_WIDTH && in.width == ZOOM_BUTTON_WIDTH);
}

fn void test_ease_expand_clamps_and_is_symmetric()
{
	assert(ease_expand(-1.0f) == 0.0f);
	assert(ease_expand(0.0f) == 0.0f);
	assert(ease_expand(0.5f) == 0.5f);
	assert(ease_expand(1.0f) == 1.0f);
	assert(ease_expand(2.0f) == 1.0f);
	assert(math::is_approx(ease_expand(0.25f), 0.15625f, 0.0001f));
	assert(math::is_approx(ease_expand(0.75f), 0.84375f, 0.0001f));
}

fn void test_update_expansion_hover_and_focus_reduced_motion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_animations(false);
	set_position(TopBarPosition.TOP);

	TopBar bar;
	bar.init();
	bar.update_expansion({ 10.0f, 10.0f }, false);
	assert(bar.expand[0] == 1.0f);
	for (usz i = 1; i < commands::bar_command_count(); i++) assert(bar.expand[i] == 0.0f);

	bar.update_expansion({ 500.0f, 500.0f }, false);
	assert(bar.expand[0] == 0.0f);

	bar.selected = 2;
	bar.update_expansion({ 500.0f, 500.0f }, true);
	assert(bar.expand[2] == 1.0f);
	assert(bar.expand[0] == 0.0f);

	bar.selected = 0;
	bar.update_expansion({ 500.0f, 500.0f }, true);
	assert(bar.expand[0] == 1.0f);
	assert(bar.expand[2] == 0.0f);
}

fn void test_update_expansion_vertical_ignores_hover()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_animations(false);
	set_position(TopBarPosition.LEFT);

	TopBar bar;
	bar.init();
	bar.expand[0] = 1.0f;
	bar.expand[1] = 0.0f;
	bar.update_expansion({ 10.0f, 10.0f }, false);
	assert(bar.expand[0] == 0.0f);
	assert(bar.expand[1] == 0.0f);

	bar.selected = 1;
	bar.update_expansion({ 10.0f, 10.0f }, true);
	assert(bar.expand[0] == 0.0f);
	assert(bar.expand[1] == 1.0f);
	set_position(TopBarPosition.TOP);
}

fn void test_update_outside_bar_clears_active()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);

	TopBar bar;
	bar.init();
	bar.active = 4;
	assert(bar.update({ 500.0f, 500.0f }, true, true) == -1);
	assert(bar.active == -1);

	bar.active = 3;
	assert(bar.update({ 10.0f, 10.0f }, true, true) == -1);
}

fn void test_hit_button_skips_disabled_commands()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);

	TopBar bar;
	bar.init();
	Rect new_file = bar.button_rect_for(TopBarPosition.TOP, 0, 1000.0f, 800.0f);
	Rect open     = bar.button_rect_for(TopBarPosition.TOP, 1, 1000.0f, 800.0f);
	Rect save     = bar.button_rect_for(TopBarPosition.TOP, 2, 1000.0f, 800.0f);
	Rect search   = bar.button_rect_for(TopBarPosition.TOP, 3, 1000.0f, 800.0f);

	assert(bar.hit_button({ new_file.x + 1.0f, new_file.y + 1.0f }, false, false) == -1);
	assert(bar.hit_button({ new_file.x + 1.0f, new_file.y + 1.0f }, true, false) == (int)commands::CommandId.NEW_FILE);
	assert(bar.hit_button({ open.x + 1.0f, open.y + 1.0f }, false, false) == (int)commands::CommandId.OPEN);
	assert(bar.hit_button({ save.x + 1.0f, save.y + 1.0f }, true, false) == -1);
	assert(bar.hit_button({ save.x + 1.0f, save.y + 1.0f }, true, true) == (int)commands::CommandId.SAVE);
	assert(bar.hit_button({ search.x + 1.0f, search.y + 1.0f }, false, true) == -1);
	assert(bar.hit_button(
		{ search.x + 1.0f, search.y + 1.0f },
		true,
		true
	) == (int)commands::CommandId.SEARCH_REPLACE_PROJECT);
}

fn void test_icon_only_button_ignores_expansion()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	set_position(TopBarPosition.TOP);

	TopBar bar;
	bar.init();
	usz settings_index = commands::bar_command_count() - 1;
	assert(commands::bar_command(settings_index).id == commands::CommandId.TOGGLE_SETTINGS);
	bar.expand[settings_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, settings_index, 1000.0f, 800.0f).width == ICON_BUTTON_WIDTH);

	set_position(TopBarPosition.LEFT);
	assert(bar.button_rect_for(TopBarPosition.LEFT, 1, 1000.0f, 800.0f).width == VERTICAL_WIDTH - PADDING_X * 2.0f);
	set_position(TopBarPosition.TOP);
}