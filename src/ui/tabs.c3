module yun::ui;

import raylib6::rl;
import std::math;
import yun::theme;

fn ComponentStyle tab_style()
{
	ComponentStyle style = component_style();
	Theme* t             = theme::current();
	style.normal = theme::with_alpha(t.panel_bg, 0);
	style.hover = t.list_hover;
	style.pressed = t.control_pressed;
	style.selected = t.list_selected;
	style.toggled = t.control_toggled;
	style.text = theme::ensure_contrast(t.list_text, t.list_hover, 4.5f);
	style.selected_text = theme::ensure_contrast(t.selection_text, t.list_selected, 4.5f);
	style.text_disabled = t.list_text_disabled;
	style.radius = row_radius();
	style.padding_x = pxf(8.0f);
	return style;
}

fn Rect tab_rect(Rect bounds, int index, int count, float gap)
{
	return stack_equal_slot(bounds, StackAxis.ROW, gap, index, count);
}

fn ComponentState tab_update(WidgetId id, Rect r, ComponentOptions options)
{
	return component_update(id, r, options);
}

fn void tab_surface(Rect r, ComponentState state, ComponentStyle style)
{
	component_surface(r, state, style);
}

fn void tab_draw(RLFont font, Rect r, String label, float text_size, ComponentState state, ComponentStyle style)
{
	component_surface(r, state, style);
	if (label.len == 0) return;
	RLColor color = component_text_color(state.state, style);
	@pool()
	{
		String shown = elide_text(font, label, text_size, math::max(0.0f, r.width - style.padding_x * 2.0f));
		if (shown.len == 0) return;
		RLVector2 measured = measure_text_ex(font, shown.zstr_tcopy(), text_size, 0.0f);
		text_draw_ex(
			font,
			shown.zstr_tcopy(),
			{ r.x + (r.width - measured[0]) * 0.5f, r.y + (r.height - measured[1]) * 0.5f },
			text_size,
			0.0f,
			color
		);
	};
}