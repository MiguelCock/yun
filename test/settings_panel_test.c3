module yun::settings_panel @test;

import raylib6::rl;
import std::math;
import yun::ui;
import yun::settings;
import yun::test_support;
import yun::theme;

fn void test_step_int_clamps()
{
	settings::SettingSpec s = settings::SETTINGS[(int)settings::SettingId.EDITOR_FONT_SIZE];
	assert(step_int(s, 16, 1) == 17);
	assert(step_int(s, 16, -1) == 15);
	assert(step_int(s, 48, 1) == 48);
	assert(step_int(s, 8, -1) == 8);
}

fn void test_step_float_clamps()
{
	settings::SettingSpec s = {
		.kind = settings::SettingKind.FLOAT,
		.min = 0.5,
		.max = 2.0,
		.step = 0.25,
	};
	assert(step_float(s, 1.0, 1) == 1.25);
	assert(step_float(s, 2.0, 1) == 2.0);
	assert(step_float(s, 0.5, -1) == 0.5);
}

fn void test_enum_next_wraps()
{
	String[] options = settings::SETTINGS[(int)settings::SettingId.APP_THEME].options;
	assert(options.len >= 2);
	assert(enum_next(options, "yun_dark", 1).compare_to("yun_dark_darker") == 0);
	assert(enum_next(options, "yun_dark", -1).compare_to("github_light") == 0);
	assert(enum_next(options, "github_light", 1).compare_to("yun_dark") == 0);
	assert(enum_next(options, "unknown", 1).compare_to("yun_dark") == 0);
	assert(enum_next(options, "unknown", -1).compare_to("github_light") == 0);
}

fn void test_matches()
{
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", ""));
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", "font"));
	assert(matches("editor", "Font size", "font_size", "Editor font size in pixels.", "edf"));
	assert(!matches("editor", "Font size", "font_size", "Editor font size in pixels.", "zzz"));
}

fn void test_cross_page_search()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		p.show();
		p.append_query('w');
		p.append_query('o');
		p.append_query('r');
		p.append_query('k');
		p.append_query('e');
		p.append_query('r');
		p.append_query('s');
		p.rebuild();

		bool found_advanced = false;
		for (sz i = 0; i < p.rows.len(); i++)
		{
			if (p.rows[i].kind == RowKind.SETTING
				&& p.rows[i].page == settings::SettingPage.ADVANCED) found_advanced = true;
		}
		assert(found_advanced);
		p.destroy();
	};
}

fn void test_value_column_uses_scaled_width()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		Panel panel;
		Rect frame = { .x = 10.0f, .y = 20.0f, .width = 800.0f, .height = 600.0f };
		ui::set_ui_scale(1.0f);
		assert(panel.value_x(frame) == 810.0f - (float)ui::px(240));
		ui::set_ui_scale(2.0f);
		assert(panel.value_x(frame) == 810.0f - (float)ui::px(240));
		ui::set_ui_scale(1.0f);
	};
}

fn void test_page_and_filter_hit_testing()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.set_page(settings::SettingPage.KEYS);

		for (int i = 0; i < (int)settings::SettingPage.COUNT; i++)
		{
			Rect page    = p.page_rect(i);
			RLVector2 at = { page.x + page.width / 2.0f, page.y + page.height / 2.0f };
			assert(p.page_at(at) == i);
		}
		assert(p.page_at({ -100.0f, -100.0f }) == -1);
		assert(p.page_at({ 5000.0f, 5000.0f }) == -1);

		for (int i = 0; i < (int)KeyFilter.COUNT; i++)
		{
			Rect filter  = p.filter_rect(i);
			RLVector2 at = { filter.x + filter.width / 2.0f, filter.y + filter.height / 2.0f };
			assert(p.filter_at(at) == i);
		}
		Rect last = p.filter_rect((int)KeyFilter.COUNT - 1);
		assert(p.filter_at({ last.x + last.width + 100.0f, last.y + 1.0f }) == -1);
		assert(key_filter_label(KeyFilter.ALL).compare_to("All") == 0);
		assert(key_filter_label(KeyFilter.CONFLICTS).compare_to("Conflicts") == 0);
		assert(key_filter_label(KeyFilter.MODIFIED).compare_to("Modified") == 0);
		assert(key_filter_label(KeyFilter.UNBOUND).compare_to("Unbound") == 0);
		assert(key_filter_label(KeyFilter.COUNT).compare_to("All") == 0);
	};
}

fn void test_row_viewport_metrics()
{
	@pool()
	{
		Panel p;
		p.init(tmem);
		defer p.destroy();
		ui::set_ui_scale(1.0f);
		defer test_support::reset_ui();
		assert(row_view_height(RowKind.HEADER) == (float)ui::px(HEADER_HEIGHT));
		assert(row_view_height(RowKind.SETTING) == (float)ui::px(ROW_HEIGHT));
		assert(row_view_height(RowKind.SKIN) == (float)ui::px(ROW_HEIGHT));
		assert(row_fits_viewport(74.0f, 46.0f, 120.0f));
		assert(!row_fits_viewport(75.0f, 46.0f, 120.0f));
		assert(!row_fits_viewport(120.0f, 46.0f, 120.0f));
		assert(row_fits_viewport(80.0f, 32.0f, 120.0f));
	};
}
fn void test_unified_list_layout_and_section_dividers() @test
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_topbar();
		defer test_support::reset_topbar();
		Panel p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		settings::SettingPage[] pages = {
			settings::SettingPage.GENERAL,
			settings::SettingPage.APPEARANCE,
			settings::SettingPage.EDITOR,
			settings::SettingPage.CANVAS,
			settings::SettingPage.INTEGRATIONS,
			settings::SettingPage.KEYS,
			settings::SettingPage.CONSOLE,
			settings::SettingPage.ADVANCED,
			settings::SettingPage.SKIN,
		};
		for (usz pi = 0; pi < pages.len; pi++)
		{
			p.set_page(pages[pi]);
			assert(p.rows.len() > 0);
			assert(p.content_height > 0.0f);
			int dividers = 0;
			for (sz i = 0; i < p.rows.len(); i++)
			{
				Row row = p.rows[i];
				float h = row_view_height(row.kind);
				assert(h > 0.0f);
				if (row.kind == RowKind.HEADER) assert(h == (float)ui::px(HEADER_HEIGHT));
				if (row.section_end)
				{
					dividers++;
					float bottom = row.grid_y + h;
					assert(row.divider_y > bottom);
					assert(row.divider_y < bottom + (float)ui::px(SECTION_DIVIDER_HEIGHT));
				}
				if (i + 1 < p.rows.len())
				{
					Row next = p.rows[i + 1];
					if (row.section_end)
					{
						assert(next.grid_y >= row.divider_y);
						assert(next.grid_y > row.grid_y + h);
					}
					else if (pages[pi] != settings::SettingPage.KEYS)
					{
						assert(next.grid_y >= row.grid_y + h - 0.001f);
					}
				}
			}
			assert(dividers > 0);
		}
	};
}

fn void test_scroll_clamp_and_reveal_helpers() @test
{
	assert(clamp_list_scroll(50.0f, 1000.0f, 300.0f) == 50.0f);
	assert(clamp_list_scroll(-10.0f, 1000.0f, 300.0f) == 0.0f);
	assert(clamp_list_scroll(900.0f, 1000.0f, 300.0f) == 700.0f);
	assert(clamp_list_scroll(10.0f, 100.0f, 300.0f) == 0.0f);
	assert(clamp_list_scroll(10.0f, 100.0f, 0.0f) == 0.0f);
	assert(reveal_list_scroll(0.0f, 100.0f, 146.0f, 300.0f) == 0.0f);
	assert(reveal_list_scroll(100.0f, 50.0f, 96.0f, 300.0f) == 50.0f);
	assert(reveal_list_scroll(0.0f, 250.0f, 296.0f, 200.0f) == 96.0f);
	assert(reveal_list_scroll(20.0f, 10.0f, 40.0f, 200.0f) == 10.0f);
	assert(reveal_list_scroll(20.0f, 10.0f, 40.0f, 0.0f) == 0.0f);
	assert(scroll_list_by(100.0f, -1.0f, 50.0f, 500.0f, 200.0f) == 150.0f);
	assert(scroll_list_by(100.0f, 1.0f, 50.0f, 500.0f, 200.0f) == 50.0f);
	assert(scroll_list_by(100.0f, 1.0f, 500.0f, 500.0f, 200.0f) == 0.0f);
	assert(scroll_list_by(250.0f, -4.0f, 50.0f, 500.0f, 200.0f) == 300.0f);
}

fn void test_section_header_color_contrast() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz i = 0; i < themes.len; i++)
		{
			assert(theme::set_by_name(themes[i]));
			Theme* t = theme::current();
			assert(theme::contrast(section_header_color(t), t.panel_bg) >= 4.5f);
		}
	};
}