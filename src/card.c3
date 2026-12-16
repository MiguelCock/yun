module yun::card;

import raylib6::rl;
import std::io::path;
import std::math;
import yun::canvas;
import yun::git;
import yun::highlight;
import yun::image;
import yun::language;
import yun::icons;
import yun::markdown;
import yun::skin;
import yun::style;
import yun::text;
import yun::theme;
import yun::ui;

const float CARD_TITLE_HEIGHT     = 34.0f;
const float CARD_TITLE_BUTTON     = 26.0f;
const float CARD_TITLE_BUTTON_GAP = 3.0f;
const float HANDLE_PX             = 10.0f;

struct FileCard
{
	Path path;
	String name;
	Rect rect;
	bool open;
	bool dirty;
	int folder;
	PieceTable* buffer;
	History* history;
	highlight::Highlighter* highlight;
	float scroll;
	float scroll_x;
	usz cursor;
	usz selection_anchor;
	usz preferred_column;
	long mtime;
	long size;
	bool missing;
	bool ephemeral;
	bool sleeping;
	bool restored;
	bool preview;
	float preview_scroll;
	markdown::View* view;
}

enum FileRole : int
{
	CODE,
	DOCUMENT,
	IMAGE,
	CONFIG,
	SECRET,
	GENERIC,
}

fn String path_basename(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return path[start:path.len - start];
}

fn bool ends_with_ci(String text, String suffix)
{
	if (suffix.len == 0 || suffix.len > text.len) return false;
	return text[text.len - suffix.len:suffix.len].compare_to_ignore_case(suffix) == 0;
}

fn bool contains_ci(String text, String needle)
{
	if (needle.len == 0 || needle.len > text.len) return false;
	for (usz i = 0; i + needle.len <= text.len; i++)
	{
		if (text[i:needle.len].compare_to_ignore_case(needle) == 0) return true;
	}
	return false;
}

fn bool secret_basename(String base)
{
	if (ends_with_ci(
		base,
		".example"
	) || ends_with_ci(base, ".sample") || ends_with_ci(base, ".template")) return false;
	if (base.compare_to_ignore_case(".env") == 0) return true;
	if (base.len > 5 && base[0:4].compare_to_ignore_case(".env") == 0 && base[4] == '.') return true;
	if (base.compare_to_ignore_case(
		".npmrc"
	) == 0 || base.compare_to_ignore_case(
		".netrc"
	) == 0 || base.compare_to_ignore_case(
		".git-credentials"
	) == 0 || base.compare_to_ignore_case("id_rsa") == 0 || base.compare_to_ignore_case("id_ed25519") == 0) return true;
	if (contains_ci(base, "secret") || contains_ci(base, "credential") || contains_ci(base, "private_key")) return true;
	String[] suffixes = { ".pem", ".key", ".p12", ".pfx", ".keystore", ".kdbx", ".jks", ".asc" };
	for (usz i = 0; i < suffixes.len; i++)
	{
		if (ends_with_ci(base, suffixes[i])) return true;
	}
	return false;
}

fn FileRole file_role(String path)
{
	String base = path_basename(path);
	if (secret_basename(base)) return FileRole.SECRET;
	if (base.len >= 4 && base[0:4].compare_to_ignore_case(".env") == 0) return FileRole.CONFIG;
	if (image::supported(path)) return FileRole.IMAGE;
	language::Language lang = language::language_for_path(path);
	if (lang == language::Language.MARKDOWN || lang == language::Language.MARKDOWN_INLINE) return FileRole.DOCUMENT;
	if (lang == language::Language.JSON || lang == language::Language.YAML || lang == language::Language.TOML
		|| lang == language::Language.INI
		|| lang == language::Language.HCL
		|| lang == language::Language.XML)
	{
		return FileRole.CONFIG;
	}
	if (lang != language::Language.NONE) return FileRole.CODE;
	if (ends_with_ci(
		base,
		".txt"
	) || ends_with_ci(
		base,
		".rst"
	) || ends_with_ci(
		base,
		".pdf"
	) || ends_with_ci(base, ".doc") || ends_with_ci(base, ".docx") || ends_with_ci(base, ".odt"))
	{
		return FileRole.DOCUMENT;
	}
	if (ends_with_ci(
		base,
		".cfg"
	) || ends_with_ci(
		base,
		".conf"
	) || ends_with_ci(base, ".ini") || ends_with_ci(base, ".lock")) return FileRole.CONFIG;
	return FileRole.GENERIC;
}

fn RLColor role_color(FileRole role, RLColor accent)
{
	style::CardLook look = style::card_look();
	Theme* t             = theme::current();
	RLColor bg           = theme::blend(t.card_body, t.window_bg);
	if (role == FileRole.SECRET) return theme::ensure_contrast(look.role_secret, bg, 3.0f);
	if (role == FileRole.IMAGE) return theme::ensure_contrast(look.role_image, bg, 3.0f);
	if (role == FileRole.DOCUMENT) return theme::ensure_contrast(look.role_document, bg, 3.0f);
	if (role == FileRole.CONFIG) return theme::ensure_contrast(look.role_config, bg, 3.0f);
	if (role == FileRole.CODE) return theme::ensure_contrast(accent, bg, 3.0f);
	return theme::ensure_contrast(look.role_default, bg, 3.0f);
}

fn void draw_role_glyph(FileRole role, Rect b, RLColor color)
{
	float stroke = math::max(1.0f, b.width * 0.075f);
	RLColor fill = color;
	fill.a = 75;
	if (role == FileRole.SECRET)
	{
		rl::draw_line_ex(
			{ b.x + b.width * 0.32f, b.y + b.height * 0.46f },
			{ b.x + b.width * 0.32f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.68f, b.y + b.height * 0.46f },
			{ b.x + b.width * 0.68f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.32f, b.y + b.height * 0.34f },
			{ b.x + b.width * 0.5f, b.y + b.height * 0.22f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.5f, b.y + b.height * 0.22f },
			{ b.x + b.width * 0.68f, b.y + b.height * 0.34f },
			stroke,
			color
		);
		rl::draw_rectangle_rec(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.44f, b.width * 0.56f, b.height * 0.40f },
			fill
		);
		rl::draw_rectangle_lines_ex(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.44f, b.width * 0.56f, b.height * 0.40f },
			stroke,
			color
		);
		rl::draw_circle_v({ b.x + b.width * 0.5f, b.y + b.height * 0.64f }, stroke * 0.75f, color);
		return;
	}
	if (role == FileRole.DOCUMENT)
	{
		icons::draw_builtin_file_icon(b, color);
		rl::draw_line_ex(
			{ b.x + b.width * 0.34f, b.y + b.height * 0.55f },
			{ b.x + b.width * 0.66f, b.y + b.height * 0.55f },
			stroke * 0.75f,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.34f, b.y + b.height * 0.68f },
			{ b.x + b.width * 0.60f, b.y + b.height * 0.68f },
			stroke * 0.75f,
			color
		);
		return;
	}
	if (role == FileRole.IMAGE)
	{
		rl::draw_rectangle_rec(
			{ b.x + b.width * 0.12f, b.y + b.height * 0.18f, b.width * 0.76f, b.height * 0.64f },
			fill
		);
		rl::draw_rectangle_lines_ex(
			{ b.x + b.width * 0.12f, b.y + b.height * 0.18f, b.width * 0.76f, b.height * 0.64f },
			stroke,
			color
		);
		rl::draw_triangle(
			{ b.x + b.width * 0.22f, b.y + b.height * 0.72f },
			{ b.x + b.width * 0.42f, b.y + b.height * 0.44f },
			{ b.x + b.width * 0.62f, b.y + b.height * 0.72f },
			color
		);
		rl::draw_circle_v({ b.x + b.width * 0.68f, b.y + b.height * 0.36f }, stroke * 1.1f, color);
		return;
	}
	if (role == FileRole.CONFIG)
	{
		for (int i = 0; i < 3; i++)
		{
			float y = b.y + b.height * (0.26f + (float)i * 0.24f);
			rl::draw_line_ex({ b.x + b.width * 0.18f, y }, { b.x + b.width * 0.82f, y }, stroke * 0.85f, color);
			float kx = b.x + b.width * (i == 1 ? 0.68f : 0.36f);
			rl::draw_rectangle_rec({ kx - stroke, y - stroke, stroke * 2.0f, stroke * 2.0f }, color);
		}
		return;
	}
	if (role == FileRole.CODE)
	{
		rl::draw_line_ex(
			{ b.x + b.width * 0.40f, b.y + b.height * 0.28f },
			{ b.x + b.width * 0.18f, b.y + b.height * 0.5f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.18f, b.y + b.height * 0.5f },
			{ b.x + b.width * 0.40f, b.y + b.height * 0.72f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.60f, b.y + b.height * 0.28f },
			{ b.x + b.width * 0.82f, b.y + b.height * 0.5f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ b.x + b.width * 0.82f, b.y + b.height * 0.5f },
			{ b.x + b.width * 0.60f, b.y + b.height * 0.72f },
			stroke,
			color
		);
		return;
	}
	icons::draw_builtin_file_icon(b, color);
}

fn RLColor card_body_fill()
{
	return style::card_look().body;
}

fn RLColor card_title_fill()
{
	return style::card_look().title;
}

fn Rect FileCard.effective_rect(&self)
{
	Rect r = self.rect;
	if (!self.open) r.height = ui::pxf(skin::closed_height());
	return r;
}

fn Rect FileCard.title_button_rect(&self, int slot)
{
	Rect r    = self.effective_rect();
	float w   = ui::pxf(CARD_TITLE_BUTTON);
	float gap = ui::pxf(CARD_TITLE_BUTTON_GAP);
	return {
		.x = r.x + r.width - (float)(3 - slot) * w - (float)(2 - slot) * gap,
		.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - w) * 0.5f,
		.width = w,
		.height = w,
	};
}

fn bool rect_has_point(Rect r, RLVector2 p)
{
	return p[0] >= r.x && p[0] <= r.x + r.width && p[1] >= r.y && p[1] <= r.y + r.height;
}

fn bool FileCard.preview_marker_hit(&self, RLVector2 world)
{
	return markdown::is_markdown_path((String)self.path) && rect_has_point(self.title_button_rect(0), world);
}

struct CardTitleLayout
{
	Rect preview;
	Rect maximize;
	Rect minimize;
	Rect dirty;
	Rect badge;
	Rect icon;
	Rect label;
	bool preview_visible;
	bool dirty_visible;
	bool badge_visible;
	char badge_char;
}

fn CardTitleLayout FileCard.title_layout(&self, RLFont font, git::GitEntry* git_entry, bool focus_mode, float zoom)
{
	Rect r                 = self.effective_rect();
	CardTitleLayout layout = { };
	layout.preview = self.title_button_rect(0);
	layout.maximize = self.title_button_rect(1);
	layout.minimize = self.title_button_rect(2);
	layout.preview_visible = markdown::is_markdown_path((String)self.path);
	style::CardLook look = style::card_look();
	float px             = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float spine_w        = look.has_spine ? screen_thickness(3.0f, zoom) : 0.0f;
	float controls_left  = layout.preview_visible ? layout.preview.x : layout.maximize.x;
	float cursor         = controls_left - 6.0f * px;
	layout.dirty_visible = self.dirty;
	if (self.dirty)
	{
		float size = 8.0f * px;
		layout.dirty = {
			.x = cursor - size,
			.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - size) * 0.5f,
			.width = size,
			.height = size
		};
		cursor = layout.dirty.x - 6.0f * px;
	}
	layout.badge_visible = false;
	layout.badge_char = ' ';
	if (git_entry)
	{
		char badge = git::entry_badge(git_entry);
		if (badge != ' ')
		{
			layout.badge_char = badge;
			float badge_size = (float)ui::tpx(12);
			char[2] label    = { badge, 0 };
			float badge_w    = ui::measure_text(font, ((ZString)&label[0]).str_view(), badge_size);
			float bw         = math::max(badge_w, 8.0f * px);
			layout.badge = {
				.x = cursor - bw,
				.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - badge_size) * 0.5f,
				.width = bw,
				.height = badge_size,
			};
			layout.badge_visible = true;
			cursor = layout.badge.x - 6.0f * px;
		}
	}
	float icon_size = (float)ui::px(18);
	float icon_x    = r.x + math::max((float)ui::px(10), spine_w + 4.0f * px);
	layout.icon = {
		.x = icon_x,
		.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - icon_size) * 0.5f,
		.width = icon_size,
		.height = icon_size,
	};
	float name_x  = layout.icon.x + icon_size + (float)ui::px(5);
	float label_w = math::max(0.0f, cursor - name_x);
	layout.label = {
		.x = name_x,
		.y = r.y,
		.width = label_w,
		.height = ui::pxf(CARD_TITLE_HEIGHT),
	};
	(void)focus_mode;
	return layout;
}

fn bool FileCard.maximize_marker_hit(&self, RLVector2 world)
{
	return rect_has_point(self.title_button_rect(1), world);
}

fn bool FileCard.minimize_marker_hit(&self, RLVector2 world)
{
	return rect_has_point(self.title_button_rect(2), world);
}

fn RLVector2 FileCard.center(&self)
{
	return { self.rect.x + self.rect.width / 2.0f, self.rect.y + self.rect.height / 2.0f };
}

fn bool FileCard.contains(&self, RLVector2 world)
{
	Rect r = self.effective_rect();
	return world[0] >= r.x && world[0] <= r.x + r.width && world[1] >= r.y && world[1] <= r.y + r.height;
}

fn void FileCard.move_by(&self, RLVector2 world_delta)
{
	self.rect.x += world_delta[0];
	self.rect.y += world_delta[1];
}

fn float screen_thickness(float px, float zoom)
{
	if (zoom <= 0.0f) return px;
	float t = px / zoom;
	if (t < 0.01f) t = 0.01f;
	return t;
}

fn RLColor card_ui_text(bool active)
{
	style::CardLook look = style::card_look();
	return active ? look.ui_text : look.text;
}

fn RLColor card_ui_hover()
{
	return style::card_look().ui_hover;
}

fn RLColor card_ui_pressed()
{
	return style::card_look().ui_pressed;
}

fn RLColor card_focus_color()
{
	return style::card_look().focus;
}

fn RLColor card_border_color(bool focused)
{
	style::CardLook look = style::card_look();
	return focused ? look.focus : look.border;
}

fn RLColor card_title_text_color()
{
	return style::card_look().text;
}

fn void draw_title_button(Rect button, icons::IconKind icon, bool active, bool hovered, bool pressed, float zoom)
{
	if (pressed)
	{
		ui::rounded_rect(button, zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(), card_ui_pressed());
	}
	else if (hovered || active)
	{
		ui::rounded_rect(button, zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(), card_ui_hover());
	}
	float size = ui::pxf(16.0f);
	icons::draw(
		icon,
		{
			.x = button.x + (button.width - size) * 0.5f,
			.y = button.y + (button.height - size) * 0.5f,
			.width = size,
			.height = size,
		},
		card_ui_text(active)
	);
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
	float zoom               = camera.zoom;
	Rect r                   = self.effective_rect();
	style::CardLook look     = style::card_look();
	float base_radius        = ui::style_card_radius();
	float radius             = zoom > 0.0f ? base_radius / zoom : base_radius;
	float px                 = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	bool images              = skin::show_image(
		selected
	) && (skin::has_image(
		skin::SurfaceId.CARD
	) || skin::has_image(
		skin::SurfaceId.CARD_TITLE
	) || skin::has_image(skin::SurfaceId.CARD_EDITOR) || skin::has_image(skin::SurfaceId.CLOSED_CARD));
	Rect title               = { .x = r.x, .y = r.y, .width = r.width, .height = ui::pxf(CARD_TITLE_HEIGHT) };
	FileRole role            = file_role((String)self.path);
	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	CardTitleLayout layout   = self.title_layout(ui::font(), git_entry, focus_mode, zoom);
	style::CardFrame frame = {
		.rect = r,
		.title = title,
		.radius = radius,
		.px = px,
		.zoom = zoom,
		.open = self.open,
		.focused = focused,
		.selected = selected,
		.hovered = rect_has_point(r, mouse_world),
		.has_images = images,
		.role = (int)role,
		.body = look.body,
		.title_fill = look.title,
		.border = focused ? look.focus : look.border,
		.accent = look.accent,
	};
	if (images)
	{
		RLColor body = look.body;
		body.a = 255;
		s_render_card_image_base(r, title, radius, body, look.title, look.border, zoom);
	}
	else
	{
		style::card_frame(&frame);
	}
	RLColor language_accent = skin::language_colors()
		? skin::language_color((String)self.path)
		: theme::current().icon_tint;
	RLColor accent          = role_color(role, language_accent);
	if (look.has_spine)
	{
		float spine_w = screen_thickness(look.radius > 12.0f ? 3.0f : 3.0f, zoom);
		float off     = math::min(radius * 0.25f, title.height * 0.3f);
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = title.y + off,
				.width = spine_w,
				.height = math::max(0.0f, title.height - off * 2.0f),
			},
			accent
		);
	}
	bool has_icon = false;
	if (role == FileRole.CODE)
	{
		has_icon = icons::draw_file((String)self.path, layout.icon, accent);
	}
	else
	{
		draw_role_glyph(role, layout.icon, accent);
		has_icon = true;
	}
	float text_size = (float)ui::tpx(18);
	float name_x    = layout.icon.x + (has_icon ? layout.icon.width + (float)ui::px(5) : (float)ui::px(2));
	float name_max  = math::max(0.0f, layout.label.x + layout.label.width - name_x);
	@pool()
	{
		String shown = ui::elide_text(ui::font(), self.name, text_size, name_max);
		if (shown.len > 0)
		{
			float name_y = layout.label.y + (layout.label.height - text_size) * 0.5f - 1.0f * px;
			rl::draw_text_ex(ui::font(), shown.zstr_tcopy(), { name_x, name_y }, text_size, 0.0f, look.text);
		}
	};
	Rect glyph_rect = { 0, 0, 0, 0 };
	bool draw_glyph = false;
	if (!self.open)
	{
		if (images && skin::show_image(selected))
		{
			skin::draw_world(
				skin::SurfaceId.CLOSED_CARD,
				{ .x = r.x, .y = r.y + title.height, .width = r.width, .height = r.height - title.height },
				zoom,
				0.0f
			);
		}
		else
		{
			style::card_cover(&frame, &glyph_rect, &draw_glyph);
			if (draw_glyph) draw_role_glyph(role, glyph_rect, accent);
		}
	}
	else
	{
		style::card_cover(&frame, &glyph_rect, &draw_glyph);
	}
	bool pressed         = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	Rect preview_button  = layout.preview;
	Rect maximize_button = layout.maximize;
	Rect minimize_button = layout.minimize;
	if (layout.preview_visible)
	{
		bool hovered = rect_has_point(preview_button, mouse_world);
		draw_title_button(preview_button, icons::IconKind.PREVIEW, self.preview, hovered, hovered && pressed, zoom);
	}
	if (layout.dirty_visible)
	{
		RLColor dirty = look.dirty;
		float cx      = layout.dirty.x + layout.dirty.width * 0.5f;
		float cy      = layout.dirty.y + layout.dirty.height * 0.5f;
		rl::draw_circle_v({ cx, cy }, math::min(layout.dirty.width, layout.dirty.height) * 0.38f, dirty);
	}
	if (git_entry)
	{
		RLColor git_color = theme::ensure_contrast(
			git::entry_color(git_entry),
			theme::blend(look.body, theme::base().window_bg),
			3.0f
		);
		float bar_top    = title.y + title.height;
		float bar_bottom = r.y + r.height - math::min(radius, r.height * 0.2f);
		if (bar_bottom > bar_top)
		{
			rl::draw_rectangle_rec(
				{ .x = r.x, .y = bar_top, .width = screen_thickness(3.0f, zoom), .height = bar_bottom - bar_top },
				git_color
			);
		}
		if (layout.badge_visible)
		{
			char[2] label    = { layout.badge_char, 0 };
			float badge_size = (float)ui::tpx(12);
			rl::draw_text_ex(
				ui::font(),
				(ZString)&label[0],
				{
					layout.badge.x + math::max(
						0.0f,
						(layout.badge.width - ui::measure_text(
							ui::font(),
							((ZString)&label[0]).str_view(),
							badge_size
						)) * 0.5f
					),
					layout.badge.y,
				},
				badge_size,
				0.0f,
				git_color
			);
		}
	}
	bool maximize_hovered = rect_has_point(maximize_button, mouse_world);
	draw_title_button(
		maximize_button,
		focus_mode ? icons::IconKind.RESTORE : icons::IconKind.MAXIMIZE,
		focus_mode,
		maximize_hovered,
		maximize_hovered && pressed,
		zoom
	);
	if (!focus_mode)
	{
		bool minimize_hovered = rect_has_point(minimize_button, mouse_world);
		draw_title_button(
			minimize_button,
			self.open ? icons::IconKind.CHEVRON_DOWN : icons::IconKind.CHEVRON_RIGHT,
			false,
			minimize_hovered,
			minimize_hovered && pressed,
			zoom
		);
	}
}

fn void s_render_card_image_base(
	Rect r,
	Rect title,
	float radius,
	RLColor body,
	RLColor title_fill,
	RLColor border,
	float zoom
)
{
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(true))
	{
		skin::draw_world(skin::SurfaceId.CARD, r, zoom, radius);
		ui::rounded_top(title, radius, title_fill);
		skin::draw_world(skin::SurfaceId.CARD_TITLE, title, zoom, radius);
	}
	else
	{
		ui::rounded_top(title, radius, title_fill);
	}
	ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), border);
}

fn void FileCard.draw_lod(&self, float zoom)
{
	Rect r               = self.effective_rect();
	style::CardLook look = style::card_look();
	float radius         = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	if (look.has_shadow)
	{
		float off = zoom > 0.0f ? look.shadow_offset / zoom : look.shadow_offset;
		ui::rounded_rect({ r.x + off * 0.55f, r.y + off, r.width, r.height }, radius, look.shadow);
	}
	ui::rounded_rect(r, radius, look.body);
	if (look.has_border) ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), look.border);
}

fn void FileCard.draw_lod_title(&self, RLFont font, float zoom, bool selected)
{
	Rect r               = self.effective_rect();
	style::CardLook look = style::card_look();
	float radius         = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	bool images          = skin::show_image(
		selected
	) && (skin::has_image(skin::SurfaceId.CARD) || skin::has_image(skin::SurfaceId.CARD_TITLE));
	RLColor body         = look.body;
	if (images) body.a = 255;
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(selected)) skin::draw_world(skin::SurfaceId.CARD, r, zoom, radius);
	Rect title         = { .x = r.x, .y = r.y, .width = r.width, .height = ui::pxf(CARD_TITLE_HEIGHT) };
	RLColor title_fill = look.title;
	if (images) title_fill.a = 255;
	ui::rounded_top(title, radius, title_fill);
	if (images && skin::show_image(selected)) skin::draw_world(skin::SurfaceId.CARD_TITLE, title, zoom, radius);
	if (look.has_border) ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), look.border);
	FileRole role           = file_role((String)self.path);
	RLColor language_accent = skin::language_colors()
		? skin::language_color((String)self.path)
		: theme::current().icon_tint;
	RLColor accent          = role_color(role, language_accent);
	if (look.has_spine)
	{
		float off = math::min(radius * 0.25f, title.height * 0.3f);
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = title.y + off,
				.width = screen_thickness(3.0f, zoom),
				.height = math::max(0.0f, title.height - off * 2.0f),
			},
			accent
		);
	}
	@pool()
	{
		float text_size = (float)ui::tpx(18);
		float name_x    = r.x + (float)ui::px(12);
		float max_w     = math::max(0.0f, r.width - (float)ui::px(18));
		String shown    = ui::elide_text(font, self.name, text_size, max_w);
		if (shown.len > 0)
		{
			float name_y = title.y + (title.height - text_size) * 0.5f - 1.0f / (zoom > 0.0f ? zoom : 1.0f);
			rl::draw_text_ex(font, shown.zstr_tcopy(), { name_x, name_y }, text_size, 0.0f, look.text);
		}
	};
}

fn void FileCard.handle_points(&self, RLVector2[8]* points)
{
	Rect r = self.rect;
	(*points)[0] = { r.x, r.y };
	(*points)[1] = { r.x + r.width / 2.0f, r.y };
	(*points)[2] = { r.x + r.width, r.y };
	(*points)[3] = { r.x + r.width, r.y + r.height / 2.0f };
	(*points)[4] = { r.x + r.width, r.y + r.height };
	(*points)[5] = { r.x + r.width / 2.0f, r.y + r.height };
	(*points)[6] = { r.x, r.y + r.height };
	(*points)[7] = { r.x, r.y + r.height / 2.0f };
}

fn int FileCard.resize_handle_at(&self, RLVector2 world, RLCamera2D camera)
{
	if (!self.open) return -1;
	RLVector2[8] points;
	self.handle_points(&points);
	float half = (HANDLE_PX / camera.zoom) / 2.0f;
	for (int i = 0; i < 8; i++)
	{
		if (world[0] >= points[i][0] - half && world[0] <= points[i][0] + half && world[1] >= points[i][1] - half
			&& world[1] <= points[i][1] + half)
		{
			return i;
		}
	}
	return -1;
}

fn Rect snap_resize_rect(Rect r, int handle, float step, float min_w, float min_h)
{
	if (step <= 0.0f) return r;
	float right  = r.x + r.width;
	float bottom = r.y + r.height;
	if (handle == 0 || handle == 6 || handle == 7)
	{
		r.x = canvas::snap_value(r.x, step);
		r.width = right - r.x;
		if (r.width < min_w) r.x = right - min_w;
		r.width = right - r.x;
	}
	if (handle == 2 || handle == 3 || handle == 4)
	{
		right = canvas::snap_value(right, step);
		r.width = right - r.x;
		if (r.width < min_w) r.width = min_w;
	}
	if (handle == 0 || handle == 1 || handle == 2)
	{
		r.y = canvas::snap_value(r.y, step);
		r.height = bottom - r.y;
		if (r.height < min_h) r.y = bottom - min_h;
		r.height = bottom - r.y;
	}
	if (handle == 4 || handle == 5 || handle == 6)
	{
		bottom = canvas::snap_value(bottom, step);
		r.height = bottom - r.y;
		if (r.height < min_h) r.height = min_h;
	}
	return r;
}

fn void FileCard.resize_from(&self, int handle, RLVector2 delta, float min_w, float min_h)
{
	Rect r = self.rect;

	if (handle == 0 || handle == 6 || handle == 7)
	{
		float new_width = r.width - delta[0];
		float new_x     = r.x + delta[0];
		if (new_width < min_w)
		{
			new_x = r.x + r.width - min_w;
			new_width = min_w;
		}
		r.x = new_x;
		r.width = new_width;
	}
	if (handle == 2 || handle == 3 || handle == 4)
	{
		float new_width = r.width + delta[0];
		if (new_width < min_w) new_width = min_w;
		r.width = new_width;
	}
	if (handle == 0 || handle == 1 || handle == 2)
	{
		float new_height = r.height - delta[1];
		float new_y      = r.y + delta[1];
		if (new_height < min_h)
		{
			new_y = r.y + r.height - min_h;
			new_height = min_h;
		}
		r.y = new_y;
		r.height = new_height;
	}
	if (handle == 4 || handle == 5 || handle == 6)
	{
		float new_height = r.height + delta[1];
		if (new_height < min_h) new_height = min_h;
		r.height = new_height;
	}

	self.rect = r;
}

fn void FileCard.draw_handles(&self, RLCamera2D camera, RLColor color)
{
	if (!self.open) return;
	RLVector2[8] points;
	self.handle_points(&points);
	float half = (HANDLE_PX / camera.zoom) / 2.0f;
	for (int i = 0; i < 8; i++)
	{
		Rect square = {
			.x = points[i][0] - half,
			.y = points[i][1] - half,
			.width = half * 2.0f,
			.height = half * 2.0f
		};
		rl::draw_rectangle_rec(square, color);
	}
}