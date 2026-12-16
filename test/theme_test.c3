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
macro bool same_color(a, b)
{
	return (a)[0] == (b)[0] && (a)[1] == (b)[1] && (a)[2] == (b)[2];
}

fn void test_derived_syntax_colors()
{
	defer test_support::reset_theme();
	for (int i = 0; i < count(); i++)
	{
		set_index(i);
		Theme* t = current();
		assert(!same_color(t.syn_keyword, t.syn_string));
		assert(!same_color(t.palette_red, t.palette_green));
		assert(!same_color(t.palette_blue, t.palette_yellow));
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