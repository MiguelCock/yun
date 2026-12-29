module yun::style;

import raylib6::rl;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;

const String[] TEST_PRESETS = {
	"classic",
	"paper",
	"blueprint",
	"terminal",
};

const skin::CardStyle[] TEST_CARD_STYLES = {
	skin::CardStyle.FLAT,
	skin::CardStyle.PAPER,
	skin::CardStyle.BLUEPRINT,
	skin::CardStyle.TERMINAL,
};

const skin::FolderStyle[] TEST_FOLDER_STYLES = {
	skin::FolderStyle.CLASSIC,
	skin::FolderStyle.EXPLORER,
	skin::FolderStyle.TRAY,
	skin::FolderStyle.BOX,
};

macro bool polarity_matches(base, fill)
{
	float eff = theme::luminance(theme::blend((fill), (base).window_bg));
	float bg  = theme::luminance((base).window_bg);
	float fg  = theme::luminance((base).fg_subtle);
	float mid = (bg + fg) * 0.5f;
	return (base).light ? eff >= mid : eff <= mid;
}

fn void test_chrome_tokens_readable_for_every_theme_and_profile() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < TEST_PRESETS.len; pi++)
			{
				skin::set_preset(TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				sync_chrome();
				Theme* base       = theme::base();
				Theme* chrome     = theme::current();
				RLColor panel_bg  = theme::blend(chrome.panel_bg, base.window_bg);
				RLColor header_bg = theme::blend(chrome.header_bg, base.window_bg);
				RLColor topbar_bg = theme::blend(chrome.topbar_bg, base.window_bg);
				assert(theme::contrast(chrome.panel_text, panel_bg) >= 4.5f);
				assert(theme::contrast(chrome.panel_dim, panel_bg) >= 3.2f);
				assert(theme::contrast(chrome.panel_header, panel_bg) >= 4.5f);
				assert(theme::contrast(chrome.control_text, chrome.control_bg) >= 4.5f);
				assert(theme::contrast(chrome.selection_text, chrome.panel_selected) >= 4.5f);
				assert(theme::contrast(chrome.header_text, header_bg) >= 4.5f);
				assert(theme::contrast(chrome.topbar_text, topbar_bg) >= 4.5f);
				assert(theme::contrast(chrome.topbar_name, topbar_bg) >= 4.5f);
				assert(theme::contrast(chrome.focus_ring, panel_bg) >= 3.0f);
				assert(theme::contrast(chrome.icon_tint, panel_bg) >= 4.5f);
				assert(theme::contrast(chrome.tooltip_text, chrome.tooltip_bg) >= 4.5f);
				assert(theme::contrast(chrome.tooltip_shortcut_text, chrome.tooltip_shortcut_bg) >= 4.5f);
				assert(theme::contrast(chrome.link, panel_bg) >= 4.5f);
				assert(theme::contrast(chrome.link, header_bg) >= 4.5f);
				assert(theme::contrast(chrome.link, topbar_bg) >= 4.5f);
				assert(polarity_matches(base, chrome.panel_bg));
				assert(polarity_matches(base, chrome.header_bg));
				assert(polarity_matches(base, chrome.topbar_bg));
			}
		}
	};
}

fn void test_card_content_tokens_readable_for_every_theme_and_card_style() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz ci = 0; ci < TEST_CARD_STYLES.len; ci++)
			{
				skin::set_card_style(TEST_CARD_STYLES[ci], settings::SettingLayer.PROJECT);
				begin_card_theme();
				Theme* base       = theme::base();
				Theme* t          = theme::current();
				RLColor bg        = theme::blend(t.card_body, base.window_bg);
				RLColor gutter_bg = theme::blend(t.editor_gutter_bg, base.window_bg);
				assert(theme::contrast(t.card_text, bg) >= 4.5f);
				assert(theme::contrast(t.editor_text, bg) >= 4.5f);
				assert(theme::contrast(t.editor_gutter_text, gutter_bg) >= 3.0f);
				assert(theme::contrast(t.card_focus, bg) >= 3.0f);
				assert(theme::contrast(t.focus_ring, bg) >= 3.0f);
				assert(theme::contrast(t.diag_error, bg) >= 4.0f);
				assert(theme::contrast(t.diag_warning, bg) >= 4.0f);
				assert(theme::contrast(t.diag_info, bg) >= 4.0f);
				assert(theme::contrast(t.syn_keyword, bg) >= 4.0f);
				assert(theme::contrast(t.syn_string, bg) >= 4.0f);
				assert(theme::contrast(t.syn_comment, bg) >= 4.0f);
				assert(theme::contrast(t.syn_number, bg) >= 4.0f);
				assert(theme::contrast(t.syn_type, bg) >= 4.0f);
				assert(theme::contrast(t.syn_function, bg) >= 4.0f);
				assert(theme::contrast(t.syn_operator, bg) >= 4.0f);
				assert(theme::contrast(t.panel_text, theme::blend(t.panel_bg_alt, base.window_bg)) >= 4.5f);
				assert(polarity_matches(base, t.card_body));
				assert(polarity_matches(base, t.card_title));
				assert(polarity_matches(base, t.editor_gutter_bg));
				CardLook look    = card_look();
				RLColor look_bg  = theme::blend(look.body, base.window_bg);
				RLColor title_bg = theme::blend(look.title, look_bg);
				RLColor hover_bg = theme::blend(look.ui_hover, title_bg);
				RLColor press_bg = theme::blend(look.ui_pressed, title_bg);
				RLColor alt_bg   = theme::blend(t.panel_bg_alt, base.window_bg);
				assert(polarity_matches(base, look.body));
				assert(polarity_matches(base, look.title));
				assert(theme::contrast(look.text, look_bg) >= 4.5f);
				assert(theme::contrast(look.text, title_bg) >= 4.5f);
				assert(theme::contrast(look.text, hover_bg) >= 4.5f);
				assert(theme::contrast(look.text, press_bg) >= 4.5f);
				assert(theme::contrast(look.focus, look_bg) >= 3.0f);
				assert(theme::contrast(look.cover_ink, theme::blend(look.cover_bg, look_bg)) >= 4.5f);
				assert(theme::contrast(look.ui_text, title_bg) >= 4.5f);
				assert(theme::contrast(look.ui_text, hover_bg) >= 4.5f);
				assert(theme::contrast(look.ui_text, press_bg) >= 4.5f);
				assert(theme::contrast(look.dirty, title_bg) >= 3.0f);
				assert(theme::contrast(look.role_secret, look_bg) >= 3.0f);
				assert(theme::contrast(look.role_image, look_bg) >= 3.0f);
				assert(theme::contrast(look.role_document, look_bg) >= 3.0f);
				assert(theme::contrast(look.role_config, look_bg) >= 3.0f);
				assert(theme::contrast(look.role_default, look_bg) >= 3.0f);
				assert(theme::contrast(t.editor_text, alt_bg) >= 4.5f);
				assert(theme::contrast(t.syn_comment, alt_bg) >= 4.0f);
				assert(theme::contrast(t.diag_warning, alt_bg) >= 4.0f);
				end_card_theme();
			}
		}
	};
}

fn void test_folder_tokens_readable_for_every_theme_and_profile() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < TEST_PRESETS.len; pi++)
			{
				skin::set_preset(TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				sync_chrome();
				for (usz fi = 0; fi < TEST_FOLDER_STYLES.len; fi++)
				{
					skin::set_folder_style(TEST_FOLDER_STYLES[fi], settings::SettingLayer.PROJECT);
					FolderLook look        = folder_look();
					Theme* base            = theme::base();
					RLColor body_bg        = theme::blend(look.body, base.window_bg);
					RLColor panel_bg       = theme::blend(look.panel, body_bg);
					RLColor panel_win      = theme::blend(look.panel, base.window_bg);
					RLColor front_bg       = theme::blend(look.front, body_bg);
					RLColor label_bg       = theme::blend(look.label, body_bg);
					RLColor label_win      = theme::blend(look.label, base.window_bg);
					RLColor label_front_bg = theme::blend(look.label, front_bg);
					assert(theme::contrast(look.text, panel_bg) >= 4.5f);
					assert(theme::contrast(look.text, panel_win) >= 4.5f);
					assert(theme::contrast(look.label_text, label_bg) >= 4.5f);
					assert(theme::contrast(look.label_text, label_win) >= 4.5f);
					assert(theme::contrast(look.label_text, label_front_bg) >= 4.5f);
					assert(theme::contrast(look.accent, body_bg) >= 3.0f);
					assert(theme::contrast(look.accent, panel_bg) >= 3.0f);
					assert(polarity_matches(base, look.body));
					assert(polarity_matches(base, look.panel));
					assert(polarity_matches(base, look.front));
				}
			}
		}
	};
}

fn void test_card_style_override_is_independent_of_preset() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("paper", settings::SettingLayer.PROJECT);
		skin::set_card_style(skin::CardStyle.FLAT, settings::SettingLayer.PROJECT);
		begin_card_theme();
		RLColor flat_body = theme::current().card_body;
		end_card_theme();
		skin::set_card_style(skin::CardStyle.PAPER, settings::SettingLayer.PROJECT);
		begin_card_theme();
		RLColor paper_body = theme::current().card_body;
		end_card_theme();
		assert(flat_body[0] != paper_body[0] || flat_body[1] != paper_body[1] || flat_body[2] != paper_body[2]);
		assert(polarity_matches(theme::base(), paper_body));
	};
}

fn void test_profiles_have_distinct_geometry() @test
{
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		float classic_radius;
		float paper_radius;
		float blueprint_radius;
		for (usz i = 0; i < TEST_PRESETS.len; i++)
		{
			skin::set_preset(TEST_PRESETS[i], settings::SettingLayer.PROJECT);
			StyleGeometry g = geometry();
			if (TEST_PRESETS[i].compare_to("classic") == 0) classic_radius = g.card_radius;
			if (TEST_PRESETS[i].compare_to("paper") == 0) paper_radius = g.card_radius;
			if (TEST_PRESETS[i].compare_to("blueprint") == 0) blueprint_radius = g.card_radius;
		}
		assert(classic_radius < paper_radius);
		assert(blueprint_radius == 0.0f);
	};
}
fn void test_card_cover_body_fill_guard() @test
{
	CardFrame frame = { .has_body_image = true };
	assert(!card_cover_body_fill_allowed(&frame));
	frame.has_body_image = false;
	assert(card_cover_body_fill_allowed(&frame));
}