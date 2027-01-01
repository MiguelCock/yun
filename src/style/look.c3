module yun::style;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::skin;
import yun::theme;


int g_chrome_theme_index            = -1;
skin::StyleProfile g_chrome_profile =  skin::StyleProfile.MINIMAL;
bool g_chrome_valid;
Theme g_chrome;

int g_card_theme_index             = -1;
skin::CardStyle g_card_theme_style =  skin::CardStyle.FLAT;
bool g_card_theme_valid;
Theme g_card_theme;

int g_card_look_theme_index       = -1;
skin::CardStyle g_card_look_style =  skin::CardStyle.FLAT;
bool g_card_look_valid;
CardLook g_card_look;

int g_folder_look_theme_index       = -1;
skin::StyleProfile g_folder_profile =  skin::StyleProfile.MINIMAL;
skin::FolderStyle g_folder_shape    =  skin::FolderStyle.CLASSIC;
bool g_folder_look_valid;
FolderLook g_folder_look;

int g_geometry_profile = -1;
bool g_geometry_valid;
StyleGeometry g_geometry;

fn void style_finalize_card_look(CardLook* look, Theme* base, StyleId id)
{
	RLColor body_bg   = style_card_body_bg(base, look.body);
	RLColor title_bg  = style_card_title_bg(base, look.body, look.title);
	RLColor cover_bg  = style_card_cover_bg(base, look.body, look.cover_bg);
	RLColor editor_bg = id == StyleId.TERMINAL ? cover_bg : body_bg;
	RLColor alt_bg    = theme::mix(editor_bg, title_bg, 0.5f);
	RLColor focus     = style_card_accent_safe(look.focus, body_bg, title_bg, editor_bg, alt_bg);
	look.focus = focus;
	look.accent = focus;
	RLColor[1] title_bgs = { title_bg };
	look.ui_hover = style_polarize_over(base, look.ui_hover, title_bgs[0:1], 4.5f);
	look.ui_pressed = style_polarize_over(base, look.ui_pressed, title_bgs[0:1], 4.5f);
	RLColor hover_bg = theme::blend(look.ui_hover, title_bg);
	RLColor press_bg = theme::blend(look.ui_pressed, title_bg);
	RLColor[6] text_bgs = {
		body_bg,
		title_bg,
		hover_bg,
		press_bg,
		look.ui_hover,
		look.ui_pressed,
	};
	look.text = style_contrast_colors(look.text, text_bgs[0:6], 4.5f);
	RLColor[5] ui_bgs = { title_bg, hover_bg, press_bg, look.ui_hover, look.ui_pressed };
	look.ui_text = style_contrast_colors(look.ui_text, ui_bgs[0:5], 4.5f);
	look.text_dim = style_contrast3(look.text_dim, body_bg, title_bg, alt_bg, 3.2f);
	look.dirty = style_contrast2(look.dirty, title_bg, body_bg, 3.0f);
	look.cover_ink = style_contrast2(look.cover_ink, cover_bg, body_bg, 4.5f);
	look.role_secret = style_contrast3(look.role_secret, body_bg, title_bg, cover_bg, 3.0f);
	look.role_image = style_contrast3(look.role_image, body_bg, title_bg, cover_bg, 3.0f);
	look.role_document = style_contrast3(look.role_document, body_bg, title_bg, cover_bg, 3.0f);
	look.role_config = style_contrast3(look.role_config, body_bg, title_bg, cover_bg, 3.0f);
	look.role_default = style_contrast3(look.role_default, body_bg, title_bg, cover_bg, 3.0f);
}

fn void style_finalize_folder_look(FolderLook* look, Theme* base)
{
	RLColor body_bg            = style_card_body_bg(base, look.body);
	RLColor[2] panel_backdrops = { base.window_bg, body_bg };
	look.panel = style_polarize_over(base, look.panel, panel_backdrops[0:2], 4.5f);
	RLColor panel_window = style_effective(look.panel, base);
	RLColor panel_body   = theme::blend(look.panel, body_bg);
	RLColor front_body   = theme::blend(look.front, body_bg);
	RLColor[4] text_bgs  = { panel_window, panel_body, body_bg, look.panel };
	look.text = style_contrast_colors(look.text, text_bgs[0:4], 4.5f);

	RLColor[3] label_backdrops = { base.window_bg, body_bg, front_body };
	look.label = style_polarize_over(base, look.label, label_backdrops[0:3], 4.5f);
	RLColor label_window = style_effective(look.label, base);
	RLColor label_body   = theme::blend(look.label, body_bg);
	RLColor label_front  = theme::blend(look.label, front_body);
	RLColor[4] label_bgs = { label_window, label_body, label_front, look.label };
	look.label_text = style_contrast_colors(look.label_text, label_bgs[0:4], 4.5f);

	RLColor[3] accent_bgs = { body_bg, panel_body, front_body };
	look.accent = style_contrast_colors(look.accent, accent_bgs[0:3], 3.0f);
}

fn void apply_folder_shape(FolderLook* look, skin::FolderStyle shape)
{
	look.style = shape;
	look.tab = shape != skin::FolderStyle.TRAY && shape != skin::FolderStyle.BOX;
	look.rails = shape == skin::FolderStyle.TRAY;
	look.lid = shape == skin::FolderStyle.BOX;
	look.lip = shape != skin::FolderStyle.CLASSIC;
}

fn StyleGeometry geometry_for_profile(StyleId id)
{
	switch (id)
	{
		case StyleId.CLASSIC:
			return classic_geometry();
		case StyleId.PAPER:
			return paper_geometry();
		case StyleId.BLUEPRINT:
			return blueprint_geometry();
		case StyleId.TERMINAL:
			return terminal_geometry();
	}
}

fn void sync_chrome()
{
	skin::StyleProfile profile = skin::style_profile();
	int theme_index            = theme::index();
	if (!g_chrome_valid || g_chrome_theme_index != theme_index || g_chrome_profile != profile)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				classic_profile_theme(base, &out);
			case StyleId.PAPER:
				paper_profile_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_profile_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_profile_theme(base, &out);
		}
		out.link = style_contrast3(
			base.link,
			style_effective(out.panel_bg, base),
			style_effective(out.header_bg, base),
			style_effective(out.topbar_bg, base),
			4.5f
		);
		theme::prepare_glass_tokens(&out);
		g_chrome = out;
		g_chrome_theme_index = theme_index;
		g_chrome_profile = profile;
		g_chrome_valid = true;
	}
	theme::set_active(g_chrome);
}

fn StyleGeometry geometry()
{
	StyleId id = style_profile_id(skin::style_profile());
	int key    = (int)id;
	if (!g_geometry_valid || g_geometry_profile != key)
	{
		g_geometry = geometry_for_profile(id);
		g_geometry_profile = key;
		g_geometry_valid = true;
	}
	return g_geometry;
}

fn CardLook card_look()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_look_valid || g_card_look_theme_index != theme_index || g_card_look_style != style)
	{
		Theme* base = theme::base();
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				g_card_look = classic_card_look(base);
			case StyleId.PAPER:
				g_card_look = paper_card_look(base);
			case StyleId.BLUEPRINT:
				g_card_look = blueprint_card_look(base);
			case StyleId.TERMINAL:
				g_card_look = terminal_card_look(base);
		}
		style_finalize_card_look(&g_card_look, base, style_card_id(style));
		g_card_look_theme_index = theme_index;
		g_card_look_style = style;
		g_card_look_valid = true;
	}
	return g_card_look;
}

fn FolderLook folder_look()
{
	int theme_index            = theme::index();
	skin::StyleProfile profile = skin::style_profile();
	skin::FolderStyle shape    = skin::folder_style();
	if (!g_folder_look_valid || g_folder_look_theme_index != theme_index || g_folder_profile != profile
		|| g_folder_shape != shape)
	{
		Theme* base = theme::base();
		FolderLook look;
		switch (style_profile_id(profile))
		{
			case StyleId.CLASSIC:
				look = classic_folder_look(base, shape);
			case StyleId.PAPER:
				look = paper_folder_look(base, shape);
			case StyleId.BLUEPRINT:
				look = blueprint_folder_look(base, shape);
			case StyleId.TERMINAL:
				look = terminal_folder_look(base, shape);
		}
		style_finalize_folder_look(&look, base);
		g_folder_look = look;
		g_folder_look_theme_index = theme_index;
		g_folder_profile = profile;
		g_folder_shape = shape;
		g_folder_look_valid = true;
	}
	return g_folder_look;
}

fn void begin_card_theme()
{
	int theme_index       = theme::index();
	skin::CardStyle style = skin::card_style();
	if (!g_card_theme_valid || g_card_theme_index != theme_index || g_card_theme_style != style)
	{
		Theme* base = theme::base();
		Theme out   = *base;
		switch (style_card_id(style))
		{
			case StyleId.CLASSIC:
				classic_card_theme(base, &out);
			case StyleId.PAPER:
				paper_card_theme(base, &out);
			case StyleId.BLUEPRINT:
				blueprint_card_theme(base, &out);
			case StyleId.TERMINAL:
				terminal_card_theme(base, &out);
		}
		g_card_theme = out;
		g_card_theme_index = theme_index;
		g_card_theme_style = style;
		g_card_theme_valid = true;
	}
	theme::set_active(g_card_theme);
}

fn void end_card_theme()
{
	sync_chrome();
}

fn void card_frame(CardFrame* frame)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_frame(frame);
		case StyleId.PAPER:
			paper_card_frame(frame);
		case StyleId.BLUEPRINT:
			blueprint_card_frame(frame);
		case StyleId.TERMINAL:
			terminal_card_frame(frame);
	}
}

fn bool card_cover_body_fill_allowed(CardFrame* frame)
{
	return !frame.has_body_image;
}

fn void card_cover(CardFrame* frame, Rect* glyph, bool* draw_glyph)
{
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_cover(frame, glyph, draw_glyph);
		case StyleId.PAPER:
			paper_card_cover(frame, glyph, draw_glyph);
		case StyleId.BLUEPRINT:
			blueprint_card_cover(frame, glyph, draw_glyph);
		case StyleId.TERMINAL:
			terminal_card_cover(frame, glyph, draw_glyph);
	}
}

fn void card_fold_overlay(CardFrame* frame)
{
	if (!frame || frame.open) return;
	switch (style_card_id(skin::card_style()))
	{
		case StyleId.CLASSIC:
			classic_card_fold(frame);
		case StyleId.PAPER:
			paper_card_fold(frame);
		case StyleId.BLUEPRINT:
			blueprint_card_fold(frame);
		case StyleId.TERMINAL:
			terminal_card_fold(frame);
	}
}

fn void panel_ornament(Rect r, float radius, bool modal)
{
	sync_chrome();
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_panel_ornament(r, radius, modal);
		case StyleId.PAPER:
			paper_panel_ornament(r, radius, modal);
		case StyleId.BLUEPRINT:
			blueprint_panel_ornament(r, radius, modal);
		case StyleId.TERMINAL:
			terminal_panel_ornament(r, radius, modal);
	}
}

fn void folder_motif(FolderMotif* motif)
{
	switch (style_profile_id(skin::style_profile()))
	{
		case StyleId.CLASSIC:
			classic_folder_motif(motif);
		case StyleId.PAPER:
			paper_folder_motif(motif);
		case StyleId.BLUEPRINT:
			blueprint_folder_motif(motif);
		case StyleId.TERMINAL:
			terminal_folder_motif(motif);
	}
}