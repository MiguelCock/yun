module yun::topbar;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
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

struct TopBarFrame
{
	bool has_project;
	bool has_buffer;
	String project_name;
	String mode;
	String folder;
	String selection;
	float zoom;
	String lsp_status;
	int errors;
	int warnings;
	RLFont font;
}

struct TopBarStatusGeometry
{
	Rect project;
	Rect mode;
	Rect folder;
	Rect selection;
	Rect lsp;
	Rect counts;
	float text_size;
}

struct TopBarStatusWidths
{
	bool has_project;
	bool has_counts;
	float project;
	float mode;
	float folder;
	float selection;
	float zoom;
	float lsp;
	float counts;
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
	ui::InteractionScope focus_scope;
	bool updated_this_frame;
	TopBarStatusGeometry status_geometry;
	bool status_layout_valid;
	bool status_horizontal;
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
	self.focus_scope = 0;
	self.updated_this_frame = false;
	self.status_geometry = { };
	self.status_layout_valid = false;
	self.status_horizontal = false;
	for (usz i = 0; i < MAX_BAR_SLOTS; i++)
	{
		self.expand[i] = 0.0f;
		self.action_hovered[i] = false;
		self.action_pressed[i] = false;
	}
}

fn bool TopBar.owns_focus_scope(&self)
{
	return self.focus_scope != 0 && ui::interaction_focus_scope() == self.focus_scope;
}

fn void TopBar.release_focus_scope(&self)
{
	if (self.focus_scope == 0) return;
	ui::interaction_focus_release(self.focus_scope);
	self.focus_scope = 0;
}

fn int TopBar.take_semantic_action(&self)
{
	if (ui::semantic_pending_action_count() == 0) return -1;
	uint mask = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS;
	if (self.zoom_out_hit.width > 0.0f && ui::semantic_take_action_identity(
		topbar_zoom_out_widget(),
		mask,
		ui::SemanticRole.BUTTON,
		"topbar.zoom.out",
		"Zoom out",
		"",
		""
	)) return (int)commands::CommandId.ZOOM_OUT;
	if (self.zoom_pct_hit.width > 0.0f && ui::semantic_take_action_identity(
		topbar_zoom_pct_widget(),
		mask,
		ui::SemanticRole.BUTTON,
		"topbar.zoom.pct",
		"Zoom percentage",
		"",
		""
	)) return (int)commands::CommandId.ZOOM_RESET;
	if (self.zoom_in_hit.width > 0.0f && ui::semantic_take_action_identity(
		topbar_zoom_in_widget(),
		mask,
		ui::SemanticRole.BUTTON,
		"topbar.zoom.in",
		"Zoom in",
		"",
		""
	)) return (int)commands::CommandId.ZOOM_IN;
	if (self.counter_hit.width > 0.0f && ui::semantic_take_action_identity(
		topbar_count_widget(),
		mask,
		ui::SemanticRole.BUTTON,
		"topbar.problems",
		"Problems",
		"",
		""
	)) return (int)commands::CommandId.PROBLEMS;
	return -1;
}

fn void TopBar.begin_frame(&self)
{
	self.updated_this_frame = false;
	self.clear_action_states();
}

fn void TopBar.finish_frame(&self)
{
	if (self.updated_this_frame) return;
	self.clear_action_states();
	self.active = -1;
	self.zoom_repeat.stop();
	ui::interaction_unregister_target_prefix("topbar");
}