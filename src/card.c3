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
	Theme* t = theme::current();
	if (role == FileRole.SECRET) return t.diag_warning;
	if (role == FileRole.IMAGE) return t.diag_info;
	if (role == FileRole.DOCUMENT) return t.syn_type;
	if (role == FileRole.CONFIG) return t.diag_warning;
	if (role == FileRole.CODE) return accent;
	return t.panel_dim;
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
	Theme* t = theme::current();
	if (skin::card_style() == skin::CardStyle.PAPER) return t.card_paper_body;
	if (skin::card_style() == skin::CardStyle.GLASS)
	{
		RLColor c = t.card_glass_body;
		c.a = 120;
		return c;
	}
	if (skin::card_style() == skin::CardStyle.BLUEPRINT) return theme::mix(t.card_body, t.card_focus, 0.06f);
	return t.card_body;
}

fn RLColor card_title_fill()
{
	Theme* t = theme::current();
	if (skin::card_style() == skin::CardStyle.PAPER) return t.card_paper_title;
	if (skin::card_style() == skin::CardStyle.GLASS)
	{
		RLColor c = t.card_glass_title;
		c.a = 140;
		return c;
	}
	if (skin::card_style() == skin::CardStyle.BLUEPRINT) return theme::mix(t.card_title, t.card_focus, 0.16f);
	return t.card_title;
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
	return rect_has_point(self.title_button_rect(0), world);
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

fn void draw_title_button(Rect button, icons::IconKind icon, bool active, bool hovered, bool pressed, float zoom)
{
	if (pressed)
	{
		ui::rounded_rect(
			button,
			zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(),
			theme::current().panel_selected
		);
	}
	else if (hovered || active)
	{
		ui::rounded_rect(
			button,
			zoom > 0.0f ? ui::row_radius() / zoom : ui::row_radius(),
			theme::current().panel_bg_alt
		);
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
		active ? theme::current().card_focus : theme::current().card_text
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
	float zoom                 = camera.zoom;
	Rect r                     = self.effective_rect();
	skin::StyleProfile profile = skin::style_profile();
	skin::CardStyle card_style = skin::card_style();
	float base_radius          = ui::style_card_radius();
	float radius               = zoom > 0.0f ? base_radius / zoom : base_radius;
	bool paper                 = profile == skin::StyleProfile.PAPER || card_style == skin::CardStyle.PAPER;
	bool glass                 = profile == skin::StyleProfile.GLASS || card_style == skin::CardStyle.GLASS;
	bool blueprint             = profile == skin::StyleProfile.BLUEPRINT || card_style == skin::CardStyle.BLUEPRINT;
	Theme* t                   = theme::current();
	bool images                = skin::show_image(
		selected
	) && (skin::has_image(
		skin::SurfaceId.CARD
	) || skin::has_image(
		skin::SurfaceId.CARD_TITLE
	) || skin::has_image(skin::SurfaceId.CARD_EDITOR) || skin::has_image(skin::SurfaceId.CLOSED_CARD));
	if (paper || glass)
	{
		RLColor shadow = { 0, 0, 0, (char)(paper ? 70 : 45) };
		float off      = zoom > 0.0f ? (float)ui::px(4) / zoom : (float)ui::px(4);
		ui::rounded_rect({ .x = r.x + off, .y = r.y + off, .width = r.width, .height = r.height }, radius, shadow);
	}
	RLColor body = card_body_fill();
	if (images) body.a = 255;
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(selected))
	{
		skin::draw_world(skin::SurfaceId.CARD, r, zoom, ui::corner_radius());
	}
	Rect title = {
		.x = r.x,
		.y = r.y,
		.width = r.width,
		.height = ui::pxf(CARD_TITLE_HEIGHT),
	};
	RLColor title_fill = card_title_fill();
	if (images) title_fill.a = 255;
	ui::rounded_top(title, radius, title_fill);
	if (skin::show_image(selected))
	{
		skin::draw_world(skin::SurfaceId.CARD_TITLE, title, zoom, ui::corner_radius());
	}
	if (paper)
	{
		RLColor rule = t.card_border;
		rule.a = 150;
		rl::draw_rectangle_rec(
			{
				.x = r.x + radius,
				.y = title.y + title.height - 1.0f,
				.width = r.width - radius * 2.0f,
				.height = 1.0f
			},
			rule
		);
	}
	if (glass)
	{
		RLColor hi = theme::with_alpha(t.editor_text, 85);
		rl::draw_rectangle_rec(
			{
				.x = r.x + radius + 1.0f,
				.y = r.y + 1.0f,
				.width = r.width - radius * 2.0f - 2.0f,
				.height = 1.0f,
			},
			hi
		);
	}
	if (blueprint)
	{
		RLColor tick = t.card_focus;
		float len    = zoom > 0.0f ? (float)ui::px(10) / zoom : (float)ui::px(10);
		float thick  = screen_thickness(2.0f, zoom);
		float off    = math::max(radius, screen_thickness(6.0f, zoom));
		rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec({ .x = r.x + off, .y = r.y + off, .width = thick, .height = len }, tick);
		rl::draw_rectangle_rec({ .x = r.x + r.width - off - len, .y = r.y + off, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - thick, .y = r.y + off, .width = thick, .height = len },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + off, .y = r.y + r.height - off - thick, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + off, .y = r.y + r.height - off - len, .width = thick, .height = len },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - len, .y = r.y + r.height - off - thick, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = r.x + r.width - off - thick, .y = r.y + r.height - off - len, .width = thick, .height = len },
			tick
		);
	}
	if (focused)
	{
		ui::rounded_rect_lines(r, radius, screen_thickness(1.5f, zoom), t.card_focus);
	}
	else if (glass)
	{
		ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), ui::style_chrome_border(t.card_border));
	}
	else
	{
		ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), blueprint ? t.card_focus : t.card_border);
	}
	if (blueprint)
	{
		float inset = screen_thickness(4.0f, zoom);
		ui::rounded_rect_lines(
			{ .x = r.x + inset, .y = r.y + inset, .width = r.width - inset * 2.0f, .height = r.height - inset * 2.0f },
			0.0f,
			screen_thickness(1.0f, zoom),
			theme::with_alpha(t.card_border, 150)
		);
	}
	FileRole role           = file_role((String)self.path);
	float file_icon_size    = (float)ui::px(18);
	RLColor language_accent = skin::language_colors() ? skin::language_color((String)self.path) : t.icon_tint;
	RLColor accent          = role_color(role, language_accent);
	Rect icon_rect = {
		.x = r.x + (float)ui::px(8),
		.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - file_icon_size) * 0.5f,
		.width = file_icon_size,
		.height = file_icon_size,
	};
	if (skin::language_colors() || profile != skin::StyleProfile.MINIMAL)
	{
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = title.y + radius,
				.width = screen_thickness(3.0f, zoom),
				.height = title.height - radius,
			},
			accent
		);
	}
	bool has_file_icon = false;
	if (role == FileRole.CODE)
	{
		has_file_icon = icons::draw_file((String)self.path, icon_rect, language_accent);
	}
	else
	{
		draw_role_glyph(role, icon_rect, accent);
		has_file_icon = true;
	}
	float name_x = r.x + (float)ui::px(10);
	if (has_file_icon) name_x += file_icon_size + (float)ui::px(4);
	float title_right = r.x + r.width - (float)ui::px(
		4
	) - 3.0f * ui::pxf(CARD_TITLE_BUTTON) - 2.0f * ui::pxf(CARD_TITLE_BUTTON_GAP);
	float name_max    = math::max(0.0f, title_right - name_x);
	@pool()
	{
		float text_size = (float)ui::tpx(18);
		String shown    = ui::elide_text(ui::font(), self.name, text_size, name_max);
		if (shown.len > 0)
		{
			rl::draw_text_ex(
				ui::font(),
				shown.zstr_tcopy(),
				{ name_x, r.y + (float)ui::px(9) },
				text_size,
				0.0f,
				t.card_text
			);
		}
	};
	if (!self.open)
	{
		if (skin::show_image(selected))
		{
			skin::draw_world(
				skin::SurfaceId.CLOSED_CARD,
				{
					.x = r.x,
					.y = r.y + ui::pxf(CARD_TITLE_HEIGHT),
					.width = r.width,
					.height = r.height - ui::pxf(CARD_TITLE_HEIGHT)
				},
				zoom,
				0.0f
			);
		}
		float body_y = r.y + ui::pxf(CARD_TITLE_HEIGHT);
		float body_h = r.height - ui::pxf(CARD_TITLE_HEIGHT);
		if (paper)
		{
			float top    = body_y + (float)ui::px(8);
			float bottom = r.y + r.height - (float)ui::px(8);
			float gap    = math::max((float)ui::px(10), (float)ui::tpx(16));
			float margin = r.x + (float)ui::px(22);
			RLColor rule = t.card_border;
			rule.a = 90;
			RLColor margin_rule = t.diag_error;
			margin_rule.a = 70;
			for (float y = top; y < bottom; y += gap)
			{
				rl::draw_line_ex(
					{ r.x + (float)ui::px(10), y },
					{ r.x + r.width - (float)ui::px(10), y },
					1.0f / (zoom > 0.0f ? zoom : 1.0f),
					rule
				);
			}
			rl::draw_line_ex({ margin, top }, { margin, bottom }, 1.0f / (zoom > 0.0f ? zoom : 1.0f), margin_rule);
			float ear = (float)ui::px(18);
			rl::draw_triangle(
				{ r.x + r.width - ear, r.y + r.height },
				{ r.x + r.width, r.y + r.height - ear },
				{ r.x + r.width, r.y + r.height },
				card_title_fill()
			);
		}
		else if (glass)
		{
			RLColor hi = theme::with_alpha(t.editor_text, 55);
			rl::draw_rectangle_rec(
				{
					.x = r.x + radius + (float)ui::px(8),
					.y = body_y + (float)ui::px(8),
					.width = r.width - radius * 2.0f - (float)ui::px(16),
					.height = 1.0f,
				},
				hi
			);
			rl::draw_rectangle_rec(
				{
					.x = r.x + radius + (float)ui::px(8),
					.y = r.y + r.height - (float)ui::px(8),
					.width = r.width - radius * 2.0f - (float)ui::px(16),
					.height = 1.0f,
				},
				theme::with_alpha(accent, 150)
			);
		}
		else if (blueprint)
		{
			float inset  = screen_thickness(14.0f, zoom);
			RLColor rule = theme::with_alpha(t.card_focus, 110);
			rl::draw_rectangle_lines_ex(
				{
					.x = r.x + inset,
					.y = body_y + inset * 0.5f,
					.width = r.width - inset * 2.0f,
					.height = body_h - inset,
				},
				screen_thickness(1.0f, zoom),
				rule
			);
			float mid_y = body_y + body_h * 0.5f;
			rl::draw_line_ex(
				{ r.x + inset, mid_y },
				{ r.x + r.width - inset, mid_y },
				screen_thickness(1.0f, zoom),
				theme::with_alpha(t.card_focus, 70)
			);
		}
		else
		{
			RLColor rule = theme::with_alpha(t.card_border, 120);
			rl::draw_rectangle_rec(
				{
					.x = r.x + (float)ui::px(12),
					.y = body_y + (float)ui::px(14),
					.width = r.width - (float)ui::px(24),
					.height = 1.0f,
				},
				rule
			);
		}
		if (role == FileRole.SECRET)
		{
			RLColor seal = theme::with_alpha(t.diag_warning, 170);
			ui::rounded_rect_lines(
				{
					.x = r.x + screen_thickness(6.0f, zoom),
					.y = body_y + screen_thickness(5.0f, zoom),
					.width = r.width - screen_thickness(12.0f, zoom),
					.height = body_h - screen_thickness(11.0f, zoom),
				},
				math::max(0.0f, radius - screen_thickness(3.0f, zoom)),
				screen_thickness(1.2f, zoom),
				seal
			);
			float glyph = (float)ui::px(28);
			draw_role_glyph(
				FileRole.SECRET,
				{
					.x = r.x + r.width - glyph - (float)ui::px(14),
					.y = r.y + r.height - glyph - (float)ui::px(14),
					.width = glyph,
					.height = glyph,
				},
				t.diag_warning
			);
		}
		else if (role == FileRole.IMAGE)
		{
			RLColor frame = theme::with_alpha(role_color(role, accent), 150);
			rl::draw_rectangle_lines_ex(
				{
					.x = r.x + (float)ui::px(10),
					.y = body_y + (float)ui::px(8),
					.width = r.width - (float)ui::px(20),
					.height = body_h - (float)ui::px(16),
				},
				screen_thickness(1.0f, zoom),
				frame
			);
		}
		else if (role == FileRole.CONFIG)
		{
			RLColor tab = role_color(role, accent);
			float size  = (float)ui::px(14);
			rl::draw_triangle(
				{ r.x + r.width - size * 2.0f, body_y },
				{ r.x + r.width, body_y },
				{ r.x + r.width, body_y + size * 2.0f },
				theme::with_alpha(tab, 170)
			);
		}
	}
	bool pressed         = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	Rect preview_button  = self.title_button_rect(0);
	Rect maximize_button = self.title_button_rect(1);
	Rect minimize_button = self.title_button_rect(2);

	if (markdown::is_markdown_path((String)self.path))
	{
		bool hovered = rect_has_point(preview_button, mouse_world);
		draw_title_button(preview_button, icons::IconKind.PREVIEW, self.preview, hovered, hovered && pressed, zoom);
	}
	if (self.dirty) rl::draw_circle(
		(int)(preview_button.x - (float)ui::px(8)),
		(int)(r.y + ui::pxf(CARD_TITLE_HEIGHT) * 0.5f),
		(float)ui::px(3),
		t.card_dirty
	);

	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	if (git_entry)
	{
		RLColor git_color = git::entry_color(git_entry);
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = r.y + radius,
				.width = screen_thickness(3.0f, zoom),
				.height = r.height - radius * 2.0f,
			},
			git_color
		);
		char badge = git::entry_badge(git_entry);
		if (badge != ' ')
		{
			char[2] label    = { badge, 0 };
			float badge_size = (float)ui::tpx(12);
			float badge_x    = preview_button.x - (self.dirty ? (float)ui::px(20) : (float)ui::px(10));
			rl::draw_text_ex(
				ui::font(),
				(ZString)&label[0],
				{ badge_x, r.y + (ui::pxf(CARD_TITLE_HEIGHT) - badge_size) * 0.5f },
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

	bool minimize_hovered = !focus_mode && rect_has_point(minimize_button, mouse_world);
	draw_title_button(
		minimize_button,
		self.open ? icons::IconKind.CHEVRON_DOWN : icons::IconKind.CHEVRON_RIGHT,
		false,
		minimize_hovered,
		minimize_hovered && pressed,
		zoom
	);
}

fn void FileCard.draw_lod(&self, float zoom)
{
	Rect r       = self.effective_rect();
	float radius = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	ui::rounded_rect(r, radius, card_body_fill());
	RLColor border = theme::current().card_border;
	if (skin::style_profile() == skin::StyleProfile.BLUEPRINT || skin::card_style() == skin::CardStyle.BLUEPRINT)
	{
		border = theme::current().card_focus;
	}
	ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), border);
}

fn void FileCard.draw_lod_title(&self, RLFont font, float zoom, bool selected)
{
	Rect r       = self.effective_rect();
	float radius = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	bool images  = skin::show_image(
		selected
	) && (skin::has_image(skin::SurfaceId.CARD) || skin::has_image(skin::SurfaceId.CARD_TITLE));
	RLColor body = card_body_fill();
	if (images) body.a = 255;
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(selected))
	{
		skin::draw_world(skin::SurfaceId.CARD, r, zoom, ui::corner_radius());
	}
	Rect title = {
		.x = r.x,
		.y = r.y,
		.width = r.width,
		.height = ui::pxf(CARD_TITLE_HEIGHT),
	};
	RLColor title_fill = card_title_fill();
	if (images) title_fill.a = 255;
	ui::rounded_top(title, radius, title_fill);
	if (skin::show_image(selected))
	{
		skin::draw_world(skin::SurfaceId.CARD_TITLE, title, zoom, ui::corner_radius());
	}
	RLColor border = theme::current().card_border;
	if (skin::style_profile() == skin::StyleProfile.BLUEPRINT || skin::card_style() == skin::CardStyle.BLUEPRINT)
	{
		border = theme::current().card_focus;
	}
	ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), border);
	FileRole role           = file_role((String)self.path);
	RLColor language_accent = skin::language_colors()
		? skin::language_color((String)self.path)
		: theme::current().icon_tint;
	RLColor accent          = role_color(role, language_accent);
	if (skin::language_colors() || skin::style_profile() != skin::StyleProfile.MINIMAL)
	{
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = r.y + radius,
				.width = screen_thickness(3.0f, zoom),
				.height = ui::pxf(CARD_TITLE_HEIGHT) - radius,
			},
			accent
		);
	}
	@pool()
	{
		float text_size = (float)ui::tpx(18);
		float name_x    = r.x + (float)ui::px(10);
		float max_w     = math::max(0.0f, r.width - (float)ui::px(16));
		String shown    = ui::elide_text(font, self.name, text_size, max_w);
		if (shown.len > 0) rl::draw_text_ex(
			font,
			shown.zstr_tcopy(),
			{ name_x, r.y + (float)ui::px(9) },
			text_size,
			0.0f,
			theme::current().card_text
		);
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