module yun::ui;

import raylib6::rl;
import std::math;
import yun::style;
import yun::theme;

struct ChipStyle
{
	RLColor bg;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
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

fn ChipStyle chip_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	RLColor text                  = theme::ensure_contrast(t.control_text, t.chip_bg, 4.5f);
	text = theme::ensure_contrast(text, t.control_hover, 4.5f);
	text = theme::ensure_contrast(text, t.control_pressed, 4.5f);
	RLColor selected_text = theme::ensure_contrast(t.selection_text, t.control_selected, 4.5f);
	selected_text = theme::ensure_contrast(selected_text, t.control_toggled, 4.5f);
	return {
		.bg = t.chip_bg,
		.hover = t.control_hover,
		.pressed = t.control_pressed,
		.selected = t.control_selected,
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
		.border_enabled = geometry.chip_border,
		.radius = row_radius(),
		.padding_x = pxf((float)CONTROL_PAD_X),
	};
}

fn RLColor chip_fill(ControlState state, ChipStyle style)
{
	switch (state)
	{
		case ControlState.HOVER:
			return style.hover;
		case ControlState.PRESSED:
			return style.pressed;
		case ControlState.SELECTED:
		case ControlState.TOGGLED:
			return style.selected;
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
			return style.bg;
	}
}

fn float chip_width(RLFont font, String label, float text_size, ChipStyle style)
{
	return measure_text(font, label, text_size) + style.padding_x * 2.0f;
}

fn RLColor chip_text_color(ControlState state, ChipStyle style)
{
	if (state == ControlState.ERROR) return style.error_text;
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED) return style.selected_text;
	return control_text(state, style.text, state == ControlState.LOADING ? style.loading_text : style.text_disabled);
}

fn void chip_surface(Rect r, ControlState state, ChipStyle style, bool focused = false)
{
	RLColor fill = chip_fill(state, style);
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

fn void chip_draw(
	RLFont font,
	Rect r,
	String label,
	float text_size,
	ControlState state,
	ChipStyle style,
	bool focused = false
)
{
	chip_surface(r, state, style, focused);
	RLColor color = chip_text_color(state, style);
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
				color
			);
		}
	};
}

fn bool chip(RLFont font, Rect r, String label, float text_size, Control* control, ControlInput input, ChipStyle style)
{
	bool clicked = control.update(r, input);
	if (control.hovered && !control.disabled) request_cursor(RLMouseCursor.POINTING_HAND, 5);
	chip_draw(font, r, label, text_size, control.state, style, control.focused);
	return clicked;
}