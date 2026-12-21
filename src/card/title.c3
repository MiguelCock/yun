module yun::card;

import raylib6::rl;
import std::math;
import yun::git;
import yun::markdown;
import yun::style;
import yun::ui;

fn Rect card_title_rect(Rect r)
{
	return {
		.x = r.x,
		.y = r.y,
		.width = r.width,
		.height = math::min(r.height, ui::pxf(CARD_TITLE_HEIGHT)),
	};
}

const float CARD_TITLE_BUTTON_MIN  = 10.0f;
const float CARD_TITLE_ICON_SIZE   = 20.0f;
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

fn Rect card_title_content_rect(Rect r, float radius_token, float zoom)
{
	float px      = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h = ui::pxf(CARD_TITLE_HEIGHT);
	if (r.width <= 0.0f || title_h <= 0.0f) return { .x = r.x, .y = r.y, .width = 0.0f, .height = 0.0f };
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
	return card_title_content_rect(r, ui::style_radius(look.radius), zoom);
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