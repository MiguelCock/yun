module yun::theme;

import raylib6::rl;
import std::math;

struct Theme
{
	bool light;
	RLColor surface_deep;
	RLColor success;
	RLColor selection;
	RLColor overlay;
	RLColor cursor;
	RLColor link;
	RLColor fg_subtle;
	// canvas
	RLColor window_bg;
	RLColor grid_minor;
	RLColor grid_major;
	// cards
	RLColor card_body;
	RLColor card_title;
	RLColor card_paper_body;
	RLColor card_paper_title;
	RLColor card_glass_body;
	RLColor card_glass_title;
	RLColor icon_tint;
	RLColor card_border;
	RLColor card_focus;
	RLColor card_text;
	RLColor card_dirty;
	// git
	RLColor git_added;
	RLColor git_modified;
	RLColor git_deleted;
	RLColor git_renamed;
	RLColor git_conflict;
	RLColor git_untracked;
	// folder clusters
	RLColor cluster_body;
	RLColor cluster_border;
	RLColor cluster_title;
	RLColor cluster_text;
	// editor
	RLColor editor_text;
	RLColor editor_placeholder;
	RLColor editor_caret;
	RLColor editor_gutter_bg;
	RLColor editor_gutter_text;
	RLColor editor_current_line;
	RLColor editor_scrollbar;
	RLColor editor_handle;
	RLColor editor_match;
	RLColor editor_match_current;
	RLColor editor_selection;
	// diagnostics
	RLColor diag_error;
	RLColor diag_warning;
	RLColor diag_info;
	RLColor diag_hint;
	// import arrows
	RLColor import_solid;
	RLColor import_external;
	RLColor import_label;
	RLColor import_solid_dim;
	RLColor import_external_dim;
	RLColor import_label_dim;
	RLColor import_solid_hover;
	RLColor import_external_hover;
	// top bar
	RLColor topbar_bg;
	RLColor topbar_border;
	RLColor topbar_button;
	RLColor topbar_hover;
	RLColor topbar_text;
	RLColor topbar_disabled;
	RLColor topbar_name;
	RLColor topbar_error;
	RLColor topbar_warning;
	// minimap
	RLColor minimap_bg;
	RLColor minimap_border;
	RLColor minimap_cluster;
	RLColor minimap_card;
	RLColor minimap_viewport;
	// notifications
	RLColor notice_bg;
	RLColor notice_text;
	// loading overlay
	RLColor loading_scrim;
	RLColor loading_panel;
	RLColor loading_border;
	RLColor loading_title;
	RLColor loading_status;
	RLColor loading_hint;
	// generic panels (browser, palette, problems, menu, hover, completion, prompt, findbar)
	RLColor panel_bg;
	RLColor panel_bg_alt;
	RLColor panel_border;
	RLColor panel_text;
	RLColor panel_dim;
	RLColor panel_disabled;
	RLColor panel_selected;
	RLColor selection_text;
	RLColor accent_text;
	RLColor panel_field;
	RLColor panel_caret;
	RLColor panel_match;
	RLColor panel_header;
	RLColor findbar_chip;
	RLColor hover_code;
	RLColor hover_code_bg;
	RLColor hover_heading;
	RLColor control_bg;
	RLColor control_hover;
	RLColor control_pressed;
	RLColor control_selected;
	RLColor control_toggled;
	RLColor control_disabled;
	RLColor control_text;
	RLColor control_text_disabled;
	RLColor control_border;
	RLColor focus_ring;
	RLColor scrim;
	RLColor overlay_scrim;
	RLColor separator;
	RLColor tooltip_bg;
	RLColor tooltip_border;
	RLColor tooltip_text;
	RLColor tooltip_shortcut_bg;
	RLColor tooltip_shortcut_text;
	RLColor header_bg;
	RLColor header_text;
	RLColor header_border;
	RLColor list_hover;
	RLColor list_selected;
	RLColor list_text;
	RLColor list_text_disabled;
	RLColor chip_bg;
	RLColor shadow;
	// syntax highlighting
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
	RLColor syn_macro;
	RLColor syn_import;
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

const ThemeSpec DRACULA = {
	.name = "dracula",
	.label = "Dracula",
	.light = false,
	.bg = { 40, 42, 54, 255 },
	.fg = { 248, 248, 242, 255 },
	.surface = { 52, 55, 70, 255 },
	.surface_alt = { 68, 71, 90, 255 },
	.surface_deep = { 25, 26, 33, 255 },
	.border = { 98, 114, 164, 255 },
	.accent = { 189, 147, 249, 255 },
	.muted = { 98, 114, 164, 255 },
	.error = { 255, 85, 85, 255 },
	.warning = { 255, 184, 108, 255 },
	.info = { 139, 233, 253, 255 },
	.hint = { 98, 114, 164, 255 },
	.success = { 80, 250, 123, 255 },
	.selection = { 68, 71, 90, 255 },
	.shadow = { 25, 26, 33, 255 },
	.overlay = { 25, 26, 33, 255 },
	.cursor = { 248, 248, 242, 255 },
	.link = { 139, 233, 253, 255 },
	.fg_subtle = { 98, 114, 164, 255 },
	.syn_keyword = { 255, 121, 198, 255 },
	.syn_string = { 241, 250, 140, 255 },
	.syn_comment = { 98, 114, 164, 255 },
	.syn_number = { 255, 184, 108, 255 },
	.syn_type = { 139, 233, 253, 255 },
	.syn_function = { 80, 250, 123, 255 },
	.syn_constant = { 255, 184, 108, 255 },
	.syn_operator = { 255, 121, 198, 255 },
	.syn_punctuation = { 248, 248, 242, 255 },
	.syn_attribute = { 139, 233, 253, 255 },
	.syn_module = { 139, 233, 253, 255 },
	.syn_label = { 255, 121, 198, 255 },
	.syn_boolean = { 255, 184, 108, 255 },
	.syn_character = { 241, 250, 140, 255 },
	.syn_escape = { 241, 250, 140, 255 },
	.syn_parameter = { 248, 248, 242, 255 },
	.syn_property = { 248, 248, 242, 255 },
	.syn_builtin = { 139, 233, 253, 255 },
	.syn_import = { 255, 121, 198, 255 },
	.syn_macro = { 80, 250, 123, 255 },
	.syn_keyword_type = { 255, 121, 198, 255 },
	.syn_doc_comment = { 98, 114, 164, 255 },
	.palette_red = { 255, 85, 85, 255 },
	.palette_orange = { 255, 184, 108, 255 },
	.palette_yellow = { 241, 250, 140, 255 },
	.palette_green = { 80, 250, 123, 255 },
	.palette_teal = { 139, 233, 253, 255 },
	.palette_cyan = { 139, 233, 253, 255 },
	.palette_sky = { 139, 233, 253, 255 },
	.palette_blue = { 189, 147, 249, 255 },
	.palette_purple = { 189, 147, 249, 255 },
	.palette_pink = { 255, 121, 198, 255 },
	.palette_rose = { 255, 121, 198, 255 },
	.palette_peach = { 255, 184, 108, 255 },
	.palette_brown = { 255, 184, 108, 255 },
};

const ThemeSpec ONE_DARK = {
	.name = "one_dark",
	.label = "One Dark",
	.light = false,
	.bg = { 40, 44, 52, 255 },
	.fg = { 171, 178, 191, 255 },
	.surface = { 49, 54, 64, 255 },
	.surface_alt = { 62, 68, 81, 255 },
	.surface_deep = { 33, 37, 43, 255 },
	.border = { 24, 26, 31, 255 },
	.accent = { 97, 175, 239, 255 },
	.muted = { 92, 99, 112, 255 },
	.error = { 224, 108, 117, 255 },
	.warning = { 229, 192, 123, 255 },
	.info = { 86, 182, 194, 255 },
	.hint = { 92, 99, 112, 255 },
	.success = { 152, 195, 121, 255 },
	.selection = { 62, 68, 81, 255 },
	.shadow = { 24, 26, 31, 255 },
	.overlay = { 8, 9, 10, 255 },
	.cursor = { 82, 139, 255, 255 },
	.link = { 97, 175, 239, 255 },
	.fg_subtle = { 130, 137, 151, 255 },
	.syn_keyword = { 198, 120, 221, 255 },
	.syn_string = { 152, 195, 121, 255 },
	.syn_comment = { 92, 99, 112, 255 },
	.syn_number = { 209, 154, 102, 255 },
	.syn_type = { 229, 192, 123, 255 },
	.syn_function = { 97, 175, 239, 255 },
	.syn_constant = { 209, 154, 102, 255 },
	.syn_operator = { 86, 182, 194, 255 },
	.syn_punctuation = { 171, 178, 191, 255 },
	.syn_attribute = { 209, 154, 102, 255 },
	.syn_module = { 229, 192, 123, 255 },
	.syn_label = { 97, 175, 239, 255 },
	.syn_boolean = { 209, 154, 102, 255 },
	.syn_character = { 152, 195, 121, 255 },
	.syn_escape = { 86, 182, 194, 255 },
	.syn_parameter = { 171, 178, 191, 255 },
	.syn_property = { 171, 178, 191, 255 },
	.syn_builtin = { 86, 182, 194, 255 },
	.syn_import = { 198, 120, 221, 255 },
	.syn_macro = { 152, 195, 121, 255 },
	.syn_keyword_type = { 198, 120, 221, 255 },
	.syn_doc_comment = { 92, 99, 112, 255 },
	.palette_red = { 224, 108, 117, 255 },
	.palette_orange = { 209, 154, 102, 255 },
	.palette_yellow = { 229, 192, 123, 255 },
	.palette_green = { 152, 195, 121, 255 },
	.palette_teal = { 86, 182, 194, 255 },
	.palette_cyan = { 86, 182, 194, 255 },
	.palette_sky = { 97, 175, 239, 255 },
	.palette_blue = { 97, 175, 239, 255 },
	.palette_purple = { 198, 120, 221, 255 },
	.palette_pink = { 198, 120, 221, 255 },
	.palette_rose = { 224, 108, 117, 255 },
	.palette_peach = { 209, 154, 102, 255 },
	.palette_brown = { 209, 154, 102, 255 },
};

const ThemeSpec GRUVBOX_DARK = {
	.name = "gruvbox_dark",
	.label = "Gruvbox Dark",
	.light = false,
	.bg = { 40, 40, 40, 255 },
	.fg = { 235, 219, 178, 255 },
	.surface = { 60, 56, 54, 255 },
	.surface_alt = { 80, 73, 69, 255 },
	.surface_deep = { 29, 32, 33, 255 },
	.border = { 102, 92, 84, 255 },
	.accent = { 131, 165, 152, 255 },
	.muted = { 146, 131, 116, 255 },
	.error = { 251, 73, 52, 255 },
	.warning = { 250, 189, 47, 255 },
	.info = { 131, 165, 152, 255 },
	.hint = { 146, 131, 116, 255 },
	.success = { 184, 187, 38, 255 },
	.selection = { 102, 92, 84, 255 },
	.shadow = { 29, 32, 33, 255 },
	.overlay = { 29, 32, 33, 255 },
	.cursor = { 254, 128, 25, 255 },
	.link = { 131, 165, 152, 255 },
	.fg_subtle = { 168, 153, 132, 255 },
	.syn_keyword = { 251, 73, 52, 255 },
	.syn_string = { 184, 187, 38, 255 },
	.syn_comment = { 146, 131, 116, 255 },
	.syn_number = { 211, 134, 155, 255 },
	.syn_type = { 250, 189, 47, 255 },
	.syn_function = { 184, 187, 38, 255 },
	.syn_constant = { 211, 134, 155, 255 },
	.syn_operator = { 235, 219, 178, 255 },
	.syn_punctuation = { 235, 219, 178, 255 },
	.syn_attribute = { 142, 192, 124, 255 },
	.syn_module = { 250, 189, 47, 255 },
	.syn_label = { 251, 73, 52, 255 },
	.syn_boolean = { 211, 134, 155, 255 },
	.syn_character = { 211, 134, 155, 255 },
	.syn_escape = { 254, 128, 25, 255 },
	.syn_parameter = { 235, 219, 178, 255 },
	.syn_property = { 131, 165, 152, 255 },
	.syn_builtin = { 254, 128, 25, 255 },
	.syn_import = { 142, 192, 124, 255 },
	.syn_macro = { 142, 192, 124, 255 },
	.syn_keyword_type = { 254, 128, 25, 255 },
	.syn_doc_comment = { 146, 131, 116, 255 },
	.palette_red = { 251, 73, 52, 255 },
	.palette_orange = { 254, 128, 25, 255 },
	.palette_yellow = { 250, 189, 47, 255 },
	.palette_green = { 184, 187, 38, 255 },
	.palette_teal = { 142, 192, 124, 255 },
	.palette_cyan = { 142, 192, 124, 255 },
	.palette_sky = { 131, 165, 152, 255 },
	.palette_blue = { 131, 165, 152, 255 },
	.palette_purple = { 211, 134, 155, 255 },
	.palette_pink = { 211, 134, 155, 255 },
	.palette_rose = { 211, 134, 155, 255 },
	.palette_peach = { 254, 128, 25, 255 },
	.palette_brown = { 146, 131, 116, 255 },
};

const ThemeSpec GRUVBOX_LIGHT = {
	.name = "gruvbox_light",
	.label = "Gruvbox Light",
	.light = true,
	.bg = { 251, 241, 199, 255 },
	.fg = { 60, 56, 54, 255 },
	.surface = { 235, 219, 178, 255 },
	.surface_alt = { 213, 196, 161, 255 },
	.surface_deep = { 242, 229, 188, 255 },
	.border = { 189, 174, 147, 255 },
	.accent = { 7, 102, 120, 255 },
	.muted = { 146, 131, 116, 255 },
	.error = { 157, 0, 6, 255 },
	.warning = { 181, 118, 20, 255 },
	.info = { 7, 102, 120, 255 },
	.hint = { 146, 131, 116, 255 },
	.success = { 121, 116, 14, 255 },
	.selection = { 189, 174, 147, 255 },
	.shadow = { 40, 40, 40, 255 },
	.overlay = { 40, 40, 40, 255 },
	.cursor = { 175, 58, 3, 255 },
	.link = { 7, 102, 120, 255 },
	.fg_subtle = { 124, 111, 100, 255 },
	.syn_keyword = { 157, 0, 6, 255 },
	.syn_string = { 121, 116, 14, 255 },
	.syn_comment = { 146, 131, 116, 255 },
	.syn_number = { 143, 63, 113, 255 },
	.syn_type = { 181, 118, 20, 255 },
	.syn_function = { 121, 116, 14, 255 },
	.syn_constant = { 143, 63, 113, 255 },
	.syn_operator = { 60, 56, 54, 255 },
	.syn_punctuation = { 60, 56, 54, 255 },
	.syn_attribute = { 66, 123, 88, 255 },
	.syn_module = { 181, 118, 20, 255 },
	.syn_label = { 157, 0, 6, 255 },
	.syn_boolean = { 143, 63, 113, 255 },
	.syn_character = { 143, 63, 113, 255 },
	.syn_escape = { 175, 58, 3, 255 },
	.syn_parameter = { 60, 56, 54, 255 },
	.syn_property = { 7, 102, 120, 255 },
	.syn_builtin = { 175, 58, 3, 255 },
	.syn_import = { 66, 123, 88, 255 },
	.syn_macro = { 66, 123, 88, 255 },
	.syn_keyword_type = { 175, 58, 3, 255 },
	.syn_doc_comment = { 146, 131, 116, 255 },
	.palette_red = { 157, 0, 6, 255 },
	.palette_orange = { 175, 58, 3, 255 },
	.palette_yellow = { 181, 118, 20, 255 },
	.palette_green = { 121, 116, 14, 255 },
	.palette_teal = { 66, 123, 88, 255 },
	.palette_cyan = { 66, 123, 88, 255 },
	.palette_sky = { 7, 102, 120, 255 },
	.palette_blue = { 7, 102, 120, 255 },
	.palette_purple = { 143, 63, 113, 255 },
	.palette_pink = { 143, 63, 113, 255 },
	.palette_rose = { 143, 63, 113, 255 },
	.palette_peach = { 175, 58, 3, 255 },
	.palette_brown = { 124, 111, 100, 255 },
};

// Nord has no official darker base; surface_deep/shadow/overlay are derived darker than nord0.
const ThemeSpec NORD = {
	.name = "nord",
	.label = "Nord",
	.light = false,
	.bg = { 46, 52, 64, 255 },
	.fg = { 216, 222, 233, 255 },
	.surface = { 59, 66, 82, 255 },
	.surface_alt = { 67, 76, 94, 255 },
	.surface_deep = { 36, 41, 51, 255 },
	.border = { 76, 86, 106, 255 },
	.accent = { 136, 192, 208, 255 },
	.muted = { 76, 86, 106, 255 },
	.error = { 191, 97, 106, 255 },
	.warning = { 235, 203, 139, 255 },
	.info = { 136, 192, 208, 255 },
	.hint = { 129, 161, 193, 255 },
	.success = { 163, 190, 140, 255 },
	.selection = { 67, 76, 94, 255 },
	.shadow = { 20, 23, 29, 255 },
	.overlay = { 20, 23, 29, 255 },
	.cursor = { 236, 239, 244, 255 },
	.link = { 136, 192, 208, 255 },
	.fg_subtle = { 129, 161, 193, 255 },
	.syn_keyword = { 129, 161, 193, 255 },
	.syn_string = { 163, 190, 140, 255 },
	.syn_comment = { 76, 86, 106, 255 },
	.syn_number = { 180, 142, 173, 255 },
	.syn_type = { 143, 188, 187, 255 },
	.syn_function = { 136, 192, 208, 255 },
	.syn_constant = { 216, 222, 233, 255 },
	.syn_operator = { 129, 161, 193, 255 },
	.syn_punctuation = { 236, 239, 244, 255 },
	.syn_attribute = { 143, 188, 187, 255 },
	.syn_module = { 143, 188, 187, 255 },
	.syn_label = { 136, 192, 208, 255 },
	.syn_boolean = { 129, 161, 193, 255 },
	.syn_character = { 163, 190, 140, 255 },
	.syn_escape = { 235, 203, 139, 255 },
	.syn_parameter = { 216, 222, 233, 255 },
	.syn_property = { 216, 222, 233, 255 },
	.syn_builtin = { 136, 192, 208, 255 },
	.syn_import = { 94, 129, 172, 255 },
	.syn_macro = { 76, 86, 106, 255 },
	.syn_keyword_type = { 129, 161, 193, 255 },
	.syn_doc_comment = { 76, 86, 106, 255 },
	.palette_red = { 191, 97, 106, 255 },
	.palette_orange = { 208, 135, 112, 255 },
	.palette_yellow = { 235, 203, 139, 255 },
	.palette_green = { 163, 190, 140, 255 },
	.palette_teal = { 143, 188, 187, 255 },
	.palette_cyan = { 136, 192, 208, 255 },
	.palette_sky = { 136, 192, 208, 255 },
	.palette_blue = { 94, 129, 172, 255 },
	.palette_purple = { 180, 142, 173, 255 },
	.palette_pink = { 180, 142, 173, 255 },
	.palette_rose = { 191, 97, 106, 255 },
	.palette_peach = { 208, 135, 112, 255 },
	.palette_brown = { 208, 135, 112, 255 },
};

const ThemeSpec CATPPUCCIN_MOCHA = {
	.name = "catppuccin_mocha",
	.label = "Catppuccin Mocha",
	.light = false,
	.bg = { 30, 30, 46, 255 },
	.fg = { 205, 214, 244, 255 },
	.surface = { 49, 50, 68, 255 },
	.surface_alt = { 69, 71, 90, 255 },
	.surface_deep = { 24, 24, 37, 255 },
	.border = { 88, 91, 112, 255 },
	.accent = { 203, 166, 247, 255 },
	.muted = { 108, 112, 134, 255 },
	.error = { 243, 139, 168, 255 },
	.warning = { 249, 226, 175, 255 },
	.info = { 148, 226, 213, 255 },
	.hint = { 127, 132, 156, 255 },
	.success = { 166, 227, 161, 255 },
	.selection = { 147, 153, 178, 70 },
	.shadow = { 17, 17, 27, 255 },
	.overlay = { 17, 17, 27, 255 },
	.cursor = { 245, 224, 220, 255 },
	.link = { 137, 180, 250, 255 },
	.fg_subtle = { 186, 194, 222, 255 },
	.syn_keyword = { 203, 166, 247, 255 },
	.syn_string = { 166, 227, 161, 255 },
	.syn_comment = { 147, 153, 178, 255 },
	.syn_number = { 250, 179, 135, 255 },
	.syn_type = { 249, 226, 175, 255 },
	.syn_function = { 137, 180, 250, 255 },
	.syn_constant = { 250, 179, 135, 255 },
	.syn_operator = { 137, 220, 235, 255 },
	.syn_punctuation = { 147, 153, 178, 255 },
	.syn_attribute = { 249, 226, 175, 255 },
	.syn_module = { 249, 226, 175, 255 },
	.syn_label = { 137, 180, 250, 255 },
	.syn_boolean = { 250, 179, 135, 255 },
	.syn_character = { 166, 227, 161, 255 },
	.syn_escape = { 245, 194, 231, 255 },
	.syn_parameter = { 235, 160, 172, 255 },
	.syn_property = { 137, 180, 250, 255 },
	.syn_builtin = { 243, 139, 168, 255 },
	.syn_import = { 137, 180, 250, 255 },
	.syn_macro = { 245, 224, 220, 255 },
	.syn_keyword_type = { 203, 166, 247, 255 },
	.syn_doc_comment = { 147, 153, 178, 255 },
	.palette_red = { 243, 139, 168, 255 },
	.palette_orange = { 250, 179, 135, 255 },
	.palette_yellow = { 249, 226, 175, 255 },
	.palette_green = { 166, 227, 161, 255 },
	.palette_teal = { 148, 226, 213, 255 },
	.palette_cyan = { 116, 199, 236, 255 },
	.palette_sky = { 137, 220, 235, 255 },
	.palette_blue = { 137, 180, 250, 255 },
	.palette_purple = { 203, 166, 247, 255 },
	.palette_pink = { 245, 194, 231, 255 },
	.palette_rose = { 245, 224, 220, 255 },
	.palette_peach = { 250, 179, 135, 255 },
	.palette_brown = { 235, 160, 172, 255 },
};

const ThemeSpec CATPPUCCIN_LATTE = {
	.name = "catppuccin_latte",
	.label = "Catppuccin Latte",
	.light = true,
	.bg = { 239, 241, 245, 255 },
	.fg = { 76, 79, 105, 255 },
	.surface = { 230, 233, 239, 255 },
	.surface_alt = { 204, 208, 218, 255 },
	.surface_deep = { 220, 224, 232, 255 },
	.border = { 188, 192, 204, 255 },
	.accent = { 136, 57, 239, 255 },
	.muted = { 140, 143, 161, 255 },
	.error = { 210, 15, 57, 255 },
	.warning = { 223, 142, 29, 255 },
	.info = { 23, 146, 153, 255 },
	.hint = { 140, 143, 161, 255 },
	.success = { 64, 160, 43, 255 },
	.selection = { 124, 127, 147, 70 },
	.shadow = { 108, 111, 133, 255 },
	.overlay = { 76, 79, 105, 255 },
	.cursor = { 220, 138, 120, 255 },
	.link = { 30, 102, 245, 255 },
	.fg_subtle = { 92, 95, 119, 255 },
	.syn_keyword = { 136, 57, 239, 255 },
	.syn_string = { 64, 160, 43, 255 },
	.syn_comment = { 124, 127, 147, 255 },
	.syn_number = { 254, 100, 11, 255 },
	.syn_type = { 223, 142, 29, 255 },
	.syn_function = { 30, 102, 245, 255 },
	.syn_constant = { 254, 100, 11, 255 },
	.syn_operator = { 4, 165, 229, 255 },
	.syn_punctuation = { 124, 127, 147, 255 },
	.syn_attribute = { 223, 142, 29, 255 },
	.syn_module = { 223, 142, 29, 255 },
	.syn_label = { 30, 102, 245, 255 },
	.syn_boolean = { 254, 100, 11, 255 },
	.syn_character = { 64, 160, 43, 255 },
	.syn_escape = { 234, 118, 203, 255 },
	.syn_parameter = { 230, 69, 83, 255 },
	.syn_property = { 30, 102, 245, 255 },
	.syn_builtin = { 210, 15, 57, 255 },
	.syn_import = { 30, 102, 245, 255 },
	.syn_macro = { 220, 138, 120, 255 },
	.syn_keyword_type = { 136, 57, 239, 255 },
	.syn_doc_comment = { 124, 127, 147, 255 },
	.palette_red = { 210, 15, 57, 255 },
	.palette_orange = { 254, 100, 11, 255 },
	.palette_yellow = { 223, 142, 29, 255 },
	.palette_green = { 64, 160, 43, 255 },
	.palette_teal = { 23, 146, 153, 255 },
	.palette_cyan = { 32, 159, 181, 255 },
	.palette_sky = { 4, 165, 229, 255 },
	.palette_blue = { 30, 102, 245, 255 },
	.palette_purple = { 136, 57, 239, 255 },
	.palette_pink = { 234, 118, 203, 255 },
	.palette_rose = { 220, 138, 120, 255 },
	.palette_peach = { 254, 100, 11, 255 },
	.palette_brown = { 230, 69, 83, 255 },
};

const ThemeSpec[] THEME_SPECS = {
	YUN_DARK,
	YUN_LIGHT,
	DRACULA,
	ONE_DARK,
	GRUVBOX_DARK,
	GRUVBOX_LIGHT,
	NORD,
	CATPPUCCIN_MOCHA,
	CATPPUCCIN_LATTE,
};

Theme active;
Theme base_active;
int active_index  = 0;
bool active_ready = false;

fn char lerp8(char a, char b, float t)
{
	float v = (float)a + ((float)b - (float)a) * t;
	if (v < 0.0f) v = 0.0f;
	if (v > 255.0f) v = 255.0f;
	return (char)v;
}

fn RLColor mix(RLColor a, RLColor b, float t)
{
	return { lerp8(a[0], b[0], t), lerp8(a[1], b[1], t), lerp8(a[2], b[2], t), a[3] };
}

fn RLColor with_alpha(RLColor c, char alpha)
{
	return { c[0], c[1], c[2], alpha };
}

fn Theme theme_build(ThemeSpec spec)
{
	Theme t;
	t.light = spec.light;
	t.surface_deep = spec.surface_deep;
	t.success = spec.success;
	t.selection = spec.selection;
	t.overlay = spec.overlay;
	t.cursor = spec.cursor;
	t.link = spec.link;
	t.fg_subtle = spec.fg_subtle;
	t.palette_red = spec.palette_red;
	t.palette_orange = spec.palette_orange;
	t.palette_yellow = spec.palette_yellow;
	t.palette_green = spec.palette_green;
	t.palette_teal = spec.palette_teal;
	t.palette_cyan = spec.palette_cyan;
	t.palette_sky = spec.palette_sky;
	t.palette_blue = spec.palette_blue;
	t.palette_purple = spec.palette_purple;
	t.palette_pink = spec.palette_pink;
	t.palette_rose = spec.palette_rose;
	t.palette_peach = spec.palette_peach;
	t.palette_brown = spec.palette_brown;
	t.window_bg = spec.bg;
	t.grid_minor = mix(spec.bg, spec.fg, 0.08f);
	t.grid_major = mix(spec.bg, spec.fg, 0.16f);

	t.card_body = spec.surface;
	t.card_title = spec.surface_alt;
	t.card_paper_body = mix(spec.surface, spec.palette_orange, spec.light ? 0.14f : 0.24f);
	t.card_paper_title = mix(spec.surface_alt, spec.palette_orange, spec.light ? 0.18f : 0.30f);
	t.card_glass_body = with_alpha(spec.surface, 210);
	t.card_glass_title = with_alpha(spec.surface_alt, 220);
	t.icon_tint = spec.fg;
	t.card_border = spec.border;
	t.card_focus = spec.accent;
	t.card_text = spec.fg;
	t.card_dirty = spec.warning;
	t.git_added = spec.success;
	t.git_modified = spec.warning;
	t.git_deleted = spec.error;
	t.git_renamed = spec.info;
	t.git_conflict = spec.error;
	t.git_untracked = spec.muted;

	t.cluster_body = with_alpha(spec.surface, 200);
	t.cluster_border = spec.border;
	t.cluster_title = spec.surface_alt;
	t.cluster_text = mix(spec.fg, spec.accent, 0.45f);

	t.editor_text = spec.fg;
	t.editor_placeholder = mix(spec.bg, spec.fg, 0.30f);
	t.editor_caret = ensure_contrast(spec.cursor, spec.surface, 3.0f);
	t.editor_gutter_bg = mix(spec.bg, spec.surface, 0.5f);
	t.editor_gutter_text = mix(spec.bg, spec.fg, 0.45f);
	t.editor_current_line = with_alpha(spec.fg, 18);
	t.editor_scrollbar = with_alpha(mix(spec.surface, spec.fg, 0.35f), 200);
	t.editor_handle = with_alpha(spec.accent, 220);
	t.editor_match = with_alpha(mix(spec.surface, spec.accent, 0.5f), 200);
	t.editor_match_current = with_alpha(spec.warning, 220);
	t.editor_selection = spec.selection;

	t.diag_error = spec.error;
	t.diag_warning = spec.warning;
	t.diag_info = spec.info;
	t.diag_hint = spec.hint;

	t.import_solid = with_alpha(spec.accent, 220);
	t.import_external = with_alpha(spec.muted, 200);
	t.import_label = spec.muted;
	t.import_solid_dim = with_alpha(spec.accent, 45);
	t.import_external_dim = with_alpha(spec.muted, 40);
	t.import_label_dim = with_alpha(spec.muted, 80);
	t.import_solid_hover = mix(spec.accent, spec.fg, 0.4f);
	t.import_external_hover = mix(spec.muted, spec.fg, 0.4f);

	t.topbar_bg = spec.surface_alt;
	t.topbar_border = spec.border;
	t.topbar_button = spec.surface;
	t.topbar_hover = mix(spec.surface, spec.fg, 0.12f);
	t.topbar_text = spec.fg;
	t.topbar_disabled = spec.muted;
	t.topbar_name = mix(spec.fg, spec.accent, 0.45f);
	t.topbar_error = spec.error;
	t.topbar_warning = spec.warning;

	t.minimap_bg = with_alpha(spec.bg, 230);
	t.minimap_border = spec.border;
	t.minimap_cluster = with_alpha(spec.accent, 160);
	t.minimap_card = mix(spec.fg, spec.accent, 0.45f);
	t.minimap_viewport = spec.fg;

	t.notice_bg = with_alpha(spec.bg, 200);
	t.notice_text = spec.fg;

	t.loading_scrim = with_alpha(spec.overlay, spec.light ? 140 : 160);
	t.loading_panel = spec.surface;
	t.loading_border = spec.border;
	t.loading_title = mix(spec.fg, spec.accent, 0.2f);
	t.loading_status = spec.muted;
	t.loading_hint = mix(spec.bg, spec.fg, 0.35f);

	t.panel_bg = spec.surface;
	t.panel_bg_alt = mix(spec.surface, spec.bg, 0.4f);
	t.panel_border = spec.border;
	t.panel_text = spec.fg;
	t.panel_dim = spec.muted;
	t.panel_disabled = mix(spec.bg, spec.fg, 0.5f);
	t.panel_selected = mix(spec.surface, spec.accent, 0.28f);
	t.selection_text = ensure_contrast(spec.fg, t.panel_selected, 4.5f);
	t.accent_text = best_ink(spec.accent);
	t.panel_field = mix(spec.bg, spec.surface, 0.3f);
	t.panel_caret = spec.fg;
	t.panel_match = spec.warning;
	t.panel_header = mix(spec.fg, spec.accent, 0.45f);
	t.findbar_chip = mix(spec.surface, spec.fg, 0.1f);
	t.hover_code = spec.syn_string;
	t.hover_code_bg = mix(spec.surface, spec.bg, 0.5f);
	t.hover_heading = spec.syn_type;

	t.control_bg = t.panel_field;
	t.control_hover = t.topbar_hover;
	t.control_pressed = mix(spec.surface, spec.accent, 0.38f);
	t.control_selected = t.panel_selected;
	t.control_toggled = mix(spec.surface, spec.accent, 0.22f);
	t.control_disabled = t.panel_bg_alt;
	t.control_text = t.panel_text;
	t.control_text_disabled = t.panel_disabled;
	t.control_border = t.panel_border;
	t.focus_ring = ensure_contrast(t.card_focus, t.panel_bg, 3.0f);
	t.scrim = t.loading_scrim;
	t.overlay_scrim = with_alpha(spec.overlay, spec.light ? 180 : 200);
	t.separator = t.panel_border;
	t.tooltip_bg = t.panel_bg_alt;
	t.tooltip_border = t.panel_border;
	t.tooltip_text = t.panel_text;
	t.tooltip_shortcut_bg = t.panel_selected;
	t.tooltip_shortcut_text = t.selection_text;
	t.header_bg = t.panel_bg_alt;
	t.header_text = t.panel_header;
	t.header_border = t.panel_border;
	t.list_hover = t.panel_bg_alt;
	t.list_selected = t.panel_selected;
	t.list_text = t.panel_text;
	t.list_text_disabled = t.panel_disabled;
	t.chip_bg = t.findbar_chip;
	t.shadow = with_alpha(spec.shadow, spec.light ? 45 : 80);

	t.syn_keyword = spec.syn_keyword;
	t.syn_string = spec.syn_string;
	t.syn_comment = spec.syn_comment;
	t.syn_number = spec.syn_number;
	t.syn_type = spec.syn_type;
	t.syn_function = spec.syn_function;
	t.syn_constant = spec.syn_constant;
	t.syn_operator = spec.syn_operator;
	t.syn_punctuation = spec.syn_punctuation;
	t.syn_attribute = spec.syn_attribute;
	t.syn_module = spec.syn_module;
	t.syn_import = spec.syn_import;
	t.syn_keyword_type = spec.syn_keyword_type;
	t.syn_macro = spec.syn_macro;
	t.syn_doc_comment = spec.syn_doc_comment;
	t.syn_label = spec.syn_label;
	t.syn_boolean = spec.syn_boolean;
	t.syn_character = spec.syn_character;
	t.syn_escape = spec.syn_escape;
	t.syn_parameter = spec.syn_parameter;
	t.syn_property = spec.syn_property;
	t.syn_builtin = spec.syn_builtin;
	return t;
}

fn int color_byte(char v)
{
	return (int)v & 0xFF;
}

fn float channel_linear(char v)
{
	float c = (float)color_byte(v) / 255.0f;
	if (c <= 0.04045f) return c / 12.92f;
	return math::pow((c + 0.055f) / 1.055f, 2.4f);
}

fn float luminance(RLColor c)
{
	return 0.2126f * channel_linear(c[0]) + 0.7152f * channel_linear(c[1]) + 0.0722f * channel_linear(c[2]);
}

fn float contrast(RLColor a, RLColor b)
{
	float la = luminance(a);
	float lb = luminance(b);
	float hi = la > lb ? la : lb;
	float lo = la > lb ? lb : la;
	return (hi + 0.05f) / (lo + 0.05f);
}

fn RLColor blend(RLColor top, RLColor bottom)
{
	int alpha = color_byte(top[3]);
	if (alpha >= 255) return { top[0], top[1], top[2], 255 };
	if (alpha <= 0) return { bottom[0], bottom[1], bottom[2], 255 };
	int inv = 255 - alpha;
	return {
		(char)((color_byte(top[0]) * alpha + color_byte(bottom[0]) * inv) / 255),
		(char)((color_byte(top[1]) * alpha + color_byte(bottom[1]) * inv) / 255),
		(char)((color_byte(top[2]) * alpha + color_byte(bottom[2]) * inv) / 255),
		255,
	};
}

fn RLColor best_ink(RLColor bg)
{
	float dark  = contrast({ 18, 20, 26, 255 }, bg);
	float light = contrast({ 248, 250, 255, 255 }, bg);
	return dark >= light ? (RLColor) { 18, 20, 26, 255 } : (RLColor) { 248, 250, 255, 255 };
}

fn RLColor ensure_contrast(RLColor fg, RLColor bg, float min_ratio)
{
	if (contrast(fg, bg) >= min_ratio) return { fg[0], fg[1], fg[2], 255 };
	RLColor dark   = { 12, 14, 18, 255 };
	RLColor light  = { 250, 252, 255, 255 };
	RLColor target = contrast(dark, bg) >= contrast(light, bg) ? dark : light;
	for (int i = 1; i <= 16; i++)
	{
		RLColor mixed = mix(fg, target, (float)i / 16.0f);
		mixed[3] = 255;
		if (contrast(mixed, bg) >= min_ratio) return mixed;
	}
	return target;
}

fn RLColor ensure_contrast_many(RLColor fg, RLColor[] backgrounds, float min_ratio)
{
	if (backgrounds.len == 0) return { fg[0], fg[1], fg[2], 255 };
	bool ok = true;
	for (usz i = 0; i < backgrounds.len; i++)
	{
		if (contrast(fg, backgrounds[i]) < min_ratio)
		{
			ok = false;
			break;
		}
	}
	if (ok) return { fg[0], fg[1], fg[2], 255 };
	RLColor dark    = { 12, 14, 18, 255 };
	RLColor light   = { 250, 252, 255, 255 };
	float dark_min  = contrast(dark, backgrounds[0]);
	float light_min = contrast(light, backgrounds[0]);
	for (usz i = 1; i < backgrounds.len; i++)
	{
		float dr = contrast(dark, backgrounds[i]);
		if (dr < dark_min) dark_min = dr;
		float lr = contrast(light, backgrounds[i]);
		if (lr < light_min) light_min = lr;
	}
	RLColor target = dark_min >= light_min ? dark : light;
	float best_min = dark_min >= light_min ? dark_min : light_min;
	if (best_min < min_ratio)
	{
		RLColor black   = { 0, 0, 0, 255 };
		RLColor white   = { 255, 255, 255, 255 };
		float black_min = contrast(black, backgrounds[0]);
		float white_min = contrast(white, backgrounds[0]);
		for (usz i = 1; i < backgrounds.len; i++)
		{
			float br = contrast(black, backgrounds[i]);
			if (br < black_min) black_min = br;
			float wr = contrast(white, backgrounds[i]);
			if (wr < white_min) white_min = wr;
		}
		if (black_min > best_min)
		{
			best_min = black_min;
			target = black;
		}
		if (white_min > best_min)
		{
			best_min = white_min;
			target = white;
		}
	}
	for (int i = 1; i <= 16; i++)
	{
		RLColor mixed = mix(fg, target, (float)i / 16.0f);
		mixed[3] = 255;
		bool pass = true;
		for (usz j = 0; j < backgrounds.len; j++)
		{
			if (contrast(mixed, backgrounds[j]) < min_ratio)
			{
				pass = false;
				break;
			}
		}
		if (pass) return mixed;
	}
	return target;
}

fn void init()
{
	if (active_ready) return;
	set_index(0);
}

fn Theme* base()
{
	if (!active_ready) init();
	return &base_active;
}

fn void set_active(Theme t)
{
	active = t;
	active_ready = true;
}

fn Theme* current()
{
	if (!active_ready) init();
	return &active;
}

fn int count()
{
	return (int)THEME_SPECS.len;
}

fn int index_of(String name)
{
	for (int i = 0; i < count(); i++)
	{
		if (THEME_SPECS[(sz)i].name.compare_to(name) == 0) return i;
	}
	return -1;
}

fn int index_by_name(String name)
{
	int found = index_of(name);
	if (found >= 0) return found;
	if (name.compare_to("dark") == 0) return index_of("yun_dark");
	if (name.compare_to("light") == 0) return index_of("yun_light");
	return -1;
}

fn String name(int index)
{
	if (index < 0 || index >= count()) index = 0;
	return THEME_SPECS[(sz)index].name;
}

fn String label(int index)
{
	if (index < 0 || index >= count()) index = 0;
	return THEME_SPECS[(sz)index].label;
}

fn void set_index(int index)
{
	if (index < 0 || index >= count()) index = 0;
	base_active = theme_build(THEME_SPECS[(sz)index]);
	active = base_active;
	active_index = index;
	active_ready = true;
}

fn void reset()
{
	set_index(0);
}

fn bool set_by_name(String name)
{
	int found = index_by_name(name);
	if (found < 0) return false;
	set_index(found);
	return true;
}

fn void next()
{
	set_index((active_index + 1) % count());
}

fn void prev()
{
	set_index((active_index + count() - 1) % count());
}

fn int index()
{
	return active_index;
}

fn String current_name()
{
	return name(active_index);
}

fn String current_label()
{
	return label(active_index);
}