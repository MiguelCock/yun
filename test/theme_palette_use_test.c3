module yun::theme_palette_use;

import raylib6::rl;
import std::core::mem::alloc;
import std::io::file;
import yun::console;
import yun::highlight;
import yun::markdown;
import yun::settings;
import yun::skin;
import yun::style;
import yun::test_support;
import yun::theme;
import yun::topbar;

const String[] OWNED_PALETTE_FILES = {
	"src/style/shapes.c3",
	"src/style/contrast.c3",
	"src/style/chrome.c3",
	"src/style/look.c3",
	"src/style/classic.c3",
	"src/style/paper.c3",
	"src/style/paper_card.c3",
	"src/style/paper_folder.c3",
	"src/style/blueprint.c3",
	"src/style/terminal.c3",
	"src/style/terminal_motifs.c3",
	"src/settings_panel/actions.c3",
	"src/settings_panel/dropdown.c3",
	"src/settings_panel/geometry.c3",
	"src/settings_panel/input.c3",
	"src/settings_panel/model.c3",
	"src/settings_panel/mouse.c3",
	"src/settings_panel/rows.c3",
	"src/settings_panel/selection.c3",
	"src/settings_panel/settings_panel.c3",
	"src/settings_panel/skin_picker.c3",
	"src/settings_panel/skin_rows.c3",
	"src/settings_panel/skin_state.c3",
	"src/settings_panel/draw.c3",
	"src/settings_panel/draw_chrome.c3",
	"src/settings_panel/draw_keys.c3",
	"src/settings_panel/draw_rows.c3",
	"src/settings_panel/draw_skin.c3",
	"src/skin/model.c3",
	"src/skin/json.c3",
	"src/console/buffer.c3",
	"src/console/buffer_ansi.c3",
	"src/console/terminal.c3",
	"src/console/terminal_output.c3",
	"src/console/panel_draw.c3",
	"src/console/panel_draw_terminal.c3",
	"src/console/panel_draw_path.c3",
	"src/console/panel_draw_output.c3",
	"src/markdown/model.c3",
	"src/markdown/parse.c3",
	"src/markdown/parse_inline.c3",
	"src/markdown/layout.c3",
	"src/markdown/layout_inline.c3",
	"src/markdown/layout_table.c3",
	"src/markdown/view.c3",
	"src/highlight/model.c3",
	"src/highlight/queries.c3",
	"src/highlight/injections.c3",
	"src/highlight/roles.c3",
	"src/highlight/runs.c3",
	"src/highlight/highlighter.c3",
	"src/topbar/model.c3",
	"src/topbar/layout.c3",
	"src/topbar/status.c3",
	"src/topbar/input.c3",
	"src/topbar/draw.c3",
	"src/ui/ui.c3",
	"src/ui/motion.c3",
	"src/ui/surface.c3",
	"src/ui/overlay.c3",
	"src/ui/primitives.c3",
	"src/skin/config.c3",
	"src/skin/layers.c3",
	"src/skin/lifecycle.c3",
};

// Color-neutral image defaults and parse fallbacks are intentionally RGB literals.
const String[] RGB_LITERAL_EXCEPTIONS = {
	"parse_color(tint, { 255, 255, 255, 255 })",
	"parse_color(scrim, { 0, 0, 0, 0 })",
	"parse_color(value, { 255, 255, 255, 255 })",
	"parse_color(value, { 0, 0, 0, 0 })",
	".tint = { 255, 255, 255, 255 },",
	".scrim = { 0, 0, 0, 0 },",
};

const String[] LANGUAGE_ACCENT_PATHS = {
	"a.c3",
	"a.c",
	"a.cpp",
	"a.py",
	"a.js",
	"a.ts",
	"a.tsx",
	"a.go",
	"a.rs",
	"a.zig",
	"a.odin",
	"a.v",
	"a.nim",
	"a.java",
	"a.kt",
	"a.scala",
	"a.cs",
	"a.css",
	"a.scss",
	"a.sass",
	"a.less",
	"a.html",
	"a.xml",
	"a.vue",
	"a.lua",
	"a.php",
	"a.rb",
	"a.r",
	"a.jl",
	"a.hs",
	"a.gleam",
	"a.erl",
	"a.ex",
	"a.dart",
	"a.md",
	"a.sol",
	"a.json",
	"a.yaml",
	"a.toml",
	"a.sql",
	"a.sh",
	"a.dockerfile",
	"a.nix",
	"a.graphql",
	"a.tex",
	"a.diff",
};

fn bool palette_audit_same(RLColor a, RLColor b)
{
	return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

fn bool palette_audit_in_theme(RLColor color, Theme* t)
{
	if (palette_audit_same(color, t.palette_red)) return true;
	if (palette_audit_same(color, t.palette_orange)) return true;
	if (palette_audit_same(color, t.palette_yellow)) return true;
	if (palette_audit_same(color, t.palette_green)) return true;
	if (palette_audit_same(color, t.palette_teal)) return true;
	if (palette_audit_same(color, t.palette_cyan)) return true;
	if (palette_audit_same(color, t.palette_sky)) return true;
	if (palette_audit_same(color, t.palette_blue)) return true;
	if (palette_audit_same(color, t.palette_purple)) return true;
	if (palette_audit_same(color, t.palette_pink)) return true;
	if (palette_audit_same(color, t.palette_rose)) return true;
	if (palette_audit_same(color, t.palette_peach)) return true;
	return palette_audit_same(color, t.palette_brown);
}

fn bool palette_audit_is_digit(char c)
{
	return c >= '0' && c <= '9';
}

fn usz palette_audit_skip_space(String line, usz index)
{
	while (index < line.len && (line[index] == ' ' || line[index] == '\t')) index++;
	return index;
}

fn bool palette_audit_line_has_rgb_literal(String line)
{
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] != '{') continue;
		usz j      = i + 1;
		bool valid = true;
		for (int component = 0; component < 3; component++)
		{
			j = palette_audit_skip_space(line, j);
			usz start = j;
			while (j < line.len && palette_audit_is_digit(line[j])) j++;
			if (j == start || (j < line.len && (line[j] == '.' || line[j] == 'f' || line[j] == '_')))
			{
				valid = false;
				break;
			}
			j = palette_audit_skip_space(line, j);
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
		j = palette_audit_skip_space(line, j);
		if (j < line.len && line[j] == ',')
		{
			j = palette_audit_skip_space(line, j + 1);
			usz start = j;
			while (j < line.len && palette_audit_is_digit(line[j])) j++;
			if (j == start) continue;
			j = palette_audit_skip_space(line, j);
		}
		if (j < line.len && line[j] == '}') return true;
	}
	return false;
}

fn void test_language_accents_resolve_from_theme_palette() @test
{
	defer test_support::reset_theme();
	@pool()
	{
		RLColor[] seen = alloc::new_array(tmem, RLColor, LANGUAGE_ACCENT_PATHS.len);
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			Theme* t         = theme::current();
			RLColor bg       = theme::blend(t.card_body, t.window_bg);
			int unique_count = 0;
			for (usz pi = 0; pi < LANGUAGE_ACCENT_PATHS.len; pi++)
			{
				RLColor color = skin::language_color(LANGUAGE_ACCENT_PATHS[pi]);
				assert(color[3] == (char)255);
				assert(palette_audit_in_theme(color, t));
				RLColor readable = theme::ensure_contrast(color, bg, 3.0f);
				assert(theme::contrast(readable, bg) >= 3.0f);
				bool seen_before = false;
				for (int si = 0; si < unique_count; si++)
				{
					if (palette_audit_same(seen[si], color)) seen_before = true;
				}
				if (!seen_before)
				{
					seen[unique_count] = color;
					unique_count++;
				}
			}
			assert(unique_count >= 7);
			RLColor fallback = skin::language_color("a.unknown");
			assert(palette_audit_same(fallback, t.panel_dim));
		}
	};
}

fn void test_language_accents_change_with_theme_polarity() @test
{
	defer test_support::reset_theme();
	theme::set_index(theme::index_of("yun_dark"));
	RLColor[] dark = alloc::new_array(tmem, RLColor, LANGUAGE_ACCENT_PATHS.len);
	for (usz pi = 0; pi < LANGUAGE_ACCENT_PATHS.len; pi++)
	{
		dark[pi] = skin::language_color(LANGUAGE_ACCENT_PATHS[pi]);
	}
	theme::set_index(theme::index_of("yun_light"));
	for (usz pi = 0; pi < LANGUAGE_ACCENT_PATHS.len; pi++)
	{
		RLColor light = skin::language_color(LANGUAGE_ACCENT_PATHS[pi]);
		assert(!palette_audit_same(dark[pi], light));
	}
}

fn void test_ansi_palette_resolves_from_theme_palette() @test
{
	defer test_support::reset_theme();
	RLColor dark_bg  = { 20, 22, 26, 255 };
	RLColor light_bg = { 238, 236, 228, 255 };
	for (int ti = 0; ti < theme::count(); ti++)
	{
		theme::set_index(ti);
		Theme* t = theme::current();
		assert(palette_audit_same(console::ansi_basic(0, false), t.overlay));
		assert(palette_audit_same(console::ansi_basic(1, false), t.palette_red));
		assert(palette_audit_same(console::ansi_basic(2, false), t.palette_green));
		assert(palette_audit_same(console::ansi_basic(3, false), t.palette_yellow));
		assert(palette_audit_same(console::ansi_basic(4, false), t.palette_blue));
		assert(palette_audit_same(console::ansi_basic(5, false), t.palette_purple));
		assert(palette_audit_same(console::ansi_basic(6, false), t.palette_cyan));
		assert(palette_audit_same(console::ansi_basic(7, false), t.fg_subtle));
		assert(palette_audit_same(console::ansi_basic(0, true), t.panel_dim));
		assert(palette_audit_same(console::ansi_basic(7, true), t.panel_text));
		for (int i = 0; i < 8; i++)
		{
			RLColor normal = console::ansi_basic(i, false);
			RLColor bright = console::ansi_basic(i, true);
			assert(normal[3] == (char)255 && bright[3] == (char)255);
			assert(!palette_audit_same(normal, bright));
			assert(theme::contrast(console::ansi_readable_color(normal, dark_bg), dark_bg) >= 4.5f);
			assert(theme::contrast(console::ansi_readable_color(bright, light_bg), light_bg) >= 4.5f);
			assert(theme::contrast(console::ansi_readable_color(normal, t.panel_bg), t.panel_bg) >= 4.5f);
			assert(theme::contrast(console::ansi_readable_color(bright, t.panel_bg), t.panel_bg) >= 4.5f);
		}
		int[] indexes = { 16, 21, 46, 88, 196, 226, 231, 232, 250, 255 };
		foreach (int index : indexes)
		{
			RLColor color = console::ansi_256(index);
			assert(theme::contrast(console::ansi_readable_color(color, dark_bg), dark_bg) >= 4.5f);
			assert(theme::contrast(console::ansi_readable_color(color, light_bg), light_bg) >= 4.5f);
		}
	}
}

fn void test_ansi_palette_changes_with_theme_polarity() @test
{
	defer test_support::reset_theme();
	theme::set_index(theme::index_of("yun_dark"));
	RLColor[8] dark_normal;
	RLColor[8] dark_bright;
	for (int i = 0; i < 8; i++)
	{
		dark_normal[i] = console::ansi_basic(i, false);
		dark_bright[i] = console::ansi_basic(i, true);
	}
	theme::set_index(theme::index_of("yun_light"));
	for (int i = 0; i < 8; i++)
	{
		assert(!palette_audit_same(dark_normal[i], console::ansi_basic(i, false)));
		assert(!palette_audit_same(dark_bright[i], console::ansi_basic(i, true)));
	}
}

fn void test_topbar_contrast_candidates_follow_theme() @test
{
	defer test_support::reset_theme();
	for (int ti = 0; ti < theme::count(); ti++)
	{
		theme::set_index(ti);
		Theme* t     = theme::current();
		RLColor text = topbar::readable_text(t.topbar_text, t.topbar_bg, t.topbar_hover, t.topbar_button, 4.5f);
		assert(theme::contrast(text, t.topbar_bg) >= 4.5f);
		assert(theme::contrast(text, t.topbar_hover) >= 4.5f);
		assert(theme::contrast(text, t.topbar_button) >= 4.5f);
	}
}

fn void test_no_hardcoded_rgb_palette_literals_in_owned_files() @test
{
	@pool()
	{
		for (usz fi = 0; fi < OWNED_PALETTE_FILES.len; fi++)
		{
			String path  = OWNED_PALETTE_FILES[fi];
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
				if (palette_audit_line_has_rgb_literal(line))
				{
					bool allowed = false;
					for (usz ei = 0; ei < RGB_LITERAL_EXCEPTIONS.len; ei++)
					{
						if (line.contains(RGB_LITERAL_EXCEPTIONS[ei])) allowed = true;
					}
					if (!allowed)
					{
						test_support::fail(
							string::format(tmem, "hardcoded RGB literal in %s:%d: %s", path, (long)line_no, line)
						);
					}
				}
				if (line_end >= source.len) break;
				line_start = line_end + 1;
				line_no++;
			}
		}
	};
}
fn void test_link_roles_follow_theme_link_across_themes_and_presets() @test
{
	defer test_support::reset_theme();
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		String[] presets    = { "classic", "paper", "blueprint", "terminal" };
		RLColor first_link;
		bool have_first     = false;
		bool found_distinct = false;
		for (int ti = 0; ti < theme::count(); ti++)
		{
			theme::set_index(ti);
			for (usz pi = 0; pi < presets.len; pi++)
			{
				skin::set_preset(presets[pi], settings::SettingLayer.PROJECT);
				style::begin_card_theme();
				Theme* t              = theme::current();
				RLColor card_bg       = theme::blend(t.card_body, t.window_bg);
				RLColor expected_link = theme::ensure_contrast(t.link, card_bg, 4.5f);
				RLColor md_link       = markdown::style_color(markdown::MdStyle.LINK);
				RLColor uri_link      = highlight::role_color(highlight::SyntaxRole.URI);
				assert(palette_audit_same(md_link, expected_link));
				assert(palette_audit_same(uri_link, expected_link));
				assert(theme::contrast(md_link, card_bg) >= 4.5f);
				assert(theme::contrast(uri_link, card_bg) >= 4.5f);
				if (!have_first)
				{
					first_link = md_link;
					have_first = true;
				}
				else if (!palette_audit_same(md_link, first_link))
				{
					found_distinct = true;
				}
				style::end_card_theme();
			}
		}
		assert(found_distinct);
	};
}

fn void test_ansi_colors_follow_style_presets() @test
{
	defer test_support::reset_theme();
	@pool()
	{
		test_support::reset_skin(tmem);
		defer skin::shutdown();
		assert(theme::set_by_name("catppuccin_mocha"));
		skin::set_preset("classic", settings::SettingLayer.PROJECT);
		style::sync_chrome();

		console::ConsoleBuffer buffer;
		buffer.init(tmem);
		defer buffer.destroy();
		buffer.append_stdout("\x1b[97mW\x1b[0m \x1b[90mK\x1b[0m \x1b[31mR\x1b[0m\n");
		console::ConsoleTerminal term;
		term.init(tmem);
		defer term.destroy();
		term.resize(6, 2);
		term.feed("\x1b[97mW\x1b[90mK\x1b[31mR");

		Theme* classic             = theme::current();
		RLColor classic_text       = classic.panel_text;
		RLColor classic_dim        = classic.panel_dim;
		RLColor classic_bg         = classic.panel_bg;
		console::ConsoleLine* line = buffer.line_at(0);
		assert(line && line.span_count == 3);
		assert(palette_audit_same(line.spans[0].fg, classic_text));
		assert(palette_audit_same(line.spans[1].fg, classic_dim));
		assert(palette_audit_same(line.spans[2].fg, classic.palette_red));
		console::TermCell* cell_w = term.cell_at(0, 0);
		console::TermCell* cell_k = term.cell_at(1, 0);
		console::TermCell* cell_r = term.cell_at(2, 0);
		assert(cell_w && palette_audit_same(cell_w.fg, classic_text));
		assert(cell_k && palette_audit_same(cell_k.fg, classic_dim));
		assert(cell_r && palette_audit_same(cell_r.fg, classic.palette_red));

		skin::set_preset("terminal", settings::SettingLayer.PROJECT);
		style::sync_chrome();
		Theme* terminal  = theme::current();
		RLColor new_text = terminal.panel_text;
		RLColor new_dim  = terminal.panel_dim;
		RLColor new_bg   = terminal.panel_bg;
		assert(!palette_audit_same(
			classic_text,
			new_text
		) || !palette_audit_same(classic_dim, new_dim) || !palette_audit_same(classic_bg, new_bg));
		line = buffer.line_at(0);
		assert(line && line.span_count == 3);
		assert(palette_audit_same(line.spans[0].fg, new_text));
		assert(palette_audit_same(line.spans[1].fg, new_dim));
		assert(palette_audit_same(line.spans[2].fg, terminal.palette_red));
		assert(theme::contrast(console::ansi_readable_color(line.spans[0].fg, new_bg), new_bg) >= 4.5f);
		assert(theme::contrast(console::ansi_readable_color(line.spans[1].fg, new_bg), new_bg) >= 4.5f);
		cell_w = term.cell_at(0, 0);
		cell_k = term.cell_at(1, 0);
		cell_r = term.cell_at(2, 0);
		assert(cell_w && palette_audit_same(cell_w.fg, new_text));
		assert(cell_k && palette_audit_same(cell_k.fg, new_dim));
		assert(cell_r && palette_audit_same(cell_r.fg, terminal.palette_red));
		assert(theme::contrast(console::ansi_readable_color(cell_w.fg, new_bg), new_bg) >= 4.5f);
	};
}