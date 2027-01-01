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

fn void test_explicit_label_width_expansion()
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

fn void test_topbar_button_style_uses_resolved_tokens()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_theme();
	defer test_support::reset_theme();
	for (int i = 0; i < theme::count(); i++)
	{
		theme::set_index(i);
		Theme* t              = theme::current();
		ui::ButtonStyle base  = ui::button_style();
		ui::ButtonStyle style = topbar_button_style();
		assert(style.border_enabled == base.border_enabled);
		assert(style.radius == base.radius);
		assert(style.padding_x == base.padding_x);
		assert(style.normal[3] == (char)0);
		assert(style.disabled[3] == (char)0);
		assert(test_support::color_same_rgba(style.hover, t.topbar_hover));
		assert(test_support::color_same_rgba(style.pressed, t.control_pressed));
		assert(test_support::color_same_rgba(style.selected, t.control_selected));
		assert(test_support::color_same_rgba(style.toggled, t.control_toggled));
		assert(theme::contrast(style.text, t.topbar_bg) >= 4.5f);
		assert(theme::contrast(style.text, style.hover) >= 4.5f);
		assert(theme::contrast(style.text, style.pressed) >= 4.5f);
		assert(theme::contrast(style.selected_text, style.selected) >= 4.5f);
		assert(theme::contrast(style.selected_text, style.toggled) >= 4.5f);
		assert(theme::contrast(style.text_disabled, t.topbar_bg) >= 3.0f);
		assert(ui::button_fill(ui::ControlState.NORMAL, style)[3] == (char)0);
		assert(ui::button_fill(ui::ControlState.DISABLED, style)[3] == (char)0);
		assert(ui::button_text_color(ui::ControlState.TOGGLED, style)[0] == style.selected_text[0]);
	}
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