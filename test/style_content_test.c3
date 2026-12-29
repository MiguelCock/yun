module yun::style;

import raylib6::rl;
import yun::card;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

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