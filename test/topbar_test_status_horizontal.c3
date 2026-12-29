module yun::topbar @test;

import std::math;
import yun::commands;
import yun::test_support;
import yun::theme;
import yun::ui;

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