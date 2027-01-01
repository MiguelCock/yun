module yun::ui;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::theme;

struct MenuItemStyle
{
	RLColor normal_fill;
	RLColor hover_fill;
	RLColor pressed_fill;
	RLColor selected_fill;
	RLColor disabled_fill;
	RLColor text;
	RLColor selected_text;
	RLColor disabled_text;
	RLColor focus;
	float radius;
}

fn MenuItemStyle menu_item_style()
{
	Theme* t = theme::current();
	return {
		.normal_fill = { 0, 0, 0, 0 },
		.hover_fill = t.list_hover,
		.pressed_fill = t.control_pressed,
		.selected_fill = t.list_selected,
		.disabled_fill = { 0, 0, 0, 0 },
		.text = theme::ensure_contrast(t.panel_text, t.list_hover, 4.5f),
		.selected_text = theme::ensure_contrast(t.selection_text, t.list_selected, 4.5f),
		.disabled_text = t.panel_disabled,
		.focus = t.focus_ring,
		.radius = row_radius(),
	};
}

fn ControlState menu_item_state(bool selected, bool hovered, bool pressed, bool enabled, bool focused = false)
{
	if (!enabled) return ControlState.DISABLED;
	if (pressed) return ControlState.PRESSED;
	if (hovered) return ControlState.HOVER;
	if (selected) return ControlState.SELECTED;
	if (focused) return ControlState.FOCUSED;
	return ControlState.NORMAL;
}

fn RLColor menu_item_fill(ControlState state, MenuItemStyle style)
{
	switch (state)
	{
		case ControlState.HOVER:
			return style.hover_fill;
		case ControlState.PRESSED:
		case ControlState.DRAG:
			return style.pressed_fill;
		case ControlState.SELECTED:
		case ControlState.TOGGLED:
		case ControlState.FOCUSED:
			return style.selected_fill;
		case ControlState.DISABLED:
			return style.disabled_fill;
		case ControlState.ERROR:
			return style.normal_fill;
		case ControlState.LOADING:
			return style.disabled_fill;
		case ControlState.NORMAL:
			return style.normal_fill;
	}
}

fn RLColor menu_item_text_color(ControlState state, MenuItemStyle style)
{
	if (state == ControlState.DISABLED || state == ControlState.LOADING) return style.disabled_text;
	if (state == ControlState.SELECTED || state == ControlState.TOGGLED || state == ControlState.FOCUSED)
	{
		return style.selected_text;
	}
	return style.text;
}

fn void menu_item_surface(Rect row, ControlState state, MenuItemStyle style, bool focused = false)
{
	RLColor fill = menu_item_fill(state, style);
	if (fill[3] != 0) rounded_rect(row, style.radius, fill);
	if (control_focus_visible(state, focused)) focus_ring(row);
}

fn void menu_item_draw(
	RLFont font,
	Rect row,
	Vec2 label_pos,
	float label_max_width,
	String label,
	float text_size,
	ControlState state,
	MenuItemStyle style,
	bool focused = false
)
{
	menu_item_surface(row, state, style, focused);
	if (label.len == 0 || label_max_width <= 0.0f) return;
	RLColor color = menu_item_text_color(state, style);
	text_draw_elided(font, label, label_pos[0], label_pos[1], text_size, label_max_width, color);
}

fn Rect menu_list_row_rect(Rect panel, int index, float padding_y, float row_height, float inset_x)
{
	float width = panel.width - inset_x * 2.0f;
	if (width < 0.0f) width = 0.0f;
	return {
		.x = panel.x + inset_x,
		.y = panel.y + padding_y + (float)index * row_height,
		.width = width,
		.height = row_height,
	};
}

fn int menu_list_row_at(Rect panel, Vec2 point, float padding_y, float row_height, int count, float inset_x = 0.0f)
{
	if (row_height <= 0.0f || count <= 0) return -1;
	float relative = point[1] - panel.y - padding_y;
	if (relative < 0.0f) return -1;
	int row = (int)(relative / row_height);
	if (row < 0 || row >= count) return -1;
	Rect bounds = menu_list_row_rect(panel, row, padding_y, row_height, inset_x);
	if (!bounds.contains_point_inclusive(point)) return -1;
	return row;
}