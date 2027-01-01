module yun::ui;

import raylib6::rl;
import std::math;
import yun::input;
import yun::style;
import yun::theme;

struct ButtonStyle
{
	RLColor normal;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
	RLColor toggled;
	RLColor disabled;
	RLColor text;
	RLColor selected_text;
	RLColor text_disabled;
	RLColor border;
	bool border_enabled;
	float radius;
	float padding_x;
}

fn ButtonStyle button_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	RLColor text                  = theme::ensure_contrast(t.control_text, t.control_bg, 4.5f);
	text = theme::ensure_contrast(text, t.control_hover, 4.5f);
	text = theme::ensure_contrast(text, t.control_pressed, 4.5f);
	RLColor selected_text = theme::ensure_contrast(t.selection_text, t.control_selected, 4.5f);
	selected_text = theme::ensure_contrast(selected_text, t.control_toggled, 4.5f);
	return {
		.normal = t.control_bg,
		.hover = t.control_hover,
		.pressed = t.control_pressed,
		.selected = t.control_selected,
		.toggled = t.control_toggled,
		.disabled = t.control_disabled,
		.text = text,
		.selected_text = selected_text,
		.text_disabled = t.control_text_disabled,
		.border = t.control_border,
		.border_enabled = geometry.control_border,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
	};
}

fn RLColor button_fill(ControlState state, ButtonStyle style)
{
	return control_fill_full(
		state,
		style.normal,
		style.hover,
		style.pressed,
		style.selected,
		style.toggled,
		style.disabled
	);
}

fn RLColor button_text_color(ControlState state, ButtonStyle style)
{
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED) return style.selected_text;
	return control_text(state, style.text, style.text_disabled);
}

fn void button_surface(Rect r, ControlState state, ButtonStyle style)
{
	RLColor fill = button_fill(state, style);
	if (fill[3] != 0) rounded_rect(r, style.radius, fill);
	if (style.border_enabled) rounded_rect_lines(r, style.radius, 1.0f, style.border);
	if (state == ControlState.FOCUSED) focus_ring(r);
}

fn void button_draw(RLFont font, Rect r, String label, float text_size, ControlState state, ButtonStyle style)
{
	button_surface(r, state, style);
	@pool()
	{
		String shown = elide_text(font, label, text_size, r.width - style.padding_x * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			text_draw_ex(
				font,
				shown.zstr_tcopy(),
				{ r.x + (r.width - measured[0]) * 0.5f, r.y + (r.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				button_text_color(state, style)
			);
		}
	};
}

fn bool button(
	RLFont font,
	Rect r,
	String label,
	float text_size,
	Control* control,
	ControlInput input,
	ButtonStyle style
)
{
	bool clicked = control.update(r, input);
	if (control.hovered && !control.disabled) request_cursor(RLMouseCursor.POINTING_HAND, 5);
	button_draw(font, r, label, text_size, control.state, style);
	return clicked;
}

fn void button_draw_enabled(RLFont font, Rect r, String label, float text_size, bool enabled)
{
	ButtonStyle style  = button_style();
	ControlState state = control_state(r, enabled, false);
	button_draw(font, r, label, text_size, state, style);
	if (enabled && pointer_in(r, input::mouse_position()))
	{
		request_cursor(RLMouseCursor.POINTING_HAND, 5);
	}
}