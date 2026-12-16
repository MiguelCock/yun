module yun::theme_palette_use;

import raylib6::rl;
import std::core::mem::alloc;
import std::io::file;
import yun::console;
import yun::skin;
import yun::test_support;
import yun::theme;
import yun::topbar;

const String[] OWNED_PALETTE_FILES = {
	"src/skin/model.c3",
	"src/console/buffer.c3",
	"src/topbar.c3",
	"src/ui/ui.c3",
	"src/skin/skin.c3",
};

// Color-neutral image defaults and parse fallbacks are intentionally RGB literals.
const String[] RGB_LITERAL_EXCEPTIONS = {
	"parse_color(tint, { 255, 255, 255, 255 })",
	"parse_color(scrim, { 0, 0, 0, 0 })",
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
			assert(unique_count >= 8);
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