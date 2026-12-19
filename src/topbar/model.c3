module yun::topbar;

import std::math::geometry;
import yun::ui;

const float TOP_BAR_HEIGHT             = 34.0f;
const float VERTICAL_WIDTH             = TOP_BAR_HEIGHT;
const float BUTTON_WIDTH               = 104.0f;
const float ICON_BUTTON_WIDTH          = 34.0f;
const float BUTTON_HEIGHT              = 24.0f;
const float BUTTON_GAP                 = 8.0f;
const float PADDING_X                  = 8.0f;
const float PADDING_Y                  = 5.0f;
const int MAX_BAR_SLOTS                = 16;
const float EXPAND_SECONDS             = 0.15f;
const float ZOOM_BUTTON_WIDTH          = 22.0f;
const float ZOOM_PCT_WIDTH             = 44.0f;
const float ZOOM_CONTROL_GAP           = 2.0f;
const float ZOOM_RIGHT_MARGIN          = 12.0f;
const float ZOOM_PCT_PADDING           = 4.0f;
const float STATUS_GAP                 = 12.0f;
const float BAR_MIN_INSET              = 4.0f;
const int VERTICAL_STATUS_ROWS         = 7;
const float VERTICAL_MIN_PAD_Y         = 1.0f;
const float VERTICAL_MIN_BUTTON_HEIGHT = 12.0f;
const float VERTICAL_MIN_BUTTON_GAP    = 1.0f;
const float VERTICAL_STATUS_GAP        = 4.0f;
const float VERTICAL_MIN_STATUS_GAP    = 1.0f;

enum TopBarPosition : int
{
	TOP,
	BOTTOM,
	LEFT,
	RIGHT,
}

TopBarPosition g_position = TopBarPosition.TOP;

fn void reset()
{
	g_position = TopBarPosition.TOP;
}

fn void set_position(TopBarPosition position)
{
	g_position = position;
}

fn TopBarPosition position()
{
	return g_position;
}

fn TopBarPosition position_from_name(String name)
{
	if (name.compare_to("bottom") == 0) return TopBarPosition.BOTTOM;
	if (name.compare_to("left") == 0) return TopBarPosition.LEFT;
	if (name.compare_to("right") == 0) return TopBarPosition.RIGHT;
	return TopBarPosition.TOP;
}

struct TopBar
{
	int active;
	int selected;
	Rect counter_hit;
	Rect zoom_out_hit;
	Rect zoom_pct_hit;
	Rect zoom_in_hit;
	float zoom_label_width;
	ui::HoldRepeat zoom_repeat;
	float[MAX_BAR_SLOTS] expand;
}

fn void TopBar.init(&self)
{
	self.active = -1;
	self.selected = 0;
	self.counter_hit = { };
	self.zoom_out_hit = { };
	self.zoom_pct_hit = { };
	self.zoom_in_hit = { };
	self.zoom_label_width = 0.0f;
	self.zoom_repeat = ui::hold_repeat();
	for (usz i = 0; i < MAX_BAR_SLOTS; i++) self.expand[i] = 0.0f;
}