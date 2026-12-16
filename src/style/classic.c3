module yun::style;

import raylib6::rl;
import std::math::geometry;
import yun::skin;
import yun::theme;

fn void classic_profile_theme(Theme* base, Theme* out)
{
	RLColor accent = theme::ensure_contrast(base.card_focus, style_effective(base.panel_bg, base), 3.0f);
	style_prepare_chrome(base, out, accent, base.panel_bg, 0.0f, 0.0f, 0.0f, 255, 255);
}

fn StyleGeometry classic_geometry()
{
	return {
		.panel_radius = 3.0f,
		.row_radius = 2.0f,
		.card_radius = 2.0f,
		.panel_border_width = 1.0f,
		.panel_border = true,
		.control_border = false,
		.field_border = true,
		.chip_border = false,
	};
}

fn void classic_card_theme(Theme* base, Theme* out)
{
	RLColor accent = theme::ensure_contrast(base.card_focus, base.card_body, 3.0f);
	style_prepare_content_theme(base, out, base.card_body, base.card_title, base.card_border, base.card_text, accent);
}

fn CardLook classic_card_look(Theme* base)
{
	RLColor body = base.card_body;
	RLColor text = theme::ensure_contrast(base.card_text, body, 4.5f);
	return {
		.body = body,
		.title = base.card_title,
		.border = base.card_border,
		.focus = theme::ensure_contrast(base.card_focus, body, 3.0f),
		.text = text,
		.text_dim = theme::ensure_contrast(base.panel_dim, body, 3.2f),
		.ui_text = theme::ensure_contrast(base.card_focus, base.card_title, 3.0f),
		.ui_hover = base.panel_bg_alt,
		.ui_pressed = base.panel_selected,
		.accent = theme::ensure_contrast(base.card_focus, body, 3.0f),
		.dirty = theme::ensure_contrast(base.card_dirty, base.card_title, 3.0f),
		.shadow = { 0, 0, 0, 0 },
		.role_secret = theme::ensure_contrast(base.diag_warning, body, 3.0f),
		.role_image = theme::ensure_contrast(base.diag_info, body, 3.0f),
		.role_document = theme::ensure_contrast(base.syn_type, body, 3.0f),
		.role_config = theme::ensure_contrast(base.diag_warning, body, 3.0f),
		.role_default = theme::ensure_contrast(base.panel_dim, body, 3.0f),
		.ornament = theme::ensure_contrast(base.card_focus, base.card_title, 3.0f),
		.ornament_soft = theme::with_alpha(base.card_border, 90),
		.cover_bg = body,
		.cover_ink = text,
		.radius = 2.0f,
		.shadow_offset = 0.0f,
		.has_shadow = false,
		.has_border = true,
		.has_spine = true,
	};
}

fn void classic_card_frame(CardFrame* f)
{
	CardLook look = card_look();
	s_rounded_rect(f.rect, f.radius, f.body);
	rl::draw_rectangle_rec(f.title, f.title_fill);
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(10.0f * f.px),
			.y = f.title.y + f.title.height - 1.0f * f.px,
			.width = f.rect.width - (float)(20.0f * f.px),
			.height = 1.0f * f.px,
		},
		look.ornament
	);
	if (f.has_images) return;
	s_rounded_rect_lines(f.rect, f.radius, (f.focused ? 2.0f : 1.0f) * f.px, f.border);
}

fn void classic_card_cover(CardFrame* f, Rect* glyph, bool* draw_glyph)
{
	CardLook look = card_look();
	float body_y  = f.rect.y + f.title.height;
	if (f.open)
	{
		*glyph = { 0, 0, 0, 0 };
		*draw_glyph = false;
		return;
	}
	RLColor rule = look.ornament_soft;
	rl::draw_rectangle_rec(
		{
			.x = f.rect.x + (float)(12.0f * f.px),
			.y = body_y + (float)(14.0f * f.px),
			.width = f.rect.width - (float)(24.0f * f.px),
			.height = 1.0f * f.px,
		},
		rule
	);
	float glyph_size = math::min((float)(28.0f * f.px), f.rect.height - f.title.height - (float)(14.0f * f.px));
	float gx         = f.rect.x + f.rect.width - glyph_size - (float)(14.0f * f.px);
	float gy         = body_y + (f.rect.height - f.title.height - glyph_size) * 0.5f;
	*glyph = { .x = gx, .y = gy, .width = glyph_size, .height = glyph_size };
	*draw_glyph = true;
}

fn FolderLook classic_folder_look(Theme* base, skin::FolderStyle shape)
{
	Theme* chrome = theme::current();
	FolderLook look = {
		.profile = StyleId.CLASSIC,
		.style = shape,
		.body = base.cluster_body,
		.panel = theme::mix(base.cluster_title, base.window_bg, 0.25f),
		.inset = theme::mix(base.cluster_body, base.window_bg, 0.5f),
		.front = base.cluster_title,
		.border = base.cluster_border,
		.text = theme::ensure_contrast(base.card_text, style_effective(base.cluster_body, base), 4.5f),
		.label = base.card_focus,
		.label_text = theme::best_ink(base.card_focus),
		.accent = theme::ensure_contrast(base.card_focus, style_effective(base.cluster_body, base), 3.0f),
		.shadow = { 0, 0, 0, 0 },
		.sheet = base.panel_bg_alt,
		.highlight = theme::with_alpha(base.card_text, 80),
		.led = base.card_focus,
		.radius = 3.0f,
		.wall = 10.0f,
		.tab = true,
		.rails = false,
		.lip = false,
		.lid = false,
		.paper = false,
		.glass = false,
		.clay = false,
		.blueprint = false,
		.terminal = false,
		.minimal = true,
		.border_enabled = true,
	};
	apply_folder_shape(&look, shape);
	(void)chrome;
	return look;
}

fn void classic_folder_motif(FolderMotif* motif)
{
	(void)motif;
}

fn void classic_panel_ornament(Rect r, float radius, bool modal)
{
	(void)r;
	(void)radius;
	(void)modal;
}