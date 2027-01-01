module yun::theme;

import raylib6::rl;

const ThemeSpec[] THEME_SPECS = {
	YUN_DARK,
	YUN_DARK_DARKER,
	YUN_LIGHT,
	DRACULA,
	DRACULA_DARKER,
	ONE_DARK,
	ONE_DARK_DARKER,
	GRUVBOX_DARK,
	GRUVBOX_DARK_DARKER,
	GRUVBOX_LIGHT,
	NORD,
	NORD_DARKER,
	CATPPUCCIN_MOCHA,
	CATPPUCCIN_MOCHA_DARKER,
	CATPPUCCIN_LATTE,
	TOKYO_NIGHT,
	MONOKAI,
	SOLARIZED_DARK,
	SOLARIZED_LIGHT,
	KANAGAWA,
	ROSE_PINE,
	EVERFOREST_DARK,
	GITHUB_DARK,
	GITHUB_LIGHT,
};

Theme active;
Theme base_active;
int active_index  = 0;
bool active_ready = false;

const int GLASS_TINT_MIN_ALPHA   = 200;
const float GLASS_TINT_MAX_SHIFT = 0.40f;

fn void prepare_glass_tokens(Theme* t)
{
	RLColor dark    = { (char)8, (char)8, (char)12, (char)255 };
	RLColor light   = { (char)248, (char)248, (char)252, (char)255 };
	RLColor base    = blend(t.panel_bg, t.window_bg);
	RLColor extreme = t.light
		? (RLColor) { (char)255, (char)255, (char)255, (char)255 }
		: (RLColor) { (char)12, (char)14, (char)18, (char)255 };
	bool chosen     = false;
	int alpha       = GLASS_TINT_MIN_ALPHA;
	while (alpha <= 255 && !chosen)
	{
		int clamped_alpha = alpha > 255 ? 255 : alpha;
		for (int step = 0; step <= 8; step++)
		{
			float shift         = GLASS_TINT_MAX_SHIFT * ((float)step / 8.0f);
			RLColor color       = mix(base, extreme, shift);
			RLColor tint        = with_alpha(color, (char)clamped_alpha);
			RLColor dark_blend  = blend(tint, dark);
			RLColor light_blend = blend(tint, light);
			if (contrast(
				t.panel_text,
				dark_blend
			) >= 4.5f && contrast(
				t.panel_text,
				light_blend
			) >= 4.5f && contrast(
				t.panel_dim,
				dark_blend
			) >= 3.2f && contrast(
				t.panel_dim,
				light_blend
			) >= 3.2f && contrast(t.focus_ring, dark_blend) >= 3.0f && contrast(t.focus_ring, light_blend) >= 3.0f)
			{
				t.glass_tint = tint;
				chosen = true;
				break;
			}
		}
		if (clamped_alpha == 255) break;
		alpha += 2;
	}
	if (!chosen) t.glass_tint = with_alpha(base, (char)255);
	RLColor[2] edge_backdrops = { blend(t.glass_tint, dark), blend(t.glass_tint, light) };
	t.glass_edge = ensure_contrast_many(mix(base, t.panel_text, 0.45f), edge_backdrops[..], 2.0f);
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
	t.grid_minor = mix(spec.bg, spec.fg, 0.095f);
	t.grid_major = mix(spec.bg, spec.fg, 0.19f);

	t.card_body = spec.surface;
	t.card_title = spec.surface_alt;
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
	t.editor_placeholder = ensure_contrast(mix(spec.bg, spec.fg, spec.light ? 0.24f : 0.22f), spec.bg, 1.45f);
	t.editor_ghost = ensure_contrast(mix(spec.bg, spec.fg, spec.light ? 0.46f : 0.44f), spec.bg, 2.2f);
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
	prepare_glass_tokens(&t);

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

fn String label_for_name(String value)
{
	int found = index_by_name(value);
	if (found < 0) return value;
	return label(found);
}

fn RLColor preview_bg(int index)
{
	if (index < 0 || index >= count()) index = 0;
	return THEME_SPECS[(sz)index].bg;
}

fn RLColor preview_surface(int index)
{
	if (index < 0 || index >= count()) index = 0;
	return THEME_SPECS[(sz)index].surface;
}

fn RLColor preview_accent(int index)
{
	if (index < 0 || index >= count()) index = 0;
	return THEME_SPECS[(sz)index].accent;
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