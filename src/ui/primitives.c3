module yun::ui;

import raylib6::rl;
import std::math;
import yun::input;
import yun::render;
import yun::style;
import yun::theme;

const int SPACE_2       = 2;
const int SPACE_4       = 4;
const int SPACE_6       = 6;
const int SPACE_8       = 8;
const int SPACE_10      = 10;
const int SPACE_12      = 12;
const int SPACE_16      = 16;
const int PANEL_PAD     = SPACE_10;
const int CONTROL_PAD_X = SPACE_8;
const int CONTROL_PAD_Y = SPACE_4;
const int ROW_PAD_X     = SPACE_8;
const int ROW_GAP       = SPACE_8;
const int HEADER_PAD_X  = SPACE_10;

const int TYPE_MICRO   = 10;
const int TYPE_CAPTION = 11;
const int TYPE_SMALL   = 12;
const int TYPE_BODY    = 13;
const int TYPE_LABEL   = 14;
const int TYPE_TITLE   = 16;
const int TYPE_HEADING = 18;

const float BORDER_HAIRLINE       = 1.0f;
const float BORDER_STRONG         = 1.5f;
const float FOCUS_RING_WIDTH      = 1.0f;
const float FOCUS_RING_HALO_WIDTH = 2.0f;

const int ICON_CHEVRON = 10;
const int ICON_INLINE  = 14;
const int ICON_BODY    = 16;
const int ICON_ACTION  = 18;

fn float type_micro()
{
	return (float)tpx(TYPE_MICRO);
}

fn float type_caption()
{
	return (float)tpx(TYPE_CAPTION);
}

fn float type_small()
{
	return (float)tpx(TYPE_SMALL);
}

fn float type_body()
{
	return (float)tpx(TYPE_BODY);
}

fn float type_label()
{
	return (float)tpx(TYPE_LABEL);
}

fn float type_title()
{
	return (float)tpx(TYPE_TITLE);
}

fn float type_heading()
{
	return (float)tpx(TYPE_HEADING);
}

fn float roundness_for(Rect r, float radius)
{
	float max = math::min(r.width, r.height) * 0.5f;
	if (max <= 0.0f || radius <= 0.0f) return 0.0f;
	return math::clamp(radius / max, 0.0f, 1.0f);
}

fn void rounded_rect(Rect r, float radius, RLColor color)
{
	if (render::render_workspace_recording())
	{
		if (radius <= 0.0f)
		{
			render::render_workspace_rect(r, color);
			return;
		}
		render::render_workspace_rounded_rect_ex(r, radius, ROUNDED_SEGMENTS, color);
		return;
	}
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_rec(r, color);
		return;
	}
	rl::draw_rectangle_rounded(r, roundness_for(r, radius), ROUNDED_SEGMENTS, color);
}

fn void rounded_rect_lines(Rect r, float radius, float thickness, RLColor color)
{
	if (render::render_workspace_recording())
	{
		if (radius <= 0.0f)
		{
			render::render_workspace_rect_lines(r, thickness, color);
			return;
		}
		render::render_workspace_rounded_rect_lines_ex(r, radius, thickness, ROUNDED_SEGMENTS, color);
		return;
	}
	if (radius <= 0.0f)
	{
		rl::draw_rectangle_lines_ex(r, thickness, color);
		return;
	}
	rl::draw_rectangle_rounded_lines_ex(r, roundness_for(r, radius), ROUNDED_SEGMENTS, thickness, color);
}

fn float style_radius(float profile_radius)
{
	float user = math::clamp(g_corner_radius, 0.0f, 16.0f);
	if (user <= 0.0f) return 0.0f;
	float adjusted = profile_radius + (user - 6.0f);
	if (adjusted < 0.0f) adjusted = 0.0f;
	return pxf(adjusted);
}

fn float row_radius()
{
	return style_radius(style::geometry().row_radius);
}

fn float style_panel_radius()
{
	return style_radius(style::geometry().panel_radius);
}

fn float style_card_radius()
{
	return style_radius(style::geometry().card_radius);
}

fn RLColor style_editor_text()
{
	return theme::current().editor_text;
}

fn RLColor style_editor_placeholder()
{
	return theme::current().editor_placeholder;
}

fn RLColor style_editor_ghost()
{
	return theme::current().editor_ghost;
}

fn RLColor style_editor_caret()
{
	return theme::current().editor_caret;
}

fn RLColor style_editor_gutter_bg()
{
	return theme::current().editor_gutter_bg;
}

fn RLColor style_editor_gutter_text()
{
	return theme::current().editor_gutter_text;
}

fn RLColor style_editor_current_line()
{
	return theme::current().editor_current_line;
}

fn RLColor style_editor_selection()
{
	return theme::current().editor_selection;
}

fn RLColor style_editor_scrollbar()
{
	return theme::current().editor_scrollbar;
}

fn RLColor style_editor_diag_error()
{
	return theme::current().diag_error;
}

fn RLColor style_editor_diag_warning()
{
	return theme::current().diag_warning;
}

fn void rounded_top(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		if (render::render_workspace_recording())
		{
			render::render_workspace_rect(r, color);
			return;
		}
		rl::draw_rectangle_rec(r, color);
		return;
	}
	if (render::render_workspace_recording())
	{
		render::render_workspace_rect(
			{ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height },
			color
		);
		render::render_workspace_rect({ .x = r.x, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
		render::render_workspace_rect(
			{ .x = r.x + r.width - rad, .y = r.y + rad, .width = rad, .height = r.height - rad },
			color
		);
		render::render_workspace_circle_sector(
			{ r.x + rad, r.y + rad },
			rad,
			math::PI,
			math::PI * 2.0f,
			ROUNDED_SEGMENTS,
			color
		);
		render::render_workspace_circle_sector(
			{ r.x + r.width - rad, r.y + rad },
			rad,
			math::PI,
			math::PI * 2.0f,
			ROUNDED_SEGMENTS,
			color
		);
		return;
	}
	rl::draw_rectangle_rec({ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height }, color);
	rl::draw_rectangle_rec({ .x = r.x, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_rectangle_rec({ .x = r.x + r.width - rad, .y = r.y + rad, .width = rad, .height = r.height - rad }, color);
	rl::draw_circle_sector({ r.x + rad, r.y + rad }, rad, 180.0f, 360.0f, ROUNDED_SEGMENTS, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + rad }, rad, 180.0f, 360.0f, ROUNDED_SEGMENTS, color);
}

fn void rounded_bottom(Rect r, float radius, RLColor color)
{
	float rad = math::min(radius, math::min(r.width * 0.5f, r.height));
	if (rad <= 0.5f)
	{
		if (render::render_workspace_recording())
		{
			render::render_workspace_rect(r, color);
			return;
		}
		rl::draw_rectangle_rec(r, color);
		return;
	}
	if (render::render_workspace_recording())
	{
		render::render_workspace_rect(
			{ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height },
			color
		);
		render::render_workspace_rect({ .x = r.x, .y = r.y, .width = rad, .height = r.height - rad }, color);
		render::render_workspace_rect(
			{ .x = r.x + r.width - rad, .y = r.y, .width = rad, .height = r.height - rad },
			color
		);
		render::render_workspace_circle_sector(
			{ r.x + rad, r.y + r.height - rad },
			rad,
			0.0f,
			math::PI,
			ROUNDED_SEGMENTS,
			color
		);
		render::render_workspace_circle_sector(
			{ r.x + r.width - rad, r.y + r.height - rad },
			rad,
			0.0f,
			math::PI,
			ROUNDED_SEGMENTS,
			color
		);
		return;
	}
	rl::draw_rectangle_rec({ .x = r.x + rad, .y = r.y, .width = r.width - rad * 2.0f, .height = r.height }, color);
	rl::draw_rectangle_rec({ .x = r.x, .y = r.y, .width = rad, .height = r.height - rad }, color);
	rl::draw_rectangle_rec({ .x = r.x + r.width - rad, .y = r.y, .width = rad, .height = r.height - rad }, color);
	rl::draw_circle_sector({ r.x + rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, ROUNDED_SEGMENTS, color);
	rl::draw_circle_sector({ r.x + r.width - rad, r.y + r.height - rad }, rad, 0.0f, 180.0f, ROUNDED_SEGMENTS, color);
}
const float SCROLLBAR_MIN_THUMB = 24.0f;

fn Rect scrollbar_thumb(Rect track, float content, float view, float scroll, bool horizontal)
{
	if (content <= view || content <= 0.0f || view <= 0.0f) return track;
	float track_len = horizontal ? track.width : track.height;
	if (track_len <= 0.0f) return track;
	float thumb_len = track_len * (view / content);
	float min_len   = pxf(SCROLLBAR_MIN_THUMB);
	thumb_len = math::min(math::max(thumb_len, min_len), track_len);
	float max_scroll = content - view;
	float t          = max_scroll > 0.0f ? scroll / max_scroll : 0.0f;
	t = math::clamp(t, 0.0f, 1.0f);
	if (horizontal)
	{
		return {
			.x = track.x + t * (track.width - thumb_len),
			.y = track.y,
			.width = thumb_len,
			.height = track.height,
		};
	}
	return {
		.x = track.x,
		.y = track.y + t * (track.height - thumb_len),
		.width = track.width,
		.height = thumb_len,
	};
}

fn void draw_scrollbar(
	Rect track,
	float content,
	float view,
	float scroll,
	bool horizontal,
	RLColor track_color,
	RLColor thumb_color,
	RLColor hover_color
)
{
	if (content <= view || content <= 0.0f || view <= 0.0f) return;
	float radius = math::min(row_radius(), math::min(track.width, track.height) * 0.5f);
	rounded_rect(track, radius, track_color);
	Rect thumb   = scrollbar_thumb(track, content, view, scroll, horizontal);
	bool hovered = pointer_in(track, input::mouse_position());
	rounded_rect(thumb, radius, hovered ? hover_color : thumb_color);
}
fn void empty_state_styled(RLFont font, Rect area, String title, String hint, RLColor title_color, RLColor hint_color)
{
	float title_size = type_title();
	float hint_size  = type_body();
	float gap        = pxf((float)SPACE_6);
	float height     = title_size + (hint.len > 0 ? gap + hint_size : 0.0f);
	float y          = area.y + (area.height - height) * 0.5f;
	@pool()
	{
		ZString title_z = title.zstr_tcopy();
		float title_w   = ui::measure_text_ex(font, title_z, title_size, 0.0f)[0];
		ui::text_draw_ex(font, title_z, { area.x + (area.width - title_w) * 0.5f, y }, title_size, 0.0f, title_color);
		if (hint.len > 0)
		{
			ZString hint_z = hint.zstr_tcopy();
			float hint_w   = ui::measure_text_ex(font, hint_z, hint_size, 0.0f)[0];
			ui::text_draw_ex(
				font,
				hint_z,
				{ area.x + (area.width - hint_w) * 0.5f, y + title_size + gap },
				hint_size,
				0.0f,
				hint_color
			);
		}
	};
}

fn void empty_state(RLFont font, Rect area, String title, String hint)
{
	Theme* t = theme::current();
	empty_state_styled(font, area, title, hint, t.panel_dim, t.panel_disabled);
}

fn void loading_state(RLFont font, Rect area, String label)
{
	empty_state(font, area, label, "");
}

fn void separator_h(Rect r)
{
	rounded_rect(r, 0.0f, theme::current().separator);
}

fn void separator_v(Rect r)
{
	rounded_rect(r, 0.0f, theme::current().separator);
}