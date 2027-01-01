module yun::connections @test;

import raylib6::rl;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::ui;

fn void test_connections_focus_and_selected_row_colors()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[4] presets = { "classic", "paper", "blueprint", "terminal" };
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < presets.len; pi++)
			{
				skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
				style::sync_chrome();
				Theme* t                   = theme::current();
				ui::ListRowStyle row_style = ui::list_row_style();
				RLColor row_fill           = ui::list_row_fill(ui::ControlState.SELECTED, row_style);
				assert(connections_row_focus_border_visible(true, ConnectionFocusLevel.MODULES));
				assert(!connections_row_focus_border_visible(false, ConnectionFocusLevel.MODULES));
				assert(!connections_row_focus_border_visible(true, ConnectionFocusLevel.DETAIL));
				assert(connections_detail_focus_border_visible(true, ConnectionFocusLevel.DETAIL));
				assert(!connections_detail_focus_border_visible(true, ConnectionFocusLevel.MODULES));
				assert(!connections_detail_focus_border_visible(false, ConnectionFocusLevel.DETAIL));
				assert(connections_focus_border_width(true) == ui::BORDER_STRONG);
				assert(connections_focus_border_width(false) == ui::BORDER_HAIRLINE);
				RLColor border = connections_selection_border(row_fill, t);
				assert(theme::contrast(border, row_fill) >= 3.0f);
				for (int incoming = 0; incoming < 2; incoming++)
				{
					RLColor title = connections_title_color(incoming == 1, row_fill, t);
					assert(theme::contrast(title, row_fill) >= 4.5f);
					RLColor normal_title = connections_title_color(incoming == 1, t.panel_bg, t);
					assert(theme::contrast(normal_title, t.panel_bg) >= 4.5f);
				}
				RLColor meta = connections_meta_color(row_fill, t, 3.2f);
				assert(theme::contrast(meta, row_fill) >= 3.2f);
				RLColor detail_fill = theme::mix(t.panel_bg_alt, t.panel_bg, 0.35f);
				assert(theme::contrast(connections_title_color(false, detail_fill, t), detail_fill) >= 4.5f);
				assert(theme::contrast(connections_meta_color(detail_fill, t, 3.2f), detail_fill) >= 3.2f);
				assert(theme::contrast(connections_selection_border(detail_fill, t), detail_fill) >= 3.0f);
				RLColor base_text = connections_base_text_color(detail_fill, t);
				assert(test_support::color_same_rgba(
					base_text,
					theme::ensure_contrast(t.panel_text, detail_fill, 4.5f)
				));
				assert(theme::contrast(base_text, detail_fill) >= 4.5f);
			}
		}
	};
}