module yun::ui;

import raylib6::rl;
import std::math;
import yun::theme;

struct ListRowStyle
{
	RLColor normal;
	RLColor hover;
	RLColor pressed;
	RLColor selected;
	RLColor disabled;
	RLColor drag;
	RLColor error;
	RLColor loading;
	RLColor text;
	RLColor text_selected;
	RLColor text_disabled;
	RLColor error_text;
	RLColor loading_text;
	RLColor meta;
	float radius;
	float padding_x;
	float gap;
}

fn ListRowStyle list_row_style()
{
	Theme* t     = theme::current();
	RLColor text = theme::ensure_contrast(t.list_text, t.list_hover, 4.5f);
	text = theme::ensure_contrast(text, t.control_pressed, 4.5f);
	RLColor selected_text = theme::ensure_contrast(t.selection_text, t.list_selected, 4.5f);
	return {
		.normal = theme::with_alpha(t.panel_bg, 0),
		.hover = t.list_hover,
		.pressed = t.control_pressed,
		.selected = t.list_selected,
		.disabled = t.control_disabled,
		.drag = t.control_pressed,
		.error = t.control_bg,
		.loading = t.control_bg,
		.text = text,
		.text_selected = selected_text,
		.text_disabled = t.list_text_disabled,
		.error_text = theme::ensure_contrast(t.diag_error, t.control_bg, 4.5f),
		.loading_text = theme::ensure_contrast(t.panel_dim, t.control_bg, 3.2f),
		.meta = t.panel_dim,
		.radius = row_radius(),
		.padding_x = pxf((float)ROW_PAD_X),
		.gap = pxf((float)ROW_GAP),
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

fn RLColor list_row_text_color(ControlState state, ListRowStyle style)
{
	if (state == ControlState.ERROR) return style.error_text;
	if (state == ControlState.DISABLED) return style.text_disabled;
	if (state == ControlState.LOADING) return style.loading_text;
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED) return style.text_selected;
	return style.text;
}

fn ControlState list_row_state(bool selected, bool hovered, bool pressed, bool enabled)
{
	return control_state_from(
		{
			.hovered = hovered,
			.pressed = pressed,
			.selected = selected,
			.disabled = !enabled,
		}
	);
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
	ListRowStyle style,
	bool focused = false
)
{
	RLColor fill = list_row_fill(state, style);
	if (fill[3] != 0) row(r, fill);
	if (state == ControlState.ERROR)
	{
		rounded_rect_lines(r, style.radius, BORDER_HAIRLINE, style.error_text);
	}
	if (control_focus_visible(state, focused)) focus_ring(r);
	@pool()
	{
		Rect inner   = rect_inset(r, style.padding_x, 0.0f);
		float meta_w = 0.0f;
		if (meta.len > 0)
		{
			String shown_meta = elide_text(font, meta, text_size, inner.width * 0.4f);
			if (shown_meta.len > 0)
			{
				RLVector2 measured_meta = measure_text_ex(font, shown_meta.zstr_tcopy(), text_size, 0.0f);
				meta_w = measured_meta[0];
				RLColor meta_color = state == ControlState.SELECTED || state == ControlState.TOGGLED
					? style.text_selected
					: (state == ControlState.DISABLED ? style.text_disabled : style.meta);
				text_draw_ex(
					font,
					shown_meta.zstr_tcopy(),
					{ inner.x + inner.width - meta_w, r.y + (r.height - measured_meta[1]) * 0.5f },
					text_size,
					0.0f,
					meta_color
				);
			}
		}
		float label_max = inner.width - (meta_w > 0.0f ? meta_w + style.gap : 0.0f);
		String shown    = elide_text(font, label, text_size, label_max);
		if (shown.len > 0)
		{
			RLVector2 measured = measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
			text_draw_ex(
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
	list_row_draw(font, r, label, meta, text_size, control.state, style, control.focused);
	return clicked;
}