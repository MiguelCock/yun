module yun::style;

import raylib6::rl;
import std::io::file;
import std::math;
import std::math::geometry;
import yun::card;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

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

fn bool style_same_rgba(RLColor a, RLColor b)
{
	return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

fn bool style_same_rgb(RLColor a, RLColor b)
{
	return a[0] == b[0] && a[1] == b[1] && a[2] == b[2];
}

fn int style_distinct_role_count(RLColor[5] colors)
{
	int count = 0;
	for (int i = 0; i < 5; i++)
	{
		bool seen = false;
		for (int j = 0; j < i; j++)
		{
			if (colors[i][0] == colors[j][0] && colors[i][1] == colors[j][1] && colors[i][2] == colors[j][2])
			{
				seen = true;
				break;
			}
		}
		if (!seen) count++;
	}
	return count;
}

fn RLColor style_test_editor_bg(Theme* base, CardLook look, skin::CardStyle card_style)
{
	RLColor body_bg  = theme::blend(look.body, base.window_bg);
	RLColor cover_bg = theme::blend(look.cover_bg, body_bg);
	StyleId id       = style_card_id(card_style);
	if (id == StyleId.TERMINAL) return cover_bg;
	return body_bg;
}

fn void test_card_title_ink_and_buttons_contrast_for_all_styles() @test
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
				Theme* base      = theme::base();
				CardLook look    = card_look();
				RLColor body_bg  = theme::blend(look.body, base.window_bg);
				RLColor title_bg = theme::blend(look.title, body_bg);
				RLColor hover_bg = theme::blend(look.ui_hover, title_bg);
				RLColor press_bg = theme::blend(look.ui_pressed, title_bg);
				assert(theme::contrast(look.text, body_bg) >= 4.5f);
				assert(theme::contrast(look.text, title_bg) >= 4.5f);
				assert(theme::contrast(look.text, hover_bg) >= 4.5f);
				assert(theme::contrast(look.text, press_bg) >= 4.5f);
				assert(theme::contrast(look.text, look.ui_hover) >= 4.5f);
				assert(theme::contrast(look.text, look.ui_pressed) >= 4.5f);
				assert(theme::contrast(look.ui_text, title_bg) >= 4.5f);
				assert(theme::contrast(look.ui_text, hover_bg) >= 4.5f);
				assert(theme::contrast(look.ui_text, press_bg) >= 4.5f);
				assert(theme::contrast(look.ui_text, look.ui_hover) >= 4.5f);
				assert(theme::contrast(look.ui_text, look.ui_pressed) >= 4.5f);
				assert(theme::contrast(look.dirty, title_bg) >= 3.0f);
			}
		}
	};
}

fn void test_card_role_colors_contrast_on_title_and_cover_for_all_styles() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		String[] role_paths = {
			"src/main.c3",
			"README.md",
			"notes.txt",
			"photo.png",
			"config.json",
			".env",
			"archive.bin"
		};
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz ci = 0; ci < TEST_CARD_STYLES.len; ci++)
			{
				skin::set_card_style(TEST_CARD_STYLES[ci], settings::SettingLayer.PROJECT);
				Theme* base      = theme::base();
				CardLook look    = card_look();
				RLColor body_bg  = theme::blend(look.body, base.window_bg);
				RLColor title_bg = theme::blend(look.title, body_bg);
				RLColor cover_bg = theme::blend(look.cover_bg, body_bg);
				RLColor[5] roles = {
					look.role_secret,
					look.role_image,
					look.role_document,
					look.role_config,
					look.role_default,
				};
				for (int i = 0; i < 5; i++)
				{
					assert(theme::contrast(roles[i], body_bg) >= 3.0f);
					assert(theme::contrast(roles[i], title_bg) >= 3.0f);
					assert(theme::contrast(roles[i], cover_bg) >= 3.0f);
				}
				int role_count = style_distinct_role_count(roles);
				assert(role_count >= 4);
				if (theme::name(ti).compare_to("yun_dark") == 0 || theme::name(ti).compare_to("yun_light") == 0)
				{
					assert(role_count == 5);
				}
				for (usz pi = 0; pi < role_paths.len; pi++)
				{
					String path             = role_paths[pi];
					card::FileRole role     = card::file_role(path);
					RLColor language_accent = skin::language_color(path);
					RLColor fallback_accent = theme::current().icon_tint;
					RLColor title_color     = card::role_color_on(role, path, language_accent, true, title_bg);
					RLColor cover_color     = card::role_color_on(role, path, language_accent, true, cover_bg);
					assert(theme::contrast(title_color, title_bg) >= 3.0f);
					assert(theme::contrast(cover_color, cover_bg) >= 3.0f);
					RLColor title_nolang = card::role_color_on(role, path, fallback_accent, false, title_bg);
					RLColor cover_nolang = card::role_color_on(role, path, fallback_accent, false, cover_bg);
					assert(theme::contrast(title_nolang, title_bg) >= 3.0f);
					assert(theme::contrast(cover_nolang, cover_bg) >= 3.0f);
				}
			}
		}
	};
}

fn void test_content_tokens_use_actual_editor_and_markdown_backgrounds() @test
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
				CardLook look     = card_look();
				RLColor body_bg   = theme::blend(look.body, base.window_bg);
				RLColor title_bg  = theme::blend(look.title, body_bg);
				RLColor editor_bg = style_test_editor_bg(base, look, TEST_CARD_STYLES[ci]);
				RLColor alt_bg    = theme::mix(editor_bg, title_bg, 0.5f);
				assert(style_same_rgba(t.panel_bg, body_bg));
				assert(style_same_rgba(t.header_bg, title_bg));
				assert(style_same_rgba(t.panel_bg_alt, alt_bg));
				assert(style_same_rgba(t.hover_code_bg, alt_bg));
				assert(style_same_rgba(t.editor_gutter_bg, theme::mix(editor_bg, title_bg, 0.45f)));
				assert(style_same_rgba(t.focus_ring, look.focus));
				assert(style_same_rgba(t.card_focus, look.focus));
				assert(theme::contrast(t.card_dirty, title_bg) >= 3.0f);
				assert(theme::contrast(t.editor_gutter_text, t.editor_gutter_bg) >= 3.2f);
				RLColor selection_bg   = theme::blend(t.editor_selection, editor_bg);
				RLColor[4] content_bgs = { body_bg, editor_bg, alt_bg, selection_bg };
				RLColor[2] ink_tokens  = { t.editor_text, t.card_text };
				for (int k = 0; k < 2; k++)
				{
					for (int b = 0; b < 4; b++)
					{
						assert(theme::contrast(ink_tokens[k], content_bgs[b]) >= 4.5f);
					}
				}
				RLColor[4] diag_tokens = { t.diag_error, t.diag_warning, t.diag_info, t.diag_hint };
				for (int k = 0; k < 4; k++)
				{
					for (int b = 0; b < 4; b++)
					{
						assert(theme::contrast(diag_tokens[k], content_bgs[b]) >= 4.0f);
					}
				}
				RLColor[22] syn_tokens = {
					t.syn_keyword,
					t.syn_string,
					t.syn_comment,
					t.syn_number,
					t.syn_type,
					t.syn_function,
					t.syn_constant,
					t.syn_operator,
					t.syn_punctuation,
					t.syn_attribute,
					t.syn_module,
					t.syn_label,
					t.syn_boolean,
					t.syn_character,
					t.syn_escape,
					t.syn_parameter,
					t.syn_property,
					t.syn_builtin,
					t.syn_macro,
					t.syn_import,
					t.syn_keyword_type,
					t.syn_doc_comment,
				};
				for (int k = 0; k < 22; k++)
				{
					for (int b = 0; b < 4; b++)
					{
						assert(theme::contrast(syn_tokens[k], content_bgs[b]) >= 4.0f);
					}
				}
				RLColor[6] git_tokens = {
					t.git_added,
					t.git_modified,
					t.git_deleted,
					t.git_renamed,
					t.git_conflict,
					t.git_untracked,
				};
				for (int k = 0; k < 6; k++)
				{
					assert(theme::contrast(git_tokens[k], body_bg) >= 3.2f);
					assert(theme::contrast(git_tokens[k], editor_bg) >= 3.2f);
					assert(theme::contrast(git_tokens[k], alt_bg) >= 3.2f);
					assert(theme::contrast(git_tokens[k], title_bg) >= 3.2f);
				}
				assert(theme::contrast(t.panel_dim, editor_bg) >= 3.2f);
				assert(theme::contrast(t.panel_dim, alt_bg) >= 3.2f);
				assert(theme::contrast(t.panel_dim, title_bg) >= 3.2f);
				assert(theme::contrast(t.panel_text, alt_bg) >= 4.5f);
				assert(theme::contrast(t.link, body_bg) >= 4.5f);
				assert(theme::contrast(t.link, editor_bg) >= 4.5f);
				assert(theme::contrast(t.link, alt_bg) >= 4.5f);
				assert(theme::contrast(t.link, title_bg) >= 4.5f);
				end_card_theme();
			}
		}
	};
}

fn void test_content_cursor_and_selection_preserve_official_theme() @test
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
				CardLook look     = card_look();
				RLColor editor_bg = style_test_editor_bg(base, look, TEST_CARD_STYLES[ci]);
				assert(theme::contrast(t.editor_caret, editor_bg) >= 3.0f);
				if (theme::contrast(base.editor_caret, editor_bg) >= 3.0f)
				{
					assert(style_same_rgba(t.editor_caret, base.editor_caret));
				}
				assert(t.editor_selection[3] == base.editor_selection[3]);
				RLColor base_selection_bg = theme::blend(base.editor_selection, editor_bg);
				if (theme::contrast(base_selection_bg, editor_bg) >= 1.2f)
				{
					assert(style_same_rgba(t.editor_selection, base.editor_selection));
				}
				RLColor selection_bg = theme::blend(t.editor_selection, editor_bg);
				assert(theme::contrast(selection_bg, editor_bg) >= 1.2f);
				assert(theme::contrast(t.editor_text, selection_bg) >= 4.5f);
				assert(theme::contrast(t.editor_text, editor_bg) >= 4.5f);
				end_card_theme();
			}
		}
	};
}

fn void test_content_panel_control_chip_and_ui_tokens_readable() @test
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
				Theme* t = theme::current();
				assert(theme::contrast(t.header_text, t.header_bg) >= 4.5f);
				assert(theme::contrast(t.header_border, t.header_bg) >= 1.4f);
				assert(theme::contrast(t.panel_text, t.panel_bg) >= 4.5f);
				assert(theme::contrast(t.panel_text, t.panel_bg_alt) >= 4.5f);
				assert(theme::contrast(t.panel_text, t.header_bg) >= 4.5f);
				assert(theme::contrast(t.panel_dim, t.panel_bg) >= 3.2f);
				assert(theme::contrast(t.panel_dim, t.panel_bg_alt) >= 3.2f);
				assert(theme::contrast(t.panel_dim, t.header_bg) >= 3.2f);
				assert(theme::contrast(t.panel_dim, t.control_bg) >= 3.2f);
				assert(theme::contrast(t.panel_disabled, t.panel_bg) >= 3.0f);
				assert(theme::contrast(t.panel_disabled, t.panel_bg_alt) >= 3.0f);
				assert(theme::contrast(t.panel_disabled, t.header_bg) >= 3.0f);
				assert(theme::contrast(t.separator, t.header_bg) >= 1.35f);
				assert(theme::contrast(t.separator, t.panel_bg) >= 1.35f);
				assert(theme::contrast(t.panel_border, t.panel_bg) >= 1.4f);
				assert(theme::contrast(t.panel_border, t.panel_bg_alt) >= 1.4f);
				assert(style_same_rgba(t.control_bg, t.panel_field));
				assert(style_same_rgba(t.findbar_chip, t.chip_bg));
				assert(style_same_rgba(t.list_selected, t.panel_selected));
				RLColor[8] control_bgs = {
					t.control_bg,
					t.control_hover,
					t.control_pressed,
					t.control_selected,
					t.control_toggled,
					t.chip_bg,
					t.panel_bg,
					t.panel_bg_alt,
				};
				for (int b = 0; b < 8; b++)
				{
					assert(theme::contrast(t.control_text, control_bgs[b]) >= 4.5f);
				}
				assert(theme::contrast(t.control_text_disabled, t.control_disabled) >= 3.0f);
				assert(theme::contrast(t.control_text_disabled, t.control_bg) >= 3.0f);
				assert(theme::contrast(t.control_text_disabled, t.panel_bg) >= 3.0f);
				assert(theme::contrast(t.control_text_disabled, t.panel_bg_alt) >= 3.0f);
				assert(theme::contrast(t.control_border, t.control_bg) >= 1.5f);
				assert(theme::contrast(t.control_border, t.control_hover) >= 1.5f);
				assert(theme::contrast(t.control_border, t.control_pressed) >= 1.5f);
				RLColor[6] selection_bgs = {
					t.control_selected,
					t.control_toggled,
					t.panel_selected,
					t.list_selected,
					t.chip_bg,
					t.control_hover,
				};
				for (int b = 0; b < 6; b++)
				{
					assert(theme::contrast(t.selection_text, selection_bgs[b]) >= 4.5f);
				}
				RLColor[4] list_bgs = { t.panel_bg, t.panel_bg_alt, t.list_hover, t.list_selected };
				for (int b = 0; b < 4; b++)
				{
					assert(theme::contrast(t.list_text, list_bgs[b]) >= 4.5f);
					assert(theme::contrast(t.list_text_disabled, list_bgs[b]) >= 3.0f);
				}
				assert(theme::contrast(t.list_text_disabled, t.control_disabled) >= 3.0f);

				ui::PanelStyle panel = ui::panel_style();
				assert(style_same_rgba(panel.fill, t.panel_bg));
				assert(style_same_rgba(panel.header_bg, t.header_bg));
				assert(style_same_rgba(panel.header_text, t.header_text));
				assert(style_same_rgba(panel.separator, t.separator));
				assert(theme::contrast(panel.header_text, panel.header_bg) >= 4.5f);

				ui::TextFieldStyle field = ui::text_field_style();
				assert(style_same_rgba(field.bg, t.control_bg));
				assert(theme::contrast(field.text, field.bg) >= 4.5f);
				assert(theme::contrast(field.placeholder, field.bg) >= 3.2f);
				assert(theme::contrast(field.placeholder, t.control_disabled) >= 3.2f);
				assert(theme::contrast(field.caret, field.bg) >= 4.5f);
				assert(theme::contrast(field.focus_border, field.bg) >= 3.0f);

				ui::ButtonStyle button = ui::button_style();
				assert(theme::contrast(button.text, button.normal) >= 4.5f);
				assert(theme::contrast(button.text, button.hover) >= 4.5f);
				assert(theme::contrast(button.text, button.pressed) >= 4.5f);
				assert(theme::contrast(button.selected_text, button.selected) >= 4.5f);
				assert(theme::contrast(button.selected_text, button.toggled) >= 4.5f);
				assert(theme::contrast(button.text_disabled, button.disabled) >= 3.0f);

				ui::ChipStyle chip = ui::chip_style();
				assert(theme::contrast(chip.text, chip.bg) >= 4.5f);
				assert(theme::contrast(chip.text, chip.hover) >= 4.5f);
				assert(theme::contrast(chip.text, chip.pressed) >= 4.5f);
				assert(theme::contrast(chip.selected_text, chip.selected) >= 4.5f);
				end_card_theme();
			}
		}
	};
}

fn void test_language_accents_apply_to_document_config_and_code_roles() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		skin::set_card_style(skin::CardStyle.FLAT, settings::SettingLayer.PROJECT);
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			begin_card_theme();
			Theme* base      = theme::base();
			CardLook look    = card_look();
			RLColor body_bg  = theme::blend(look.body, base.window_bg);
			RLColor title_bg = theme::blend(look.title, body_bg);
			RLColor cover_bg = theme::blend(look.cover_bg, body_bg);
			RLColor fallback = theme::current().icon_tint;
			RLColor md_lang  = skin::language_color("README.md");
			RLColor js_lang  = skin::language_color("config.json");
			RLColor c3_lang  = skin::language_color("src/main.c3");

			assert(style_same_rgba(
				card::role_base_color(card::FileRole.DOCUMENT, "README.md", md_lang, true),
				md_lang
			));
			assert(style_same_rgba(
				card::role_base_color(card::FileRole.DOCUMENT, "notes.txt", md_lang, true),
				look.role_document
			));
			assert(style_same_rgba(
				card::role_base_color(card::FileRole.CONFIG, "config.json", js_lang, true),
				js_lang
			));
			assert(style_same_rgba(
				card::role_base_color(card::FileRole.CONFIG, ".env", js_lang, true),
				look.role_config
			));
			assert(style_same_rgba(card::role_base_color(card::FileRole.CODE, "src/main.c3", c3_lang, true), c3_lang));
			assert(style_same_rgba(
				card::role_base_color(card::FileRole.CODE, "src/main.c3", fallback, false),
				fallback
			));
			RLColor[3] title_targets = { title_bg, body_bg, cover_bg };
			String[] mapped_paths    = { "README.md", "config.json", "src/main.c3" };
			for (int p = 0; p < 3; p++)
			{
				card::FileRole role = card::file_role(mapped_paths[p]);
				RLColor lang        = skin::language_color(mapped_paths[p]);
				for (int b = 0; b < 3; b++)
				{
					RLColor lang_color = card::role_color_on(role, mapped_paths[p], lang, true, title_targets[b]);
					RLColor neutral    = card::role_color_on(role, mapped_paths[p], fallback, false, title_targets[b]);
					assert(theme::contrast(lang_color, title_targets[b]) >= 3.0f);
					assert(theme::contrast(neutral, title_targets[b]) >= 3.0f);
				}
			}
			RLColor doc_md  = card::role_color_on(card::FileRole.DOCUMENT, "README.md", md_lang, true, title_bg);
			RLColor doc_txt = card::role_color_on(card::FileRole.DOCUMENT, "notes.txt", md_lang, true, title_bg);
			assert(!style_same_rgb(doc_md, doc_txt));
			RLColor conf_json = card::role_color_on(card::FileRole.CONFIG, "config.json", js_lang, true, title_bg);
			RLColor conf_env  = card::role_color_on(card::FileRole.CONFIG, ".env", js_lang, true, title_bg);
			assert(!style_same_rgb(conf_json, conf_env));
			end_card_theme();
		}
	};
}

fn bool style_scan_is_digit(char c)
{
	return c >= '0' && c <= '9';
}

fn usz style_scan_skip_space(String line, usz index)
{
	while (index < line.len && (line[index] == ' ' || line[index] == '\t')) index++;
	return index;
}

fn bool style_scan_line_has_rgb_literal(String line)
{
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] != '{') continue;
		usz j      = i + 1;
		bool valid = true;
		for (int component = 0; component < 3; component++)
		{
			j = style_scan_skip_space(line, j);
			usz start = j;
			while (j < line.len && style_scan_is_digit(line[j])) j++;
			if (j == start || (j < line.len && (line[j] == '.' || line[j] == 'f' || line[j] == '_')))
			{
				valid = false;
				break;
			}
			j = style_scan_skip_space(line, j);
			if (component < 2)
			{
				if (j >= line.len || line[j] != ',')
				{
					valid = false;
					break;
				}
				j++;
			}
		}
		if (!valid) continue;
		j = style_scan_skip_space(line, j);
		if (j < line.len && line[j] == ',')
		{
			j = style_scan_skip_space(line, j + 1);
			usz start = j;
			while (j < line.len && style_scan_is_digit(line[j])) j++;
			if (j == start) continue;
			j = style_scan_skip_space(line, j);
		}
		if (j < line.len && line[j] == '}') return true;
	}
	return false;
}

const String[] STYLE_RGB_AUDIT_FILES = {
	"src/style/shapes.c3",
	"src/style/contrast.c3",
	"src/style/chrome.c3",
	"src/style/look.c3",
	"src/style/types.c3",
	"src/style/classic.c3",
	"src/style/paper.c3",
	"src/style/paper_card.c3",
	"src/style/paper_folder.c3",
	"src/style/blueprint.c3",
	"src/style/terminal.c3",
	"src/style/terminal_motifs.c3",
};

fn void test_card_fold_geometry_and_bounds() @test
{
	Rect r               = { .x = 10.0f, .y = 20.0f, .width = 260.0f, .height = 200.0f };
	Rect title           = { .x = 10.0f, .y = 20.0f, .width = 260.0f, .height = 34.0f };
	CardFrame open_frame = { .rect = r, .title = title, .px = 1.0f, .zoom = 1.0f, .open = true };
	assert(!card_fold_for(&open_frame, 18.0f).active);
	assert(!card_fold(&open_frame).active);

	CardFrame closed = { .rect = r, .title = title, .px = 1.0f, .zoom = 1.0f, .open = false };
	CardFold fold    = card_fold_for(&closed, 18.0f);
	assert(fold.active);
	assert(math::is_approx(fold.size, 18.0f, 0.001f));
	assert(fold.ear.x >= r.x - 0.001f);
	assert(fold.ear.y >= title.y + title.height - 0.001f);
	assert(fold.ear.x + fold.ear.width <= r.x + r.width + 0.001f);
	assert(fold.ear.y + fold.ear.height <= r.y + r.height + 0.001f);
	assert(math::is_approx(fold.ear.width, fold.size, 0.001f));
	assert(math::is_approx(fold.ear.height, fold.size, 0.001f));

	CardFrame lod_like = {
		.rect = r,
		.title = title,
		.px = 1.0f,
		.zoom = 4.0f,
		.open = false,
		.focused = true,
		.selected = true,
		.hovered = true,
	};
	CardFold base_fold = card_fold(&closed);
	CardFold lod_fold  = card_fold(&lod_like);
	assert(base_fold.active && lod_fold.active);
	assert(math::is_approx(lod_fold.size, base_fold.size, 0.001f));
	assert(math::is_approx(lod_fold.ear.x, base_fold.ear.x, 0.001f));
	assert(math::is_approx(lod_fold.ear.y, base_fold.ear.y, 0.001f));

	CardFrame short_card = {
		.rect = { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 35.0f },
		.title = { .x = 0.0f, .y = 0.0f, .width = 40.0f, .height = 34.0f },
		.px = 1.0f,
		.zoom = 1.0f,
		.open = false,
	};
	assert(!card_fold(&short_card).active);

	float[] widths  = { 4.0f, 40.0f, 100.0f, 400.0f };
	float[] heights = { 36.0f, 40.0f, 96.0f, 300.0f };
	float[] px_vals = { 1.0f, 2.0f };
	for (usz wi = 0; wi < widths.len; wi++)
	{
		for (usz hi = 0; hi < heights.len; hi++)
		{
			for (usz pi = 0; pi < px_vals.len; pi++)
			{
				float p         = px_vals[pi];
				float th        = math::min(heights[hi], 34.0f * p);
				Rect rr         = { .x = 5.0f, .y = 7.0f, .width = widths[wi], .height = heights[hi] * p };
				Rect tt         = { .x = rr.x, .y = rr.y, .width = rr.width, .height = th };
				CardFrame frame = { .rect = rr, .title = tt, .px = p, .zoom = 1.0f, .open = false };
				CardFold f      = card_fold_for(&frame, 18.0f);
				if (!f.active) continue;
				assert(f.size > 0.0f);
				assert(f.ear.x >= rr.x - 0.001f);
				assert(f.ear.y >= tt.y + tt.height - 0.001f);
				assert(f.ear.x + f.ear.width <= rr.x + rr.width + 0.001f);
				assert(f.ear.y + f.ear.height <= rr.y + rr.height + 0.001f);
			}
		}
	}
}

fn void test_all_styles_have_noticeable_shadows() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz t = 0; t < themes.len; t++)
		{
			assert(theme::set_by_name(themes[t]));
			bool light      = theme::base().light;
			int chord_alpha = light ? 100 : 180;
			for (usz i = 0; i < TEST_CARD_STYLES.len; i++)
			{
				skin::set_card_style(TEST_CARD_STYLES[i], settings::SettingLayer.PROJECT);
				begin_card_theme();
				CardLook look = card_look();
				assert(look.has_shadow);
				assert(look.shadow_offset >= 3.5f);
				assert(((int)look.shadow.a & 0xFF) >= chord_alpha);
				end_card_theme();
			}
			for (usz pi = 0; pi < TEST_PRESETS.len; pi++)
			{
				skin::set_preset(TEST_PRESETS[pi], settings::SettingLayer.PROJECT);
				sync_chrome();
				FolderLook look = folder_look();
				assert(((int)look.shadow.a & 0xFF) >= chord_alpha);
				assert(((int)theme::current().shadow.a & 0xFF) >= chord_alpha);
			}
		}
	};
}

fn void test_style_files_have_no_hardcoded_rgb_literals() @test
{
	@pool()
	{
		for (usz fi = 0; fi < STYLE_RGB_AUDIT_FILES.len; fi++)
		{
			String path  = STYLE_RGB_AUDIT_FILES[fi];
			char[]? data = file::load(tmem, path);
			if (catch err = data)
			{
				test_support::fail(string::format(tmem, "test setup: could not read %s", path));
				return;
			}
			String source  = (String)data;
			usz line_start = 0;
			int line_no    = 1;
			while (line_start <= source.len)
			{
				usz line_end = line_start;
				while (line_end < source.len && source[line_end] != '\n') line_end++;
				String line = source[line_start:line_end - line_start];
				if (style_scan_line_has_rgb_literal(line))
				{
					test_support::fail(
						string::format(tmem, "hardcoded RGB literal in %s:%d: %s", path, (long)line_no, line)
					);
				}
				if (line_end >= source.len) break;
				line_start = line_end + 1;
				line_no++;
			}
		}
	};
}
fn void test_shadow_layers_only_extend_down_and_right() @test
{
	Rect[] rects = {
		{ .x = 10.0f, .y = 20.0f, .width = 120.0f, .height = 80.0f },
		{ .x = -40.0f, .y = -30.0f, .width = 4.0f, .height = 4.0f },
		{ .x = 0.0f, .y = 0.0f, .width = 640.0f, .height = 480.0f },
	};
	float[] offsets_true = { 0.5f, 1.0f, 2.0f, 4.0f, 8.0f };
	float[] spreads      = { 0.0f, 1.0f, 3.0f, 8.0f };
	for (usz ri = 0; ri < rects.len; ri++)
	{
		Rect r = rects[ri];
		for (usz oi = 0; oi < offsets_true.len; oi++)
		{
			float ox = offsets_true[oi];
			float oy = offsets_true[oi];
			for (usz si = 0; si < spreads.len; si++)
			{
				float spread = spreads[si] * 0.4f;
				for (int layer = 1; layer <= 3; layer++)
				{
					float expand    = spread * (float)(layer - 1) * 0.5f;
					Rect layer_rect = shadow_layer_rect(r, ox, oy, expand);
					assert(layer_rect.x >= r.x + ox - 0.001f);
					assert(layer_rect.y >= r.y + oy - 0.001f);
					assert(layer_rect.x >= r.x - 0.001f);
					assert(layer_rect.y >= r.y - 0.001f);
					assert(math::is_approx(layer_rect.width, r.width + expand, 0.001f));
					assert(math::is_approx(layer_rect.height, r.height + expand, 0.001f));
					Rect right  = shadow_right_strip(r, ox, oy, expand);
					Rect bottom = shadow_bottom_strip(r, ox, oy, expand);
					assert(right.x >= r.x + r.width - 0.001f);
					assert(right.y >= r.y + oy - 0.001f);
					assert(bottom.x >= r.x + ox - 0.001f);
					assert(bottom.y >= r.y + r.height - 0.001f);
					float min_x = math::min(right.x, bottom.x);
					float min_y = math::min(right.y, bottom.y);
					float max_x = math::max(right.x + right.width, bottom.x + bottom.width);
					float max_y = math::max(right.y + right.height, bottom.y + bottom.height);
					assert(math::is_approx(min_x, r.x + math::min(r.width, ox), 0.001f));
					assert(math::is_approx(min_y, r.y + math::min(r.height, oy), 0.001f));
					assert(min_x >= r.x - 0.001f && min_y >= r.y - 0.001f);
					assert(math::is_approx(max_x, layer_rect.x + layer_rect.width, 0.001f));
					assert(math::is_approx(max_y, layer_rect.y + layer_rect.height, 0.001f));
				}
			}
		}
	}
}
fn void test_shadow_world_px_stays_screen_constant_across_zoom() @test
{
	float[] zooms = { 0.05f, 0.1f, 0.35f, 0.65f, 1.0f, 2.0f, 4.0f };
	for (usz i = 0; i < zooms.len; i++)
	{
		float zoom     = zooms[i];
		float world_px = shadow_world_px(1.0f, zoom);
		assert(math::is_approx(world_px * zoom, 1.0f, 0.001f));
		float scaled = shadow_world_px(2.5f, zoom);
		assert(math::is_approx(scaled * zoom, 2.5f, 0.001f));
	}
	assert(math::is_approx(shadow_world_px(0.0f, 1.0f), 1.0f, 0.001f));
	assert(math::is_approx(shadow_world_px(2.0f, 0.0f), 2.0f, 0.001f));
}

fn void test_editor_placeholder_is_subtle_and_polar() @test
{
	@pool()
	{
		test_support::reset_theme();
		defer test_support::reset_theme();
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[2] themes = { "yun_dark", "yun_light" };
		for (usz ti = 0; ti < themes.len; ti++)
		{
			assert(theme::set_by_name(themes[ti]));
			bool light = theme::base().light;
			for (usz si = 0; si < TEST_CARD_STYLES.len; si++)
			{
				skin::set_card_style(TEST_CARD_STYLES[si], settings::SettingLayer.PROJECT);
				begin_card_theme();
				Theme* t          = theme::current();
				Theme* base       = theme::base();
				RLColor editor_bg = style_card_body_bg(base, t.card_body);
				float ratio       = theme::contrast(t.editor_placeholder, editor_bg);
				assert(ratio >= 1.35f && ratio <= 2.6f);
				float bg_l          = theme::luminance(editor_bg);
				float fg_l          = theme::luminance(t.editor_text);
				float placeholder_l = theme::luminance(t.editor_placeholder);
				assert(theme::contrast(
					t.editor_placeholder,
					editor_bg
				) < theme::contrast(t.editor_placeholder, t.editor_text));
				if (light)
				{
					assert(placeholder_l < bg_l && placeholder_l > fg_l);
				}
				else
				{
					assert(placeholder_l > bg_l && placeholder_l < fg_l);
				}
				end_card_theme();
			}
		}
	};
}
fn void test_card_border_screen_thickness_stable_at_far_zoom() @test
{
	CardFrame near_f  = { .px = 1.0f, .zoom = 1.0f, .focused = false };
	CardFrame far_f   = { .px = 1.0f, .zoom = 0.1f, .focused = false };
	CardFrame focus_f = { .px = 1.0f, .zoom = 0.1f, .focused = true };
	float near_w      = card_border_thickness(&near_f, 1.0f);
	float far_w       = card_border_thickness(&far_f, 1.0f);
	float focus_w     = card_border_thickness(&focus_f, 2.0f);
	assert(math::is_approx(near_w * near_f.zoom, 1.0f, 0.001f));
	assert(math::is_approx(far_w * far_f.zoom, 1.0f, 0.001f));
	assert(math::is_approx(focus_w * focus_f.zoom, 2.0f, 0.001f));
	assert(far_w > near_w * 9.0f);
}
fn void test_title_rule_screen_thickness_stable_at_far_zoom() @test
{
	CardFrame near_f = { .px = 1.0f, .zoom = 1.0f };
	CardFrame far_f  = { .px = 1.0f, .zoom = 0.1f };
	float near_w     = title_rule_thickness(&near_f, 2.0f);
	float far_w      = title_rule_thickness(&far_f, 2.0f);
	assert(math::is_approx(near_w * near_f.zoom, 2.0f, 0.001f));
	assert(math::is_approx(far_w * far_f.zoom, 2.0f, 0.001f));
	assert(far_w > near_w * 9.0f);
}