module yun::ui;

import raylib6::rl;
import std::math;

fn ComponentState icon_button_update(WidgetId id, Rect r, ComponentOptions options)
{
	return component_update(id, r, options);
}

fn Rect icon_button_icon_rect(Rect r, float size)
{
	float actual = math::min(size, math::min(r.width, r.height));
	return rect_centered_in(r, actual, actual);
}

fn void icon_button_surface(Rect r, ComponentState state, ButtonStyle style)
{
	button_surface(r, state.state, style);
	if (state.error) rounded_rect_lines(r, style.radius, 1.0f, style.error_text);
	if (state.focused && state.state != ControlState.FOCUSED && state.state != ControlState.DISABLED)
	{
		focus_ring(r);
	}
}

fn void icon_button_draw_glyph(
	RLFont font,
	Rect r,
	String glyph,
	float text_size,
	ComponentState state,
	ButtonStyle style
)
{
	icon_button_surface(r, state, style);
	if (glyph.len == 0) return;
	RLColor color = button_text_color(state.state, style);
	@pool()
	{
		String shown = elide_text(font, glyph, text_size, math::max(0.0f, r.width - style.padding_x * 2.0f));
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

fn RLColor icon_button_icon_color(ComponentState state, ButtonStyle style)
{
	return button_text_color(state.state, style);
}