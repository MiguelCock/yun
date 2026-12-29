module yun::topbar @test;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::test_support;
import yun::theme;
import yun::ui;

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