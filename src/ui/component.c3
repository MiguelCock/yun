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
	String semantic_key;
	String tooltip;
	String tooltip_shortcut;
	String label;
	String value;
	String hint;
	SemanticRole semantic_role;
	uint semantic_states;
	uint semantic_actions;
	bool semantic_actions_set;
	WidgetId semantic_parent;
	WidgetId label_for;
	WidgetId controls;
	int semantic_order;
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
	bool semantic_activated;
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
				if (options.focusable) interaction_focus_set(id);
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
	bool focused  = id != 0 && interaction_focused_on(id);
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
	result.hovered = hovered;
	result.focused = focused;
	result.pressed = pressed;
	result.dragging = dragging;
	result.pointer_pressed = pressed_event;
	if (id != 0)
	{
		SemanticRole role = options.semantic_role != SemanticRole.NONE ? options.semantic_role : SemanticRole.BUTTON;
		uint states       = options.semantic_states;
		if (result.selected) states |= SEMANTIC_STATE_SELECTED;
		if (result.toggled) states |= SEMANTIC_STATE_TOGGLED;
		if (result.disabled) states |= SEMANTIC_STATE_DISABLED;
		if (result.loading) states |= SEMANTIC_STATE_LOADING;
		if (result.error) states |= SEMANTIC_STATE_INVALID;
		if (role == SemanticRole.TEXT_FIELD) states |= SEMANTIC_STATE_EDITABLE;
		uint actions = options.semantic_actions != 0 || options.semantic_actions_set
			? options.semantic_actions
			: semantic_default_actions(role);
		if (!options.focusable) actions &= ~SEMANTIC_ACTION_FOCUS;
		SemanticOptions semantic = {
			.id = id,
			.parent = options.semantic_parent,
			.label_for = options.label_for,
			.controls = options.controls,
			.order = options.semantic_order != 0 ? options.semantic_order : options.focus_order,
			.role = role,
			.states = states,
			.actions = actions,
			.bounds = bounds,
			.key = options.semantic_key.len > 0 ? options.semantic_key : options.target,
			.name = options.label,
			.value = options.value,
			.hint = options.hint.len > 0 ? options.hint : options.tooltip,
		};
		(void)semantic_register(semantic);
	}
	bool keyboard_activate = interactive && focused && interaction_focus_activation() == id;
	bool semantic_activate = interactive && id != 0 && semantic_take_action(
		id,
		SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_TOGGLE | SEMANTIC_ACTION_SELECT
	);
	if (semantic_activate && options.focusable) interaction_focus_set(id);
	result.semantic_activated = semantic_activate;
	result.activated = interactive && (clicked || keyboard_activate || semantic_activate);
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

fn ComponentState component_update_for(ComponentKind kind, WidgetId id, Rect bounds, ComponentOptions options)
{
	ComponentDescriptor desc = component_descriptor(kind);
	if (options.semantic_role == SemanticRole.NONE) options.semantic_role = semantic_component_role(kind);
	if (options.semantic_actions == 0 && !options.semantic_actions_set)
	{
		options.semantic_actions = semantic_component_actions(kind);
	}
	if (!desc.focusable) options.focusable = false;
	if ((desc.states & COMPONENT_STATE_SELECTED) == 0) options.selected = false;
	if (!desc.togglable || (desc.states & COMPONENT_STATE_TOGGLED) == 0) options.toggled = false;
	if ((desc.states & COMPONENT_STATE_DISABLED) == 0) options.disabled = false;
	if ((desc.states & COMPONENT_STATE_DRAG) == 0) options.draggable = false;
	if ((desc.states & COMPONENT_STATE_ERROR) == 0) options.error = false;
	if ((desc.states & COMPONENT_STATE_LOADING) == 0) options.loading = false;
	if (!desc.focusable) options.semantic_actions &= ~SEMANTIC_ACTION_FOCUS;
	if (!desc.togglable) options.semantic_actions &= ~SEMANTIC_ACTION_TOGGLE;
	return component_update(id, bounds, options);
}