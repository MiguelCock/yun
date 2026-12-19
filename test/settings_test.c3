module yun::settings @test;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::encoding::json;
import yun::editor;
import yun::test_support;
import yun::theme;

macro Object* parse_json_fixture(String text)
{
	Object*? parsed = json::parse(tmem, text);
	if (try value = parsed) return value;
	test_support::fail("test setup: invalid settings JSON fixture");
	return null;
}

macro Object* json_section(Object* root, String name)
{
	Object*? part = root.get(name);
	if (try value = part) return value;
	test_support::fail("test setup: missing settings JSON section");
	return null;
}

fn void test_defaults()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		assert(s.get_string(SettingId.APP_THEME).compare_to("dark") == 0);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 16);
		assert(s.get_bool(SettingId.APP_THEME) == false);
		assert(s.get_float(SettingId.EDITOR_FONT_SIZE) == 0.0);
		assert(s.source(SettingId.APP_THEME) == SettingLayer.DEFAULT);
		assert(s.source(SettingId.EDITOR_FONT_SIZE) == SettingLayer.DEFAULT);
		s.destroy();
	};
}

fn void test_layers_and_precedence()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		s.set_string(SettingId.APP_THEME, "nord", SettingLayer.GLOBAL);
		s.set_int(SettingId.EDITOR_FONT_SIZE, 20, SettingLayer.PROJECT);

		assert(s.get_string(SettingId.APP_THEME).compare_to("nord") == 0);
		assert(s.source(SettingId.APP_THEME) == SettingLayer.GLOBAL);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 20);
		assert(s.source(SettingId.EDITOR_FONT_SIZE) == SettingLayer.PROJECT);

		s.set_string(SettingId.APP_THEME, "dracula", SettingLayer.PROJECT);
		assert(s.get_string(SettingId.APP_THEME).compare_to("dracula") == 0);
		assert(s.source(SettingId.APP_THEME) == SettingLayer.PROJECT);
		s.destroy();
	};
}

fn void test_change_tracking()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		assert(!s.consume_change(SettingId.APP_THEME));
		s.set_string(SettingId.APP_THEME, "nord", SettingLayer.GLOBAL);
		assert(s.consume_change(SettingId.APP_THEME));
		assert(!s.consume_change(SettingId.APP_THEME));

		assert(!s.consume_change(SettingId.EDITOR_FONT_SIZE));
		s.mark_all_changed();
		assert(s.consume_change(SettingId.EDITOR_FONT_SIZE));
		s.destroy();
	};
}

fn void test_clamp_high()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);

		Object* root = parse_json_fixture("{\"editor\":{\"font_size\":999}}");
		Object* part = json_section(root, "editor");
		s.apply_section("editor", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 48);
		assert(warnings.len() == 0);

		s.destroy();
		warnings.free();
	};
}

fn void test_clamp_low()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);

		Object* root = parse_json_fixture("{\"editor\":{\"font_size\":1}}");
		Object* part = json_section(root, "editor");
		s.apply_section("editor", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 8);
		assert(warnings.len() == 0);

		s.destroy();
		warnings.free();
	};
}

fn void test_type_mismatch_warns()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);

		Object* root = parse_json_fixture("{\"editor\":{\"font_size\":\"big\"}}");
		Object* part = json_section(root, "editor");
		s.apply_section("editor", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 16);
		assert(warnings.len() == 1);

		s.destroy();
		warnings.free();
	};
}

fn void test_unknown_key_warns()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);

		Object* root = parse_json_fixture("{\"editor\":{\"nope\":1}}");
		Object* part = json_section(root, "editor");
		s.apply_section("editor", part, SettingLayer.GLOBAL, &warnings);
		assert(warnings.len() == 1);
		assert(warnings[0].compare_to("Unknown config key: editor.nope") == 0);

		s.destroy();
		warnings.free();
	};
}

fn void test_write_sections_roundtrip()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		s.set_string(SettingId.APP_THEME, "nord", SettingLayer.GLOBAL);
		s.set_int(SettingId.EDITOR_FONT_SIZE, 24, SettingLayer.GLOBAL);
		s.set_int(SettingId.CANVAS_GRID_CELL, 128, SettingLayer.GLOBAL);

		DString out;
		out.init(tmem, 256);
		out.append_string("{\n");
		s.write_sections(&out, SettingLayer.GLOBAL);
		out.append_string("  \"keymap\": {}\n}\n");

		Object* root = parse_json_fixture(out.str_view());
		Settings s2;
		s2.init(tmem);
		List{String} warnings;
		warnings.init(tmem);

		Object* app_section = json_section(root, "app");
		s2.apply_section("app", app_section, SettingLayer.GLOBAL, &warnings);
		Object* editor_section = json_section(root, "editor");
		s2.apply_section("editor", editor_section, SettingLayer.GLOBAL, &warnings);

		assert(s2.get_string(SettingId.APP_THEME).compare_to("nord") == 0);
		assert(s2.get_int(SettingId.EDITOR_FONT_SIZE) == 24);
		Object* canvas_section = json_section(root, "canvas");
		s2.apply_section("canvas", canvas_section, SettingLayer.GLOBAL, &warnings);
		assert(s2.get_int(SettingId.CANVAS_GRID_CELL) == 128);
		assert(warnings.len() == 0);
		s2.destroy();
		warnings.free();

		out.free();
		s.destroy();
	};
}

fn void test_font_bounds_match_editor()
{
	assert(SETTINGS[(int)SettingId.EDITOR_FONT_SIZE].min == (double)editor::FONT_SIZE_MIN);
	assert(SETTINGS[(int)SettingId.EDITOR_FONT_SIZE].max == (double)editor::FONT_SIZE_MAX);
	assert(SETTINGS[(int)SettingId.EDITOR_FONT_SIZE].fallback.i == editor::FONT_SIZE_DEFAULT);
}

fn void test_clear_falls_back()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		s.set_string(SettingId.APP_THEME, "nord", SettingLayer.GLOBAL);
		s.set_int(SettingId.EDITOR_FONT_SIZE, 20, SettingLayer.PROJECT);
		assert(s.source(SettingId.EDITOR_FONT_SIZE) == SettingLayer.PROJECT);

		s.clear(SettingId.EDITOR_FONT_SIZE, SettingLayer.PROJECT);
		assert(s.source(SettingId.EDITOR_FONT_SIZE) == SettingLayer.DEFAULT);
		assert(s.get_int(SettingId.EDITOR_FONT_SIZE) == 16);

		s.clear(SettingId.APP_THEME, SettingLayer.GLOBAL);
		assert(s.source(SettingId.APP_THEME) == SettingLayer.DEFAULT);
		assert(s.get_string(SettingId.APP_THEME).compare_to("dark") == 0);
		s.destroy();
	};
}

fn void test_theme_options_match_theme_module()
{
	assert(SETTINGS[(int)SettingId.APP_THEME].kind == SettingKind.ENUM);
	String[] options = SETTINGS[(int)SettingId.APP_THEME].options;
	assert(options.len == (usz)theme::count());
	for (int i = 0; i < theme::count(); i++)
	{
		assert(options[(usz)i].compare_to(theme::name(i)) == 0);
	}
}

fn void test_topbar_position_options()
{
	assert(SETTINGS[(int)SettingId.APP_TOPBAR_POSITION].kind == SettingKind.ENUM);
	assert(SETTINGS[(int)SettingId.APP_TOPBAR_POSITION].fallback.s.compare_to("top") == 0);
	String[] options = SETTINGS[(int)SettingId.APP_TOPBAR_POSITION].options;
	assert(options.len == 4);
	assert(options[0].compare_to("top") == 0);
	assert(options[1].compare_to("bottom") == 0);
	assert(options[2].compare_to("left") == 0);
	assert(options[3].compare_to("right") == 0);
}

fn void test_editor_defaults()
{
	assert(SETTINGS[(int)SettingId.EDITOR_FONT_SIZE].fallback.i == 16);
	assert(SETTINGS[(int)SettingId.EDITOR_FONT_FAMILY].fallback.s.compare_to("JetBrains Mono") == 0);
	assert(SETTINGS[(int)SettingId.EDITOR_LINE_HEIGHT].fallback.f == 1.25);
	assert(SETTINGS[(int)SettingId.EDITOR_PADDING_X].fallback.i == 8);
	assert(SETTINGS[(int)SettingId.EDITOR_PADDING_Y].fallback.i == 6);
	assert(SETTINGS[(int)SettingId.EDITOR_INDENT_STYLE].fallback.s.compare_to("tabs") == 0);
	assert(SETTINGS[(int)SettingId.EDITOR_INDENT_WIDTH].fallback.i == 4);
	assert(SETTINGS[(int)SettingId.EDITOR_AUTO_INDENT].fallback.b);
	assert(SETTINGS[(int)SettingId.EDITOR_AUTO_CLOSING_PAIRS].fallback.b);
	assert(SETTINGS[(int)SettingId.EDITOR_AUTO_CLOSING_PAIRS].section.compare_to("editor") == 0);
	assert(SETTINGS[(int)SettingId.EDITOR_AUTO_CLOSING_PAIRS].key.compare_to("auto_closing_pairs") == 0);
	assert(SETTINGS[(int)SettingId.EDITOR_AUTO_CLOSING_PAIRS].kind == SettingKind.BOOL);
	assert(page_for(SettingId.EDITOR_AUTO_CLOSING_PAIRS) == SettingPage.EDITOR);
	assert(group_for(SettingId.EDITOR_AUTO_CLOSING_PAIRS).compare_to("Text") == 0);
	assert(SETTINGS[(int)SettingId.EDITOR_CARET_BLINK_MS].fallback.i == 500);
	assert(SETTINGS[(int)SettingId.EDITOR_SCROLL_MARGIN_LINES].fallback.i == 1);
	assert(SETTINGS[(int)SettingId.EDITOR_WHEEL_SCROLL_LINES].fallback.i == 3);
	assert(SETTINGS[(int)SettingId.EDITOR_SHOW_LINE_NUMBERS].fallback.b);
	assert(SETTINGS[(int)SettingId.EDITOR_HIGHLIGHT_MAX_MB].fallback.i == 4);
}

fn void test_font_options_hook()
{
	test_support::reset_settings();
	defer test_support::reset_settings();
	String[] opts = { "A", "B" };
	set_font_options(opts);
	assert(setting_options(SettingId.EDITOR_FONT_FAMILY).len == 2);
	assert(setting_options(SettingId.APP_UI_FONT_FAMILY).len == 2);
	assert(setting_options(SettingId.EDITOR_INDENT_STYLE).len == 2);
	set_font_options({ });
	assert(setting_options(SettingId.EDITOR_FONT_FAMILY).len == 1);
	assert(setting_options(SettingId.APP_UI_FONT_FAMILY).len == 1);
}

fn void test_ui_font_defaults()
{
	assert(SETTINGS[(int)SettingId.APP_UI_FONT_FAMILY].kind == SettingKind.ENUM);
	assert(SETTINGS[(int)SettingId.APP_UI_FONT_FAMILY].fallback.s.compare_to("JetBrains Mono") == 0);
	assert(SETTINGS[(int)SettingId.APP_UI_FONT_SIZE].fallback.i == 16);
}

fn void test_editor_clamp()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);
		Object* root = parse_json_fixture("{\"editor\":{\"indent_width\":999}}");
		Object* part = json_section(root, "editor");
		s.apply_section("editor", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.EDITOR_INDENT_WIDTH) == 16);
		s.destroy();
		warnings.free();
	};
}

fn void test_canvas_defaults()
{
	assert(SETTINGS[(int)SettingId.CANVAS_ZOOM_MIN].fallback.f == 0.1);
	assert(SETTINGS[(int)SettingId.CANVAS_ZOOM_MAX].fallback.f == 8.0);
	assert(SETTINGS[(int)SettingId.CANVAS_ZOOM_STEP].fallback.f == 1.1);
	assert(SETTINGS[(int)SettingId.CANVAS_KEY_PAN_STEP].fallback.f == 48.0);
	assert(SETTINGS[(int)SettingId.CANVAS_PAN_SMOOTHING].fallback.f == 20.0);
	assert(SETTINGS[(int)SettingId.CANVAS_ZOOM_SMOOTHING].fallback.f == 16.0);
	assert(SETTINGS[(int)SettingId.CANVAS_SMOOTHING].fallback.b);
	assert(SETTINGS[(int)SettingId.CANVAS_FOLLOW_SELECTION].fallback.b);
	assert(SETTINGS[(int)SettingId.CANVAS_INERTIA_FRICTION].fallback.f == 0.9);
	assert(SETTINGS[(int)SettingId.CANVAS_INERTIA_MIN_SPEED].fallback.f == 5.0);
	assert(SETTINGS[(int)SettingId.CANVAS_DRAG_THRESHOLD].fallback.f == 4.0);
	assert(SETTINGS[(int)SettingId.CANVAS_MAX_PAN_DELTA].fallback.f == 200.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID].fallback.b);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CELL].fallback.i == 64);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_LINE_WIDTH].kind == SettingKind.FLOAT);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_LINE_WIDTH].fallback.f == 1.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_LINE_WIDTH].min == 0.25);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_LINE_WIDTH].max == 8.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_LINE_WIDTH].step == 0.25);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].kind == SettingKind.FLOAT);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].fallback.f == 1.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].min == 0.25);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].min > 0.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].max == 8.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_DOT_RADIUS].step == 0.25);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CROSS_SIZE].kind == SettingKind.FLOAT);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CROSS_SIZE].fallback.f == 2.5);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CROSS_SIZE].min == 0.5);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CROSS_SIZE].max == 16.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_CROSS_SIZE].step == 0.25);
	assert(page_for(SettingId.CANVAS_GRID_LINE_WIDTH) == SettingPage.CANVAS);
	assert(page_for(SettingId.CANVAS_GRID_DOT_RADIUS) == SettingPage.CANVAS);
	assert(page_for(SettingId.CANVAS_GRID_CROSS_SIZE) == SettingPage.CANVAS);
	assert(group_for(SettingId.CANVAS_GRID_LINE_WIDTH).compare_to("Grid") == 0);
	assert(group_for(SettingId.CANVAS_GRID_DOT_RADIUS).compare_to("Grid") == 0);
	assert(group_for(SettingId.CANVAS_GRID_CROSS_SIZE).compare_to("Grid") == 0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_MIN_PX].fallback.f == 16.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_MAX_PX].fallback.f == 64.0);
	assert(SETTINGS[(int)SettingId.CANVAS_GRID_STYLE].fallback.s.compare_to("lines") == 0);
	assert(setting_options(SettingId.CANVAS_GRID_STYLE).len == 4);
	assert(SETTINGS[(int)SettingId.CANVAS_JUMP_ZOOM_MIN].fallback.f == 0.6);
	assert(SETTINGS[(int)SettingId.CANVAS_JUMP_ZOOM_TARGET].fallback.f == 1.0);
	assert(SETTINGS[(int)SettingId.MINIMAP_ENABLED].fallback.b);
	assert(SETTINGS[(int)SettingId.MINIMAP_SIZE].fallback.f == 1.0);
	assert(SETTINGS[(int)SettingId.MINIMAP_ZOOM_THRESHOLD].fallback.f == 0.0);
	assert(SETTINGS[(int)SettingId.MINIMAP_ZOOM_THRESHOLD].description.compare_to(
		"Hide the minimap at or above this zoom; 0 keeps it always visible."
	) == 0);
}

fn void test_canvas_clamp()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);
		Object* root = parse_json_fixture(
			"{\"canvas\":{\"grid_cell\":9999,\"zoom_min\":0.0001,\"grid_min_px\":500,"
				"\"grid_line_width\":0.0,\"grid_dot_radius\":0.0,\"grid_cross_size\":999.0}}"
		);
		Object* part = json_section(root, "canvas");
		s.apply_section("canvas", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.CANVAS_GRID_CELL) == 512);
		assert(s.get_float(SettingId.CANVAS_ZOOM_MIN) == 0.01);
		assert(s.get_float(SettingId.CANVAS_GRID_MIN_PX) == 128.0);
		assert(s.get_float(SettingId.CANVAS_GRID_LINE_WIDTH) == 0.25);
		assert(s.get_float(SettingId.CANVAS_GRID_DOT_RADIUS) == 0.25);
		assert(s.get_float(SettingId.CANVAS_GRID_CROSS_SIZE) == 16.0);
		s.destroy();
		warnings.free();
	};
}

fn void test_arrows_defaults()
{
	assert(SETTINGS[(int)SettingId.ARROWS_ENABLED].fallback.b);
	assert(SETTINGS[(int)SettingId.ARROWS_RELATED_ONLY].fallback.b);
	assert(!SETTINGS[(int)SettingId.ARROWS_DRAW_ON_TOP].fallback.b);
	assert(SETTINGS[(int)SettingId.ARROWS_MIN_ZOOM].fallback.f == 0.05);
	assert(SETTINGS[(int)SettingId.ARROWS_LABELS].fallback.b);
	assert(SETTINGS[(int)SettingId.ARROWS_LINE_THICKNESS].fallback.f == 2.0);
	assert(SETTINGS[(int)SettingId.ARROWS_HOVER_THICKNESS].fallback.f == 3.6);
	assert(SETTINGS[(int)SettingId.ARROWS_ARROWHEAD_SIZE].fallback.f == 10.0);
	assert(SETTINGS[(int)SettingId.ARROWS_HIT_TOLERANCE].fallback.f == 6.0);
	assert(SETTINGS[(int)SettingId.ARROWS_RESCAN_DEBOUNCE].fallback.f == 0.15);
	assert(SETTINGS[(int)SettingId.ARROWS_SCAN_WORKERS].fallback.i == 0);
}

fn void test_legacy_arrow_keys_are_ignored()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);
		Object* root = parse_json_fixture(
			"{\"arrows\":{\"aggregation\":\"folder\",\"show_internal\":true,\"show_external\":true,"
				"\"external_style\":\"dashed\"}}"
		);
		Object* part = json_section(root, "arrows");
		s.apply_section("arrows", part, SettingLayer.GLOBAL, &warnings);
		assert(warnings.len() == 0);
		assert(s.get_bool(SettingId.ARROWS_RELATED_ONLY));
		s.destroy();
		warnings.free();
	};
}

fn void test_arrows_clamp()
{
	@pool()
	{
		Settings s;
		s.init(tmem);
		List{String} warnings;
		warnings.init(tmem);
		Object* root = parse_json_fixture(
			"{\"arrows\":{\"scan_workers\":99,\"line_thickness\":0.0,\"arrowhead_size\":999,\"min_zoom\":99}}"
		);
		Object* part = json_section(root, "arrows");
		s.apply_section("arrows", part, SettingLayer.GLOBAL, &warnings);
		assert(s.get_int(SettingId.ARROWS_SCAN_WORKERS) == 8);
		assert(s.get_float(SettingId.ARROWS_LINE_THICKNESS) == 0.5);
		assert(s.get_float(SettingId.ARROWS_ARROWHEAD_SIZE) == 40.0);
		assert(s.get_float(SettingId.ARROWS_MIN_ZOOM) == 0.5);
		s.destroy();
		warnings.free();
	};
}
fn void test_grid_snap_defaults()
{
	SettingSpec snap = spec(SettingId.CANVAS_SNAP_TO_GRID);
	assert(snap.kind == SettingKind.BOOL);
	assert(snap.fallback.b);
	SettingSpec step = spec(SettingId.CANVAS_SNAP_STEP);
	assert(step.fallback.i == 0);
}
fn void test_console_settings_defaults()
{
	assert(spec(SettingId.CONSOLE_WHEEL_LINES).fallback.i == 3);
	assert(spec(SettingId.CONSOLE_ANSI_COLORS).fallback.b);
	assert(spec(SettingId.CONSOLE_SHOW_HEADERS).fallback.b);
	assert(!spec(SettingId.CONSOLE_CLEAR_ON_RUN).fallback.b);
	assert(!spec(SettingId.CONSOLE_KILL_ON_CLOSE).fallback.b);
	assert(spec(SettingId.CONSOLE_NOTIFY).fallback.s.compare_to("failure") == 0);
	assert(spec(SettingId.CONSOLE_PERSIST_HISTORY).fallback.b);
	assert(spec(SettingId.CONSOLE_RESTORE_SESSIONS).fallback.b);
	assert(spec(SettingId.CONSOLE_PTY).fallback.b);
	assert(spec(SettingId.CONSOLE_PTY).description.contains("persistent PTY"));
	assert(spec(SettingId.CONSOLE_SHELL).kind == SettingKind.STRING);
	assert(spec(SettingId.CONSOLE_SHELL).fallback.s.len == 0);
	assert(page_for(SettingId.CONSOLE_SHELL) == SettingPage.CONSOLE);
	assert(group_for(SettingId.CONSOLE_PTY).compare_to("Terminal") == 0);
	assert(group_for(SettingId.CONSOLE_SHELL).compare_to("Terminal") == 0);
}
fn void test_git_settings_defaults()
{
	assert(spec(SettingId.GIT_BINARY).section.compare_to("git") == 0);
	assert(spec(SettingId.GIT_BINARY).fallback.s.compare_to("git") == 0);
	assert(spec(SettingId.GIT_AUTO_REFRESH).fallback.b);
	assert(spec(SettingId.GIT_DEBOUNCE_MS).fallback.i == 250);
	assert(spec(SettingId.GIT_CONFIRM_DISCARD).fallback.b);
	assert(spec(SettingId.GIT_DEFAULT_REMOTE).fallback.s.compare_to("origin") == 0);
	assert(page_for(SettingId.GIT_BINARY) == SettingPage.INTEGRATIONS);
	assert(group_for(SettingId.GIT_BINARY).compare_to("Git") == 0);
}