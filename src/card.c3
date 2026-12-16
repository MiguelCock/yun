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
	Theme* t                   = theme::current();
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER || profile == skin::StyleProfile.CLAY)
	{
		if (role == FileRole.SECRET) return { 164, 54, 42, 255 };
		if (role == FileRole.IMAGE) return { 36, 106, 120, 255 };
		if (role == FileRole.DOCUMENT) return { 100, 76, 24, 255 };
		if (role == FileRole.CONFIG) return { 148, 98, 20, 255 };
		if (role == FileRole.CODE)
		{
			return {
				(char)((int)accent[0] * 65 / 100),
				(char)((int)accent[1] * 65 / 100),
				(char)((int)accent[2] * 65 / 100),
				255,
			};
		}
		return { 92, 84, 76, 255 };
	}
	if (profile == skin::StyleProfile.TERMINAL)
	{
		if (role == FileRole.SECRET) return { 255, 196, 120, 255 };
		if (role == FileRole.IMAGE) return { 120, 226, 246, 255 };
		return { 124, 242, 160, 255 };
	}
	if (profile == skin::StyleProfile.BLUEPRINT)
	{
		if (role == FileRole.SECRET) return { 255, 214, 146, 255 };
		if (role == FileRole.IMAGE) return { 164, 220, 255, 255 };
		return { 226, 242, 255, 255 };
	}
	if (profile == skin::StyleProfile.GLASS)
	{
		if (role == FileRole.SECRET) return { 255, 196, 150, 255 };
		if (role == FileRole.IMAGE) return { 140, 230, 255, 255 };
		return { 224, 240, 255, 255 };
	}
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
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			return { 243, 234, 212, 255 };
		case skin::StyleProfile.CLAY:
			return { 218, 220, 230, 255 };
		case skin::StyleProfile.GLASS:
			{
				RLColor c = t.card_glass_body;
				c.a = 92;
				return c;
			}
		case skin::StyleProfile.BLUEPRINT:
			return { 14, 48, 98, 255 };
		case skin::StyleProfile.TERMINAL:
			return { 8, 22, 13, 255 };
		case skin::StyleProfile.MINIMAL:
			return t.card_body;
	}
}

fn RLColor card_title_fill()
{
	Theme* t = theme::current();
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			return { 231, 219, 191, 255 };
		case skin::StyleProfile.CLAY:
			return { 228, 230, 240, 255 };
		case skin::StyleProfile.GLASS:
			{
				RLColor c = t.card_glass_title;
				c.a = 128;
				return c;
			}
		case skin::StyleProfile.BLUEPRINT:
			return { 22, 68, 130, 255 };
		case skin::StyleProfile.TERMINAL:
			return { 18, 42, 26, 255 };
		case skin::StyleProfile.MINIMAL:
			return t.card_title;
	}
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

fn RLColor card_ui_text(bool active)
{
	Theme* t                   = theme::current();
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER) return active
		? (RLColor) { 156, 56, 38, 255 }
		: (RLColor) { 76, 62, 46, 255 };
	if (profile == skin::StyleProfile.CLAY) return active
		? (RLColor) { 62, 94, 210, 255 }
		: (RLColor) { 64, 68, 84, 255 };
	if (profile == skin::StyleProfile.TERMINAL) return active
		? (RLColor) { 196, 255, 212, 255 }
		: (RLColor) { 110, 220, 142, 255 };
	if (profile == skin::StyleProfile.BLUEPRINT) return active
		? (RLColor) { 180, 232, 255, 255 }
		: (RLColor) { 216, 236, 255, 255 };
	if (profile == skin::StyleProfile.GLASS) return active
		? (RLColor) { 170, 230, 255, 255 }
		: (RLColor) { 238, 246, 255, 255 };
	return active ? t.card_focus : t.card_text;
}

fn RLColor card_ui_hover()
{
	Theme* t                   = theme::current();
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER) return { 214, 198, 166, 255 };
	if (profile == skin::StyleProfile.CLAY) return { 205, 209, 224, 255 };
	if (profile == skin::StyleProfile.TERMINAL) return { 24, 58, 36, 255 };
	if (profile == skin::StyleProfile.BLUEPRINT) return { 36, 96, 170, 255 };
	if (profile == skin::StyleProfile.GLASS) return { 180, 215, 255, 70 };
	return t.panel_bg_alt;
}

fn RLColor card_ui_pressed()
{
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER) return { 196, 174, 136, 255 };
	if (profile == skin::StyleProfile.CLAY) return { 184, 190, 210, 255 };
	if (profile == skin::StyleProfile.TERMINAL) return { 34, 86, 50, 255 };
	if (profile == skin::StyleProfile.BLUEPRINT) return { 50, 118, 196, 255 };
	if (profile == skin::StyleProfile.GLASS) return { 140, 190, 255, 90 };
	return theme::current().panel_selected;
}

fn RLColor card_focus_color()
{
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			return { 164, 62, 42, 255 };
		case skin::StyleProfile.CLAY:
			return { 72, 104, 224, 255 };
		case skin::StyleProfile.TERMINAL:
			return { 132, 248, 164, 255 };
		case skin::StyleProfile.BLUEPRINT:
			return { 168, 220, 255, 255 };
		case skin::StyleProfile.GLASS:
			return { 190, 232, 255, 255 };
		case skin::StyleProfile.MINIMAL:
			return theme::current().card_focus;
	}
}

fn RLColor card_border_color(bool focused)
{
	if (focused) return card_focus_color();
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			return { 138, 118, 88, 255 };
		case skin::StyleProfile.CLAY:
			return { 255, 255, 255, 110 };
		case skin::StyleProfile.TERMINAL:
			return { 64, 168, 96, 200 };
		case skin::StyleProfile.BLUEPRINT:
			return { 144, 204, 255, 230 };
		case skin::StyleProfile.GLASS:
			return { 208, 232, 255, 180 };
		case skin::StyleProfile.MINIMAL:
			return theme::current().card_border;
	}
}

fn RLColor card_title_text_color()
{
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
		case skin::StyleProfile.CLAY:
			return { 54, 46, 42, 255 };
		case skin::StyleProfile.TERMINAL:
			return { 146, 250, 176, 255 };
		case skin::StyleProfile.BLUEPRINT:
			return { 228, 241, 255, 255 };
		case skin::StyleProfile.GLASS:
			return { 240, 247, 255, 255 };
		case skin::StyleProfile.MINIMAL:
			return theme::current().card_text;
	}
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
	float zoom                 = camera.zoom;
	Rect r                     = self.effective_rect();
	skin::StyleProfile profile = skin::style_profile();
	Theme* t                   = theme::current();
	float base_radius          = ui::style_card_radius();
	float radius               = zoom > 0.0f ? base_radius / zoom : base_radius;
	bool images                = skin::show_image(
		selected
	) && (skin::has_image(
		skin::SurfaceId.CARD
	) || skin::has_image(
		skin::SurfaceId.CARD_TITLE
	) || skin::has_image(skin::SurfaceId.CARD_EDITOR) || skin::has_image(skin::SurfaceId.CLOSED_CARD));
	float px                   = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	if (profile == skin::StyleProfile.PAPER || profile == skin::StyleProfile.CLAY
		|| profile == skin::StyleProfile.GLASS
		|| profile == skin::StyleProfile.TERMINAL)
	{
		RLColor shadow = {
			0,
			0,
			0,
			(char)(profile == skin::StyleProfile.PAPER ? 95 : (profile == skin::StyleProfile.CLAY ? 95 : 55))
		};
		float off = (profile == skin::StyleProfile.PAPER
			? 5.0f
			: (profile == skin::StyleProfile.CLAY ? 8.0f : 6.0f)) * px;
		ui::rounded_rect(
			{ .x = r.x + off * 0.55f, .y = r.y + off, .width = r.width, .height = r.height },
			radius,
			shadow
		);
		if (profile == skin::StyleProfile.CLAY)
		{
			RLColor glint = { 255, 255, 255, 60 };
			ui::rounded_rect(
				{ .x = r.x - off * 0.35f, .y = r.y - off * 0.35f, .width = r.width, .height = r.height },
				radius,
				glint
			);
		}
	}
	RLColor body = card_body_fill();
	if (images) body.a = 255;
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(selected)) skin::draw_world(skin::SurfaceId.CARD, r, zoom, ui::corner_radius());
	Rect title         = { .x = r.x, .y = r.y, .width = r.width, .height = ui::pxf(CARD_TITLE_HEIGHT) };
	RLColor title_fill = card_title_fill();
	if (images) title_fill.a = 255;
	if (profile == skin::StyleProfile.MINIMAL)
	{
		rl::draw_rectangle_rec(title, title_fill);
		rl::draw_rectangle_rec(
			{
				.x = r.x + (float)ui::px(10),
				.y = title.y + title.height - 1.0f,
				.width = r.width - (float)ui::px(20),
				.height = 1.0f
			},
			card_focus_color()
		);
		for (int grid = 1; grid < 4; grid++)
		{
			float gx = r.x + r.width * (float)grid * 0.25f;
			rl::draw_line_ex(
				{ gx, title.y + title.height },
				{ gx, r.y + r.height },
				px,
				theme::with_alpha(t.card_border, 34)
			);
		}
	}
	else if (profile == skin::StyleProfile.PAPER)
	{
		ui::rounded_top(title, radius, title_fill);
		rl::draw_rectangle_rec(
			{ .x = r.x, .y = title.y + title.height - 2.0f, .width = r.width, .height = 2.0f },
			{ 178, 70, 52, 210 }
		);
		float clip_x = r.x + (float)ui::px(16);
		rl::draw_line_ex(
			{ clip_x, title.y + (float)ui::px(4) },
			{ clip_x, title.y + title.height - (float)ui::px(5) },
			2.0f * px,
			{ 184, 78, 58, 190 }
		);
		rl::draw_rectangle_rec(
			{ .x = r.x, .y = title.y + title.height, .width = r.width, .height = 1.0f },
			{ 160, 142, 112, 180 }
		);
		Rect tape = {
			.x = r.x + r.width * 0.42f,
			.y = r.y - (float)ui::px(5),
			.width = (float)ui::px(58),
			.height = (float)ui::px(14),
		};
		ui::rounded_rect(tape, 1.0f * px, { 214, 194, 150, 170 });
	}
	else if (profile == skin::StyleProfile.CLAY)
	{
		Rect pill = {
			.x = r.x + (float)ui::px(8),
			.y = r.y + (float)ui::px(6),
			.width = r.width - (float)ui::px(16),
			.height = ui::pxf(CARD_TITLE_HEIGHT) - (float)ui::px(10),
		};
		RLColor pill_fill = title_fill;
		ui::rounded_rect(pill, math::min(radius * 0.75f, ui::pxf(14.0f)), pill_fill);
		RLColor hi = { 255, 255, 255, 120 };
		ui::rounded_rect_lines(
			{ pill.x + 1.0f, pill.y + 1.0f, pill.width - 2.0f, pill.height - 2.0f },
			math::min(radius * 0.7f, ui::pxf(13.0f)),
			1.0f,
			hi
		);
		Rect well = {
			.x = r.x + (float)ui::px(9),
			.y = title.y + (float)ui::px(4),
			.width = r.width - (float)ui::px(18),
			.height = r.height - ui::pxf(CARD_TITLE_HEIGHT) - (float)ui::px(11),
		};
		if (well.height > 0.0f)
		{
			ui::rounded_rect(well, math::max(0.0f, radius - (float)ui::px(8)), { 202, 205, 218, 255 });
			rl::draw_rectangle_rec(
				{
					.x = well.x + radius * 0.4f,
					.y = well.y + 1.0f,
					.width = well.width - radius * 0.8f,
					.height = 2.0f
				},
				{ 84, 90, 112, 65 }
			);
		}
	}
	else if (profile == skin::StyleProfile.GLASS)
	{
		ui::rounded_top(title, radius, title_fill);
		RLColor hi = { 244, 250, 255, 150 };
		rl::draw_rectangle_rec(
			{ .x = r.x + radius + 2.0f, .y = r.y + 1.0f, .width = r.width - radius * 2.0f - 4.0f, .height = 1.0f },
			hi
		);
		rl::draw_rectangle_rec(
			{
				.x = r.x + (float)ui::px(10),
				.y = title.y + title.height - 1.0f,
				.width = r.width - (float)ui::px(20),
				.height = 1.0f
			},
			{ 210, 236, 255, 80 }
		);
		float sheen = math::min(r.width * 0.22f, (float)ui::px(70));
		rl::draw_triangle(
			{ r.x + r.width * 0.18f, title.y + title.height },
			{ r.x + r.width * 0.18f + sheen, title.y + title.height },
			{ r.x + r.width * 0.18f, r.y + r.height * 0.62f },
			{ 235, 246, 255, 16 }
		);
	}
	else if (profile == skin::StyleProfile.BLUEPRINT)
	{
		rl::draw_rectangle_rec(title, title_fill);
		RLColor line = { 148, 210, 255, 210 };
		rl::draw_rectangle_rec(
			{
				.x = r.x + (float)ui::px(6),
				.y = title.y + title.height - 1.0f,
				.width = r.width - (float)ui::px(12),
				.height = 1.0f
			},
			line
		);
		rl::draw_rectangle_rec(
			{
				.x = r.x + (float)ui::px(6),
				.y = title.y + title.height - 4.0f,
				.width = r.width - (float)ui::px(12),
				.height = 1.0f
			},
			theme::with_alpha(line, 110)
		);
		float inset = (float)ui::px(4);
		ui::rounded_rect_lines(
			{ r.x + inset, r.y + inset, r.width - inset * 2.0f, r.height - inset * 2.0f },
			0.0f,
			1.0f,
			theme::with_alpha(line, 150)
		);
		RLColor tick = { 168, 220, 255, 255 };
		for (int tx = 0; tx < 3; tx++)
		{
			float x = r.x + (float)ui::px(12) + (float)tx * (float)ui::px(8);
			rl::draw_rectangle_rec(
				{ .x = x, .y = r.y + r.height - (float)ui::px(8), .width = 1.0f, .height = (float)ui::px(4) },
				tick
			);
		}
	}
	else
	{
		rl::draw_rectangle_rec(title, title_fill);
		RLColor green = { 86, 224, 124, 200 };
		rl::draw_rectangle_rec(
			{
				.x = r.x + (float)ui::px(6),
				.y = title.y + title.height - 1.0f,
				.width = r.width - (float)ui::px(12),
				.height = 1.0f
			},
			green
		);
		rl::draw_circle_v(
			{ title.x + (float)ui::px(10), title.y + title.height * 0.5f },
			ui::pxf(2.5f),
			{ 132, 248, 164, 255 }
		);
		for (float sy = title.y + title.height; sy < r.y + r.height; sy += 4.0f * px)
		{
			rl::draw_rectangle_rec(
				{ .x = r.x + 5.0f * px, .y = sy, .width = r.width - 10.0f * px, .height = 1.0f },
				{ 104, 232, 142, 12 }
			);
		}
	}
	ui::rounded_rect_lines(r, radius, screen_thickness(focused ? 2.0f : 1.0f, zoom), card_border_color(focused));
	if (profile == skin::StyleProfile.CLAY)
	{
		ui::rounded_rect_lines(
			{ r.x + 2.0f * px, r.y + 2.0f * px, r.width - 4.0f * px, r.height - 4.0f * px },
			radius,
			screen_thickness(1.0f, zoom),
			{ 255, 255, 255, 100 }
		);
	}
	else if (profile == skin::StyleProfile.GLASS)
	{
		ui::rounded_rect_lines(
			{ r.x + 4.0f * px, r.y + 4.0f * px, r.width - 8.0f * px, r.height - 8.0f * px },
			math::max(0.0f, radius - 3.0f * px),
			screen_thickness(1.0f, zoom),
			{ 220, 240, 255, 60 }
		);
	}
	FileRole role           = file_role((String)self.path);
	float file_icon_size    = (float)ui::px(18);
	RLColor language_accent = skin::language_colors() ? skin::language_color((String)self.path) : t.icon_tint;
	RLColor accent          = role_color(role, language_accent);
	Rect icon_rect = {
		.x = r.x + (float)ui::px(10),
		.y = r.y + (ui::pxf(CARD_TITLE_HEIGHT) - file_icon_size) * 0.5f,
		.width = file_icon_size,
		.height = file_icon_size,
	};
	if (profile == skin::StyleProfile.GLASS)
	{
		icon_rect.x = title.x + (float)ui::px(12);
		icon_rect.y = title.y + (title.height - file_icon_size) * 0.5f;
	}
	if (profile != skin::StyleProfile.MINIMAL || skin::language_colors())
	{
		RLColor spine = accent;
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = title.y + (profile == skin::StyleProfile.CLAY ? radius * 0.4f : radius),
				.width = screen_thickness(profile == skin::StyleProfile.CLAY ? 5.0f : 3.0f, zoom),
				.height = title.height - (profile == skin::StyleProfile.CLAY ? radius * 0.4f : radius),
			},
			spine
		);
	}
	bool has_icon = false;
	if (role == FileRole.CODE)
	{
		has_icon = icons::draw_file((String)self.path, icon_rect, accent);
	}
	else
	{
		draw_role_glyph(role, icon_rect, accent);
		has_icon = true;
	}
	float name_x      = icon_rect.x + (has_icon ? file_icon_size + (float)ui::px(5) : (float)ui::px(2));
	float name_y      = r.y + (float)ui::px(profile == skin::StyleProfile.CLAY ? 11 : 9);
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
				{ name_x, name_y },
				text_size,
				0.0f,
				card_title_text_color()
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
		float body_y      = r.y + ui::pxf(CARD_TITLE_HEIGHT);
		float body_h      = r.height - ui::pxf(CARD_TITLE_HEIGHT);
		RLColor close_ink = card_title_text_color();
		if (profile == skin::StyleProfile.PAPER)
		{
			float top    = body_y + (float)ui::px(12);
			float bottom = r.y + r.height - (float)ui::px(10);
			float gap    = math::max((float)ui::px(10), (float)ui::tpx(16));
			RLColor rule = { 158, 176, 188, 170 };
			for (float y = top; y < bottom; y += gap)
			{
				rl::draw_line_ex({ r.x + (float)ui::px(14), y }, { r.x + r.width - (float)ui::px(14), y }, px, rule);
			}
			rl::draw_line_ex(
				{ r.x + (float)ui::px(26), top },
				{ r.x + (float)ui::px(26), bottom },
				px,
				{ 194, 92, 72, 170 }
			);
			float ear = (float)ui::px(20);
			rl::draw_triangle(
				{ r.x + r.width - ear, r.y + r.height },
				{ r.x + r.width, r.y + r.height - ear },
				{ r.x + r.width, r.y + r.height },
				{ 222, 208, 178, 255 }
			);
			if (role == FileRole.SECRET)
			{
				RLColor seal = { 154, 48, 38, 255 };
				float cx     = r.x + r.width * 0.5f;
				float cy     = body_y + body_h * 0.58f;
				rl::draw_circle_v({ cx, cy }, (float)ui::px(15), seal);
				rl::draw_circle_lines_v({ cx, cy }, ui::pxf(11.0f), { 236, 206, 172, 255 });
				rl::draw_line_ex(
					{ r.x + (float)ui::px(12), body_y + body_h * 0.24f },
					{ cx, cy - (float)ui::px(8) },
					px,
					{ 138, 78, 62, 170 }
				);
				rl::draw_line_ex(
					{ r.x + r.width - (float)ui::px(12), body_y + body_h * 0.24f },
					{ cx, cy - (float)ui::px(8) },
					px,
					{ 138, 78, 62, 170 }
				);
			}
			else if (role == FileRole.IMAGE)
			{
				Rect frame = {
					.x = r.x + (float)ui::px(12),
					.y = body_y + (float)ui::px(8),
					.width = r.width - (float)ui::px(24),
					.height = body_h - (float)ui::px(18)
				};
				rl::draw_rectangle_lines_ex(frame, 2.0f * px, { 232, 224, 206, 255 });
				rl::draw_triangle(
					{ frame.x + frame.width * 0.14f, frame.y + frame.height * 0.78f },
					{ frame.x + frame.width * 0.42f, frame.y + frame.height * 0.34f },
					{ frame.x + frame.width * 0.70f, frame.y + frame.height * 0.78f },
					{ 118, 144, 156, 180 }
				);
			}
			else if (role == FileRole.CONFIG)
			{
				float size = (float)ui::px(16);
				rl::draw_triangle(
					{ r.x + r.width - size * 2.0f, body_y },
					{ r.x + r.width, body_y },
					{ r.x + r.width, body_y + size * 2.0f },
					{ 164, 112, 42, 220 }
				);
			}
		}
		else if (profile == skin::StyleProfile.CLAY)
		{
			Rect inset = {
				.x = r.x + (float)ui::px(16),
				.y = body_y + (float)ui::px(8),
				.width = r.width - (float)ui::px(32),
				.height = body_h - (float)ui::px(20),
			};
			ui::rounded_rect(inset, math::max(0.0f, radius - (float)ui::px(10)), { 202, 205, 218, 255 });
			ui::rounded_rect_lines(inset, math::max(0.0f, radius - (float)ui::px(10)), 1.0f, { 255, 255, 255, 90 });
			float glyph = math::min((float)ui::px(34), inset.height * 0.7f);
			draw_role_glyph(
				role,
				{ inset.x + (float)ui::px(14), inset.y + (inset.height - glyph) * 0.5f, glyph, glyph },
				accent
			);
			if (role == FileRole.SECRET)
			{
				draw_role_glyph(
					FileRole.SECRET,
					{
						inset.x + inset.width - glyph - (float)ui::px(12),
						inset.y + (inset.height - glyph) * 0.5f,
						glyph,
						glyph
					},
					accent
				);
			}
		}
		else if (profile == skin::StyleProfile.GLASS)
		{
			RLColor hi = { 235, 248, 255, 90 };
			rl::draw_rectangle_rec(
				{ .x = r.x + 18.0f, .y = body_y + (float)ui::px(8), .width = r.width - 36.0f, .height = 1.0f },
				hi
			);
			float glyph = math::min((float)ui::px(34), body_h - (float)ui::px(16));
			draw_role_glyph(role, { r.x + (float)ui::px(18), body_y + (body_h - glyph) * 0.5f, glyph, glyph }, accent);
			if (role == FileRole.SECRET)
			{
				draw_role_glyph(
					FileRole.SECRET,
					{ r.x + r.width - glyph - (float)ui::px(18), body_y + (body_h - glyph) * 0.5f, glyph, glyph },
					accent
				);
			}
		}
		else if (profile == skin::StyleProfile.BLUEPRINT)
		{
			float inset = (float)ui::px(8);
			Rect sheet = {
				.x = r.x + inset,
				.y = body_y + inset,
				.width = r.width - inset * 2.0f,
				.height = body_h - inset * 2.0f
			};
			ui::rounded_rect_lines(sheet, 0.0f, 1.0f, { 140, 202, 255, 180 });
			float block_h = math::min((float)ui::px(24), sheet.height * 0.4f);
			Rect block = {
				.x = sheet.x,
				.y = sheet.y + sheet.height - block_h,
				.width = sheet.width,
				.height = block_h
			};
			rl::draw_rectangle_lines_ex(block, 1.0f, { 140, 202, 255, 170 });
			rl::draw_line_ex(
				{ block.x + block.width * 0.55f, block.y },
				{ block.x + block.width * 0.55f, block.y + block.height },
				1.0f,
				{ 140, 202, 255, 170 }
			);
			float glyph = math::min((float)ui::px(28), sheet.height - block_h - (float)ui::px(8));
			draw_role_glyph(role, { sheet.x + (float)ui::px(10), sheet.y + (float)ui::px(8), glyph, glyph }, accent);
		}
		else if (profile == skin::StyleProfile.TERMINAL)
		{
			Rect screen = {
				.x = r.x + (float)ui::px(8),
				.y = body_y + (float)ui::px(6),
				.width = r.width - (float)ui::px(16),
				.height = body_h - (float)ui::px(12)
			};
			ui::rounded_rect(screen, 1.0f, { 4, 14, 8, 255 });
			ui::rounded_rect_lines(screen, 1.0f, 1.0f, { 60, 154, 90, 180 });
			for (float sy = screen.y + 4.0f; sy < screen.y + screen.height; sy += 4.0f * px)
			{
				rl::draw_rectangle_rec(
					{ .x = screen.x + 2.0f, .y = sy, .width = screen.width - 4.0f, .height = 1.0f },
					{ 96, 244, 136, 14 }
				);
			}
			float glyph = math::min((float)ui::px(30), screen.height - (float)ui::px(12));
			draw_role_glyph(
				role,
				{ screen.x + (float)ui::px(10), screen.y + (screen.height - glyph) * 0.5f, glyph, glyph },
				accent
			);
			if (role == FileRole.SECRET)
			{
				draw_role_glyph(
					FileRole.SECRET,
					{
						screen.x + screen.width - glyph - (float)ui::px(10),
						screen.y + (screen.height - glyph) * 0.5f,
						glyph,
						glyph
					},
					accent
				);
			}
		}
		else
		{
			RLColor rule = theme::with_alpha(t.card_border, 120);
			rl::draw_rectangle_rec(
				{
					.x = r.x + (float)ui::px(12),
					.y = body_y + (float)ui::px(14),
					.width = r.width - (float)ui::px(24),
					.height = 1.0f
				},
				rule
			);
			float glyph = math::min((float)ui::px(28), body_h - (float)ui::px(14));
			draw_role_glyph(
				role,
				{ r.x + r.width - glyph - (float)ui::px(14), body_y + (body_h - glyph) * 0.5f, glyph, glyph },
				accent
			);
			if (role == FileRole.SECRET)
			{
				rl::draw_circle_v(
					{ r.x + (float)ui::px(18), body_y + (float)ui::px(20) },
					(float)ui::px(6),
					{ 190, 68, 54, 230 }
				);
			}
		}
		(void)close_ink;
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
	if (self.dirty)
	{
		RLColor dirty = profile == skin::StyleProfile.PAPER || profile == skin::StyleProfile.CLAY
			? (RLColor) { 174, 74, 48, 255 }
			: (profile == skin::StyleProfile.GLASS ? (RLColor) { 255, 190, 130, 255 } : t.card_dirty);
		if (profile == skin::StyleProfile.CLAY)
		{
			ui::rounded_rect(
				{ preview_button.x - (float)ui::px(8), r.y + (float)ui::px(12), (float)ui::px(8), (float)ui::px(8) },
				4.0f,
				dirty
			);
		}
		else
		{
			rl::draw_circle(
				(int)(preview_button.x - (float)ui::px(8)),
				(int)(r.y + ui::pxf(CARD_TITLE_HEIGHT) * 0.5f),
				(float)ui::px(3),
				dirty
			);
		}
	}
	git::GitEntry* git_entry = git::status_entry(git_status, (String)self.path);
	if (git_entry)
	{
		RLColor git_color = git::entry_color(git_entry);
		rl::draw_rectangle_rec(
			{ .x = r.x, .y = r.y + radius, .width = screen_thickness(3.0f, zoom), .height = r.height - radius * 2.0f },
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
	Rect r                     = self.effective_rect();
	float radius               = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER || profile == skin::StyleProfile.CLAY
		|| profile == skin::StyleProfile.GLASS)
	{
		float off = zoom > 0.0f ? (float)ui::px(5) / zoom : (float)ui::px(5);
		ui::rounded_rect({ r.x + off, r.y + off, r.width, r.height }, radius, { 0, 0, 0, 70 });
	}
	ui::rounded_rect(r, radius, card_body_fill());
	RLColor border = card_border_color(false);
	ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), border);
}

fn void FileCard.draw_lod_title(&self, RLFont font, float zoom, bool selected)
{
	Rect r                     = self.effective_rect();
	float radius               = zoom > 0.0f ? ui::style_card_radius() / zoom : ui::style_card_radius();
	skin::StyleProfile profile = skin::style_profile();
	bool images                = skin::show_image(
		selected
	) && (skin::has_image(skin::SurfaceId.CARD) || skin::has_image(skin::SurfaceId.CARD_TITLE));
	RLColor body               = card_body_fill();
	if (images) body.a = 255;
	ui::rounded_rect(r, radius, body);
	if (skin::show_image(selected)) skin::draw_world(skin::SurfaceId.CARD, r, zoom, ui::corner_radius());
	Rect title         = { .x = r.x, .y = r.y, .width = r.width, .height = ui::pxf(CARD_TITLE_HEIGHT) };
	RLColor title_fill = card_title_fill();
	if (images) title_fill.a = 255;
	if (profile == skin::StyleProfile.CLAY)
	{
		ui::rounded_rect(
			{
				r.x + (float)ui::px(10),
				r.y + (float)ui::px(8),
				r.width - (float)ui::px(20),
				ui::pxf(CARD_TITLE_HEIGHT) - (float)ui::px(14)
			},
			math::max(1.0f, radius * 0.7f),
			title_fill
		);
	}
	else
	{
		ui::rounded_top(title, radius, title_fill);
	}
	if (skin::show_image(selected)) skin::draw_world(skin::SurfaceId.CARD_TITLE, title, zoom, ui::corner_radius());
	ui::rounded_rect_lines(r, radius, screen_thickness(1.0f, zoom), card_border_color(false));
	FileRole role           = file_role((String)self.path);
	RLColor language_accent = skin::language_colors()
		? skin::language_color((String)self.path)
		: theme::current().icon_tint;
	RLColor accent          = role_color(role, language_accent);
	if (profile != skin::StyleProfile.MINIMAL || skin::language_colors())
	{
		rl::draw_rectangle_rec(
			{
				.x = r.x,
				.y = r.y + radius,
				.width = screen_thickness(3.0f, zoom),
				.height = ui::pxf(CARD_TITLE_HEIGHT) - radius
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
			rl::draw_text_ex(
				font,
				shown.zstr_tcopy(),
				{ name_x, r.y + (float)ui::px(profile == skin::StyleProfile.CLAY ? 12 : 9) },
				text_size,
				0.0f,
				card_title_text_color()
			);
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