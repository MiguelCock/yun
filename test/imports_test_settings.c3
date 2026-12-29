module yun::imports @test;

import raylib6::rl;
import yun::test_support;

fn void test_edit_debounce_elapsed()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.rescan_debounce = 0.25f;
	set_settings(s);
	assert(!edit_debounce_elapsed(10.0, 10.0));
	assert(!edit_debounce_elapsed(10.0, 10.2));
	assert(edit_debounce_elapsed(10.0, 10.25));
	assert(edit_debounce_elapsed(10.0, 11.0));

	s.rescan_debounce = 0.0f;
	set_settings(s);
	assert(edit_debounce_elapsed(10.0, 10.0));
}

fn void test_settings_clamps()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.line_thickness = -1.0f;
	s.hover_thickness = -2.0f;
	s.arrowhead_size = -3.0f;
	s.hit_tolerance = -4.0f;
	s.rescan_debounce = -1.0f;
	s.min_zoom = -1.0f;
	s.scan_workers = 99;
	set_settings(s);
	ImportSettings got = settings();
	assert(got.line_thickness >= 0.0f);
	assert(got.hover_thickness >= 0.0f);
	assert(got.arrowhead_size >= 0.0f);
	assert(got.hit_tolerance >= 0.0f);
	assert(got.rescan_debounce >= 0.0f);
	assert(got.min_zoom >= 0.001f);
	assert(got.scan_workers <= MAX_SCAN_WORKERS);
}

fn void test_resolve_scan_workers()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.scan_workers = 0;
	set_settings(s);
	assert(resolve_scan_workers() >= 1);
	assert(resolve_scan_workers() <= MAX_SCAN_WORKERS);

	s.scan_workers = 3;
	set_settings(s);
	assert(resolve_scan_workers() == 3);
}

fn void test_hit_test_disabled_gate()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = false;
	set_settings(s);
	ImportIndex index;
	RLCamera2D camera = { };
	assert(!index.hit_test(null, camera, { 0.0f, 0.0f }));
}

fn void test_parse_arrow_style()
{
	assert(parse_arrow_style("solid") == ArrowStyle.SOLID);
	assert(parse_arrow_style("dashed") == ArrowStyle.DASHED);
	assert(parse_arrow_style("dotted") == ArrowStyle.DOTTED);
	assert(parse_arrow_style("long-dash") == ArrowStyle.LONG_DASH);
	assert(parse_arrow_style("dash-dot") == ArrowStyle.DASH_DOT);
	assert(parse_arrow_style("nope") == ArrowStyle.SOLID);
	assert(parse_arrow_style("") == ArrowStyle.SOLID);
}

fn void test_draw_on_top_toggle()
{
	defer test_support::reset_imports();
	set_draw_on_top(true);
	assert(draw_on_top());
	set_draw_on_top(false);
	assert(!draw_on_top());
}

fn void test_arrow_mode_cycles_off_related_all_and_on_top()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = false;
	s.related_only = true;
	s.draw_on_top = false;
	set_settings(s);
	assert(mode() == ArrowMode.OFF);
	cycle_mode();
	assert(mode() == ArrowMode.RELATED);
	assert(!draw_on_top());
	cycle_mode();
	assert(mode() == ArrowMode.ALL);
	assert(!draw_on_top());
	cycle_mode();
	assert(mode() == ArrowMode.ALL_ON_TOP);
	assert(draw_on_top());
	assert(mode_name().compare_to("all on top") == 0);
	cycle_mode();
	assert(mode() == ArrowMode.OFF);
	assert(!draw_on_top());
}

fn void test_draw_on_top_overrides_related_only_and_prioritizes_all_on_top()
{
	defer test_support::reset_imports();
	ImportSettings s = settings();
	s.enabled = true;
	s.related_only = true;
	s.draw_on_top = true;
	set_settings(s);
	assert(!settings().related_only);
	assert(mode() == ArrowMode.ALL_ON_TOP);
	assert(draw_on_top());
	assert(!settings().related_only);
}