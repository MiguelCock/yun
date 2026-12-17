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
	bool buffer_unloaded;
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

fn bool role_accepts_language_accent(FileRole role)
{
	return role == FileRole.CODE || role == FileRole.DOCUMENT || role == FileRole.CONFIG;
}

fn RLColor role_base_color(FileRole role, String path, RLColor language_accent, bool language_colors_enabled)
{
	style::CardLook look = style::card_look();
	if (role == FileRole.SECRET) return look.role_secret;
	if (role == FileRole.IMAGE) return look.role_image;
	if (role == FileRole.GENERIC) return look.role_default;
	if (language_colors_enabled && role_accepts_language_accent(
		role
	) && language::language_for_path(path) != language::Language.NONE)
	{
		return language_accent;
	}
	if (role == FileRole.CODE) return language_accent;
	if (role == FileRole.DOCUMENT) return look.role_document;
	if (role == FileRole.CONFIG) return look.role_config;
	return look.role_default;
}

fn RLColor role_color_on(FileRole role, String path, RLColor language_accent, bool language_colors_enabled, RLColor bg)
{
	RLColor color = role_base_color(role, path, language_accent, language_colors_enabled);
	return theme::ensure_contrast(color, bg, 3.0f);
}

fn RLColor role_color(FileRole role, RLColor accent)
{
	style::CardLook look = style::card_look();
	Theme* base          = theme::base();
	RLColor body_bg      = theme::blend(look.body, base.window_bg);
	RLColor title_bg     = theme::blend(look.title, body_bg);
	RLColor cover_bg     = theme::blend(look.cover_bg, body_bg);
	RLColor color        = role_base_color(role, "", accent, false);
	return style::style_contrast3(color, body_bg, title_bg, cover_bg, 3.0f);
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

struct CardSurfacePlan
{
	bool active;
	bool card_base;
	bool card_title;
	bool closed_body;
	bool editor_body;
}

fn CardSurfacePlan card_surface_plan(bool open, bool selected)
{
	CardSurfacePlan plan = { };
	if (!skin::show_image(selected)) return plan;
	bool card_ready = skin::surface_ready(skin::SurfaceId.CARD);
	if (open)
	{
		plan.editor_body = skin::surface_ready(skin::SurfaceId.CARD_EDITOR);
	}
	else
	{
		plan.closed_body = skin::surface_ready(skin::SurfaceId.CLOSED_CARD);
	}
	bool has_state_body = plan.editor_body || plan.closed_body;
	plan.card_base = card_ready && !has_state_body;
	plan.card_title = skin::surface_ready(skin::SurfaceId.CARD_TITLE);
	plan.active = plan.card_base || plan.card_title || plan.closed_body || plan.editor_body;
	return plan;
}

fn bool card_surface_body_image(CardSurfacePlan plan, bool open)
{
	if (!plan.active) return false;
	return plan.card_base || (open ? plan.editor_body : plan.closed_body);
}

fn bool card_surface_title_image(CardSurfacePlan plan)
{
	return plan.active && (plan.card_base || plan.card_title);
}

fn Rect card_title_rect(Rect r)
{
	return {
		.x = r.x,
		.y = r.y,
		.width = r.width,
		.height = math::min(r.height, ui::pxf(CARD_TITLE_HEIGHT)),
	};
}

fn Rect card_closed_body_rect(Rect r, Rect title)
{
	float top = math::min(r.y + r.height, title.y + title.height);
	return {
		.x = r.x,
		.y = top,
		.width = r.width,
		.height = math::max(0.0f, r.y + r.height - top),
	};
}

fn float card_surface_clip_radius(Rect dest, float screen_radius, float zoom)
{
	return skin::surface_clip_radius(dest, screen_radius, zoom);
}

fn float card_surface_clip_radius_for(Rect dest, float screen_radius, float zoom, int clip_mode)
{
	return skin::surface_clip_radius_for(dest, screen_radius, zoom, clip_mode);
}

fn void draw_card_surface_base(
	Rect r,
	Rect title,
	float zoom,
	float base_radius,
	RLColor body_fill,
	RLColor title_fill,
	CardSurfacePlan plan
)
{
	float z      = zoom > 0.0f ? zoom : 1.0f;
	float radius = base_radius / z;
	ui::rounded_rect(r, radius, body_fill);
	if (plan.card_base)
	{
		skin::draw_world(skin::SurfaceId.CARD, r, z, card_surface_clip_radius(r, base_radius, z));
	}
	if (plan.closed_body)
	{
		Rect body = card_closed_body_rect(r, title);
		if (body.width > 0.0f && body.height > 0.0f)
		{
			skin::draw_world_bottom(
				skin::SurfaceId.CLOSED_CARD,
				body,
				z,
				card_surface_clip_radius_for(body, base_radius, z, 2)
			);
		}
	}
	if (title.height > 0.0f)
	{
		if (skin::card_style() == skin::CardStyle.CLAY)
		{
			float px    = ui::pxf(1.0f);
			float pad_x = 8.0f * px;
			float pad_y = 5.0f * px;
			Rect pill = {
				.x = title.x + pad_x,
				.y = title.y + pad_y,
				.width = math::max(0.0f, title.width - pad_x * 2.0f),
				.height = math::max(0.0f, title.height - pad_y * 2.0f),
			};
			float pill_radius = math::min(pill.height * 0.5f, base_radius * 0.8f);
			if (pill.width > 0.0f && pill.height > 0.0f)
			{
				ui::rounded_rect(pill, pill_radius / z, title_fill);
				if (plan.card_title)
				{
					skin::draw_world(
						skin::SurfaceId.CARD_TITLE,
						pill,
						z,
						card_surface_clip_radius(pill, pill_radius, z)
					);
				}
			}
		}
		else
		{
			ui::rounded_top(title, radius, title_fill);
			if (plan.card_title)
			{
				skin::draw_world_top(
					skin::SurfaceId.CARD_TITLE,
					title,
					z,
					card_surface_clip_radius_for(title, base_radius, z, 1)
				);
			}
		}
	}
}

fn bool editor_surface_active(bool open, bool selected)
{
	CardSurfacePlan plan = card_surface_plan(open, selected);
	return plan.editor_body;
}

fn void draw_editor_surface(Rect area, float zoom, bool open, bool selected)
{
	CardSurfacePlan plan = card_surface_plan(open, selected);
	if (!plan.editor_body) return;
	if (area.width <= 0.0f || area.height <= 0.0f) return;
	skin::draw_world_bottom(
		skin::SurfaceId.CARD_EDITOR,
		area,
		zoom,
		card_surface_clip_radius_for(area, ui::style_card_radius(), zoom, 2)
	);
}

fn Rect FileCard.effective_rect(&self)
{
	Rect r = self.rect;
	if (!self.open) r.height = ui::pxf(skin::closed_height());
	return r;
}

const float CARD_TITLE_BUTTON_MIN  = 10.0f;
const float CARD_TITLE_ICON_SIZE   = 18.0f;
const float CARD_TITLE_PAD         = 10.0f;
const float CARD_TITLE_GAP         = 5.0f;
const float CARD_TITLE_DOT_SIZE    = 8.0f;
const float CARD_TITLE_BADGE_SIZE  = 12.0f;
const float CARD_TITLE_CONTROL_GAP = 5.0f;

struct CardTitleButtons
{
	Rect preview;
	Rect maximize;
	Rect minimize;
	bool preview_visible;
	bool maximize_visible;
	bool minimize_visible;
	float controls_left;
}

fn bool rect_has_point(Rect r, RLVector2 p)
{
	return p[0] >= r.x && p[0] <= r.x + r.width && p[1] >= r.y && p[1] <= r.y + r.height;
}

fn Rect card_title_content_rect(Rect r, bool pill, float radius_token, float zoom)
{
	float px      = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h = ui::pxf(CARD_TITLE_HEIGHT);
	if (r.width <= 0.0f || title_h <= 0.0f) return { .x = r.x, .y = r.y, .width = 0.0f, .height = 0.0f };
	if (pill)
	{
		float inset_x = math::min(8.0f * px, math::min(r.width * 0.2f, title_h * 0.3f));
		float inset_y = math::min(6.0f * px, title_h * 0.2f);
		float inset_b = math::min(4.0f * px, title_h * 0.15f);
		float x0      = math::clamp(r.x + inset_x, r.x, r.x + r.width);
		float x1      = math::clamp(r.x + r.width - inset_x, x0, r.x + r.width);
		float y0      = math::clamp(r.y + inset_y, r.y, r.y + title_h);
		float y1      = math::clamp(r.y + title_h - inset_b, y0, r.y + title_h);
		return { .x = x0, .y = y0, .width = math::max(0.0f, x1 - x0), .height = math::max(0.0f, y1 - y0) };
	}
	float inset_x = 0.0f;
	if (radius_token > 8.0f)
	{
		inset_x = math::min(radius_token * 0.5f, 8.0f) * px;
		if (inset_x * 2.0f > r.width) inset_x = r.width * 0.25f;
	}
	float width = math::max(0.0f, r.width - inset_x * 2.0f);
	return { .x = r.x + inset_x, .y = r.y, .width = width, .height = title_h };
}

fn CardTitleButtons card_title_buttons(Rect content, bool preview_allowed, float zoom)
{
	CardTitleButtons buttons = { };
	buttons.controls_left = content.x + content.width;
	(void)zoom;
	if (content.width <= 0.0f || content.height <= 0.0f) return buttons;
	float gap  = ui::pxf(CARD_TITLE_BUTTON_GAP);
	float size = math::min(ui::pxf(CARD_TITLE_BUTTON), content.height);
	if (size < ui::pxf(CARD_TITLE_BUTTON_MIN) || size > content.width) return buttons;
	float y = content.y + (content.height - size) * 0.5f;
	buttons.minimize = { .x = content.x + content.width - size, .y = y, .width = size, .height = size };
	buttons.maximize = { .x = content.x + content.width - size * 2.0f - gap, .y = y, .width = size, .height = size };
	buttons.preview = {
		.x = content.x + content.width - size * 3.0f - gap * 2.0f,
		.y = y,
		.width = size,
		.height = size,
	};
	buttons.minimize_visible = buttons.minimize.x >= content.x;
	buttons.maximize_visible = buttons.maximize.x >= content.x;
	buttons.preview_visible = preview_allowed && buttons.preview.x >= content.x;
	if (buttons.preview_visible)
	{
		buttons.controls_left = buttons.preview.x;
	}
	else if (buttons.maximize_visible)
	{
		buttons.controls_left = buttons.maximize.x;
	}
	else if (buttons.minimize_visible)
	{
		buttons.controls_left = buttons.minimize.x;
	}
	return buttons;
}

struct CardTitleLayout
{
	Rect content;
	Rect preview;
	Rect maximize;
	Rect minimize;
	Rect dirty;
	Rect badge;
	Rect icon;
	Rect label;
	bool preview_visible;
	bool maximize_visible;
	bool minimize_visible;
	bool dirty_visible;
	bool badge_visible;
	bool icon_visible;
	bool label_visible;
	char badge_char;
}

fn CardTitleLayout card_title_layout_in_rect(
	Rect content,
	bool dirty,
	bool markdown,
	bool focus_mode,
	char badge_char,
	float badge_width,
	float badge_size,
	float zoom
)
{
	CardTitleLayout layout = { };
	layout.content = content;
	layout.badge_char = badge_char;
	if (content.width <= 0.0f || content.height <= 0.0f) return layout;
	CardTitleButtons buttons = card_title_buttons(content, markdown, zoom);
	layout.preview = buttons.preview;
	layout.maximize = buttons.maximize;
	layout.minimize = buttons.minimize;
	layout.preview_visible = buttons.preview_visible;
	layout.maximize_visible = buttons.maximize_visible;
	layout.minimize_visible = buttons.minimize_visible && !focus_mode;
	float controls_left = content.x + content.width;
	if (layout.preview_visible) controls_left = math::min(controls_left, layout.preview.x);
	if (layout.maximize_visible) controls_left = math::min(controls_left, layout.maximize.x);
	if (layout.minimize_visible) controls_left = math::min(controls_left, layout.minimize.x);
	bool has_controls = layout.preview_visible || layout.maximize_visible || layout.minimize_visible;

	float pad         = ui::pxf(CARD_TITLE_PAD);
	float gap         = ui::pxf(CARD_TITLE_GAP);
	float min_slot    = ui::pxf(CARD_TITLE_BUTTON_MIN);
	float icon_size   = math::min(ui::pxf(CARD_TITLE_ICON_SIZE), content.height);
	float icon_x      = content.x + pad;
	float icon_right  = icon_x + icon_size;
	bool icon_visible = icon_size > 0.0f && content.height >= min_slot && icon_right <= content.x + content.width;
	float label_x     = icon_visible ? icon_right + gap : content.x + pad;
	if (icon_visible && has_controls && icon_right + gap > controls_left) icon_visible = false;
	if (!icon_visible) label_x = content.x + pad;
	label_x = math::min(label_x, content.x + content.width);
	if (icon_visible)
	{
		layout.icon = {
			.x = icon_x,
			.y = content.y + (content.height - icon_size) * 0.5f,
			.width = icon_size,
			.height = icon_size,
		};
		layout.icon_visible = true;
	}

	float control_gap = ui::pxf(CARD_TITLE_CONTROL_GAP);
	float cursor      = has_controls ? controls_left - control_gap : content.x + content.width;
	if (cursor < content.x) cursor = content.x;
	float item_gap = ui::pxf(4.0f);
	if (dirty)
	{
		float size = math::min(ui::pxf(CARD_TITLE_DOT_SIZE), content.height);
		if (size > 0.0f && size >= min_slot * 0.5f)
		{
			float x = cursor - size;
			if (x >= label_x)
			{
				layout.dirty = {
					.x = x,
					.y = content.y + (content.height - size) * 0.5f,
					.width = size,
					.height = size,
				};
				layout.dirty_visible = true;
				cursor = x - item_gap;
			}
		}
	}
	if (badge_char != ' ')
	{
		float height = math::min(badge_size > 0.0f ? badge_size : ui::pxf(CARD_TITLE_BADGE_SIZE), content.height);
		float width  = math::max(badge_width, ui::pxf(CARD_TITLE_DOT_SIZE));
		width = math::min(width, content.width);
		if (height > 0.0f && width > 0.0f && height >= min_slot * 0.5f)
		{
			float x = cursor - width;
			if (x >= label_x)
			{
				layout.badge = {
					.x = x,
					.y = content.y + (content.height - height) * 0.5f,
					.width = width,
					.height = height,
				};
				layout.badge_visible = true;
				cursor = x - item_gap;
			}
		}
	}
	if (cursor < label_x) cursor = label_x;
	layout.label = {
		.x = label_x,
		.y = content.y,
		.width = math::max(0.0f, cursor - label_x),
		.height = content.height,
	};
	layout.label_visible = layout.label.width > 0.0f;
	return layout;
}

fn Rect FileCard.title_content_rect(&self, float zoom)
{
	Rect r               = self.effective_rect();
	style::CardLook look = style::card_look();
	return card_title_content_rect(r, skin::card_style() == skin::CardStyle.CLAY, ui::style_radius(look.radius), zoom);
}

fn CardTitleButtons FileCard.title_buttons_at(&self, float zoom)
{
	float z = zoom > 0.0f ? zoom : 1.0f;
	return card_title_buttons(self.title_content_rect(z), markdown::is_markdown_path((String)self.path), z);
}

fn Rect FileCard.title_button_rect(&self, int slot, float zoom)
{
	if (slot < 0 || slot > 2) return { 0, 0, 0, 0 };
	CardTitleButtons buttons = self.title_buttons_at(zoom);
	if (slot == 0) return buttons.preview;
	if (slot == 1) return buttons.maximize;
	return buttons.minimize;
}

fn CardTitleLayout FileCard.title_layout(&self, RLFont font, git::GitEntry* git_entry, bool focus_mode, float zoom)
{
	if (zoom <= 0.0f) zoom = 1.0f;
	Rect content     = self.title_content_rect(zoom);
	char badge_char  = ' ';
	float badge_size = 0.0f;
	float badge_w    = 0.0f;
	if (git_entry)
	{
		char badge = git::entry_badge(git_entry);
		if (badge != ' ')
		{
			badge_char = badge;
			badge_size = math::min((float)ui::tpx(12), content.height);
			if (badge_size > 0.0f)
			{
				char[2] label = { badge, 0 };
				badge_w = ui::measure_text(font, ((ZString)&label[0]).str_view(), badge_size);
			}
		}
	}
	return card_title_layout_in_rect(
		content,
		self.dirty,
		markdown::is_markdown_path((String)self.path),
		focus_mode,
		badge_char,
		badge_w,
		badge_size,
		zoom
	);
}

fn bool FileCard.preview_marker_hit(&self, RLVector2 world, float zoom, bool title_buttons)
{
	if (!title_buttons || !markdown::is_markdown_path((String)self.path)) return false;
	CardTitleButtons buttons = self.title_buttons_at(zoom);
	return buttons.preview_visible && rect_has_point(buttons.preview, world);
}

fn bool FileCard.maximize_marker_hit(&self, RLVector2 world, float zoom, bool title_buttons)
{
	if (!title_buttons) return false;
	CardTitleButtons buttons = self.title_buttons_at(zoom);
	return buttons.maximize_visible && rect_has_point(buttons.maximize, world);
}

fn bool FileCard.minimize_marker_hit(&self, RLVector2 world, float zoom, bool title_buttons)
{
	if (!title_buttons) return false;
	CardTitleButtons buttons = self.title_buttons_at(zoom);
	return buttons.minimize_visible && rect_has_point(buttons.minimize, world);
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
	float size = math::min(ui::pxf(16.0f), math::min(button.width, button.height) * 0.7f);
	if (size <= 0.0f) return;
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

struct CardLeftBars
{
	Rect spine;
	Rect git;
	bool spine_visible;
	bool git_visible;
}

fn CardLeftBars card_left_bars(
	Rect r,
	float title_height,
	float radius,
	float bar_x,
	float thickness,
	bool has_spine,
	bool has_git
)
{
	CardLeftBars bars = { };
	if (r.width <= 0.0f || r.height <= 0.0f || thickness <= 0.0f) return bars;
	bar_x = math::clamp(bar_x, r.x, r.x + r.width);
	thickness = math::min(thickness, r.x + r.width - bar_x);
	if (thickness <= 0.0f) return bars;
	float top_inset    = math::clamp(radius * 0.25f, 0.0f, math::max(0.0f, title_height * 0.3f));
	float top          = math::clamp(r.y + top_inset, r.y, r.y + r.height);
	float card_bottom  = r.y + r.height;
	float bottom_inset = math::min(math::max(0.0f, radius), r.height * 0.2f);
	float bottom       = math::max(top, card_bottom - bottom_inset);
	float title_end    = math::min(r.y + title_height, card_bottom);
	if (has_spine && has_git)
	{
		float split = math::max(top, math::min(title_end, bottom));
		if (split > top)
		{
			bars.spine = { .x = bar_x, .y = top, .width = thickness, .height = split - top };
			bars.spine_visible = true;
		}
		if (bottom > split)
		{
			bars.git = { .x = bar_x, .y = split, .width = thickness, .height = bottom - split };
			bars.git_visible = true;
		}
	}
	else if (has_spine)
	{
		float spine_bottom = math::max(top, math::min(card_bottom, r.y + title_height - top_inset));
		if (spine_bottom > top)
		{
			bars.spine = { .x = bar_x, .y = top, .width = thickness, .height = spine_bottom - top };
			bars.spine_visible = true;
		}
	}
	else if (has_git)
	{
		if (bottom > top)
		{
			bars.git = { .x = bar_x, .y = top, .width = thickness, .height = bottom - top };
			bars.git_visible = true;
		}
	}
	return bars;
}

fn style::CardFrame card_frame_make(
	Rect r,
	Rect title,
	float zoom,
	bool open,
	bool focused,
	bool selected,
	bool hovered,
	int role,
	style::CardLook look,
	CardSurfacePlan plan
)
{
	float z      = zoom > 0.0f ? zoom : 1.0f;
	float radius = ui::style_card_radius() / z;
	return {
		.rect = r,
		.title = title,
		.radius = radius,
		.px = ui::pxf(1.0f),
		.zoom = z,
		.open = open,
		.focused = focused,
		.selected = selected,
		.hovered = hovered,
		.has_images = plan.active,
		.has_body_image = card_surface_body_image(plan, open),
		.has_title_image = card_surface_title_image(plan),
		.role = role,
		.body = look.body,
		.title_fill = look.title,
		.border = focused ? look.focus : look.border,
		.accent = look.accent,
	};
}

fn void draw_card_frame_plan(style::CardFrame* frame, style::CardLook look, CardSurfacePlan plan)
{
	style::card_shadow(frame);
	if (plan.active)
	{
		draw_card_surface_base(
			frame.rect,
			frame.title,
			frame.zoom,
			ui::style_card_radius(),
			look.body,
			look.title,
			plan
		);
	}
	style::card_frame(frame);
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
	style::CardLook look     = style::card_look();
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
		rect_has_point(r, mouse_world),
		(int)role,
		look,
		plan
	);
	draw_card_frame_plan(&frame, look, plan);
	Theme* base             = theme::base();
	RLColor body_bg         = theme::blend(look.body, base.window_bg);
	RLColor title_bg        = theme::blend(look.title, body_bg);
	RLColor cover_bg        = theme::blend(look.cover_bg, body_bg);
	bool language_enabled   = skin::language_colors();
	RLColor language_accent = language_enabled ? skin::language_color((String)self.path) : theme::current().icon_tint;
	RLColor title_accent    = role_color_on(role, (String)self.path, language_accent, language_enabled, title_bg);
	RLColor cover_accent    = role_color_on(role, (String)self.path, language_accent, language_enabled, cover_bg);
	Rect glyph_rect         = { 0, 0, 0, 0 };
	bool draw_glyph         = false;
	style::card_cover(&frame, &glyph_rect, &draw_glyph);
	if (draw_glyph) draw_role_glyph(role, glyph_rect, cover_accent);
	style::card_fold_overlay(&frame);
	bool has_git      = git_entry != null;
	float bar_x       = layout.content.width > 0.0f ? layout.content.x : r.x;
	float bar_size    = math::min(ui::pxf(3.0f), math::max(0.0f, r.width * 0.1f));
	CardLeftBars bars = card_left_bars(r, title.height, frame.radius, bar_x, bar_size, look.has_spine, has_git);
	if (bars.spine_visible) rl::draw_rectangle_rec(bars.spine, title_accent);
	RLColor git_body_color = title_accent;
	if (git_entry)
	{
		git_body_color = theme::ensure_contrast(git::entry_color(git_entry), body_bg, 3.0f);
	}
	if (bars.git_visible) rl::draw_rectangle_rec(bars.git, git_body_color);
	if (layout.icon_visible)
	{
		if (role == FileRole.CODE)
		{
			(void)icons::draw_file((String)self.path, layout.icon, title_accent);
		}
		else
		{
			draw_role_glyph(role, layout.icon, title_accent);
		}
	}
	if (layout.label_visible && layout.label.width > 0.0f && layout.label.height > 0.0f)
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
					rl::draw_text_ex(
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
	bool pressed = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	if (layout.preview_visible)
	{
		bool hovered = rect_has_point(layout.preview, mouse_world);
		draw_title_button(layout.preview, icons::IconKind.PREVIEW, self.preview, hovered, hovered && pressed, zoom);
	}
	if (layout.dirty_visible)
	{
		float cx = layout.dirty.x + layout.dirty.width * 0.5f;
		float cy = layout.dirty.y + layout.dirty.height * 0.5f;
		rl::draw_circle_v({ cx, cy }, math::min(layout.dirty.width, layout.dirty.height) * 0.38f, look.dirty);
	}
	if (git_entry && layout.badge_visible)
	{
		RLColor badge_color = theme::ensure_contrast(git::entry_color(git_entry), title_bg, 4.5f);
		char[2] badge_label = { layout.badge_char, 0 };
		float badge_size    = math::min((float)ui::tpx(12), layout.badge.height);
		if (badge_size > 0.0f)
		{
			float badge_w = ui::measure_text(ui::font(), ((ZString)&badge_label[0]).str_view(), badge_size);
			rl::draw_text_ex(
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
		bool maximize_hovered = rect_has_point(layout.maximize, mouse_world);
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
		bool minimize_hovered = rect_has_point(layout.minimize, mouse_world);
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
	style::CardLook look   = style::card_look();
	CardSurfacePlan plan   = card_surface_plan(self.open, selected);
	Rect title             = card_title_rect(r);
	int role               = (int)file_role((String)self.path);
	style::CardFrame frame = card_frame_make(r, title, zoom, self.open, false, selected, false, role, look, plan);
	draw_card_frame_plan(&frame, look, plan);
	style::card_fold_overlay(&frame);
}

fn void FileCard.draw_lod_title(&self, RLFont font, float zoom, bool selected, git::GitStatus* git_status)
{
	if (zoom <= 0.0f) zoom = 1.0f;
	Rect r                 = self.effective_rect();
	style::CardLook look   = style::card_look();
	CardSurfacePlan plan   = card_surface_plan(self.open, selected);
	Rect title             = card_title_rect(r);
	FileRole role          = file_role((String)self.path);
	style::CardFrame frame = card_frame_make(r, title, zoom, self.open, false, selected, false, (int)role, look, plan);
	draw_card_frame_plan(&frame, look, plan);
	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	CardTitleLayout layout   = self.title_layout(font, git_entry, false, zoom);
	Theme* base              = theme::base();
	RLColor body_bg          = theme::blend(look.body, base.window_bg);
	RLColor title_bg         = theme::blend(look.title, body_bg);
	bool language_enabled    = skin::language_colors();
	RLColor language_accent  = language_enabled ? skin::language_color((String)self.path) : theme::current().icon_tint;
	RLColor title_accent     = role_color_on(role, (String)self.path, language_accent, language_enabled, title_bg);
	bool has_git             = git_entry != null;
	float bar_x              = layout.content.width > 0.0f ? layout.content.x : r.x;
	float bar_size           = math::min(ui::pxf(3.0f), math::max(0.0f, r.width * 0.1f));
	CardLeftBars bars        = card_left_bars(r, title.height, frame.radius, bar_x, bar_size, look.has_spine, has_git);
	if (bars.spine_visible) rl::draw_rectangle_rec(bars.spine, title_accent);
	if (bars.git_visible)
	{
		RLColor git_body_color = title_accent;
		if (git_entry)
		{
			git_body_color = theme::ensure_contrast(git::entry_color(git_entry), body_bg, 3.0f);
		}
		rl::draw_rectangle_rec(bars.git, git_body_color);
	}
	if (layout.icon_visible)
	{
		if (role == FileRole.CODE)
		{
			(void)icons::draw_file((String)self.path, layout.icon, title_accent);
		}
		else
		{
			draw_role_glyph(role, layout.icon, title_accent);
		}
	}
	if (layout.label_visible && layout.label.width > 0.0f && layout.label.height > 0.0f)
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
					rl::draw_text_ex(font, shown.zstr_tcopy(), { layout.label.x, name_y }, text_size, 0.0f, look.text);
				}
			}
		};
	}
	if (layout.dirty_visible)
	{
		float cx = layout.dirty.x + layout.dirty.width * 0.5f;
		float cy = layout.dirty.y + layout.dirty.height * 0.5f;
		rl::draw_circle_v({ cx, cy }, math::min(layout.dirty.width, layout.dirty.height) * 0.38f, look.dirty);
	}
	if (git_entry && layout.badge_visible)
	{
		RLColor badge_color = theme::ensure_contrast(git::entry_color(git_entry), title_bg, 4.5f);
		char[2] badge_label = { layout.badge_char, 0 };
		float badge_size    = math::min((float)ui::tpx(12), layout.badge.height);
		if (badge_size > 0.0f)
		{
			float badge_w = ui::measure_text(font, ((ZString)&badge_label[0]).str_view(), badge_size);
			rl::draw_text_ex(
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