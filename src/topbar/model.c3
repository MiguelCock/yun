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
const uint TOPBAR_PANEL_WIDGET         = 16000;
const uint TOPBAR_ACTION_WIDGET_BASE   = 16010;
const uint TOPBAR_ZOOM_OUT_WIDGET      = 16030;
const uint TOPBAR_ZOOM_PCT_WIDGET      = 16031;
const uint TOPBAR_ZOOM_IN_WIDGET       = 16032;
const uint TOPBAR_COUNT_WIDGET         = 16040;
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

fn ui::WidgetId topbar_panel_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_PANEL_WIDGET);
}

fn ui::WidgetId topbar_action_widget(usz index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_ACTION_WIDGET_BASE + (uint)index);
}

fn ui::WidgetId topbar_zoom_out_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_ZOOM_OUT_WIDGET);
}

fn ui::WidgetId topbar_zoom_pct_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_ZOOM_PCT_WIDGET);
}

fn ui::WidgetId topbar_zoom_in_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_ZOOM_IN_WIDGET);
}

fn ui::WidgetId topbar_count_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, TOPBAR_COUNT_WIDGET);
}

fn bool topbar_owns_focus_widget(ui::WidgetId id)
{
	if (id == 0) return false;
	if (ui::interaction_widget_layer(id) != (uint)ui::InteractionLayer.PANEL) return false;
	uint local = ui::interaction_widget_local(id);
	return local >= TOPBAR_ACTION_WIDGET_BASE && local < TOPBAR_ACTION_WIDGET_BASE + (uint)MAX_BAR_SLOTS;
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
	bool[MAX_BAR_SLOTS] action_hovered;
	bool[MAX_BAR_SLOTS] action_pressed;
	ui::ControlState zoom_out_state;
	ui::ControlState zoom_pct_state;
	ui::ControlState zoom_in_state;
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
	self.zoom_out_state = ui::ControlState.NORMAL;
	self.zoom_pct_state = ui::ControlState.NORMAL;
	self.zoom_in_state = ui::ControlState.NORMAL;
	for (usz i = 0; i < MAX_BAR_SLOTS; i++)
	{
		self.expand[i] = 0.0f;
		self.action_hovered[i] = false;
		self.action_pressed[i] = false;
	}
}