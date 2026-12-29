module yun::topbar @test;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::icons;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_command_icons()
{
	assert(icon_for_command(commands::CommandId.TOGGLE_SCM) == icons::IconKind.GIT);
	assert(icon_for_command(commands::CommandId.TOGGLE_CONSOLE) == icons::IconKind.CONSOLE);
	assert(icon_for_command(commands::CommandId.TOGGLE_CONNECTIONS) == icons::IconKind.CONNECTIONS);
	assert(icon_for_command(commands::CommandId.TOGGLE_EXPLORER) == icons::IconKind.EXPLORER);
	assert(icon_for_command(commands::CommandId.TOGGLE_SETTINGS) == icons::IconKind.SETTINGS);
	assert(icon_for_command(commands::CommandId.AI_TOGGLE_PANEL) == icons::IconKind.AI);
	assert(!command_toggled(commands::CommandId.AI_TOGGLE_PANEL, false, false));
	assert(command_toggled(commands::CommandId.AI_TOGGLE_PANEL, true, false));
	assert(!command_toggled(commands::CommandId.TOGGLE_SETTINGS, true, false));
	assert(command_toggled(commands::CommandId.TOGGLE_EXPLORER, false, true));
	assert(!command_toggled(commands::CommandId.TOGGLE_EXPLORER, false, false));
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
	assert(VERTICAL_WIDTH == TOP_BAR_HEIGHT);
	Rect left = bar_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	assert(left.x == 0.0f && left.width == TOP_BAR_HEIGHT);
	Rect right = bar_rect_for(TopBarPosition.RIGHT, 1000.0f, 800.0f);
	assert(right.x == 1000.0f - TOP_BAR_HEIGHT);
	Rect content = content_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	assert(content.x == TOP_BAR_HEIGHT && content.width == 1000.0f - TOP_BAR_HEIGHT);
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
	usz count = commands::bar_command_count();
	assert(count == 11);
	Rect settings = bar.button_rect_for(TopBarPosition.TOP, count - 2, 1000.0f, 800.0f);
	assert(settings.width == ICON_BUTTON_WIDTH);
	assert(settings.x > b.x);
	Rect agents = bar.button_rect_for(TopBarPosition.TOP, count - 1, 1000.0f, 800.0f);
	assert(agents.width == ICON_BUTTON_WIDTH);
	assert(agents.x == settings.x + settings.width + BUTTON_GAP);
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
	usz agents_index  = commands::bar_command_count() - 1;
	Rect agents_left  = bar.button_rect_for(TopBarPosition.LEFT, agents_index, 1000.0f, 800.0f);
	Rect agents_right = bar.button_rect_for(TopBarPosition.RIGHT, agents_index, 1000.0f, 800.0f);
	assert(agents_left.width > 0.0f && agents_left.height == BUTTON_HEIGHT);
	assert(agents_left.y >= second.y + BUTTON_HEIGHT + BUTTON_GAP);
	assert(agents_left.width == VERTICAL_WIDTH - PADDING_X * 2.0f);
	assert(agents_right.width == agents_left.width && agents_right.y == agents_left.y);
	assert(agents_right.x == right.x);
}

fn void test_agents_button_layout_hit_and_activate()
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
	usz ai_index = commands::bar_command_count() - 1;
	assert(commands::bar_command(ai_index).id == commands::CommandId.AI_TOGGLE_PANEL);
	Rect bar_top = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	Rect top     = bar.button_rect_for(TopBarPosition.TOP, ai_index, 1000.0f, 800.0f);
	assert(test_support::rect_inside(top, bar_top));
	assert(top.width == ICON_BUTTON_WIDTH && top.height == BUTTON_HEIGHT);
	bar.expand[ai_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, ai_index, 1000.0f, 800.0f).width == BUTTON_WIDTH);
	bar.expand[ai_index] = 0.0f;
	RLVector2 top_point = { top.x + 1.0f, top.y + 1.0f };
	assert(bar.hit_button(top_point, false, false) == (int)commands::CommandId.AI_TOGGLE_PANEL);
	assert(bar.hit_button(top_point, true, true) == (int)commands::CommandId.AI_TOGGLE_PANEL);
	bar.selected = (int)ai_index;
	assert(bar.activate(false, false) == (int)commands::CommandId.AI_TOGGLE_PANEL);

	set_position(TopBarPosition.LEFT);
	Rect bar_left = bar_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	Rect left     = bar.button_rect_for(TopBarPosition.LEFT, ai_index, 1000.0f, 800.0f);
	assert(test_support::rect_inside(left, bar_left));
	assert(left.width == VERTICAL_WIDTH - PADDING_X * 2.0f);
	assert(bar.hit_button({ left.x + 1.0f, left.y + 1.0f }, false, false) == (int)commands::CommandId.AI_TOGGLE_PANEL);
	assert(bar.activate_for(false, false, 1000.0f, 800.0f) == (int)commands::CommandId.AI_TOGGLE_PANEL);

	set_position(TopBarPosition.RIGHT);
	Rect bar_right = bar_rect_for(TopBarPosition.RIGHT, 1000.0f, 800.0f);
	Rect right     = bar.button_rect_for(TopBarPosition.RIGHT, ai_index, 1000.0f, 800.0f);
	assert(test_support::rect_inside(right, bar_right));
	assert(right.x == left.x + 1000.0f - VERTICAL_WIDTH);
	Rect hit_right = bar.button_rect_for(
		TopBarPosition.RIGHT,
		ai_index,
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height()
	);
	assert(test_support::rect_visible(hit_right));
	assert(bar.hit_button(
		{ hit_right.x + 1.0f, hit_right.y + 1.0f },
		true,
		true
	) == (int)commands::CommandId.AI_TOGGLE_PANEL);

	ui::ButtonStyle style = topbar_button_style();
	ui::ControlState toggled = ui::control_state_full(
		top,
		{ 0.0f, 0.0f },
		false,
		true,
		false,
		false,
		command_toggled(commands::CommandId.AI_TOGGLE_PANEL, true, false)
	);
	assert(toggled == ui::ControlState.TOGGLED);
	ui::ControlState normal = ui::control_state_full(
		top,
		{ 0.0f, 0.0f },
		false,
		true,
		false,
		false,
		command_toggled(commands::CommandId.AI_TOGGLE_PANEL, false, false)
	);
	assert(normal == ui::ControlState.NORMAL);
	assert(ui::button_text_color(toggled, style)[0] == style.selected_text[0]);
	assert(ui::button_fill(toggled, style)[0] == style.toggled[0]);
	set_position(TopBarPosition.TOP);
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
fn void test_focus_top_bar_is_explicit_command()
{
	commands::CommandDef focus = commands::command_def(commands::CommandId.FOCUS_TOP_BAR);
	assert(focus.label.compare_to("Focus Top Bar") == 0);
	assert(focus.shortcut.compare_to("F6") == 0);
	assert(focus.contexts == commands::CTX_MOVE);
	assert(!focus.in_top_bar);
	assert(commands::command_from_name("focus_top_bar") == (int)commands::CommandId.FOCUS_TOP_BAR);

	commands::CommandDef cycle = commands::command_def(commands::CommandId.CYCLE_FOCUS);
	assert(cycle.label.compare_to("Grab / Release") == 0);
	assert(cycle.description.contains("grab"));
	assert(cycle.shortcut.compare_to("Tab") == 0);
	assert(cycle.contexts == commands::CTX_MOVE);
	assert(commands::command_from_name("cycle_focus") == (int)commands::CommandId.CYCLE_FOCUS);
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

fn void test_zoom_button_hold_repeats_and_stops()
{
	TopBar bar;
	bar.init();
	bar.zoom_out_hit = { .x = 10.0f, .y = 5.0f, .width = 22.0f, .height = 24.0f };
	bar.zoom_pct_hit = { .x = 34.0f, .y = 5.0f, .width = 44.0f, .height = 24.0f };
	bar.zoom_in_hit = { .x = 80.0f, .y = 5.0f, .width = 22.0f, .height = 24.0f };
	RLVector2 out_point = { 21.0f, 17.0f };
	RLVector2 pct_point = { 56.0f, 17.0f };
	RLVector2 in_point  = { 91.0f, 17.0f };
	RLVector2 away      = { 400.0f, 17.0f };

	assert(bar.zoom_update(in_point, true, true, 5.0) == (int)commands::CommandId.ZOOM_IN);
	assert(bar.zoom_repeat.direction == 1);
	assert(bar.zoom_update(in_point, false, true, 5.29) == -1);
	assert(bar.zoom_update(in_point, false, true, 5.31) == (int)commands::CommandId.ZOOM_IN);
	assert(bar.zoom_update(in_point, false, true, 5.34) == -1);
	assert(bar.zoom_update(in_point, false, true, 5.36) == (int)commands::CommandId.ZOOM_IN);
	assert(bar.zoom_update(in_point, false, false, 5.50) == -1);
	assert(bar.zoom_repeat.direction == 0);
	assert(bar.zoom_update(in_point, false, true, 6.0) == -1);

	assert(bar.zoom_update(out_point, true, true, 7.0) == (int)commands::CommandId.ZOOM_OUT);
	assert(bar.zoom_update(in_point, false, true, 7.31) == -1);
	assert(bar.zoom_repeat.direction == 0);
	assert(bar.zoom_update(in_point, false, true, 7.32) == -1);

	assert(bar.zoom_update(pct_point, true, true, 8.0) == (int)commands::CommandId.ZOOM_RESET);
	assert(bar.zoom_repeat.direction == 0);
	assert(bar.zoom_update(pct_point, false, true, 8.31) == -1);

	assert(bar.zoom_update(out_point, true, true, 9.0) == (int)commands::CommandId.ZOOM_OUT);
	assert(bar.zoom_update(away, true, true, 9.1) == -1);
	assert(bar.zoom_repeat.direction == 0);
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
	assert(bar.update({ 500.0f, 500.0f }, true, true, 0.0) == -1);
	assert(bar.active == -1);

	bar.active = 3;
	assert(bar.update({ 10.0f, 10.0f }, true, true, 0.0) == -1);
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
	usz settings_index = commands::bar_command_count() - 2;
	usz agents_index   = commands::bar_command_count() - 1;
	assert(commands::bar_command(settings_index).id == commands::CommandId.TOGGLE_SETTINGS);
	assert(commands::bar_command(agents_index).id == commands::CommandId.AI_TOGGLE_PANEL);
	bar.expand[settings_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, settings_index, 1000.0f, 800.0f).width == ICON_BUTTON_WIDTH);
	bar.expand[agents_index] = 1.0f;
	assert(bar.button_rect_for(TopBarPosition.TOP, agents_index, 1000.0f, 800.0f).width == BUTTON_WIDTH);

	set_position(TopBarPosition.LEFT);
	assert(bar.button_rect_for(TopBarPosition.LEFT, 1, 1000.0f, 800.0f).width == VERTICAL_WIDTH - PADDING_X * 2.0f);
	set_position(TopBarPosition.TOP);
}

macro void assert_horizontal_layout_valid(layout, bar)
{
	HorizontalStatusLayout _layout = layout;
	Rect _bar                      = bar;
	Rect[9] _rects = {
		_layout.project,
		_layout.mode,
		_layout.folder,
		_layout.selection,
		_layout.counts,
		_layout.lsp,
		_layout.zoom_out,
		_layout.zoom_pct,
		_layout.zoom_in,
	};
	for (usz _i = 0; _i < _rects.len; _i++)
	{
		assert(test_support::rect_inside(_rects[_i], _bar));
		for (usz _j = _i + 1; _j < _rects.len; _j++)
		{
			assert(!test_support::rects_intersect(_rects[_i], _rects[_j]));
		}
	}
}

macro void assert_vertical_layout_valid(layout, bar)
{
	VerticalStatusLayout _layout = layout;
	Rect _bar                    = bar;
	Rect[9] _rects = {
		_layout.project,
		_layout.mode,
		_layout.folder,
		_layout.selection,
		_layout.zoom_out,
		_layout.zoom_pct,
		_layout.zoom_in,
		_layout.lsp,
		_layout.counts,
	};
	for (usz _i = 0; _i < _rects.len; _i++)
	{
		assert(test_support::rect_inside(_rects[_i], _bar));
		if (test_support::rect_visible(_rects[_i]))
		{
			assert(_rects[_i].x >= _bar.x + ui::pxf(PADDING_X) - 0.001f);
			assert(_rects[_i].x + _rects[_i].width <= _bar.x + _bar.width - ui::pxf(PADDING_X) + 0.001f);
		}
		for (usz _j = _i + 1; _j < _rects.len; _j++)
		{
			assert(!test_support::rects_intersect(_rects[_i], _rects[_j]));
		}
	}
	assert(!test_support::rect_visible(_layout.zoom_out) || test_support::rect_inside(_layout.zoom_out, _layout.zoom));
	assert(!test_support::rect_visible(_layout.zoom_pct) || test_support::rect_inside(_layout.zoom_pct, _layout.zoom));
	assert(!test_support::rect_visible(_layout.zoom_in) || test_support::rect_inside(_layout.zoom_in, _layout.zoom));
}

macro HorizontalStatusInput base_horizontal_input(bar)
{
	Rect _bar = bar;
	return {
		.bar = _bar,
		.left_x = 100.0f,
		.project_width = 240.0f,
		.mode_width = 120.0f,
		.folder_width = 140.0f,
		.selection_width = 90.0f,
		.zoom_label_width = 30.0f,
		.lsp_width = 70.0f,
		.counts_width = 50.0f,
		.has_project = true,
		.has_counts = true,
	};
}

macro ZoomLayout vertical_zoom_layout_for(bar, label_width, row_height)
{
	Rect _bar    = bar;
	float _label = label_width;
	float _row_h = row_height;
	VerticalStatusInput _input = {
		.bar = _bar,
		.top_y = _bar.y + ui::pxf(120.0f),
		.row_height = _row_h,
		.project_width = 180.0f,
		.mode_width = 120.0f,
		.folder_width = 160.0f,
		.selection_width = 140.0f,
		.zoom_width = _label,
		.lsp_width = 120.0f,
		.counts_width = 70.0f,
		.has_project = true,
		.has_counts = true,
	};
	VerticalStatusLayout _layout = layout_vertical_status(_input);
	ZoomLayout _zoom = {
		.out = _layout.zoom_out,
		.pct = _layout.zoom_pct,
		.in = _layout.zoom_in,
	};
	return _zoom;
}

fn void test_horizontal_status_hides_when_no_space()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Rect bar                    = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	HorizontalStatusInput input = base_horizontal_input(bar);
	input.left_x = 982.0f;
	HorizontalStatusLayout layout = layout_horizontal_status(input);
	assert(!test_support::rect_visible(layout.project));
	assert(!test_support::rect_visible(layout.mode));
	assert(!test_support::rect_visible(layout.folder));
	assert(!test_support::rect_visible(layout.selection));
	assert(!test_support::rect_visible(layout.counts));
	assert(!test_support::rect_visible(layout.lsp));
	assert(test_support::rect_visible(
		layout.zoom_out
	) && test_support::rect_visible(layout.zoom_pct) && test_support::rect_visible(layout.zoom_in));
	assert_horizontal_layout_valid(layout, bar);

	TopBar topbar;
	topbar.init();
	Rect expanded_bar     = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	float collapsed_start = topbar.status_start() + ui::pxf(12.0f);
	topbar.expand[0] = 1.0f;
	float expanded_start = topbar.status_start() + ui::pxf(12.0f);
	assert(expanded_start > collapsed_start);
	input.left_x = expanded_start;
	layout = layout_horizontal_status(input);
	assert(test_support::rect_visible(layout.project));
	assert(layout.project.x >= expanded_start - 0.001f);
	assert_horizontal_layout_valid(layout, expanded_bar);
}

fn void test_horizontal_status_long_names_order_and_priority()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Rect bar = bar_rect_for(TopBarPosition.TOP, 1280.0f, 800.0f);
	HorizontalStatusInput input = {
		.bar = bar,
		.left_x = 100.0f,
		.project_width = 400.0f,
		.mode_width = 200.0f,
		.folder_width = 300.0f,
		.selection_width = 200.0f,
		.zoom_label_width = 40.0f,
		.lsp_width = 90.0f,
		.counts_width = 55.0f,
		.has_project = true,
		.has_counts = true,
	};
	HorizontalStatusLayout layout = layout_horizontal_status(input);
	assert(test_support::rect_visible(layout.project));
	assert(test_support::rect_visible(layout.mode));
	assert(test_support::rect_visible(layout.folder));
	assert(test_support::rect_visible(layout.selection));
	assert(test_support::rect_visible(layout.counts));
	assert(test_support::rect_visible(layout.lsp));
	assert(layout.project.width < input.project_width);
	assert(layout.mode.width <= input.mode_width);
	assert(layout.folder.width <= input.folder_width);
	assert(layout.selection.width <= input.selection_width);
	assert(layout.project.x < layout.mode.x);
	assert(layout.mode.x < layout.folder.x);
	assert(layout.folder.x < layout.selection.x);
	assert(layout.selection.x < layout.counts.x);
	assert(layout.counts.x < layout.lsp.x);
	assert(layout.lsp.x < layout.zoom_out.x);
	assert(layout.project.x + layout.project.width <= layout.mode.x - ui::pxf(STATUS_GAP) + 0.001f);
	assert(layout.folder.x + layout.folder.width <= layout.selection.x - ui::pxf(STATUS_GAP) + 0.001f);
	assert_horizontal_layout_valid(layout, bar);
}

fn void test_horizontal_status_folder_independent_of_empty_or_long_mode()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Rect bar = bar_rect_for(TopBarPosition.TOP, 420.0f, 800.0f);
	HorizontalStatusInput input = {
		.bar = bar,
		.left_x = 80.0f,
		.project_width = 180.0f,
		.mode_width = 0.0f,
		.folder_width = 160.0f,
		.selection_width = 100.0f,
		.zoom_label_width = 30.0f,
		.lsp_width = 0.0f,
		.counts_width = 0.0f,
		.has_project = true,
		.has_counts = false,
	};
	HorizontalStatusLayout empty_mode = layout_horizontal_status(input);
	assert(test_support::rect_visible(empty_mode.folder));
	assert(test_support::rect_visible(empty_mode.selection));
	assert(empty_mode.folder.x < empty_mode.selection.x);
	assert_horizontal_layout_valid(empty_mode, bar);

	input.mode_width = 900.0f;
	HorizontalStatusLayout long_mode = layout_horizontal_status(input);
	assert(test_support::rect_visible(long_mode.mode));
	assert(test_support::rect_visible(long_mode.folder));
	assert(test_support::rect_visible(long_mode.selection));
	assert(long_mode.folder.width > 0.0f);
	assert(empty_mode.folder.width >= long_mode.folder.width);
	assert(long_mode.folder.x > long_mode.mode.x);
	assert(long_mode.folder.x + long_mode.folder.width <= long_mode.selection.x - ui::pxf(STATUS_GAP) + 0.001f);
	assert_horizontal_layout_valid(long_mode, bar);
}

fn void test_horizontal_status_counts_lsp_and_narrow_bars()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Rect normal = bar_rect_for(TopBarPosition.TOP, 520.0f, 800.0f);
	HorizontalStatusInput input = {
		.bar = normal,
		.left_x = 120.0f,
		.project_width = 260.0f,
		.mode_width = 150.0f,
		.folder_width = 180.0f,
		.selection_width = 120.0f,
		.zoom_label_width = 60.0f,
		.lsp_width = 120.0f,
		.counts_width = 70.0f,
		.has_project = true,
		.has_counts = true,
	};
	HorizontalStatusLayout layout = layout_horizontal_status(input);
	assert(test_support::rect_visible(layout.counts));
	assert(test_support::rect_visible(layout.lsp));
	assert(layout.counts.width <= input.counts_width);
	assert(layout.lsp.width <= input.lsp_width);
	assert(layout.counts.x + layout.counts.width <= layout.lsp.x - ui::pxf(STATUS_GAP) + 0.001f);
	assert(test_support::rect_visible(layout.project));
	assert(test_support::rect_visible(layout.folder));
	assert_horizontal_layout_valid(layout, normal);

	float[8] widths = { 0.0f, 40.0f, 90.0f, 160.0f, 240.0f, 360.0f, 520.0f, 800.0f };
	for (usz i = 0; i < widths.len; i++)
	{
		Rect bar                     = bar_rect_for(TopBarPosition.TOP, widths[i], 800.0f);
		HorizontalStatusInput narrow = base_horizontal_input(bar);
		narrow.left_x = bar.width * 0.35f;
		HorizontalStatusLayout result = layout_horizontal_status(narrow);
		assert_horizontal_layout_valid(result, bar);
	}

	ui::set_ui_scale(2.0f);
	Rect scaled                = bar_rect_for(TopBarPosition.TOP, 640.0f, 900.0f);
	HorizontalStatusInput high = base_horizontal_input(scaled);
	high.left_x = 140.0f;
	HorizontalStatusLayout high_layout = layout_horizontal_status(high);
	assert_horizontal_layout_valid(high_layout, scaled);
}

fn void test_zoom_percent_width_handles_large_labels()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	assert(zoom_pct_width_for(0.0f) == ZOOM_PCT_WIDTH);
	assert(zoom_pct_width_for(20.0f) == ZOOM_PCT_WIDTH);
	float label_width = 60.0f;
	float wide        = zoom_pct_width_for(label_width);
	assert(wide >= label_width + ZOOM_PCT_PADDING * 2.0f);
	assert(wide > ZOOM_PCT_WIDTH);
	Rect bar        = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	ZoomLayout zoom = layout_zoom_controls(bar, label_width);
	assert(zoom.pct.width == wide);
	assert(zoom.out.x < zoom.pct.x && zoom.pct.x < zoom.in.x);
	assert(zoom.out.y == zoom.pct.y && zoom.pct.y == zoom.in.y);
	assert(zoom.pct.width - ZOOM_PCT_PADDING * 2.0f >= label_width);

	HorizontalStatusInput input = base_horizontal_input(bar);
	input.zoom_label_width = label_width;
	HorizontalStatusLayout layout = layout_horizontal_status(input);
	assert(layout.zoom_pct.width == wide);
	assert_horizontal_layout_valid(layout, bar);

	ZoomLayout fallback = layout_zoom_controls(bar, 2000.0f);
	assert(!test_support::rect_visible(fallback.pct));
	assert(test_support::rect_visible(fallback.out) && test_support::rect_visible(fallback.in));
	assert(test_support::rect_inside(fallback.out, bar) && test_support::rect_inside(fallback.in, bar));
	assert(!test_support::rects_intersect(fallback.out, fallback.in));
}

fn void test_status_layout_top_bottom_left_right()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	ui::set_ui_scale(1.0f);
	ui::set_dpi(1.0f, 1.0f);
	Rect top_bar                         = bar_rect_for(TopBarPosition.TOP, 1000.0f, 800.0f);
	Rect bottom_bar                      = bar_rect_for(TopBarPosition.BOTTOM, 1000.0f, 800.0f);
	HorizontalStatusInput top_input      = base_horizontal_input(top_bar);
	HorizontalStatusInput bottom_input   = base_horizontal_input(bottom_bar);
	HorizontalStatusLayout top_layout    = layout_horizontal_status(top_input);
	HorizontalStatusLayout bottom_layout = layout_horizontal_status(bottom_input);
	assert_horizontal_layout_valid(top_layout, top_bar);
	assert_horizontal_layout_valid(bottom_layout, bottom_bar);
	assert(top_layout.project.y >= top_bar.y
		&& top_layout.project.y + top_layout.project.height <= top_bar.y + top_bar.height);
	assert(bottom_layout.project.y >= bottom_bar.y
		&& bottom_layout.project.y + bottom_layout.project.height <= bottom_bar.y + bottom_bar.height);
	assert(top_layout.zoom_out.x == bottom_layout.zoom_out.x);
	assert(bottom_layout.zoom_out.y - top_layout.zoom_out.y == bottom_bar.y - top_bar.y);

	Rect left_bar  = bar_rect_for(TopBarPosition.LEFT, 1000.0f, 800.0f);
	Rect right_bar = bar_rect_for(TopBarPosition.RIGHT, 1000.0f, 800.0f);
	float top_y    = 320.0f;
	VerticalStatusInput vertical = {
		.bar = left_bar,
		.top_y = top_y,
		.row_height = 20.0f,
		.project_width = 500.0f,
		.mode_width = 300.0f,
		.folder_width = 400.0f,
		.selection_width = 350.0f,
		.zoom_width = 120.0f,
		.lsp_width = 280.0f,
		.counts_width = 100.0f,
		.has_project = true,
		.has_counts = true,
	};
	VerticalStatusLayout left_layout = layout_vertical_status(vertical);
	assert_vertical_layout_valid(left_layout, left_bar);
	assert(test_support::rect_visible(left_layout.project));
	assert(test_support::rect_visible(left_layout.mode));
	assert(test_support::rect_visible(left_layout.folder));
	assert(test_support::rect_visible(left_layout.selection));
	assert(test_support::rect_visible(left_layout.zoom));
	assert(test_support::rect_visible(left_layout.lsp));
	assert(test_support::rect_visible(left_layout.counts));
	assert(left_layout.project.x == left_bar.x + PADDING_X);
	assert(left_layout.project.width == left_bar.width - PADDING_X * 2.0f);
	assert(left_layout.mode.x == left_layout.project.x);
	assert(left_layout.mode.y == left_layout.project.y + 20.0f);
	assert(left_layout.folder.y == left_layout.mode.y + 20.0f);
	assert(left_layout.selection.y == left_layout.folder.y + 20.0f);

	vertical.bar = right_bar;
	vertical.mode_width = 0.0f;
	VerticalStatusLayout right_layout = layout_vertical_status(vertical);
	assert_vertical_layout_valid(right_layout, right_bar);
	assert(!test_support::rect_visible(right_layout.mode));
	assert(test_support::rect_visible(right_layout.folder));
	assert(right_layout.folder.x == right_bar.x + PADDING_X);
	assert(right_layout.project.x - left_layout.project.x == right_bar.x - left_bar.x);

	Rect short_bar = bar_rect_for(TopBarPosition.LEFT, 1000.0f, 220.0f);
	vertical.bar = short_bar;
	vertical.mode_width = 300.0f;
	vertical.top_y = 150.0f;
	VerticalStatusLayout clipped = layout_vertical_status(vertical);
	assert_vertical_layout_valid(clipped, short_bar);
	assert(test_support::rect_visible(clipped.project));
	assert(test_support::rect_visible(clipped.mode));
	assert(test_support::rect_visible(clipped.folder));
	assert(!test_support::rect_visible(clipped.selection));
	assert(!test_support::rect_visible(clipped.zoom));
	assert(!test_support::rect_visible(clipped.counts));
}

fn void test_horizontal_buttons_fit_narrow_bars_and_expansion()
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
	TopBar topbar;
	topbar.init();
	topbar.expand[1] = 1.0f;

	Rect[MAX_BAR_SLOTS] rects;
	usz count = commands::bar_command_count();
	assert(count == 11 && count <= rects.len);
	for (usz i = 0; i < count; i++)
	{
		rects[i] = topbar.button_rect_for(TopBarPosition.TOP, i, 500.0f, 800.0f);
		assert(test_support::rect_visible(rects[i]));
		assert(rects[i].width >= ui::pxf(ZOOM_BUTTON_WIDTH));
		assert(rects[i].width <= BUTTON_WIDTH);
		assert(test_support::rect_inside(rects[i], bar_rect_for(TopBarPosition.TOP, 500.0f, 800.0f)));
		for (usz j = 0; j < i; j++) assert(!test_support::rects_intersect(rects[i], rects[j]));
	}
	ZoomLayout zoom = layout_zoom_controls(bar_rect_for(TopBarPosition.TOP, 500.0f, 800.0f), 0.0f);
	for (usz i = 0; i < count; i++)
	{
		assert(!test_support::rects_intersect(rects[i], zoom.out));
		assert(!test_support::rects_intersect(rects[i], zoom.pct));
		assert(!test_support::rects_intersect(rects[i], zoom.in));
	}
	float status_start = topbar.status_start_for(500.0f, 800.0f);
	assert(status_start > rects[count - 1].x + rects[count - 1].width);
	HorizontalStatusInput status = base_horizontal_input(bar_rect_for(TopBarPosition.TOP, 500.0f, 800.0f));
	status.left_x = status_start + ui::pxf(12.0f);
	HorizontalStatusLayout status_layout = layout_horizontal_status(status);
	assert_horizontal_layout_valid(status_layout, bar_rect_for(TopBarPosition.TOP, 500.0f, 800.0f));

	Rect hidden = topbar.button_rect_for(TopBarPosition.TOP, count - 1, 300.0f, 800.0f);
	assert(!test_support::rect_visible(hidden));
	Rect first = topbar.button_rect_for(TopBarPosition.TOP, 0, 300.0f, 800.0f);
	assert(test_support::rect_visible(first));
	assert(test_support::rect_inside(first, bar_rect_for(TopBarPosition.TOP, 300.0f, 800.0f)));
	ZoomLayout small_zoom         = layout_zoom_controls(bar_rect_for(TopBarPosition.TOP, 300.0f, 800.0f), 0.0f);
	HorizontalButtonLayout narrow = topbar.horizontal_button_layout(TopBarPosition.TOP, 300.0f, 800.0f);
	for (usz i = 0; i < narrow.count; i++)
	{
		assert(test_support::rect_inside(narrow.rects[i], bar_rect_for(TopBarPosition.TOP, 300.0f, 800.0f)));
		assert(!test_support::rects_intersect(narrow.rects[i], small_zoom.out));
		assert(!test_support::rects_intersect(narrow.rects[i], small_zoom.pct));
		assert(!test_support::rects_intersect(narrow.rects[i], small_zoom.in));
		for (usz j = 0; j < i; j++) assert(!test_support::rects_intersect(narrow.rects[i], narrow.rects[j]));
	}
}

fn void test_topbar_button_style_uses_resolved_tokens()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	for (int i = 0; i < theme::count(); i++)
	{
		theme::set_index(i);
		ui::ButtonStyle base  = ui::button_style();
		ui::ButtonStyle style = topbar_button_style();
		assert(style.border_enabled == base.border_enabled);
		assert(style.radius == base.radius);
		assert(style.padding_x == base.padding_x);
		assert(theme::contrast(style.text, style.normal) >= 4.5f);
		assert(theme::contrast(style.text, style.hover) >= 4.5f);
		assert(theme::contrast(style.text, style.pressed) >= 4.5f);
		assert(theme::contrast(style.selected_text, style.selected) >= 4.5f);
		assert(theme::contrast(style.selected_text, style.toggled) >= 4.5f);
		assert(theme::contrast(style.text_disabled, style.normal) >= 3.0f);
		assert(theme::contrast(style.text_disabled, style.disabled) >= 2.2f);
		assert(ui::button_text_color(ui::ControlState.TOGGLED, style)[0] == style.selected_text[0]);
	}
}
fn void test_centered_text_position_matches_rect_center()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	float[3] scales = { 0.75f, 1.0f, 2.0f };
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale(scales[s]);
		ui::set_dpi(1.0f, 1.0f);
		for (usz p = 0; p < positions.len; p++)
		{
			TopBarPosition pos = positions[p];
			Rect bar           = bar_rect_for(pos, 1280.0f, 720.0f);
			ZoomLayout zoom    = horizontal_position(pos)
				? layout_zoom_controls(bar, 72.0f * scales[s])
				: vertical_zoom_layout_for(bar, 72.0f * scales[s], 22.0f * scales[s]);
			Rect[3] rects      = { zoom.out, zoom.pct, zoom.in };
			for (usz r = 0; r < rects.len; r++)
			{
				Rect rect = rects[r];
				if (r == 1 && zoom.pct.width > 0.0f) rect = zoom_pct_inner_rect(zoom.pct);
				if (rect.width <= 0.0f || rect.height <= 0.0f) continue;
				float[4] widths = { 0.0f, 4.0f * scales[s], 30.0f * scales[s], 95.0f * scales[s] };
				for (usz w = 0; w < widths.len; w++)
				{
					RLVector2 measured = { widths[w], 12.0f * scales[s] };
					RLVector2 placed   = centered_text_position(rect, measured);
					assert(math::is_approx(placed[0] + measured[0] * 0.5f, rect.x + rect.width * 0.5f, 0.01f));
					assert(math::is_approx(placed[1] + measured[1] * 0.5f, rect.y + rect.height * 0.5f, 0.01f));
				}
			}
		}
	}
}

fn void test_zoom_pct_padding_and_large_labels()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	float[2] scales = { 1.0f, 1.5f };
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale(scales[s]);
		ui::set_dpi(1.0f, 1.0f);
		float label_width = 68.0f * scales[s];
		for (usz p = 0; p < positions.len; p++)
		{
			Rect bar = bar_rect_for(positions[p], 1280.0f, 720.0f);
			if (!horizontal_position(positions[p]))
			{
				float wide = ui::pxf(140.0f);
				bar.width = wide;
				bar.x = positions[p] == TopBarPosition.RIGHT ? 1280.0f - wide : 0.0f;
			}
			ZoomLayout zoom = horizontal_position(positions[p])
				? layout_zoom_controls(bar, label_width)
				: vertical_zoom_layout_for(bar, label_width, 22.0f * scales[s]);
			assert(test_support::rect_visible(zoom.pct));
			float padding = ui::pxf(ZOOM_PCT_PADDING);
			assert(zoom.pct.width >= label_width + padding * 2.0f - 0.001f);
			Rect inner = zoom_pct_inner_rect(zoom.pct);
			assert(math::is_approx(inner.x, zoom.pct.x + padding, 0.001f));
			assert(math::is_approx(inner.width, zoom.pct.width - padding * 2.0f, 0.001f));
			assert(inner.width >= label_width - 0.001f);
			assert(math::is_approx(inner.x + inner.width * 0.5f, zoom.pct.x + zoom.pct.width * 0.5f, 0.001f));
			RLVector2 measured = { label_width, 14.0f * scales[s] };
			RLVector2 placed   = centered_text_position(inner, measured);
			assert(placed[0] >= inner.x - 0.001f);
			assert(placed[0] + measured[0] <= inner.x + inner.width + 0.001f);
			assert(math::is_approx(placed[0] + measured[0] * 0.5f, zoom.pct.x + zoom.pct.width * 0.5f, 0.01f));
		}
	}
}

fn void test_vertical_status_center_position()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	for (int side = 0; side < 2; side++)
	{
		float wide = ui::pxf(140.0f);
		Rect bar = {
			.x = side == 0 ? 0.0f : 1280.0f - wide,
			.y = 0.0f,
			.width = wide,
			.height = 720.0f,
		};
		VerticalStatusInput input = {
			.bar = bar,
			.top_y = bar.y + 200.0f,
			.row_height = 22.0f,
			.project_width = 180.0f,
			.mode_width = 120.0f,
			.folder_width = 160.0f,
			.selection_width = 140.0f,
			.zoom_width = 30.0f,
			.lsp_width = 120.0f,
			.counts_width = 70.0f,
			.has_project = true,
			.has_counts = true,
		};
		VerticalStatusLayout layout = layout_vertical_status(input);
		assert(test_support::rect_visible(
			layout.zoom_out
		) && test_support::rect_visible(layout.zoom_pct) && test_support::rect_visible(layout.zoom_in));
		Rect[6] rects = {
			layout.project,
			layout.mode,
			layout.folder,
			layout.selection,
			layout.lsp,
			layout.counts,
		};
		for (usz i = 0; i < rects.len; i++)
		{
			if (rects[i].width <= 0.0f) continue;
			RLVector2 measured = { math::min(input.zoom_width, rects[i].width), 14.0f };
			RLVector2 placed   = centered_text_position(rects[i], measured);
			assert(math::is_approx(placed[0] + measured[0] * 0.5f, rects[i].x + rects[i].width * 0.5f, 0.01f));
		}
		float group_left  = layout.zoom_out.x;
		float group_right = layout.zoom_in.x + layout.zoom_in.width;
		assert(math::is_approx((group_left + group_right) * 0.5f, bar.x + bar.width * 0.5f, 0.01f));
		Rect inner         = zoom_pct_inner_rect(layout.zoom_pct);
		Rect[3] zoom_rects = { layout.zoom_out, inner, layout.zoom_in };
		for (usz i = 0; i < zoom_rects.len; i++)
		{
			RLVector2 measured = { math::min(input.zoom_width, zoom_rects[i].width), 14.0f };
			RLVector2 placed   = centered_text_position(zoom_rects[i], measured);
			assert(math::is_approx(
				placed[0] + measured[0] * 0.5f,
				zoom_rects[i].x + zoom_rects[i].width * 0.5f,
				0.01f
			));
			assert(math::is_approx(
				placed[1] + measured[1] * 0.5f,
				zoom_rects[i].y + zoom_rects[i].height * 0.5f,
				0.01f
			));
		}
	}
}

fn void test_vertical_zoom_controls_and_adaptive_layout_scale2()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	uint[2] scales              = { 100, 200 };
	float[3] heights            = { 720.0f, 600.0f, 520.0f };
	TopBarPosition[2] positions = { TopBarPosition.LEFT, TopBarPosition.RIGHT };
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale((float)scales[s] / 100.0f);
		ui::set_dpi(1.0f, 1.0f);
		for (usz h = 0; h < heights.len; h++)
		{
			for (usz p = 0; p < positions.len; p++)
			{
				TopBarPosition pos = positions[p];
				set_position(pos);
				Rect bar        = bar_rect_for(pos, 1280.0f, heights[h]);
				Rect layout_bar = bar;
				float wide      = ui::pxf(140.0f);
				layout_bar.width = wide;
				layout_bar.x = pos == TopBarPosition.RIGHT ? 1280.0f - wide : 0.0f;
				VerticalGeometry geom = vertical_geometry_for(bar);
				assert(geom.button_height > 0.0f && geom.row_height > 0.0f);
				assert(geom.pad_x > 0.0f && geom.pad_y > 0.0f);
				float scale       = (float)scales[s] / 100.0f;
				float label_width = 32.0f * scale;
				VerticalStatusInput input = {
					.bar = layout_bar,
					.padding_y = geom.pad_y,
					.top_y = geom.status_top,
					.row_height = geom.row_height,
					.project_width = 180.0f * scale,
					.mode_width = 90.0f * scale,
					.folder_width = 140.0f * scale,
					.selection_width = 110.0f * scale,
					.zoom_width = label_width,
					.lsp_width = 120.0f * scale,
					.counts_width = 70.0f * scale,
					.has_project = true,
					.has_counts = true,
				};
				VerticalStatusLayout layout = layout_vertical_status(input);
				assert_vertical_layout_valid(layout, layout_bar);
				assert(test_support::rect_visible(layout.project));
				assert(test_support::rect_visible(layout.mode));
				assert(test_support::rect_visible(layout.folder));
				assert(test_support::rect_visible(layout.selection));
				assert(test_support::rect_visible(layout.zoom_out));
				assert(test_support::rect_visible(layout.zoom_pct));
				assert(test_support::rect_visible(layout.zoom_in));
				assert(test_support::rect_visible(layout.lsp));
				assert(test_support::rect_visible(layout.counts));
				assert(layout.zoom_out.x < layout.zoom_pct.x && layout.zoom_pct.x < layout.zoom_in.x);
				assert(layout.zoom_out.y == layout.zoom_pct.y && layout.zoom_pct.y == layout.zoom_in.y);
				assert(math::is_approx(layout.zoom_out.width, ZOOM_BUTTON_WIDTH * scale, 0.001f));
				assert(math::is_approx(layout.zoom_in.width, ZOOM_BUTTON_WIDTH * scale, 0.001f));
				float group_center = (layout.zoom_out.x + layout.zoom_in.x + layout.zoom_in.width) * 0.5f;
				assert(math::is_approx(group_center, layout_bar.x + layout_bar.width * 0.5f, 0.01f));
				Rect inner = zoom_pct_inner_rect(layout.zoom_pct);
				assert(inner.width >= label_width - 0.001f);
				RLVector2 measured = { label_width, 14.0f * scale };
				RLVector2 placed   = centered_text_position(inner, measured);
				assert(math::is_approx(
					placed[0] + measured[0] * 0.5f,
					layout.zoom_pct.x + layout.zoom_pct.width * 0.5f,
					0.01f
				));

				TopBar topbar;
				topbar.init();
				topbar.zoom_out_hit = layout.zoom_out;
				topbar.zoom_pct_hit = layout.zoom_pct;
				topbar.zoom_in_hit = layout.zoom_in;
				assert(topbar.zoom_command_at(
					{
						layout.zoom_out.x + layout.zoom_out.width * 0.5f,
						layout.zoom_out.y + layout.zoom_out.height * 0.5f
					}
				) == (int)commands::CommandId.ZOOM_OUT);
				assert(topbar.zoom_command_at(
					{
						layout.zoom_pct.x + layout.zoom_pct.width * 0.5f,
						layout.zoom_pct.y + layout.zoom_pct.height * 0.5f
					}
				) == (int)commands::CommandId.ZOOM_RESET);
				assert(topbar.zoom_command_at(
					{ layout.zoom_in.x + layout.zoom_in.width * 0.5f, layout.zoom_in.y + layout.zoom_in.height * 0.5f }
				) == (int)commands::CommandId.ZOOM_IN);
				assert(topbar.zoom_command_at({ bar.x + 1.0f, bar.y + 1.0f }) == -1);

				Rect previous = { };
				for (usz i = 0; i < commands::bar_command_count(); i++)
				{
					Rect r = topbar.button_rect_for(pos, i, 1280.0f, heights[h]);
					assert(test_support::rect_visible(r));
					assert(test_support::rect_inside(r, bar));
					assert(r.y + r.height <= geom.status_top + 0.001f);
					assert(r.x == bar.x + geom.pad_x);
					assert(r.width == bar.width - geom.pad_x * 2.0f);
					if (i > 0) assert(r.y >= previous.y + previous.height - 0.001f);
					previous = r;
				}
			}
		}
	}
	set_position(TopBarPosition.TOP);
}

fn void test_topbar_content_rect_all_positions_at_scale()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	float[2] scales  = { 1.0f, 2.0f };
	float[2] heights = { 720.0f, 600.0f };
	TopBarPosition[4] positions = {
		TopBarPosition.TOP,
		TopBarPosition.BOTTOM,
		TopBarPosition.LEFT,
		TopBarPosition.RIGHT,
	};
	for (usz s = 0; s < scales.len; s++)
	{
		ui::set_ui_scale(scales[s]);
		ui::set_dpi(1.0f, 1.0f);
		for (usz h = 0; h < heights.len; h++)
		{
			for (usz p = 0; p < positions.len; p++)
			{
				TopBarPosition pos = positions[p];
				Rect bar           = bar_rect_for(pos, 1280.0f, heights[h]);
				Rect content       = content_rect_for(pos, 1280.0f, heights[h]);
				if (pos == TopBarPosition.TOP)
				{
					assert(bar.y == 0.0f && bar.height == TOP_BAR_HEIGHT * scales[s]);
					assert(content.y == bar.height && content.width == 1280.0f);
					assert(content.height == heights[h] - bar.height);
				}
				else if (pos == TopBarPosition.BOTTOM)
				{
					assert(bar.y == heights[h] - TOP_BAR_HEIGHT * scales[s]);
					assert(content.y == 0.0f && content.width == 1280.0f);
					assert(content.height == heights[h] - bar.height);
				}
				else if (pos == TopBarPosition.LEFT)
				{
					assert(bar.x == 0.0f && bar.width == VERTICAL_WIDTH * scales[s]);
					assert(content.x == bar.width && content.height == heights[h]);
					assert(content.width == 1280.0f - bar.width);
				}
				else
				{
					assert(bar.x == 1280.0f - VERTICAL_WIDTH * scales[s]);
					assert(content.x == 0.0f && content.height == heights[h]);
					assert(content.width == 1280.0f - bar.width);
				}
				assert(content.width > 0.0f && content.height > 0.0f);
				Rect inner = {
					.x = content.x + content.width / 2.0f - 1.0f,
					.y = content.y + content.height / 2.0f - 1.0f,
					.width = 2.0f,
					.height = 2.0f
				};
				assert(test_support::rect_inside(inner, content));
			}
		}
	}
	set_position(TopBarPosition.TOP);
}

fn void test_keyboard_selection_skips_hidden_buttons_narrow()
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
	TopBar topbar;
	topbar.init();
	float screen_w                = 300.0f;
	float screen_h                = 800.0f;
	HorizontalButtonLayout layout = topbar.horizontal_button_layout(TopBarPosition.TOP, screen_w, screen_h);
	usz total                     = commands::bar_command_count();
	assert(layout.count > 0 && layout.count < total);
	usz hidden = layout.count;
	assert(!topbar.button_visible_for(TopBarPosition.TOP, hidden, screen_w, screen_h));
	topbar.selected = (int)hidden;
	topbar.clamp_selection_for(true, true, screen_w, screen_h);
	assert(topbar.selected >= 0 && topbar.selected < (int)layout.count);
	assert(topbar.button_visible_for(TopBarPosition.TOP, (usz)topbar.selected, screen_w, screen_h));
	for (int i = 0; i < (int)total * 2; i++)
	{
		topbar.move_selection_for(1, true, true, screen_w, screen_h);
		assert(topbar.selected >= 0 && topbar.selected < (int)layout.count);
		assert(topbar.button_visible_for(TopBarPosition.TOP, (usz)topbar.selected, screen_w, screen_h));
	}
	topbar.selected = (int)hidden;
	assert(topbar.activate_for(true, true, screen_w, screen_h) == -1);
	topbar.selected = 0;
	assert(topbar.activate_for(true, true, screen_w, screen_h) == (int)commands::CommandId.NEW_FILE);

	set_position(TopBarPosition.LEFT);
	topbar.selected = (int)total - 1;
	assert(!topbar.button_visible_for(TopBarPosition.LEFT, total - 1, 1000.0f, 60.0f));
	topbar.clamp_selection_for(true, true, 1000.0f, 60.0f);
	assert(topbar.button_visible_for(TopBarPosition.LEFT, (usz)topbar.selected, 1000.0f, 60.0f));
	topbar.selected = (int)total - 1;
	assert(topbar.activate_for(true, true, 1000.0f, 60.0f) == -1);
	set_position(TopBarPosition.TOP);
}