module yun::ui;

import raylib6::rl;
import std::math::geometry;
import yun::style;
import yun::theme;

struct ComponentStyle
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
	RLColor focus;
	bool border_enabled;
	float radius;
	float padding_x;
	float gap;
}

fn ComponentStyle component_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	RLColor error_fill            = t.control_bg;
	RLColor loading_fill          = t.control_bg;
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
		.error = error_fill,
		.loading = loading_fill,
		.text = text,
		.selected_text = selected_text,
		.text_disabled = t.control_text_disabled,
		.error_text = theme::ensure_contrast(t.diag_error, error_fill, 4.5f),
		.loading_text = theme::ensure_contrast(t.panel_dim, loading_fill, 3.2f),
		.border = t.control_border,
		.focus = t.focus_ring,
		.border_enabled = geometry.control_border,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
		.gap = pxf(6.0f),
	};
}

fn RLColor component_fill(ControlState state, ComponentStyle style)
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

fn RLColor component_text_color(ControlState state, ComponentStyle style)
{
	switch (state)
	{
		case ControlState.ERROR:
			return style.error_text;
		case ControlState.LOADING:
			return style.loading_text;
		case ControlState.DISABLED:
			return style.text_disabled;
		case ControlState.SELECTED:
		case ControlState.TOGGLED:
			return style.selected_text;
		default:
			return style.text;
	}
}

fn void component_surface(Rect r, ComponentState state, ComponentStyle style)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	RLColor fill = component_fill(state.state, style);
	if (fill[3] != 0) rounded_rect(r, style.radius, fill);
	if (state.error)
	{
		rounded_rect_lines(r, style.radius, 1.0f, style.error_text);
	}
	else if (style.border_enabled)
	{
		rounded_rect_lines(r, style.radius, 1.0f, style.border);
	}
	component_focus_ring(r, state);
}

fn Rect component_content_rect(Rect r, ComponentStyle style)
{
	return rect_inset(r, style.padding_x, 0.0f);
}