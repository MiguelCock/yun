module yun::ui;

import raylib6::rl;
import std::math;
import yun::style;
import yun::theme;

struct TextFieldStyle
{
	RLColor bg;
	RLColor border;
	RLColor focus_border;
	RLColor text;
	RLColor placeholder;
	RLColor caret;
	bool border_enabled;
	float radius;
	float padding_x;
	float padding_y;
}

fn TextFieldStyle text_field_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	return {
		.bg = t.control_bg,
		.border = t.control_border,
		.focus_border = t.focus_ring,
		.text = theme::ensure_contrast(t.control_text, t.control_bg, 4.5f),
		.placeholder = theme::ensure_contrast(t.panel_dim, t.control_bg, 3.2f),
		.caret = theme::ensure_contrast(t.panel_caret, t.control_bg, 4.5f),
		.border_enabled = geometry.field_border,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
		.padding_y = pxf(4.0f),
	};
}

struct TextFieldView
{
	String text;
	String placeholder;
	usz caret;
	float scroll;
	bool active;
	TextSelection selection;
}

fn Rect text_field_inner_rect(Rect r, TextFieldStyle style)
{
	return rect_inset(r, style.padding_x, style.padding_y);
}

fn float text_field_caret_x(
	Rect field,
	TextFieldStyle style,
	RLFont font,
	String text,
	float text_size,
	usz caret,
	float scroll
)
{
	Rect inner  = text_field_inner_rect(field, style);
	float local = text_caret_x(font, text, text_size, caret) - scroll;
	return inner.x + math::clamp(local, 0.0f, inner.width);
}

fn float text_field_scroll(
	Rect field,
	TextFieldStyle style,
	RLFont font,
	String text,
	float text_size,
	usz caret,
	float scroll
)
{
	Rect inner = text_field_inner_rect(field, style);
	return text_scroll_to_caret(text_caret_x(font, text, text_size, caret), inner.width, scroll);
}

fn void text_field_draw(
	RLFont font,
	Rect r,
	TextFieldView view,
	float text_size,
	ControlState state,
	TextFieldStyle style,
	RLCamera2D* camera = null
)
{
	RLColor bg = state == ControlState.DISABLED ? theme::current().control_disabled : style.bg;
	rounded_rect(r, style.radius, bg);
	if (style.border_enabled)
	{
		RLColor border = style.border;
		if (state == ControlState.FOCUSED || view.active) border = style.focus_border;
		if (state == ControlState.DISABLED) border = style.border;
		rounded_rect_lines(r, style.radius, 1.0f, border);
	}
	else if (state == ControlState.FOCUSED || view.active)
	{
		focus_ring(r);
	}
	Rect inner         = text_field_inner_rect(r, style);
	RLColor text_color = state == ControlState.DISABLED ? style.placeholder : style.text;
	bool editing       = view.active && state != ControlState.DISABLED;
	float scroll       = view.scroll;
	if (editing)
	{
		scroll = text_field_scroll(r, style, font, view.text, text_size, view.caret, scroll);
	}
	if (view.text.len == 0)
	{
		if (view.placeholder.len > 0)
		{
			text_draw_elided(font, view.placeholder, inner.x, inner.y, text_size, inner.width, style.placeholder);
		}
	}
	else if (editing)
	{
		if (text_selection_has(view.selection))
		{
			usz sel_start = 0;
			usz sel_end   = 0;
			text_selection_bounds(view.selection, &sel_start, &sel_end);
			sel_start = text_utf8_align(view.text, sel_start);
			sel_end = text_utf8_align(view.text, sel_end);
			float x1 = text_caret_x(font, view.text, text_size, sel_start) - scroll;
			float x2 = text_caret_x(font, view.text, text_size, sel_end) - scroll;
			if (x1 < 0.0f) x1 = 0.0f;
			if (x2 > inner.width) x2 = inner.width;
			if (x2 > x1)
			{
				rl::draw_rectangle_rec(
					{ .x = inner.x + x1, .y = inner.y, .width = x2 - x1, .height = inner.height },
					theme::current().editor_selection
				);
			}
		}
		text_draw_in_rect(font, view.text, inner, inner.x - scroll, inner.y, text_size, text_color, camera);
	}
	else
	{
		text_draw_elided(font, view.text, inner.x, inner.y, text_size, inner.width, text_color);
	}
	if (editing)
	{
		float caret_x = text_field_caret_x(r, style, font, view.text, text_size, view.caret, scroll);
		float caret_h = inner.height > 0.0f ? inner.height : text_size;
		rl::draw_rectangle_rec({ .x = caret_x, .y = inner.y, .width = 2.0f, .height = caret_h }, style.caret);
	}
}

fn bool text_field(
	RLFont font,
	Rect r,
	TextFieldView view,
	float text_size,
	Control* control,
	ControlInput input,
	TextFieldStyle style
)
{
	bool clicked = control.update(r, input);
	if (control.hovered && !control.disabled) request_cursor(RLMouseCursor.IBEAM, 4);
	text_field_draw(font, r, view, text_size, control.state, style);
	return clicked;
}