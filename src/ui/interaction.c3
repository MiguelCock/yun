module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import std::math::vector;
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
const int INTERACTION_MAX_TARGETS             = 128;
const int INTERACTION_TARGET_NAME_MAX         = 48;
const int INTERACTION_DEFAULT_ORDER           = 0;
const double INTERACTION_DOUBLE_CLICK_SECONDS = 0.35;
const float INTERACTION_DOUBLE_CLICK_DIST     = 6.0f;

struct InteractionInput
{
	Vec2 pointer;
	Vec2 delta;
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

struct InteractionTarget
{
	WidgetId id;
	Rect bounds;
	char[INTERACTION_TARGET_NAME_MAX] name;
	int name_len;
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
	int hovered_order;
	WidgetId captured;
	int capture_button;
	WidgetId last_click_widget;
	double last_click_time;
	Vec2 last_click_pos;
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
	int target_count;
	InteractionTarget[INTERACTION_MAX_TARGETS] targets;
	int frame_layer_depth;
	WidgetId frame_layer_id;
	int frame_clip_depth;
	Rect frame_clip;
	bool frame_pointer_consumed;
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

fn InteractionInput interaction_input(Vec2 pointer, double now = 0.0)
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

fn bool interaction_target_name_matches(InteractionTarget* target, String name)
{
	return ((String)target.name[0:(usz)target.name_len]).compare_to(name) == 0;
}

fn void interaction_target_store_name(InteractionTarget* target, String name)
{
	int count = name.len < (usz)(INTERACTION_TARGET_NAME_MAX - 1) ? (int)name.len : INTERACTION_TARGET_NAME_MAX - 1;
	for (int i = 0; i < count; i++) target.name[i] = name[(usz)i];
	target.name_len = count;
	target.name[count] = 0;
}

fn void interaction_register_target(WidgetId id, String name, Rect bounds)
{
	if (id == 0 || name.len == 0 || name.len >= (usz)INTERACTION_TARGET_NAME_MAX) return;
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (!interaction_target_name_matches(&g_interaction.targets[i], name)) continue;
		g_interaction.targets[i].id = id;
		g_interaction.targets[i].bounds = bounds;
		return;
	}
	if (g_interaction.target_count >= INTERACTION_MAX_TARGETS) return;
	InteractionTarget target = {
		.id = id,
		.bounds = bounds,
	};
	interaction_target_store_name(&target, name);
	g_interaction.targets[g_interaction.target_count] = target;
	g_interaction.target_count++;
}

fn void interaction_register_target_indexed(WidgetId id, String prefix, int index, Rect bounds)
{
	if (prefix.len == 0) return;
	char[INTERACTION_TARGET_NAME_MAX] buffer = { };
	int len                                  = 0;
	usz max_prefix                           = (usz)(INTERACTION_TARGET_NAME_MAX - 12);
	usz count                                = prefix.len < max_prefix ? prefix.len : max_prefix;
	for (usz i = 0; i < count; i++)
	{
		buffer[len] = prefix[i];
		len++;
	}
	char[12] digits = { };
	int digits_len  = 0;
	int value       = index < 0 ? -index : index;
	if (value == 0)
	{
		digits[digits_len] = '0';
		digits_len++;
	}
	while (value > 0 && digits_len < 10)
	{
		digits[digits_len] = (char)('0' + (value % 10));
		digits_len++;
		value /= 10;
	}
	if (index < 0 && len < INTERACTION_TARGET_NAME_MAX - 1)
	{
		buffer[len] = '-';
		len++;
	}
	for (int i = digits_len; i > 0; i--)
	{
		if (len >= INTERACTION_TARGET_NAME_MAX - 1) break;
		buffer[len] = digits[i - 1];
		len++;
	}
	interaction_register_target(id, (String)buffer[0:(usz)len], bounds);
}

fn void interaction_register_panel_rows(
	uint layer,
	uint first_local,
	String prefix,
	Rect panel,
	float inset_x,
	float top_offset,
	float row_height,
	int first_index,
	int count
)
{
	if (count <= 0 || row_height <= 0.0f) return;
	float width = panel.width - inset_x * 2.0f;
	float x     = panel.x + inset_x;
	float y     = panel.y + top_offset;
	for (int slot = 0; slot < count; slot++)
	{
		int index = first_index + slot;
		Rect row_rect = {
			.x = x,
			.y = y + (float)slot * row_height,
			.width = width,
			.height = row_height,
		};
		interaction_register_target_indexed(
			interaction_widget_id(layer, first_local + (uint)index),
			prefix,
			index,
			row_rect
		);
	}
}

fn void interaction_unregister_target(String name)
{
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (!interaction_target_name_matches(&g_interaction.targets[i], name)) continue;
		for (int j = i + 1; j < g_interaction.target_count; j++)
		{
			g_interaction.targets[j - 1] = g_interaction.targets[j];
		}
		g_interaction.target_count--;
		return;
	}
}

fn bool interaction_target_prefix_matches(InteractionTarget* target, String prefix)
{
	if (prefix.len == 0) return true;
	if ((usz)target.name_len < prefix.len) return false;
	return ((String)target.name[0:prefix.len]).compare_to(prefix) == 0;
}

fn void interaction_unregister_target_prefix(String prefix)
{
	int write = 0;
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (interaction_target_prefix_matches(&g_interaction.targets[i], prefix)) continue;
		if (write != i) g_interaction.targets[write] = g_interaction.targets[i];
		write++;
	}
	g_interaction.target_count = write;
}

fn bool interaction_target_find(String name, WidgetId* out_id, Rect* out_rect)
{
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		InteractionTarget* target = &g_interaction.targets[i];
		if (!interaction_target_name_matches(target, name)) continue;
		if (out_id != null) *out_id = target.id;
		if (out_rect != null) *out_rect = target.bounds;
		return true;
	}
	return false;
}

fn bool interaction_target_rect(String name, Rect* out)
{
	return interaction_target_find(name, null, out);
}

fn bool interaction_target_center(String name, Vec2* out)
{
	Rect rect;
	if (!interaction_target_find(name, null, &rect)) return false;
	if (out != null)
	{
		*out = { rect.x + rect.width * 0.5f, rect.y + rect.height * 0.5f };
	}
	return true;
}

fn String interaction_widget_name(WidgetId id)
{
	if (id == 0) return "";
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (g_interaction.targets[i].id != id) continue;
		return (String)g_interaction.targets[i].name[0:(usz)g_interaction.targets[i].name_len];
	}
	return "";
}

fn int interaction_target_count()
{
	return g_interaction.target_count;
}

fn int interaction_layer_depth()
{
	return g_interaction.layer_count;
}

fn int interaction_clip_depth()
{
	return g_interaction.clip_count;
}

fn int interaction_frame_layer_depth()
{
	return g_interaction.frame_layer_depth;
}

fn WidgetId interaction_frame_layer_id()
{
	return g_interaction.frame_layer_id;
}

fn int interaction_frame_clip_depth()
{
	return g_interaction.frame_clip_depth;
}

fn Rect interaction_frame_clip()
{
	return g_interaction.frame_clip;
}

fn bool interaction_frame_pointer_consumed()
{
	return g_interaction.frame_pointer_consumed;
}

fn bool interaction_point_in_rect(Rect r, Vec2 point)
{
	return r.contains_point_inclusive(point);
}

fn Rect interaction_rect_intersect(Rect a, Rect b)
{
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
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
	g_interaction.hovered_order = INTERACTION_DEFAULT_ORDER;
	g_interaction.clip_count = 0;
	g_interaction.layer_count = 0;
	g_interaction.focus_count = 0;
	g_interaction.click_target = 0;
	g_interaction.press_origin = 0;
	g_interaction.frame_layer_depth = 0;
	g_interaction.frame_layer_id = 0;
	g_interaction.frame_clip_depth = 0;
	g_interaction.frame_clip = { };
	g_interaction.frame_pointer_consumed = false;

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
	Vec2 pointer = input::mouse_position();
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