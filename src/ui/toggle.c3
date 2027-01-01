module yun::ui;

import raylib6::rl;
import std::math;
import yun::style;
import yun::theme;


struct ToggleStyle
{
	RLColor track_off;
	RLColor track_on;
	RLColor track_disabled;
	RLColor thumb;
	RLColor thumb_disabled;
	RLColor border;
	RLColor error;
	bool border_enabled;
}

fn ToggleStyle toggle_style()
{
	Theme* t                      = theme::current();
	style::StyleGeometry geometry = style::geometry();
	return {
		.track_off = t.control_bg,
		.track_on = theme::ensure_contrast(t.control_selected, t.panel_bg, 2.0f),
		.track_disabled = t.control_disabled,
		.thumb = theme::ensure_contrast(t.control_text, t.control_selected, 4.5f),
		.thumb_disabled = t.control_text_disabled,
		.border = t.control_border,
		.error = t.diag_error,
		.border_enabled = geometry.control_border,
	};
}

fn Rect toggle_track_rect(Rect bounds)
{
	float height = math::min(bounds.height, pxf(18.0f));
	float width  = math::min(bounds.width, pxf(34.0f));
	return rect_centered_in(bounds, width, height);
}

fn void toggle_draw(Rect bounds, bool toggled, ComponentState state, ToggleStyle style)
{
	Rect track = toggle_track_rect(bounds);
	if (track.width <= 0.0f || track.height <= 0.0f) return;
	RLColor track_color = state.disabled
		? style.track_disabled
		: (state.state == ControlState.ERROR ? style.track_off : (toggled ? style.track_on : style.track_off));
	rounded_rect(track, track.height * 0.5f, track_color);
	if (state.error)
	{
		rounded_rect_lines(track, track.height * 0.5f, 1.0f, style.error);
	}
	else if (style.border_enabled)
	{
		rounded_rect_lines(track, track.height * 0.5f, 1.0f, style.border);
	}
	float pad      = pxf(2.0f);
	float radius   = math::max(1.0f, track.height * 0.5f - pad);
	float center_y = track.y + track.height * 0.5f;
	float center_x = toggled ? track.x + track.width - pad - radius : track.x + pad + radius;
	rl::draw_circle_v({ center_x, center_y }, radius, state.disabled ? style.thumb_disabled : style.thumb);
	if (state.focused && !state.disabled) focus_ring(track);
}

fn bool toggle_interact(WidgetId id, Rect bounds, bool* toggled, ComponentOptions options)
{
	ComponentState state = component_update(id, bounds, options);
	if (!state.activated || toggled == null) return false;
	*toggled = !*toggled;
	return true;
}