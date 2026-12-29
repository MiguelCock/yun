module yun::style;

import raylib6::rl;
import std::io::file;
import yun::card;
import yun::settings;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::ui;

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