module yun::ui;

import raylib6::rl;
import std::math::geometry;

struct ComponentOptions
{
	bool disabled;
	bool selected;
	bool toggled;
	bool loading;
	bool error;
	bool focusable;
	bool draggable;
	bool consume_pointer;
	int focus_order;
	RLMouseCursor cursor;
	String target;
	String tooltip;
	String tooltip_shortcut;
}

fn ComponentOptions component_options()
{
	return {
		.focusable = true,
		.consume_pointer = true,
		.cursor = RLMouseCursor.POINTING_HAND,
	};
}

struct ComponentState
{
	WidgetId id;
	Rect bounds;
	ControlState state;
	bool hovered;
	bool pressed;
	bool focused;
	bool selected;
	bool toggled;
	bool disabled;
	bool loading;
	bool error;
	bool dragging;
	bool pointer_pressed;
	bool activated;
}

fn ComponentState component_update(WidgetId id, Rect bounds, ComponentOptions options)
{
	ComponentState result = {
		.id = id,
		.bounds = bounds,
		.selected = options.selected,
		.toggled = options.toggled,
		.disabled = options.disabled,
		.loading = options.loading,
		.error = options.error,
	};
	bool interactive = !options.disabled && !options.loading;
	if (id != 0 && options.target.len > 0)
	{
		interaction_register_target(id, options.target, bounds);
	}
	bool hovered = false;
	if (id != 0)
	{
		hovered = interaction_hover(id, bounds);
	}
	if (options.focusable && !options.disabled && id != 0)
	{
		interaction_focus_register(id, options.focus_order);
	}
	bool focused       = id != 0 && interaction_focused_on(id);
	bool pressed_event = false;
	bool clicked       = false;
	if (interactive && id != 0)
	{
		if (interaction_pointer_pressed(rl::RLMouseButton.LEFT) && interaction_pointer_in(bounds))
		{
			pressed_event = interaction_press(id, bounds);
			if (pressed_event)
			{
				if (options.consume_pointer) interaction_consume_pointer();
				if (options.draggable) interaction_capture_pointer(id, rl::RLMouseButton.LEFT);
			}
		}
		clicked = interaction_click(id, bounds);
		if (clicked && options.consume_pointer) interaction_consume_pointer();
	}
	else if (options.consume_pointer && id != 0)
	{
		if (interaction_pointer_pressed(rl::RLMouseButton.LEFT) && interaction_pointer_in(bounds))
		{
			interaction_consume_pointer();
		}
	}
	bool pressed  = id != 0 && interaction_is_pressed(id);
	bool dragging = options.draggable && id != 0 && interaction_drag_active(id);
	if (hovered && !options.disabled)
	{
		if (options.cursor != RLMouseCursor.DEFAULT)
		{
			request_cursor(options.cursor, 5);
		}
		if (options.tooltip.len > 0)
		{
			(void)interaction_hover_tooltip(id, bounds, options.tooltip, options.tooltip_shortcut);
		}
	}
	bool keyboard_activate = interactive && focused && interaction_focus_activation() == id;
	result.hovered = hovered;
	result.focused = focused;
	result.pressed = pressed;
	result.dragging = dragging;
	result.pointer_pressed = pressed_event;
	result.activated = interactive && (clicked || keyboard_activate);
	result.state = control_state_from(
		{
			.hovered = hovered,
			.pressed = pressed,
			.focused = focused,
			.selected = options.selected,
			.toggled = options.toggled,
			.disabled = options.disabled,
			.dragging = dragging,
			.error = options.error,
			.loading = options.loading,
		}
	);
	return result;
}

fn ComponentState component_static_state(ControlState state)
{
	ComponentState result = { .state = state };
	switch (state)
	{
		case ControlState.HOVER:
			result.hovered = true;
		case ControlState.PRESSED:
			result.hovered = true;
			result.pressed = true;
		case ControlState.FOCUSED:
			result.focused = true;
		case ControlState.SELECTED:
			result.selected = true;
		case ControlState.TOGGLED:
			result.toggled = true;
		case ControlState.DISABLED:
			result.disabled = true;
		case ControlState.DRAG:
			result.dragging = true;
			result.pressed = true;
		case ControlState.ERROR:
			result.error = true;
		case ControlState.LOADING:
			result.loading = true;
		case ControlState.NORMAL:
			break;
	}
	return result;
}

fn void component_register_target(WidgetId id, String name, Rect bounds)
{
	interaction_register_target(id, name, bounds);
}

fn void component_unregister_target(String name)
{
	interaction_unregister_target(name);
}

fn void component_unregister_target_prefix(String prefix)
{
	interaction_unregister_target_prefix(prefix);
}

fn void component_focus_ring(Rect r, ComponentState state)
{
	if (!state.focused || state.disabled) return;
	focus_ring(r);
}