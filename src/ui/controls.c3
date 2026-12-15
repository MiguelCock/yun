module yun::ui;

import raylib6::rl;
import std::math;
import yun::skin;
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

struct ButtonStyle
{
	RLColor normal;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
	RLColor toggled;
	RLColor disabled;
	RLColor text;
	RLColor text_disabled;
	RLColor border;
	bool border_enabled;
	float radius;
	float padding_x;
}

fn ButtonStyle button_style()
{
	Theme* t = theme::current();
	ButtonStyle style = {
		.normal = t.control_bg,
		.hover = t.control_hover,
		.pressed = t.control_pressed,
		.selected = t.control_selected,
		.toggled = t.control_toggled,
		.disabled = t.control_disabled,
		.text = t.control_text,
		.text_disabled = t.control_text_disabled,
		.border = t.control_border,
		.border_enabled = false,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
	};
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			style.border_enabled = true;
			style.normal = theme::mix(style.normal, t.card_paper_title, 0.18f);
		case skin::StyleProfile.GLASS:
			style.border_enabled = true;
			style.normal = theme::with_alpha(style.normal, 175);
			style.hover = theme::with_alpha(style.hover, 205);
			break;
		case skin::StyleProfile.BLUEPRINT:
			style.border_enabled = true;
			style.normal = theme::mix(style.normal, t.card_focus, 0.06f);
			break;
		case skin::StyleProfile.CLAY:
			style.border_enabled = true;
			style.border = theme::with_alpha(t.card_text, 55);
			style.normal = theme::mix(style.normal, t.card_title, 0.35f);
			style.hover = theme::mix(style.hover, t.card_title, 0.35f);
			break;
		case skin::StyleProfile.TERMINAL:
			style.border_enabled = true;
			style.border = { 64, 170, 98, 200 };
			style.normal = theme::mix(style.normal, t.window_bg, 0.55f);
			style.hover = theme::mix(style.hover, t.window_bg, 0.40f);
			style.text = { 132, 236, 164, 255 };
			style.text_disabled = { 52, 110, 72, 255 };
			break;
		case skin::StyleProfile.MINIMAL:
			break;
	}
	return style;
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
	return control_text(state, style.text, style.text_disabled);
}

fn void button_draw(RLFont font, Rect r, String label, float text_size, ControlState state, ButtonStyle style)
{
	RLColor fill = button_fill(state, style);
	if (fill[3] != 0) rounded_rect(r, style.radius, fill);
	if (style.border_enabled) rounded_rect_lines(r, style.radius, 1.0f, style.border);
	if (state == ControlState.FOCUSED) focus_ring(r);
	@pool()
	{
		String shown = elide_text(font, label, text_size, r.width - style.padding_x * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = rl::measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			rl::draw_text_ex(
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
	if (enabled && pointer_in(r, rl::get_mouse_position()))
	{
		request_cursor(RLMouseCursor.POINTING_HAND, 5);
	}
}

struct TextFieldStyle
{
	RLColor bg;
	RLColor border;
	RLColor focus_border;
	RLColor text;
	RLColor placeholder;
	RLColor caret;
	float radius;
	float padding_x;
	float padding_y;
}

fn TextFieldStyle text_field_style()
{
	Theme* t = theme::current();
	TextFieldStyle style = {
		.bg = t.control_bg,
		.border = t.control_border,
		.focus_border = t.focus_ring,
		.text = t.control_text,
		.placeholder = t.panel_dim,
		.caret = t.panel_caret,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
		.padding_y = pxf(4.0f),
	};
	switch (skin::style_profile())
	{
		case skin::StyleProfile.PAPER:
			style.bg = theme::mix(style.bg, t.card_paper_body, 0.22f);
		case skin::StyleProfile.GLASS:
			style.bg = theme::with_alpha(style.bg, 165);
		case skin::StyleProfile.BLUEPRINT:
			style.border = theme::mix(style.border, t.card_focus, 0.25f);
		case skin::StyleProfile.CLAY:
			style.bg = theme::mix(t.card_body, t.card_title, 0.30f);
			style.border = theme::with_alpha(t.card_text, 60);
			style.focus_border = t.card_focus;
			break;
		case skin::StyleProfile.TERMINAL:
			style.bg = { 8, 22, 13, 255 };
			style.border = { 64, 170, 98, 200 };
			style.focus_border = { 132, 248, 164, 255 };
			style.text = { 132, 248, 164, 255 };
			style.placeholder = { 54, 124, 76, 255 };
			style.caret = { 180, 255, 198, 255 };
			break;
		case skin::StyleProfile.MINIMAL:
			break;
	}
	return style;
}

struct TextFieldView
{
	String text;
	String placeholder;
	usz caret;
	float scroll;
	bool active;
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
	TextFieldStyle style
)
{
	RLColor bg = state == ControlState.DISABLED ? theme::current().control_disabled : style.bg;
	rounded_rect(r, style.radius, bg);
	RLColor border = style.border;
	if (state == ControlState.FOCUSED || view.active) border = style.focus_border;
	if (state == ControlState.DISABLED) border = style.border;
	rounded_rect_lines(r, style.radius, 1.0f, border);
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
		text_draw_in_rect(font, view.text, inner, inner.x - scroll, inner.y, text_size, text_color);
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

struct ListRowStyle
{
	RLColor normal;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
	RLColor disabled;
	RLColor text;
	RLColor text_selected;
	RLColor text_disabled;
	RLColor meta;
	float radius;
	float padding_x;
	float gap;
}

fn ListRowStyle list_row_style()
{
	Theme* t = theme::current();
	return {
		.normal = theme::with_alpha(t.panel_bg, 0),
		.hover = t.list_hover,
		.pressed = t.control_pressed,
		.selected = t.list_selected,
		.disabled = t.control_disabled,
		.text = t.list_text,
		.text_selected = t.control_text,
		.text_disabled = t.list_text_disabled,
		.meta = t.panel_dim,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
		.gap = pxf(8.0f),
	};
}

fn RLColor list_row_fill(ControlState state, ListRowStyle style)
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
		case ControlState.NORMAL:
		case ControlState.FOCUSED:
			return style.normal;
	}
}

fn RLColor list_row_text_color(ControlState state, ListRowStyle style)
{
	if (state == ControlState.DISABLED) return style.text_disabled;
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED) return style.text_selected;
	return style.text;
}

struct ListRowLeadingLayout
{
	Rect leading;
	Rect label;
}

fn ListRowLeadingLayout list_row_leading_layout(
	Rect row,
	float leading_x,
	float leading_y,
	float leading_size,
	float label_x,
	float gap,
	bool has_leading
)
{
	float leading_left = row.x + leading_x;
	Rect leading = {
		.x = leading_left,
		.y = row.y + leading_y,
		.width = has_leading ? leading_size : 0.0f,
		.height = leading_size,
	};
	float label_left = row.x + label_x;
	if (has_leading) label_left += leading_size + gap;
	Rect label = {
		.x = label_left,
		.y = row.y + leading_y,
		.width = math::max(0.0f, row.x + row.width - label_left),
		.height = leading_size,
	};
	return { .leading = leading, .label = label };
}

fn void list_row_draw(
	RLFont font,
	Rect r,
	String label,
	String meta,
	float text_size,
	ControlState state,
	ListRowStyle style
)
{
	RLColor fill = list_row_fill(state, style);
	if (fill[3] != 0) row(r, fill);
	if (state == ControlState.FOCUSED) focus_ring(r);
	@pool()
	{
		Rect inner   = rect_inset(r, style.padding_x, 0.0f);
		float meta_w = 0.0f;
		if (meta.len > 0)
		{
			String shown_meta = elide_text(font, meta, text_size, inner.width * 0.4f);
			if (shown_meta.len > 0)
			{
				RLVector2 measured_meta = rl::measure_text_ex(font, shown_meta.zstr_tcopy(), text_size, 0.0f);
				meta_w = measured_meta[0];
				rl::draw_text_ex(
					font,
					shown_meta.zstr_tcopy(),
					{ inner.x + inner.width - meta_w, r.y + (r.height - measured_meta[1]) * 0.5f },
					text_size,
					0.0f,
					style.meta
				);
			}
		}
		float label_max = inner.width - (meta_w > 0.0f ? meta_w + style.gap : 0.0f);
		String shown    = elide_text(font, label, text_size, label_max);
		if (shown.len > 0)
		{
			RLVector2 measured = rl::measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			rl::draw_text_ex(
				font,
				shown.zstr_tcopy(),
				{ inner.x, r.y + (r.height - measured[1]) * 0.5f },
				text_size,
				0.0f,
				list_row_text_color(state, style)
			);
		}
	};
}

fn bool list_row(
	RLFont font,
	Rect r,
	String label,
	String meta,
	float text_size,
	Control* control,
	ControlInput input,
	ListRowStyle style
)
{
	bool clicked = control.update(r, input);
	if (control.hovered && !control.disabled) request_cursor(RLMouseCursor.POINTING_HAND, 5);
	list_row_draw(font, r, label, meta, text_size, control.state, style);
	return clicked;
}

struct ChipStyle
{
	RLColor bg;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
	RLColor disabled;
	RLColor text;
	RLColor text_disabled;
	RLColor border;
	bool border_enabled;
	float radius;
	float padding_x;
}

fn ChipStyle chip_style()
{
	Theme* t = theme::current();
	ChipStyle style = {
		.bg = t.chip_bg,
		.hover = t.control_hover,
		.pressed = t.control_pressed,
		.selected = t.control_selected,
		.disabled = t.control_disabled,
		.text = t.control_text,
		.text_disabled = t.control_text_disabled,
		.border = t.control_border,
		.border_enabled = false,
		.radius = row_radius(),
		.padding_x = pxf(8.0f),
	};
	skin::StyleProfile profile = skin::style_profile();
	if (profile == skin::StyleProfile.PAPER || profile == skin::StyleProfile.BLUEPRINT
		|| profile == skin::StyleProfile.CLAY
		|| profile == skin::StyleProfile.TERMINAL)
	{
		style.border_enabled = true;
	}
	return style;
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
		case ControlState.NORMAL:
		case ControlState.FOCUSED:
			return style.bg;
	}
}

fn float chip_width(RLFont font, String label, float text_size, ChipStyle style)
{
	return measure_text(font, label, text_size) + style.padding_x * 2.0f;
}

fn void chip_draw(RLFont font, Rect r, String label, float text_size, ControlState state, ChipStyle style)
{
	RLColor fill = chip_fill(state, style);
	if (fill[3] != 0) rounded_rect(r, style.radius, fill);
	if (style.border_enabled) rounded_rect_lines(r, style.radius, 1.0f, style.border);
	if (state == ControlState.FOCUSED) focus_ring(r);
	RLColor color = control_text(state, style.text, style.text_disabled);
	@pool()
	{
		String shown = elide_text(font, label, text_size, r.width - style.padding_x * 2.0f);
		if (shown.len > 0)
		{
			RLVector2 measured = rl::measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			rl::draw_text_ex(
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
	chip_draw(font, r, label, text_size, control.state, style);
	return clicked;
}