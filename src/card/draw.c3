module yun::card;

import raylib6::rl;
import std::math;
import yun::git;
import yun::icons;
import yun::render;
import yun::input;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

fn style::CardLook card_look_for_color(ColorTag color)
{
	style::CardLook look = style::card_look();
	if (color == ColorTag.NONE) return look;
	RLColor accent = color_tag_color(color);
	look.title = theme::mix(look.title, accent, 0.42f);
	look.text = theme::ensure_contrast(look.text, look.title, 4.5f);
	look.border = theme::ensure_contrast(theme::mix(look.border, accent, 0.85f), look.body, 2.0f);
	look.ornament = theme::ensure_contrast(accent, look.body, 2.4f);
	look.ornament_soft = theme::with_alpha(accent, 150);
	return look;
}

fn RLColor card_title_accent(
	ColorTag color,
	FileRole role,
	String path,
	RLColor language_accent,
	bool language_enabled,
	RLColor title_bg
)
{
	if (color != ColorTag.NONE) return theme::ensure_contrast(color_tag_color(color), title_bg, 3.0f);
	return role_color_on(role, path, language_accent, language_enabled, title_bg);
}

const float CARD_TITLE_MIN_TEXT_PX = 8.0f;
const float CARD_BODY_ICON_RATIO   = 0.70f;

fn bool card_title_show_label(CardTitleLayout layout, float zoom)
{
	if (!layout.label_visible || layout.label.width <= 0.0f || layout.label.height <= 0.0f) return false;
	float text_size = math::min((float)ui::tpx(18), layout.label.height);
	return text_size * zoom >= CARD_TITLE_MIN_TEXT_PX && layout.label.width * zoom >= 10.0f;
}

fn Rect card_body_icon_area(Rect card, Rect title)
{
	float top    = title.y + title.height;
	float bottom = card.y + card.height;
	return {
		.x = card.x,
		.y = top,
		.width = card.width,
		.height = math::max(0.0f, bottom - top),
	};
}

fn Rect card_compact_icon_box(Rect area)
{
	if (area.width <= 0.0f || area.height <= 0.0f) return { .x = area.x, .y = area.y, .width = 0.0f, .height = 0.0f };
	float size = math::min(area.width, area.height) * CARD_BODY_ICON_RATIO;
	return {
		.x = area.x + (area.width - size) * 0.5f,
		.y = area.y + (area.height - size) * 0.5f,
		.width = size,
		.height = size,
	};
}

fn bool card_detail_show_body_icon(bool open, bool show_label)
{
	return !open && !show_label;
}

fn void draw_compact_language_icon(String path, FileRole role, Rect area, RLColor accent, float zoom)
{
	Rect box = card_compact_icon_box(area);
	if (box.width <= 0.0f || box.width * zoom < 2.0f) return;
	if (role == FileRole.CODE)
	{
		render::render_workspace_legacy_begin();
		(void)icons::draw_file(path, box, accent);
		render::render_workspace_legacy_end();
	}
	else
	{
		draw_role_glyph(role, box, accent);
	}
}

fn void FileCard.draw(
	&self,
	bool focused,
	bool selected,
	RLCamera2D camera,
	RLVector2 mouse_world,
	bool focus_mode,
	git::GitStatus* git_status
)
{
	float zoom               = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	Rect r                   = self.effective_rect();
	style::CardLook look     = card_look_for_color(self.color);
	CardSurfacePlan plan     = card_surface_plan(self.open, selected);
	Rect title               = card_title_rect(r);
	FileRole role            = file_role((String)self.path);
	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	CardTitleLayout layout   = self.title_layout(ui::font(), git_entry, focus_mode, zoom);
	style::CardFrame frame = card_frame_make(
		r,
		title,
		zoom,
		self.open,
		focused,
		selected,
		ui::pointer_in(r, mouse_world),
		(int)role,
		look,
		plan
	);
	draw_card_frame_plan(&frame, look, plan);
	Theme* base             = theme::base();
	RLColor body_bg         = style::style_card_body_bg(base, look.body);
	RLColor title_bg        = style::style_card_title_bg(base, look.body, look.title);
	RLColor cover_bg        = style::style_card_cover_bg(base, look.body, look.cover_bg);
	bool language_enabled   = skin::language_colors();
	RLColor language_accent = language_enabled ? skin::language_color((String)self.path) : theme::current().icon_tint;
	RLColor title_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		title_bg
	);
	RLColor body_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		body_bg
	);
	RLColor cover_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		cover_bg
	);
	Rect glyph_rect = { 0, 0, 0, 0 };
	bool draw_glyph = false;
	style::card_cover(&frame, &glyph_rect, &draw_glyph);
	if (draw_glyph) draw_role_glyph(role, glyph_rect, cover_accent);
	style::card_fold_overlay(&frame);
	bool has_git      = git_entry != null;
	float bar_x       = layout.content.width > 0.0f ? layout.content.x : r.x;
	float bar_size    = math::min(ui::pxf(3.0f), math::max(0.0f, r.width * 0.1f));
	CardLeftBars bars = card_left_bars(r, title.height, frame.radius, bar_x, bar_size, look.has_spine, has_git);
	if (bars.spine_visible) render::render_workspace_rect(bars.spine, title_accent);
	RLColor git_body_color = title_accent;
	if (git_entry)
	{
		git_body_color = theme::ensure_contrast(git::entry_color(git_entry), body_bg, 3.0f);
	}
	if (bars.git_visible) render::render_workspace_rect(bars.git, git_body_color);
	bool show_label = card_title_show_label(layout, zoom);
	if (show_label && layout.icon_visible)
	{
		if (role == FileRole.CODE)
		{
			render::render_workspace_legacy_begin();
			(void)icons::draw_file((String)self.path, layout.icon, title_accent);
			render::render_workspace_legacy_end();
		}
		else
		{
			draw_role_glyph(role, layout.icon, title_accent);
		}
	}
	if (show_label && layout.label_visible && layout.label.width > 0.0f && layout.label.height > 0.0f)
	{
		float text_size = math::min((float)ui::tpx(18), layout.label.height);
		@pool()
		{
			if (text_size > 0.0f)
			{
				String shown = ui::elide_text(ui::font(), self.name, text_size, layout.label.width);
				if (shown.len > 0)
				{
					float name_y = layout.label.y + (layout.label.height - text_size) * 0.5f;
					ui::text_draw_ex(
						ui::font(),
						shown.zstr_tcopy(),
						{ layout.label.x, name_y },
						text_size,
						0.0f,
						look.text
					);
				}
			}
		};
	}
	else if (card_detail_show_body_icon(self.open, show_label))
	{
		draw_compact_language_icon((String)self.path, role, card_body_icon_area(r, title), body_accent, zoom);
	}
	bool pressed = input::mouse_button_down(rl::RLMouseButton.LEFT);
	if (layout.preview_visible)
	{
		bool hovered = ui::pointer_in(layout.preview, mouse_world);
		draw_title_button(layout.preview, icons::IconKind.PREVIEW, self.preview, hovered, hovered && pressed, zoom);
	}
	if (layout.dirty_visible)
	{
		float cx = layout.dirty.x + layout.dirty.width * 0.5f;
		float cy = layout.dirty.y + layout.dirty.height * 0.5f;
		render::render_workspace_circle(
			{ cx, cy },
			math::min(layout.dirty.width, layout.dirty.height) * 0.38f,
			look.dirty
		);
	}
	if (git_entry && layout.badge_visible)
	{
		RLColor badge_color = theme::ensure_contrast(git::entry_color(git_entry), title_bg, 4.5f);
		char[2] badge_label = { layout.badge_char, 0 };
		float badge_size    = math::min((float)ui::tpx(12), layout.badge.height);
		if (badge_size > 0.0f)
		{
			float badge_w = ui::measure_text(ui::font(), ((ZString)&badge_label[0]).str_view(), badge_size);
			ui::text_draw_ex(
				ui::font(),
				(ZString)&badge_label[0],
				{
					.x = layout.badge.x + math::max(0.0f, (layout.badge.width - badge_w) * 0.5f),
					.y = layout.badge.y + (layout.badge.height - badge_size) * 0.5f,
				},
				badge_size,
				0.0f,
				badge_color
			);
		}
	}
	if (layout.maximize_visible)
	{
		bool maximize_hovered = ui::pointer_in(layout.maximize, mouse_world);
		draw_title_button(
			layout.maximize,
			focus_mode ? icons::IconKind.RESTORE : icons::IconKind.MAXIMIZE,
			focus_mode,
			maximize_hovered,
			maximize_hovered && pressed,
			zoom
		);
	}
	if (layout.minimize_visible)
	{
		bool minimize_hovered = ui::pointer_in(layout.minimize, mouse_world);
		draw_title_button(
			layout.minimize,
			self.open ? icons::IconKind.CHEVRON_DOWN : icons::IconKind.CHEVRON_RIGHT,
			false,
			minimize_hovered,
			minimize_hovered && pressed,
			zoom
		);
	}
}

fn void FileCard.draw_lod(&self, float zoom, bool selected)
{
	if (zoom <= 0.0f) zoom = 1.0f;
	Rect r                 = self.effective_rect();
	style::CardLook look   = card_look_for_color(self.color);
	CardSurfacePlan plan   = card_surface_plan(self.open, selected);
	Rect title             = card_title_rect(r);
	FileRole role          = file_role((String)self.path);
	style::CardFrame frame = card_frame_make(r, title, zoom, self.open, false, selected, false, (int)role, look, plan);
	draw_card_frame_plan(&frame, look, plan);
	style::card_fold_overlay(&frame);
	Theme* base             = theme::base();
	RLColor body_bg         = style::style_card_body_bg(base, look.body);
	RLColor title_bg        = style::style_card_title_bg(base, look.body, look.title);
	bool language_enabled   = skin::language_colors();
	RLColor language_accent = language_enabled ? skin::language_color((String)self.path) : theme::current().icon_tint;
	RLColor body_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		body_bg
	);
	draw_compact_language_icon((String)self.path, role, card_body_icon_area(r, title), body_accent, zoom);
}

fn void FileCard.draw_lod_title(&self, RLFont font, float zoom, bool selected, git::GitStatus* git_status)
{
	if (zoom <= 0.0f) zoom = 1.0f;
	Rect r                 = self.effective_rect();
	style::CardLook look   = card_look_for_color(self.color);
	CardSurfacePlan plan   = card_surface_plan(self.open, selected);
	Rect title             = card_title_rect(r);
	FileRole role          = file_role((String)self.path);
	style::CardFrame frame = card_frame_make(r, title, zoom, self.open, false, selected, false, (int)role, look, plan);
	draw_card_frame_plan(&frame, look, plan);
	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	CardTitleLayout layout   = self.title_layout(font, git_entry, false, zoom);
	Theme* base              = theme::base();
	RLColor body_bg          = style::style_card_body_bg(base, look.body);
	RLColor title_bg         = style::style_card_title_bg(base, look.body, look.title);
	bool language_enabled    = skin::language_colors();
	RLColor language_accent  = language_enabled ? skin::language_color((String)self.path) : theme::current().icon_tint;
	RLColor title_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		title_bg
	);
	RLColor body_accent = card_title_accent(
		self.color,
		role,
		(String)self.path,
		language_accent,
		language_enabled,
		body_bg
	);
	bool has_git      = git_entry != null;
	float bar_x       = layout.content.width > 0.0f ? layout.content.x : r.x;
	float bar_size    = math::min(ui::pxf(3.0f), math::max(0.0f, r.width * 0.1f));
	CardLeftBars bars = card_left_bars(r, title.height, frame.radius, bar_x, bar_size, look.has_spine, has_git);
	if (bars.spine_visible) render::render_workspace_rect(bars.spine, title_accent);
	if (bars.git_visible)
	{
		RLColor git_body_color = title_accent;
		if (git_entry)
		{
			git_body_color = theme::ensure_contrast(git::entry_color(git_entry), body_bg, 3.0f);
		}
		render::render_workspace_rect(bars.git, git_body_color);
	}
	bool show_label = card_title_show_label(layout, zoom);
	if (show_label && layout.icon_visible)
	{
		if (role == FileRole.CODE)
		{
			render::render_workspace_legacy_begin();
			(void)icons::draw_file((String)self.path, layout.icon, title_accent);
			render::render_workspace_legacy_end();
		}
		else
		{
			draw_role_glyph(role, layout.icon, title_accent);
		}
	}
	if (show_label && layout.label_visible && layout.label.width > 0.0f && layout.label.height > 0.0f)
	{
		@pool()
		{
			float text_size = math::min((float)ui::tpx(18), layout.label.height);
			if (text_size > 0.0f)
			{
				String shown = ui::elide_text(font, self.name, text_size, layout.label.width);
				if (shown.len > 0)
				{
					float name_y = layout.label.y + (layout.label.height - text_size) * 0.5f;
					ui::text_draw_ex(font, shown.zstr_tcopy(), { layout.label.x, name_y }, text_size, 0.0f, look.text);
				}
			}
		};
	}
	else if (!show_label)
	{
		draw_compact_language_icon((String)self.path, role, card_body_icon_area(r, title), body_accent, zoom);
	}
	if (layout.dirty_visible)
	{
		float cx = layout.dirty.x + layout.dirty.width * 0.5f;
		float cy = layout.dirty.y + layout.dirty.height * 0.5f;
		render::render_workspace_circle(
			{ cx, cy },
			math::min(layout.dirty.width, layout.dirty.height) * 0.38f,
			look.dirty
		);
	}
	if (git_entry && layout.badge_visible)
	{
		RLColor badge_color = theme::ensure_contrast(git::entry_color(git_entry), title_bg, 4.5f);
		char[2] badge_label = { layout.badge_char, 0 };
		float badge_size    = math::min((float)ui::tpx(12), layout.badge.height);
		if (badge_size > 0.0f)
		{
			float badge_w = ui::measure_text(font, ((ZString)&badge_label[0]).str_view(), badge_size);
			ui::text_draw_ex(
				font,
				(ZString)&badge_label[0],
				{
					.x = layout.badge.x + math::max(0.0f, (layout.badge.width - badge_w) * 0.5f),
					.y = layout.badge.y + (layout.badge.height - badge_size) * 0.5f,
				},
				badge_size,
				0.0f,
				badge_color
			);
		}
	}
	if (!self.open) style::card_fold_overlay(&frame);
}