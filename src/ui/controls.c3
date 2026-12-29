module yun::ui;

import raylib6::rl;
import std::math;
import yun::theme;

struct ControlFlags
{
	bool hovered;
	bool pressed;
	bool focused;
	bool selected;
	bool toggled;
	bool disabled;
}

struct ControlInput
{
	RLVector2 mouse;
	bool mouse_down;
	bool mouse_pressed;
	bool mouse_released;
	bool enabled;
	bool focused;
	bool selected;
	bool toggled;
}

fn ControlInput control_input(
	RLVector2 mouse,
	bool mouse_down = false,
	bool mouse_pressed = false,
	bool mouse_released = false,
	bool enabled = true,
	bool focused = false,
	bool selected = false,
	bool toggled = false
)
{
	return {
		.mouse = mouse,
		.mouse_down = mouse_down,
		.mouse_pressed = mouse_pressed,
		.mouse_released = mouse_released,
		.enabled = enabled,
		.focused = focused,
		.selected = selected,
		.toggled = toggled,
	};
}

struct Control
{
	ControlState state;
	bool hovered;
	bool pressed;
	bool focused;
	bool selected;
	bool toggled;
	bool disabled;
	bool press_origin;
	bool clicked;
}

fn ControlState control_state_from(ControlFlags flags)
{
	if (flags.disabled) return ControlState.DISABLED;
	if (flags.pressed) return ControlState.PRESSED;
	if (flags.hovered) return ControlState.HOVER;
	if (flags.selected) return ControlState.SELECTED;
	if (flags.toggled) return ControlState.TOGGLED;
	if (flags.focused) return ControlState.FOCUSED;
	return ControlState.NORMAL;
}

fn ControlState control_state_full(
	Rect r,
	RLVector2 mouse,
	bool mouse_down,
	bool enabled,
	bool focused,
	bool selected,
	bool toggled
)
{
	bool hovered = pointer_in(r, mouse);
	return control_state_from(
		{
			.hovered = hovered,
			.pressed = hovered && mouse_down,
			.focused = focused,
			.selected = selected,
			.toggled = toggled,
			.disabled = !enabled,
		}
	);
}

fn bool Control.update(&self, Rect bounds, ControlInput input)
{
	bool inside = pointer_in(bounds, input.mouse);
	if (input.mouse_pressed)
	{
		self.press_origin = inside && input.enabled;
	}
	bool pressed = input.mouse_down && self.press_origin && inside && input.enabled;
	bool clicked = input.mouse_released && self.press_origin && inside && input.enabled;
	if (input.mouse_released) self.press_origin = false;
	self.hovered = inside;
	self.pressed = pressed;
	self.focused = input.focused;
	self.selected = input.selected;
	self.toggled = input.toggled;
	self.disabled = !input.enabled;
	self.clicked = clicked;
	self.state = control_state_from(
		{
			.hovered = inside,
			.pressed = pressed,
			.focused = input.focused,
			.selected = input.selected,
			.toggled = input.toggled,
			.disabled = !input.enabled,
		}
	);
	return clicked;
}

fn RLColor control_fill_themed(ControlState state)
{
	Theme* t = theme::current();
	return control_fill_full(
		state,
		t.control_bg,
		t.control_hover,
		t.control_pressed,
		t.control_selected,
		t.control_toggled,
		t.control_disabled
	);
}

fn RLColor control_text_themed(ControlState state)
{
	Theme* t = theme::current();
	return control_text(state, t.control_text, t.control_text_disabled);
}