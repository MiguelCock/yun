module yun::card;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math::geometry;
import yun::highlight;
import yun::markdown;
import yun::skin;
import yun::text;
import yun::theme;
import yun::ui;

const float CARD_TITLE_HEIGHT     = 34.0f;
const float CARD_TITLE_BUTTON     = 26.0f;
const float CARD_TITLE_BUTTON_GAP = 3.0f;
const float HANDLE_PX             = 10.0f;

enum ColorTag : int
{
	NONE,
	RED,
	ORANGE,
	YELLOW,
	GREEN,
	TEAL,
	BLUE,
	PURPLE,
	PINK,
	COUNT,
}

fn String color_tag_key(ColorTag tag)
{
	switch (tag)
	{
		case ColorTag.RED:
			return "red";
		case ColorTag.ORANGE:
			return "orange";
		case ColorTag.YELLOW:
			return "yellow";
		case ColorTag.GREEN:
			return "green";
		case ColorTag.TEAL:
			return "teal";
		case ColorTag.BLUE:
			return "blue";
		case ColorTag.PURPLE:
			return "purple";
		case ColorTag.PINK:
			return "pink";
		default:
			return "";
	}
}

fn ColorTag color_tag_from_key(String key)
{
	if (key.len == 0) return ColorTag.NONE;
	for (int i = 1; i < (int)ColorTag.COUNT; i++)
	{
		if (color_tag_key((ColorTag)i).compare_to(key) == 0) return (ColorTag)i;
	}
	return ColorTag.NONE;
}

fn String color_tag_label(ColorTag tag)
{
	switch (tag)
	{
		case ColorTag.RED:
			return "Red";
		case ColorTag.ORANGE:
			return "Orange";
		case ColorTag.YELLOW:
			return "Yellow";
		case ColorTag.GREEN:
			return "Green";
		case ColorTag.TEAL:
			return "Teal";
		case ColorTag.BLUE:
			return "Blue";
		case ColorTag.PURPLE:
			return "Purple";
		case ColorTag.PINK:
			return "Pink";
		default:
			return "None";
	}
}

fn RLColor color_tag_color(ColorTag tag)
{
	Theme* t = theme::current();
	switch (tag)
	{
		case ColorTag.RED:
			return t.palette_red;
		case ColorTag.ORANGE:
			return t.palette_orange;
		case ColorTag.YELLOW:
			return t.palette_yellow;
		case ColorTag.GREEN:
			return t.palette_green;
		case ColorTag.TEAL:
			return t.palette_teal;
		case ColorTag.BLUE:
			return t.palette_blue;
		case ColorTag.PURPLE:
			return t.palette_purple;
		case ColorTag.PINK:
			return t.palette_pink;
		default:
			return t.card_focus;
	}
}

struct FoldRange
{
	usz start_line;
	usz end_line;
}

struct FoldSet
{
	Allocator allocator;
	List{FoldRange} folded;
	List{FoldRange} candidates;
	usz parsed_table_id;
	usz parsed_edit_count;
	bool candidates_valid;
}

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
	ColorTag color;
	FoldSet* folds;
}

fn Rect FileCard.effective_rect(&self)
{
	Rect r = self.rect;
	if (!self.open) r.height = ui::pxf(skin::closed_height());
	return r;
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