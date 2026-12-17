module yun::style;

import raylib6::rl;
import std::math::geometry;
import yun::skin;
import yun::theme;

enum StyleId : int
{
	CLASSIC,
	PAPER,
	GLASS,
	BLUEPRINT,
	CLAY,
	TERMINAL,
}

struct StyleGeometry
{
	float panel_radius;
	float row_radius;
	float card_radius;
	float panel_border_width;
	bool panel_border;
	bool control_border;
	bool field_border;
	bool chip_border;
}

struct CardLook
{
	RLColor body;
	RLColor title;
	RLColor border;
	RLColor focus;
	RLColor text;
	RLColor text_dim;
	RLColor ui_text;
	RLColor ui_hover;
	RLColor ui_pressed;
	RLColor accent;
	RLColor dirty;
	RLColor shadow;
	RLColor role_secret;
	RLColor role_image;
	RLColor role_document;
	RLColor role_config;
	RLColor role_default;
	RLColor ornament;
	RLColor ornament_soft;
	RLColor cover_bg;
	RLColor cover_ink;
	float radius;
	float shadow_offset;
	bool has_shadow;
	bool has_border;
	bool has_spine;
}

struct FolderLook
{
	skin::FolderStyle style;
	RLColor body;
	RLColor panel;
	RLColor inset;
	RLColor front;
	RLColor border;
	RLColor text;
	RLColor label;
	RLColor label_text;
	RLColor accent;
	RLColor shadow;
	RLColor sheet;
	RLColor highlight;
	RLColor led;
	float radius;
	bool tab;
	bool rails;
	bool lip;
	bool lid;
	bool blueprint;
	bool terminal;
	bool border_enabled;
}

struct CardFrame
{
	Rect rect;
	Rect title;
	float radius;
	float px;
	float zoom;
	bool open;
	bool focused;
	bool selected;
	bool hovered;
	bool has_images;
	bool has_body_image;
	bool has_title_image;
	int role;
	RLColor body;
	RLColor title_fill;
	RLColor border;
	RLColor accent;
}

struct CardFold
{
	bool active;
	Rect bounds;
	Rect ear;
	float size;
}

struct FolderMotif
{
	Rect bounds;
	Rect body;
	Rect title;
	Rect header;
	Rect well;
	float radius;
	float px;
	float zoom;
	bool collapsed;
	bool front;
	bool with_images;
	FolderLook look;
}

struct StyleTokens
{
	StyleId profile;
	StyleId card;
	StyleGeometry geometry;
	CardLook card_look;
	FolderLook folder;
	Theme* base;
	Theme* chrome;
}

fn StyleId style_profile_id(skin::StyleProfile profile)
{
	switch (profile)
	{
		case skin::StyleProfile.MINIMAL:
			return StyleId.CLASSIC;
		case skin::StyleProfile.PAPER:
			return StyleId.PAPER;
		case skin::StyleProfile.GLASS:
			return StyleId.GLASS;
		case skin::StyleProfile.BLUEPRINT:
			return StyleId.BLUEPRINT;
		case skin::StyleProfile.CLAY:
			return StyleId.CLAY;
		case skin::StyleProfile.TERMINAL:
			return StyleId.TERMINAL;
	}
}

fn StyleId style_card_id(skin::CardStyle card)
{
	switch (card)
	{
		case skin::CardStyle.FLAT:
			return StyleId.CLASSIC;
		case skin::CardStyle.PAPER:
			return StyleId.PAPER;
		case skin::CardStyle.GLASS:
			return StyleId.GLASS;
		case skin::CardStyle.BLUEPRINT:
			return StyleId.BLUEPRINT;
		case skin::CardStyle.CLAY:
			return StyleId.CLAY;
		case skin::CardStyle.TERMINAL:
			return StyleId.TERMINAL;
	}
}