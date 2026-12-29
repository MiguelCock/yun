module yun::topbar @test;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::test_support;
import yun::theme;
import yun::ui;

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