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
	RLColor drag;
	RLColor error;
	RLColor loading;
	RLColor text;
	RLColor selected_text;
	RLColor text_disabled;
	RLColor error_text;
	RLColor loading_text;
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
		.drag = t.control_pressed,
		.error = t.control_bg,
		.loading = t.control_bg,
		.text = text,
		.selected_text = selected_text,
		.text_disabled = t.control_text_disabled,
		.error_text = theme::ensure_contrast(t.diag_error, t.control_bg, 4.5f),
		.loading_text = theme::ensure_contrast(t.panel_dim, t.control_bg, 3.2f),
		.border = t.control_border,
		.border_enabled = geometry.control_border,
		.radius = row_radius(),
		.padding_x = pxf((float)CONTROL_PAD_X),
	};
}

fn RLColor button_fill(ControlState state, ButtonStyle style)
{
	switch (state)
	{
		case ControlState.HOVER:
			return style.hover;
		case ControlState.PRESSED:
			return style.pressed;
		case ControlState.SELECTED:
			return style.selected;
		case ControlState.TOGGLED:
			return style.toggled;
		case ControlState.DISABLED:
			return style.disabled;
		case ControlState.DRAG:
			return style.drag;
		case ControlState.ERROR:
			return style.error;
		case ControlState.LOADING:
			return style.loading;
		case ControlState.NORMAL:
		case ControlState.FOCUSED:
			return style.normal;
	}
}

fn RLColor button_text_color(ControlState state, ButtonStyle style)
{
	if (state == ControlState.ERROR) return style.error_text;
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED) return style.selected_text;
	return control_text(state, style.text, state == ControlState.LOADING ? style.loading_text : style.text_disabled);
}

fn void button_surface(Rect r, ControlState state, ButtonStyle style, bool focused = false)
{
	RLColor fill = button_fill(state, style);
	if (fill[3] != 0) rounded_rect(r, style.radius, fill);
	if (state == ControlState.ERROR)
	{
		rounded_rect_lines(r, style.radius, BORDER_HAIRLINE, style.error_text);
	}
	else if (style.border_enabled)
	{
		rounded_rect_lines(r, style.radius, BORDER_HAIRLINE, style.border);
	}
	if (control_focus_visible(state, focused)) focus_ring(r);
}

struct IconButtonPaint
{
	bool valid;
	bool circular;
	float radius;
	float circle_radius;
	RLColor fill;
	bool draw_fill;
	bool draw_error_border;
	RLColor error_color;
	bool draw_focus_ring;
	float focus_radius;
}

fn IconButtonPaint icon_button_paint(
	Rect r,
	float radius,
	ControlState state,
	ButtonStyle style,
	bool focused = false,
	bool circular = false
)
{
	IconButtonPaint paint = { };
	if (r.width <= 0.0f || r.height <= 0.0f) return paint;
	ControlState filled = state == ControlState.FOCUSED ? ControlState.HOVER : state;
	paint.valid = true;
	paint.circular = circular;
	paint.radius = radius;
	paint.circle_radius = math::min(r.width, r.height) * 0.5f;
	paint.fill = button_fill(filled, style);
	paint.draw_fill = paint.fill[3] != 0;
	paint.draw_error_border = state == ControlState.ERROR;
	paint.error_color = style.error_text;
	paint.draw_focus_ring = control_focus_visible(state, focused);
	paint.focus_radius = radius;
	return paint;
}

fn void icon_button_surface(
	Rect r,
	float radius,
	ControlState state,
	ButtonStyle style,
	bool focused = false,
	bool circular = false
)
{
	if (!rl::is_window_ready()) return;
	IconButtonPaint paint = icon_button_paint(r, radius, state, style, focused, circular);
	if (!paint.valid) return;
	if (paint.draw_fill)
	{
		if (paint.circular)
		{
			rl::draw_circle_v({ r.x + r.width * 0.5f, r.y + r.height * 0.5f }, paint.circle_radius, paint.fill);
		}
		else
		{
			rounded_rect(r, paint.radius, paint.fill);
		}
	}
	if (paint.draw_error_border) rounded_rect_lines(r, paint.radius, BORDER_HAIRLINE, paint.error_color);
	if (paint.draw_focus_ring)
	{
		if (paint.circular)
		{
			focus_ring_circle(r);
		}
		else
		{
			focus_ring_radius(r, paint.focus_radius);
		}
	}
}

fn void button_draw(
	RLFont font,
	Rect r,
	String label,
	float text_size,
	ControlState state,
	ButtonStyle style,
	bool focused = false
)
{
	button_surface(r, state, style, focused);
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
	button_draw(font, r, label, text_size, control.state, style, control.focused);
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