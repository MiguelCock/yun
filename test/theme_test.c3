module yun::theme @test;

import raylib6::rl;
import yun::test_support;

fn void test_registry_non_empty()
{
	assert(count() >= 2);
	assert(name(0).len > 0);
	assert(label(0).len > 0);
}

fn void test_set_by_name_and_aliases()
{
	defer test_support::reset_theme();
	assert(set_by_name("yun_dark"));
	assert(current_name().compare_to("yun_dark") == 0);

	assert(set_by_name("dark"));
	assert(current_name().compare_to("yun_dark") == 0);

	assert(set_by_name("light"));
	assert(current_name().compare_to("yun_light") == 0);

	assert(set_by_name("dracula"));
	assert(current_name().compare_to("dracula") == 0);

	assert(!set_by_name("does_not_exist"));
	assert(current_name().compare_to("dracula") == 0);
}

fn void test_set_index_updates_current()
{
	defer test_support::reset_theme();
	set_index(index_of("nord"));
	assert(current_name().compare_to("nord") == 0);
	Theme* t = current();
	assert(t.window_bg[0] == 46 && t.window_bg[1] == 52 && t.window_bg[2] == 64);
}

fn void test_palettes_differ()
{
	defer test_support::reset_theme();
	set_by_name("yun_dark");
	RLColor dark_bg = current().window_bg;
	set_by_name("yun_light");
	RLColor light_bg = current().window_bg;
	assert(dark_bg[0] != light_bg[0] || dark_bg[1] != light_bg[1] || dark_bg[2] != light_bg[2]);
}

fn void test_next_cycles()
{
	defer test_support::reset_theme();
	set_index(0);
	next();
	assert(index() == 1);
	prev();
	assert(index() == 0);
}

fn void test_derived_syntax_colors()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		assert(!test_support::color_same_rgb(t.syn_keyword, t.syn_string));
		assert(!test_support::color_same_rgb(t.palette_red, t.palette_green));
		assert(!test_support::color_same_rgb(t.palette_blue, t.palette_yellow));
		assert(t.selection[3] != (char)0);
		assert(t.success[3] != (char)0);
		assert(t.palette_orange[3] != (char)0);
		assert(t.palette_brown[3] != (char)0);
		assert(t.syn_import[3] != (char)0 && t.syn_macro[3] != (char)0);
		assert(t.surface_deep[3] != (char)0 && t.cursor[3] != (char)0 && t.link[3] != (char)0);
	}
}

fn void test_theme_full_palette_complete()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		assert(t.surface_deep[3] != (char)0);
		assert(t.success[3] != (char)0);
		assert(t.selection[3] != (char)0);
		assert(t.overlay[3] != (char)0);
		assert(t.cursor[3] != (char)0);
		assert(t.link[3] != (char)0);
		assert(t.fg_subtle[3] != (char)0);
		assert(t.syn_import[3] != (char)0);
		assert(t.syn_macro[3] != (char)0);
		assert(t.syn_keyword_type[3] != (char)0);
		assert(t.syn_doc_comment[3] != (char)0);
		assert(t.palette_red[3] != (char)0);
		assert(t.palette_orange[3] != (char)0);
		assert(t.palette_yellow[3] != (char)0);
		assert(t.palette_green[3] != (char)0);
		assert(t.palette_teal[3] != (char)0);
		assert(t.palette_cyan[3] != (char)0);
		assert(t.palette_sky[3] != (char)0);
		assert(t.palette_blue[3] != (char)0);
		assert(t.palette_purple[3] != (char)0);
		assert(t.palette_pink[3] != (char)0);
		assert(t.palette_rose[3] != (char)0);
		assert(t.palette_peach[3] != (char)0);
		assert(t.palette_brown[3] != (char)0);
		float bg_l = luminance(t.window_bg);
		float fg_l = luminance(t.card_text);
		assert(t.light ? bg_l > fg_l : bg_l < fg_l);
	}
}

macro int theme_color_key(c)
{
	return (((int)(c)[0] & 0xFF) << 16) | (((int)(c)[1] & 0xFF) << 8) | ((int)(c)[2] & 0xFF);
}

macro bool theme_color_opaque(c)
{
	return (((int)(c)[3] & 0xFF) == 255);
}

macro bool theme_color_warm(c)
{
	return (((int)(c)[0] & 0xFF) > ((int)(c)[2] & 0xFF)) && (((int)(c)[1] & 0xFF) > ((int)(c)[2] & 0xFF));
}

macro bool theme_color_red_dominant(c)
{
	return (((int)(c)[0] & 0xFF) > ((int)(c)[1] & 0xFF)) && (((int)(c)[0] & 0xFF) > ((int)(c)[2] & 0xFF));
}

macro bool theme_color_cool(c)
{
	return (((int)(c)[2] & 0xFF) > ((int)(c)[0] & 0xFF)) && (((int)(c)[1] & 0xFF) > ((int)(c)[0] & 0xFF));
}

macro RLColor theme_palette_role(t, role)
{
	Theme* _t = t;
	int _role = role;
	switch (_role)
	{
		case 0:
			return _t.palette_red;
		case 1:
			return _t.palette_orange;
		case 2:
			return _t.palette_yellow;
		case 3:
			return _t.palette_green;
		case 4:
			return _t.palette_teal;
		case 5:
			return _t.palette_cyan;
		case 6:
			return _t.palette_sky;
		case 7:
			return _t.palette_blue;
		case 8:
			return _t.palette_purple;
		case 9:
			return _t.palette_pink;
		case 10:
			return _t.palette_rose;
		case 11:
			return _t.palette_peach;
		case 12:
			return _t.palette_brown;
		default:
			return _t.palette_brown;
	}
}

macro void theme_assert_palette(theme_name, expected)
{
	String _name    = theme_name;
	int[] _expected = expected;
	assert(set_by_name(_name));
	Theme* _t = current();
	for (int _i = 0; _i < 13; _i++)
	{
		RLColor _color = theme_palette_role(_t, _i);
		assert(theme_color_opaque(_color));
		assert(theme_color_key(_color) == _expected[_i]);
	}
}

fn void test_builtin_theme_palettes_match_official_roles()
{
	defer test_support::reset_theme();
	int[] dracula = {
		0xFF5555,
		0xFFB86C,
		0xF1FA8C,
		0x50FA7B,
		0x8BE9FD,
		0x8BE9FD,
		0x8BE9FD,
		0xBD93F9,
		0xBD93F9,
		0xFF79C6,
		0xFF79C6,
		0xFFB86C,
		0xFFB86C,
	};
	theme_assert_palette("dracula", dracula);
	int[] one_dark = {
		0xE06C75,
		0xD19A66,
		0xE5C07B,
		0x98C379,
		0x56B6C2,
		0x56B6C2,
		0x61AFEF,
		0x61AFEF,
		0xC678DD,
		0xC678DD,
		0xE06C75,
		0xD19A66,
		0xD19A66,
	};
	theme_assert_palette("one_dark", one_dark);
	int[] gruvbox_dark = {
		0xFB4934,
		0xFE8019,
		0xFABD2F,
		0xB8BB26,
		0x8EC07C,
		0x8EC07C,
		0x83A598,
		0x83A598,
		0xD3869B,
		0xD3869B,
		0xD3869B,
		0xFE8019,
		0x928374,
	};
	theme_assert_palette("gruvbox_dark", gruvbox_dark);
	int[] gruvbox_light = {
		0x9D0006,
		0xAF3A03,
		0xB57614,
		0x79740E,
		0x427B58,
		0x427B58,
		0x076678,
		0x076678,
		0x8F3F71,
		0x8F3F71,
		0x8F3F71,
		0xAF3A03,
		0x7C6F64,
	};
	theme_assert_palette("gruvbox_light", gruvbox_light);
	int[] nord = {
		0xBF616A,
		0xD08770,
		0xEBCB8B,
		0xA3BE8C,
		0x8FBCBB,
		0x88C0D0,
		0x88C0D0,
		0x5E81AC,
		0xB48EAD,
		0xB48EAD,
		0xBF616A,
		0xD08770,
		0xD08770,
	};
	theme_assert_palette("nord", nord);
	int[] mocha = {
		0xF38BA8,
		0xFAB387,
		0xF9E2AF,
		0xA6E3A1,
		0x94E2D5,
		0x74C7EC,
		0x89DCEB,
		0x89B4FA,
		0xCBA6F7,
		0xF5C2E7,
		0xF5E0DC,
		0xFAB387,
		0xEBA0AC,
	};
	theme_assert_palette("catppuccin_mocha", mocha);
	int[] latte = {
		0xD20F39,
		0xFE640B,
		0xDF8E1D,
		0x40A02B,
		0x179299,
		0x209FB5,
		0x04A5E5,
		0x1E66F5,
		0x8839EF,
		0xEA76CB,
		0xDC8A78,
		0xFE640B,
		0xE64553,
	};
	theme_assert_palette("catppuccin_latte", latte);
}

fn void test_palette_roles_are_well_formed_across_themes()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		for (int role = 0; role < 13; role++)
		{
			assert(theme_color_opaque(theme_palette_role(t, role)));
		}
		assert(theme_color_red_dominant(t.palette_red));
		assert(((int)t.palette_green[1] & 0xFF) > ((int)t.palette_green[2] & 0xFF));
		assert(!test_support::color_same_rgb(t.palette_green, t.palette_yellow));
		assert(((int)t.palette_blue[2] & 0xFF) > ((int)t.palette_blue[0] & 0xFF));
		assert(theme_color_red_dominant(t.palette_brown));
		assert(!test_support::color_same_rgb(t.palette_brown, t.palette_blue));
	}
}

fn void test_git_and_diag_roles_use_expected_palette_semantics()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		assert(theme_color_opaque(t.git_added));
		assert(test_support::color_same_rgb(t.git_added, t.palette_green));
		assert(!test_support::color_same_rgb(t.git_added, t.palette_yellow));
		assert(theme_color_opaque(t.git_modified));
		assert(test_support::color_same_rgb(t.git_modified, t.diag_warning));
		assert(theme_color_warm(t.git_modified));
		assert(theme_color_opaque(t.git_deleted));
		assert(test_support::color_same_rgb(t.git_deleted, t.diag_error));
		assert(theme_color_red_dominant(t.git_deleted));
		assert(theme_color_opaque(t.git_renamed));
		assert(test_support::color_same_rgb(t.git_renamed, t.diag_info));
		assert(theme_color_cool(t.git_renamed));
		assert(theme_color_opaque(t.git_conflict));
		assert(test_support::color_same_rgb(t.git_conflict, t.diag_error));
		assert(theme_color_opaque(t.git_untracked));
		assert(!test_support::color_same_rgb(t.git_untracked, t.git_added));
		assert(!test_support::color_same_rgb(t.git_untracked, t.git_deleted));
		assert(theme_color_opaque(t.diag_error));
		assert(theme_color_opaque(t.diag_warning));
		assert(theme_color_opaque(t.diag_info));
		assert(theme_color_opaque(t.diag_hint));
		assert(theme_color_red_dominant(t.diag_error));
		assert(theme_color_warm(t.diag_warning));
		assert(theme_color_cool(t.diag_info));
		assert(!test_support::color_same_rgb(t.diag_hint, t.window_bg));
		assert(!test_support::color_same_rgb(t.diag_hint, t.card_text));
	}
}

fn void test_link_selection_and_cursor_roles_are_semantic()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		assert(theme_color_opaque(t.link));
		assert(!test_support::color_same_rgb(t.link, t.window_bg));
		assert(!test_support::color_same_rgb(t.link, t.card_text));
		RLColor card_bg      = blend(t.card_body, t.window_bg);
		RLColor link_on_card = ensure_contrast(t.link, card_bg, 4.5f);
		assert(contrast(link_on_card, card_bg) >= 4.5f);
		assert(theme_color_opaque(t.success));
		assert(((int)t.selection[3] & 0xFF) > 0);
		RLColor selection_eff = blend(t.selection, t.window_bg);
		assert(!test_support::color_same_rgb(selection_eff, t.window_bg));
		assert(contrast(selection_eff, t.window_bg) >= 1.2f);
		assert(theme_color_opaque(t.cursor));
		assert(!test_support::color_same_rgb(t.cursor, t.window_bg));
		assert(contrast(t.editor_caret, card_bg) >= 3.0f);
	}
}

fn void test_shadow_overlay_and_deep_surface_differ_from_background()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t           = current();
		float bg_lum       = luminance(t.window_bg);
		RLColor shadow_eff = blend(t.shadow, t.window_bg);
		assert(!test_support::color_same_rgb(t.surface_deep, t.window_bg));
		assert(luminance(t.surface_deep) < bg_lum);
		assert(!test_support::color_same_rgb(shadow_eff, t.window_bg));
		assert(luminance(shadow_eff) < bg_lum);
		RLColor overlay_eff = blend(t.overlay, t.window_bg);
		assert(!test_support::color_same_rgb(overlay_eff, t.window_bg));
		assert(luminance(overlay_eff) < bg_lum);
		RLColor loading_eff = blend(t.loading_scrim, t.window_bg);
		assert(!test_support::color_same_rgb(loading_eff, t.window_bg));
		assert(luminance(loading_eff) < bg_lum);
		RLColor scrim_eff = blend(t.overlay_scrim, t.window_bg);
		assert(!test_support::color_same_rgb(scrim_eff, t.window_bg));
		assert(luminance(scrim_eff) < bg_lum);
	}
	assert(set_by_name("nord"));
	Theme* nord = current();
	assert(!test_support::color_same_rgb(nord.surface_deep, nord.window_bg));
	assert(!test_support::color_same_rgb(nord.shadow, nord.window_bg));
	assert(!test_support::color_same_rgb(nord.overlay, nord.window_bg));
}
fn void test_darker_variants_are_darker_than_base_themes()
{
	defer test_support::reset_theme();
	String[] pairs = {
		"yun_dark",
		"yun_dark_darker",
		"dracula",
		"dracula_darker",
		"one_dark",
		"one_dark_darker",
		"gruvbox_dark",
		"gruvbox_dark_darker",
		"nord",
		"nord_darker",
		"catppuccin_mocha",
		"catppuccin_mocha_darker",
	};
	for (usz i = 0; i < pairs.len; i += 2)
	{
		assert(set_by_name(pairs[i]));
		Theme* base      = current();
		float base_bg    = luminance(base.window_bg);
		float base_panel = luminance(base.panel_bg);
		float base_alt   = luminance(base.panel_bg_alt);
		float base_deep  = luminance(base.surface_deep);
		assert(!base.light);
		assert(set_by_name(pairs[i + 1]));
		Theme* darker = current();
		assert(!darker.light);
		assert(luminance(darker.window_bg) < base_bg);
		assert(luminance(darker.panel_bg) < base_panel);
		assert(luminance(darker.panel_bg_alt) < base_alt);
		assert(luminance(darker.surface_deep) < base_deep);
	}
}

fn void test_theme_labels_and_preview_colors()
{
	defer test_support::reset_theme();
	String[] themes = {
		"tokyo_night",
		"monokai",
		"solarized_dark",
		"solarized_light",
		"kanagawa",
		"rose_pine",
		"everforest_dark",
		"github_dark",
		"github_light",
	};
	for (usz i = 0; i < themes.len; i++)
	{
		int ti = index_of(themes[i]);
		assert(ti >= 0);
		assert(label(ti).len > 0);
		assert(label_for_name(themes[i]).compare_to(label(ti)) == 0);
		set_index(ti);
		Theme* t = current();
		assert(test_support::color_same_rgb(preview_bg(ti), t.window_bg));
		assert(test_support::color_same_rgb(preview_surface(ti), t.panel_bg));
		assert(test_support::color_same_rgb(preview_accent(ti), t.card_focus));
	}
	int dark = index_of("yun_dark");
	assert(dark >= 0);
	assert(label_for_name("dark").compare_to(label(dark)) == 0);
	assert(label_for_name("unknown_theme").compare_to("unknown_theme") == 0);
	assert(!test_support::color_same_rgb(preview_bg(0), preview_bg(count() - 1)));
}