module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::input;

alias WidgetId = ulong;

enum InteractionLayer : uint
{
	CANVAS,
	DOCK,
	PANEL,
	OVERLAY,
	POPUP,
	TOOLTIP,
}

const int INTERACTION_BUTTON_COUNT            = 3;
const int INTERACTION_MAX_CLIPS               = 16;
const int INTERACTION_MAX_LAYERS              = 32;
const int INTERACTION_MAX_FOCUS               = 128;
const int INTERACTION_MAX_SCOPES              = 32;
const int INTERACTION_DEFAULT_ORDER           = 0;
const double INTERACTION_DOUBLE_CLICK_SECONDS = 0.35;
const float INTERACTION_DOUBLE_CLICK_DIST     = 6.0f;
const float INTERACTION_DEG_TO_RAD            = 0.017453292519943295f;

struct InteractionInput
{
	RLVector2 pointer;
	RLVector2 delta;
	bool pointer_valid;
	float wheel_x;
	float wheel_y;
	bool[INTERACTION_BUTTON_COUNT] down;
	bool[INTERACTION_BUTTON_COUNT] pressed;
	bool[INTERACTION_BUTTON_COUNT] released;
	double now;
	bool tab_pressed;
	bool shift_down;
	bool escape_pressed;
	bool enter_pressed;
}

struct InteractionLayerEntry
{
	WidgetId id;
	int order;
}

struct InteractionFocusEntry
{
	WidgetId id;
	WidgetId scope;
	int order;
}

struct InteractionScopeEntry
{
	WidgetId token;
	WidgetId saved_focus;
}

struct InteractionState
{
	InteractionInput input;
	bool pointer_consumed;
	int consumed_order;
	WidgetId press_origin;
	int press_button;
	WidgetId click_target;
	WidgetId hovered;
	WidgetId captured;
	int capture_button;
	WidgetId last_click_widget;
	double last_click_time;
	RLVector2 last_click_pos;
	int last_click_count;
	int clip_count;
	Rect[INTERACTION_MAX_CLIPS] clips;
	int layer_count;
	InteractionLayerEntry[INTERACTION_MAX_LAYERS] layers;
	WidgetId focused;
	int focus_count;
	InteractionFocusEntry[INTERACTION_MAX_FOCUS] focus_entries;
	int scope_count;
	InteractionScopeEntry[INTERACTION_MAX_SCOPES] scopes;
	ulong next_scope_token;
}

InteractionState g_interaction;

fn WidgetId interaction_widget_id(uint layer, uint local)
{
	return ((ulong)layer << 32) | (ulong)local;
}

fn uint interaction_widget_layer(WidgetId id)
{
	return (uint)(id >> 32);
}

fn uint interaction_widget_local(WidgetId id)
{
	return (uint)(id & 0xFFFFFFFF);
}

fn int interaction_button_index(rl::RLMouseButton button)
{
	switch (button)
	{
		case rl::RLMouseButton.LEFT:
			return 0;
		case rl::RLMouseButton.RIGHT:
			return 1;
		case rl::RLMouseButton.MIDDLE:
			return 2;
		default:
			return -1;
	}
}

fn InteractionInput interaction_input(RLVector2 pointer, double now = 0.0)
{
	return {
		.pointer = pointer,
		.pointer_valid = true,
		.now = now,
	};
}

fn void InteractionInput.set_button(
	&self,
	rl::RLMouseButton button,
	bool down,
	bool pressed = false,
	bool released = false
)
{
	int index = interaction_button_index(button);
	if (index < 0) return;
	self.down[index] = down;
	self.pressed[index] = pressed;
	self.released[index] = released;
}

fn void interaction_reset()
{
	g_interaction = { };
}

fn bool interaction_point_in_rect(Rect r, RLVector2 point)
{
	return point[0] >= r.x && point[0] <= r.x + r.width && point[1] >= r.y && point[1] <= r.y + r.height;
}

fn Rect interaction_rect_intersect(Rect a, Rect b)
{
	float x0 = math::max(a.x, b.x);
	float y0 = math::max(a.y, b.y);
	float x1 = math::min(a.x + a.width, b.x + b.width);
	float y1 = math::min(a.y + a.height, b.y + b.height);
	float w  = x1 - x0;
	float h  = y1 - y0;
	if (w < 0.0f) w = 0.0f;
	if (h < 0.0f) h = 0.0f;
	return { .x = x0, .y = y0, .width = w, .height = h };
}

fn int interaction_layer_order()
{
	if (g_interaction.layer_count > 0) return g_interaction.layers[g_interaction.layer_count - 1].order;
	return INTERACTION_DEFAULT_ORDER;
}

fn void interaction_begin_frame(InteractionInput input)
{
	WidgetId old_press     = g_interaction.press_origin;
	int old_press_button   = g_interaction.press_button;
	WidgetId old_capture   = g_interaction.captured;
	int old_capture_button = g_interaction.capture_button;

	g_interaction.input = input;
	g_interaction.pointer_consumed = false;
	g_interaction.consumed_order = 0;
	g_interaction.hovered = 0;
	g_interaction.clip_count = 0;
	g_interaction.layer_count = 0;
	g_interaction.focus_count = 0;
	g_interaction.click_target = 0;
	g_interaction.press_origin = 0;

	if (old_press != 0 && old_press_button >= 0 && old_press_button < INTERACTION_BUTTON_COUNT)
	{
		if (input.released[old_press_button])
		{
			g_interaction.click_target = old_press;
		}
		else if (!input.down[old_press_button])
		{
			g_interaction.press_origin = 0;
		}
		else
		{
			g_interaction.press_origin = old_press;
			g_interaction.press_button = old_press_button;
		}
	}

	if (old_capture != 0 && old_capture_button >= 0 && old_capture_button < INTERACTION_BUTTON_COUNT)
	{
		bool released = input.released[old_capture_button];
		bool down     = input.down[old_capture_button];
		if (!released && (!down || !input.pointer_valid))
		{
			g_interaction.captured = 0;
			g_interaction.capture_button = 0;
		}
	}
}

fn void interaction_fill_button(InteractionInput* input, int index, rl::RLMouseButton button)
{
	if (index < 0 || index >= INTERACTION_BUTTON_COUNT) return;
	input.down[index] = input::mouse_button_down(button);
	input.pressed[index] = input::mouse_button_pressed(button);
	input.released[index] = input::mouse_button_released(button);
}

fn InteractionInput interaction_input_from_input(double now)
{
	RLVector2 pointer = input::mouse_position();
	InteractionInput result = {
		.pointer = pointer,
		.delta = input::mouse_delta(),
		.pointer_valid = math::is_finite(pointer[0]) && math::is_finite(pointer[1]),
		.wheel_y = input::mouse_wheel_move(),
		.now = now,
		.tab_pressed = input::key_pressed(rl::RLKeyboardKey.TAB),
		.shift_down = input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT),
		.escape_pressed = input::key_pressed(rl::RLKeyboardKey.ESCAPE),
		.enter_pressed = input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER),
	};
	interaction_fill_button(&result, 0, rl::RLMouseButton.LEFT);
	interaction_fill_button(&result, 1, rl::RLMouseButton.RIGHT);
	interaction_fill_button(&result, 2, rl::RLMouseButton.MIDDLE);
	return result;
}

fn void interaction_begin_frame_from_input(double now)
{
	interaction_begin_frame(interaction_input_from_input(now));
}

fn void interaction_begin_frame_parked(double now)
{
	InteractionInput input = interaction_input({ -4096.0f, -4096.0f }, now);
	input.pointer_valid = false;
	interaction_begin_frame(input);
}