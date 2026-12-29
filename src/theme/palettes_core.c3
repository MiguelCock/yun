module yun::theme;

import raylib6::rl;

struct ThemeSpec
{
	String name;
	String label;
	bool light;
	RLColor bg;
	RLColor fg;
	RLColor surface;
	RLColor surface_alt;
	RLColor surface_deep;
	RLColor border;
	RLColor accent;
	RLColor muted;
	RLColor error;
	RLColor warning;
	RLColor info;
	RLColor hint;
	RLColor success;
	RLColor selection;
	RLColor shadow;
	RLColor overlay;
	RLColor cursor;
	RLColor link;
	RLColor fg_subtle;
	RLColor syn_keyword;
	RLColor syn_string;
	RLColor syn_comment;
	RLColor syn_number;
	RLColor syn_type;
	RLColor syn_function;
	RLColor syn_constant;
	RLColor syn_operator;
	RLColor syn_punctuation;
	RLColor syn_attribute;
	RLColor syn_module;
	RLColor syn_label;
	RLColor syn_boolean;
	RLColor syn_character;
	RLColor syn_escape;
	RLColor syn_parameter;
	RLColor syn_property;
	RLColor syn_builtin;
	RLColor syn_import;
	RLColor syn_macro;
	RLColor syn_keyword_type;
	RLColor syn_doc_comment;
	// official palette roles; nearest official color when the theme lacks a hue
	RLColor palette_red;
	RLColor palette_orange;
	RLColor palette_yellow;
	RLColor palette_green;
	RLColor palette_teal;
	RLColor palette_cyan;
	RLColor palette_sky;
	RLColor palette_blue;
	RLColor palette_purple;
	RLColor palette_pink;
	RLColor palette_rose;
	RLColor palette_peach;
	RLColor palette_brown;
}

const ThemeSpec YUN_DARK = {
	.name = "yun_dark",
	.label = "Yun Dark",
	.light = false,
	.bg = { 24, 24, 28, 255 },
	.fg = { 210, 214, 222, 255 },
	.surface = { 32, 32, 38, 255 },
	.surface_alt = { 44, 44, 54, 255 },
	.surface_deep = { 18, 18, 22, 255 },
	.border = { 70, 70, 84, 255 },
	.accent = { 110, 170, 240, 255 },
	.muted = { 140, 150, 170, 255 },
	.error = { 240, 90, 90, 255 },
	.warning = { 230, 190, 80, 255 },
	.info = { 90, 160, 230, 255 },
	.hint = { 140, 150, 170, 255 },
	.success = { 120, 210, 150, 255 },
	.selection = { 68, 72, 92, 120 },
	.shadow = { 12, 12, 16, 255 },
	.overlay = { 12, 12, 16, 255 },
	.cursor = { 230, 234, 242, 255 },
	.link = { 110, 180, 250, 255 },
	.fg_subtle = { 160, 170, 190, 255 },
	.syn_keyword = { 197, 134, 192, 255 },
	.syn_string = { 152, 195, 121, 255 },
	.syn_comment = { 108, 112, 134, 255 },
	.syn_number = { 209, 154, 102, 255 },
	.syn_type = { 229, 192, 123, 255 },
	.syn_function = { 97, 175, 239, 255 },
	.syn_constant = { 209, 154, 102, 255 },
	.syn_operator = { 86, 182, 194, 255 },
	.syn_punctuation = { 150, 155, 170, 255 },
	.syn_attribute = { 229, 192, 123, 255 },
	.syn_module = { 229, 192, 123, 255 },
	.syn_label = { 97, 175, 239, 255 },
	.syn_boolean = { 209, 154, 102, 255 },
	.syn_character = { 152, 195, 121, 255 },
	.syn_escape = { 86, 182, 194, 255 },
	.syn_parameter = { 220, 190, 160, 255 },
	.syn_property = { 224, 108, 117, 255 },
	.syn_builtin = { 86, 182, 194, 255 },
	.syn_import = { 211, 160, 161, 255 },
	.syn_macro = { 204, 145, 142, 255 },
	.syn_keyword_type = { 211, 160, 161, 255 },
	.syn_doc_comment = { 115, 127, 132, 255 },
	.palette_red = { 240, 90, 90, 255 },
	.palette_orange = { 230, 160, 80, 255 },
	.palette_yellow = { 230, 200, 100, 255 },
	.palette_green = { 120, 210, 150, 255 },
	.palette_teal = { 86, 182, 194, 255 },
	.palette_cyan = { 100, 200, 220, 255 },
	.palette_sky = { 110, 170, 240, 255 },
	.palette_blue = { 110, 170, 240, 255 },
	.palette_purple = { 197, 134, 192, 255 },
	.palette_pink = { 224, 108, 160, 255 },
	.palette_rose = { 230, 150, 170, 255 },
	.palette_peach = { 240, 170, 130, 255 },
	.palette_brown = { 160, 120, 90, 255 },
};

const ThemeSpec YUN_LIGHT = {
	.name = "yun_light",
	.label = "Yun Light",
	.light = true,
	.bg = { 246, 246, 249, 255 },
	.fg = { 40, 42, 52, 255 },
	.surface = { 255, 255, 255, 255 },
	.surface_alt = { 236, 237, 242, 255 },
	.surface_deep = { 230, 232, 240, 255 },
	.border = { 205, 207, 215, 255 },
	.accent = { 60, 120, 220, 255 },
	.muted = { 120, 125, 140, 255 },
	.error = { 200, 50, 50, 255 },
	.warning = { 170, 120, 20, 255 },
	.info = { 30, 110, 190, 255 },
	.hint = { 120, 125, 140, 255 },
	.success = { 30, 130, 70, 255 },
	.selection = { 120, 140, 190, 90 },
	.shadow = { 150, 155, 170, 255 },
	.overlay = { 30, 35, 50, 255 },
	.cursor = { 20, 24, 34, 255 },
	.link = { 30, 90, 190, 255 },
	.fg_subtle = { 100, 105, 120, 255 },
	.syn_keyword = { 170, 40, 140, 255 },
	.syn_string = { 30, 120, 60, 255 },
	.syn_comment = { 140, 145, 155, 255 },
	.syn_number = { 160, 90, 20, 255 },
	.syn_type = { 140, 100, 20, 255 },
	.syn_function = { 30, 90, 190, 255 },
	.syn_constant = { 160, 90, 20, 255 },
	.syn_operator = { 20, 120, 140, 255 },
	.syn_punctuation = { 110, 115, 130, 255 },
	.syn_attribute = { 140, 100, 20, 255 },
	.syn_module = { 140, 100, 20, 255 },
	.syn_label = { 30, 90, 190, 255 },
	.syn_boolean = { 160, 90, 20, 255 },
	.syn_character = { 30, 120, 60, 255 },
	.syn_escape = { 20, 120, 140, 255 },
	.syn_parameter = { 140, 90, 60, 255 },
	.syn_property = { 190, 60, 70, 255 },
	.syn_builtin = { 20, 120, 140, 255 },
	.syn_import = { 156, 67, 86, 255 },
	.syn_macro = { 164, 67, 74, 255 },
	.syn_keyword_type = { 156, 67, 86, 255 },
	.syn_doc_comment = { 120, 140, 138, 255 },
	.palette_red = { 200, 50, 50, 255 },
	.palette_orange = { 200, 110, 30, 255 },
	.palette_yellow = { 180, 140, 30, 255 },
	.palette_green = { 30, 130, 70, 255 },
	.palette_teal = { 20, 120, 140, 255 },
	.palette_cyan = { 20, 130, 160, 255 },
	.palette_sky = { 40, 130, 220, 255 },
	.palette_blue = { 60, 120, 220, 255 },
	.palette_purple = { 150, 60, 170, 255 },
	.palette_pink = { 190, 60, 120, 255 },
	.palette_rose = { 190, 80, 110, 255 },
	.palette_peach = { 200, 120, 60, 255 },
	.palette_brown = { 140, 90, 50, 255 },
};