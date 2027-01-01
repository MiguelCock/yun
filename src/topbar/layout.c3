module yun::topbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::ui;

fn bool horizontal_position(TopBarPosition position)
{
	return position == TopBarPosition.TOP || position == TopBarPosition.BOTTOM;
}

fn float status_text_size(TopBarPosition position)
{
	return horizontal_position(position) ? ui::type_title() : ui::type_label();
}

fn float thickness_for(TopBarPosition position)
{
	return ui::pxf(horizontal_position(position) ? TOP_BAR_HEIGHT : VERTICAL_WIDTH);
}

fn Rect bar_rect_for(TopBarPosition position, float screen_w, float screen_h)
{
	float thickness = thickness_for(position);
	if (position == TopBarPosition.TOP) return { .x = 0.0f, .y = 0.0f, .width = screen_w, .height = thickness };
	if (position == TopBarPosition.BOTTOM)
	{
		return { .x = 0.0f, .y = screen_h - thickness, .width = screen_w, .height = thickness };
	}
	if (position == TopBarPosition.LEFT) return { .x = 0.0f, .y = 0.0f, .width = thickness, .height = screen_h };
	return { .x = screen_w - thickness, .y = 0.0f, .width = thickness, .height = screen_h };
}

fn Rect bar_rect()
{
	return bar_rect_for(g_position, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn Rect content_rect_for(TopBarPosition position, float screen_w, float screen_h)
{
	Rect bar = bar_rect_for(position, screen_w, screen_h);
	if (position == TopBarPosition.TOP) return {
		.x = 0.0f,
		.y = bar.height,
		.width = screen_w,
		.height = math::max(0.0f, screen_h - bar.height)
	};
	if (position == TopBarPosition.BOTTOM) return {
		.x = 0.0f,
		.y = 0.0f,
		.width = screen_w,
		.height = math::max(0.0f, screen_h - bar.height)
	};
	if (position == TopBarPosition.LEFT) return {
		.x = bar.width,
		.y = 0.0f,
		.width = math::max(0.0f, screen_w - bar.width),
		.height = screen_h
	};
	return { .x = 0.0f, .y = 0.0f, .width = math::max(0.0f, screen_w - bar.width), .height = screen_h };
}

fn Rect content_rect()
{
	return content_rect_for(g_position, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn float zoom_pct_width_for(float label_width)
{
	float minimum = ui::pxf(ZOOM_PCT_WIDTH);
	float needed  = label_width + ui::pxf(ZOOM_PCT_PADDING) * 2.0f;
	return math::max(minimum, needed);
}

struct ZoomLayout
{
	Rect out;
	Rect pct;
	Rect in;
}

fn float row_height_for(Rect bar)
{
	float height = ui::pxf(BUTTON_HEIGHT);
	float limit  = bar.height - ui::pxf(BAR_MIN_INSET) * 2.0f;
	return math::max(0.0f, math::min(height, limit));
}

fn ZoomLayout layout_zoom_controls(Rect bar, float zoom_label_width)
{
	ZoomLayout layout = { };
	if (bar.width <= 0.0f || bar.height <= 0.0f) return layout;
	float height = row_height_for(bar);
	if (height <= 0.0f) return layout;
	float icon_w    = ui::pxf(ZOOM_BUTTON_WIDTH);
	float pct_w     = zoom_pct_width_for(zoom_label_width);
	float gap       = ui::pxf(ZOOM_CONTROL_GAP);
	float inset     = ui::pxf(BAR_MIN_INSET);
	float margin    = ui::pxf(ZOOM_RIGHT_MARGIN);
	float bar_left  = bar.x;
	float bar_right = bar.x + bar.width;
	float y         = bar.y + (bar.height - height) * 0.5f;
	float group     = icon_w * 2.0f + pct_w + gap * 2.0f;
	float left      = bar_right - margin - group;
	if (left < bar_left + inset || group > bar.width - inset * 2.0f)
	{
		float max_right = bar_right - inset;
		if (group <= max_right - (bar_left + inset))
		{
			left = max_right - group;
		}
		else
		{
			float pair = icon_w * 2.0f + gap;
			if (pair <= bar.width - inset * 2.0f)
			{
				float pair_left = bar_right - margin - pair;
				if (pair_left < bar_left + inset) pair_left = bar_left + inset;
				layout.out = { .x = pair_left, .y = y, .width = icon_w, .height = height };
				layout.in = { .x = pair_left + icon_w + gap, .y = y, .width = icon_w, .height = height };
				return layout;
			}
			if (icon_w <= bar.width - inset * 2.0f)
			{
				layout.in = { .x = bar_right - inset - icon_w, .y = y, .width = icon_w, .height = height };
			}
			return layout;
		}
	}
	layout.out = { .x = left, .y = y, .width = icon_w, .height = height };
	layout.pct = { .x = layout.out.x + icon_w + gap, .y = y, .width = pct_w, .height = height };
	layout.in = { .x = layout.pct.x + pct_w + gap, .y = y, .width = icon_w, .height = height };
	return layout;
}

fn ZoomLayout layout_zoom_controls_centered(Rect row, float zoom_label_width)
{
	ZoomLayout layout = { };
	if (row.width <= 0.0f || row.height <= 0.0f) return layout;
	float icon_w = ui::pxf(ZOOM_BUTTON_WIDTH);
	float pct_w  = zoom_pct_width_for(zoom_label_width);
	float gap    = ui::pxf(ZOOM_CONTROL_GAP);
	float group  = icon_w * 2.0f + pct_w + gap * 2.0f;
	if (group <= row.width + 0.001f)
	{
		float left = row.x + (row.width - group) * 0.5f;
		layout.out = { .x = left, .y = row.y, .width = icon_w, .height = row.height };
		layout.pct = { .x = left + icon_w + gap, .y = row.y, .width = pct_w, .height = row.height };
		layout.in = { .x = layout.pct.x + pct_w + gap, .y = row.y, .width = icon_w, .height = row.height };
		return layout;
	}
	float pair = icon_w * 2.0f + gap;
	if (pair <= row.width + 0.001f)
	{
		float left = row.x + (row.width - pair) * 0.5f;
		layout.out = { .x = left, .y = row.y, .width = icon_w, .height = row.height };
		layout.in = { .x = left + icon_w + gap, .y = row.y, .width = icon_w, .height = row.height };
		return layout;
	}
	if (icon_w <= row.width + 0.001f)
	{
		float left = row.x + (row.width - icon_w) * 0.5f;
		layout.in = { .x = left, .y = row.y, .width = icon_w, .height = row.height };
	}
	return layout;
}

struct VerticalGeometry
{
	float pad_x;
	float pad_y;
	float button_height;
	float button_gap;
	float status_top;
	float row_height;
	float text_size;
}

fn VerticalGeometry vertical_geometry_for(Rect bar)
{
	VerticalGeometry geometry = { };
	if (bar.width <= 0.0f) return geometry;
	usz count = commands::bar_command_count();
	if (count > MAX_BAR_SLOTS) count = MAX_BAR_SLOTS;
	float n                  = (float)count;
	float text_size          = ui::type_label();
	float pad_y_desired      = ui::pxf(PADDING_Y);
	float pad_y_min          = ui::pxf(VERTICAL_MIN_PAD_Y);
	float button_h_desired   = ui::pxf(BUTTON_HEIGHT);
	float button_h_min       = ui::pxf(VERTICAL_MIN_BUTTON_HEIGHT);
	float gap_desired        = ui::pxf(BUTTON_GAP);
	float gap_min            = ui::pxf(VERTICAL_MIN_BUTTON_GAP);
	float status_gap_desired = ui::pxf(VERTICAL_STATUS_GAP);
	float status_gap_min     = ui::pxf(VERTICAL_MIN_STATUS_GAP);
	float row_desired        = text_size + ui::pxf(6.0f);
	float row_min            = text_size;
	float desired            = pad_y_desired * 2.0f + n * (button_h_desired + gap_desired) + status_gap_desired
		+ (float)VERTICAL_STATUS_ROWS * row_desired;
	float minimum            = pad_y_min * 2.0f + n * (button_h_min + gap_min) + status_gap_min
		+ (float)VERTICAL_STATUS_ROWS * row_min;
	float t                  = 1.0f;
	if (bar.height > 0.0f && desired > bar.height)
	{
		if (bar.height <= minimum || desired <= minimum)
		{
			t = 0.0f;
		}
		else
		{
			t = (bar.height - minimum) / (desired - minimum);
		}
	}
	t = math::clamp(t, 0.0f, 1.0f);
	geometry.pad_x = ui::pxf(PADDING_X);
	geometry.pad_y = pad_y_min + (pad_y_desired - pad_y_min) * t;
	geometry.button_height = button_h_min + (button_h_desired - button_h_min) * t;
	geometry.button_gap = gap_min + (gap_desired - gap_min) * t;
	float status_gap = status_gap_min + (status_gap_desired - status_gap_min) * t;
	geometry.row_height = row_min + (row_desired - row_min) * t;
	geometry.text_size = text_size;
	geometry.status_top = bar.y + geometry.pad_y + n * (geometry.button_height + geometry.button_gap) + status_gap;
	return geometry;
}

fn bool contains_screen(RLVector2 screen)
{
	return ui::pointer_in(bar_rect(), screen);
}

fn Rect topbar_action_backdrop(Rect button, TopBarPosition position)
{
	if (button.width <= 0.0f || button.height <= 0.0f) return { };
	if (!horizontal_position(position)) return button;
	float cell_w = math::min(button.width, ui::pxf(ICON_BUTTON_WIDTH));
	float size   = math::min(button.height, cell_w);
	float cx     = button.x + cell_w * 0.5f;
	float cy     = button.y + button.height * 0.5f;
	return { .x = cx - size * 0.5f, .y = cy - size * 0.5f, .width = size, .height = size };
}

fn float topbar_action_backdrop_radius(Rect backdrop)
{
	return math::min(backdrop.width, backdrop.height) * 0.5f;
}

struct TopBarActiveDot
{
	RLVector2 center;
	float radius;
}

fn float topbar_active_dot_radius()
{
	return ui::pxf(2.0f);
}

fn float topbar_point_distance(RLVector2 a, RLVector2 b)
{
	float dx = a[0] - b[0];
	float dy = a[1] - b[1];
	return math::sqrt(dx * dx + dy * dy);
}

fn TopBarActiveDot topbar_active_dot_geometry(Rect button, TopBarPosition position, Rect backdrop)
{
	TopBarActiveDot dot = { };
	if (button.width <= 0.0f || button.height <= 0.0f || backdrop.width <= 0.0f) return dot;
	float radius = topbar_active_dot_radius();
	dot.radius = radius;
	if (!horizontal_position(position))
	{
		dot.center = {
			button.x + button.width + ui::pxf(5.0f),
			button.y + ui::pxf(4.0f),
		};
		return dot;
	}
	float margin     = ui::pxf(0.5f);
	float ring_outer = topbar_action_backdrop_radius(backdrop) + 3.0f;
	float clearance  = ring_outer + radius + margin;
	float cell_w     = math::min(button.width, ui::pxf(ICON_BUTTON_WIDTH));
	RLVector2 center = { backdrop.x + backdrop.width * 0.5f, backdrop.y + backdrop.height * 0.5f };
	RLVector2 corner = { button.x + cell_w - ui::pxf(2.0f), button.y + ui::pxf(2.0f) };
	RLVector2 gap_far = {
		button.x + button.width + ui::pxf(BUTTON_GAP) - radius - margin,
		button.y + ui::pxf(2.0f),
	};
	if (topbar_point_distance(corner, center) >= clearance)
	{
		dot.center = corner;
		return dot;
	}
	dot.center = gap_far;
	return dot;
}

struct HorizontalButtonLayout
{
	Rect[MAX_BAR_SLOTS] rects;
	usz count;
}

fn float TopBar.button_desired_width(&self, TopBarPosition position, usz index)
{
	CommandDef def  = commands::bar_command(index);
	float collapsed = ui::pxf(ICON_BUTTON_WIDTH);
	if (def.icon_only || !horizontal_position(position) || index >= MAX_BAR_SLOTS) return collapsed;
	float expanded = ui::pxf(BUTTON_WIDTH);
	float t        = math::clamp(self.expand[index], 0.0f, 1.0f);
	return collapsed + (expanded - collapsed) * t;
}

fn HorizontalButtonLayout TopBar.horizontal_button_layout(
	&self,
	TopBarPosition position,
	float screen_w,
	float screen_h
)
{
	HorizontalButtonLayout layout = { };
	usz total                     = commands::bar_command_count();
	if (total > MAX_BAR_SLOTS) total = MAX_BAR_SLOTS;
	if (total == 0) return layout;
	Rect bar        = bar_rect_for(position, screen_w, screen_h);
	float left      = bar.x + ui::pxf(PADDING_X);
	float top       = bar.y + ui::pxf(PADDING_Y);
	float gap       = ui::pxf(BUTTON_GAP);
	float height    = ui::pxf(BUTTON_HEIGHT);
	float collapsed = ui::pxf(ICON_BUTTON_WIDTH);
	float[16] desired = { 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f,
		0.0f };
	for (usz i = 0; i < total; i++) desired[i] = self.button_desired_width(position, i);

	float x = left;
	if (screen_w <= 0.0f || bar.width <= 0.0f)
	{
		layout.count = total;
		for (usz i = 0; i < total; i++)
		{
			layout.rects[i] = { .x = x, .y = top, .width = desired[i], .height = height };
			x += desired[i] + gap;
		}
		return layout;
	}

	ZoomLayout zoom = layout_zoom_controls(bar, self.zoom_label_width);
	float limit     = bar.x + bar.width - ui::pxf(ZOOM_RIGHT_MARGIN);
	if (zoom.out.width > 0.0f)
	{
		limit = zoom.out.x;
	}
	else if (zoom.pct.width > 0.0f)
	{
		limit = zoom.pct.x;
	}
	else if (zoom.in.width > 0.0f)
	{
		limit = zoom.in.x;
	}
	limit -= gap;
	if (limit < left) limit = left;
	float available = limit - left;
	float total_min = collapsed * (float)total + gap * (float)(total - 1);
	float[16] widths = { 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f, 0.0f,
		0.0f };
	if (total_min <= available)
	{
		float total_extra = 0.0f;
		for (usz i = 0; i < total; i++) total_extra += desired[i] - collapsed;
		float scale = 1.0f;
		if (total_extra > 0.0f && total_min + total_extra > available)
		{
			scale = math::max(0.0f, (available - total_min) / total_extra);
		}
		for (usz i = 0; i < total; i++) widths[i] = collapsed + (desired[i] - collapsed) * scale;
	}
	else
	{
		float compact       = ui::pxf(ZOOM_BUTTON_WIDTH);
		float total_compact = compact * (float)total + gap * (float)(total - 1);
		if (total_compact <= available)
		{
			for (usz i = 0; i < total; i++) widths[i] = compact;
		}
		else
		{
			usz visible = 0;
			float probe = left;
			for (usz i = 0; i < total; i++)
			{
				if (probe + compact > limit + 0.001f) break;
				widths[i] = compact;
				probe += compact + gap;
				visible++;
			}
			layout.count = visible;
			for (usz i = 0; i < visible; i++)
			{
				layout.rects[i] = { .x = x, .y = top, .width = widths[i], .height = height };
				x += widths[i] + gap;
			}
			return layout;
		}
	}
	layout.count = total;
	for (usz i = 0; i < total; i++)
	{
		layout.rects[i] = { .x = x, .y = top, .width = widths[i], .height = height };
		x += widths[i] + gap;
	}
	return layout;
}

fn Rect TopBar.button_rect_for(&self, TopBarPosition position, usz index, float screen_w, float screen_h)
{
	Rect bar = bar_rect_for(position, screen_w, screen_h);
	if (!horizontal_position(position))
	{
		if (index >= commands::bar_command_count() || index >= MAX_BAR_SLOTS) return { };
		VerticalGeometry geometry = vertical_geometry_for(bar);
		if (geometry.button_height <= 0.0f || bar.width <= geometry.pad_x * 2.0f) return { };
		float y = bar.y + geometry.pad_y + (float)index * (geometry.button_height + geometry.button_gap);
		if (bar.height > 0.0f && y + geometry.button_height > bar.y + bar.height + 0.001f) return { };
		return {
			.x = bar.x + geometry.pad_x,
			.y = y,
			.width = bar.width - geometry.pad_x * 2.0f,
			.height = geometry.button_height,
		};
	}
	HorizontalButtonLayout layout = self.horizontal_button_layout(position, screen_w, screen_h);
	if (index >= layout.count) return { };
	return layout.rects[index];
}

fn Rect TopBar.button_rect(&self, usz index)
{
	return self.button_rect_for(g_position, index, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn void TopBar.zoom_rects(&self, Rect bar, Rect* out, Rect* pct, Rect* in)
{
	ZoomLayout zoom = layout_zoom_controls(bar, 0.0f);
	*out = zoom.out;
	*pct = zoom.pct;
	*in = zoom.in;
}

fn float TopBar.status_start_for(&self, float screen_w, float screen_h)
{
	HorizontalButtonLayout layout = self.horizontal_button_layout(g_position, screen_w, screen_h);
	Rect bar                      = bar_rect_for(g_position, screen_w, screen_h);
	if (layout.count == 0) return bar.x + ui::pxf(PADDING_X);
	Rect last = layout.rects[layout.count - 1];
	return last.x + last.width + ui::pxf(BUTTON_GAP) * 2.0f;
}

fn float TopBar.status_start(&self)
{
	return self.status_start_for((float)rl::get_screen_width(), (float)rl::get_screen_height());
}