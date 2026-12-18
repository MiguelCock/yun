module yun::topbar;

import raylib6::rl;
import std::math;
import yun::commands;
import yun::icons;
import yun::imports;
import yun::input;
import yun::skin;
import yun::theme;
import yun::ui;

const float TOP_BAR_HEIGHT             = 34.0f;
const float VERTICAL_WIDTH             = TOP_BAR_HEIGHT;
const float BUTTON_WIDTH               = 104.0f;
const float ICON_BUTTON_WIDTH          = 34.0f;
const float BUTTON_HEIGHT              = 24.0f;
const float BUTTON_GAP                 = 8.0f;
const float PADDING_X                  = 8.0f;
const float PADDING_Y                  = 5.0f;
const int MAX_BAR_SLOTS                = 16;
const float EXPAND_SECONDS             = 0.15f;
const float ZOOM_BUTTON_WIDTH          = 22.0f;
const float ZOOM_PCT_WIDTH             = 44.0f;
const float ZOOM_CONTROL_GAP           = 2.0f;
const float ZOOM_RIGHT_MARGIN          = 12.0f;
const float ZOOM_PCT_PADDING           = 4.0f;
const float STATUS_GAP                 = 12.0f;
const float BAR_MIN_INSET              = 4.0f;
const int VERTICAL_STATUS_ROWS         = 7;
const float VERTICAL_MIN_PAD_Y         = 1.0f;
const float VERTICAL_MIN_BUTTON_HEIGHT = 12.0f;
const float VERTICAL_MIN_BUTTON_GAP    = 1.0f;
const float VERTICAL_STATUS_GAP        = 4.0f;
const float VERTICAL_MIN_STATUS_GAP    = 1.0f;

enum TopBarPosition : int
{
	TOP,
	BOTTOM,
	LEFT,
	RIGHT,
}

TopBarPosition g_position = TopBarPosition.TOP;

fn void reset()
{
	g_position = TopBarPosition.TOP;
}

fn void set_position(TopBarPosition position)
{
	g_position = position;
}

fn TopBarPosition position()
{
	return g_position;
}

fn TopBarPosition position_from_name(String name)
{
	if (name.compare_to("bottom") == 0) return TopBarPosition.BOTTOM;
	if (name.compare_to("left") == 0) return TopBarPosition.LEFT;
	if (name.compare_to("right") == 0) return TopBarPosition.RIGHT;
	return TopBarPosition.TOP;
}

struct TopBar
{
	int active;
	int selected;
	Rect counter_hit;
	Rect zoom_out_hit;
	Rect zoom_pct_hit;
	Rect zoom_in_hit;
	float zoom_label_width;
	ui::HoldRepeat zoom_repeat;
	float[MAX_BAR_SLOTS] expand;
}

fn bool horizontal_position(TopBarPosition position)
{
	return position == TopBarPosition.TOP || position == TopBarPosition.BOTTOM;
}

fn float status_text_size(TopBarPosition position)
{
	return (float)ui::tpx(horizontal_position(position) ? 16 : 14);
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
	if (limit < 0.0f) limit = 0.0f;
	return math::min(height, limit);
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
	float text_size          = (float)ui::tpx(14);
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
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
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

struct HorizontalStatusInput
{
	Rect bar;
	float left_x;
	float project_width;
	float mode_width;
	float folder_width;
	float selection_width;
	float zoom_label_width;
	float lsp_width;
	float counts_width;
	bool has_project;
	bool has_counts;
}

struct HorizontalStatusLayout
{
	Rect zoom_out;
	Rect zoom_pct;
	Rect zoom_in;
	Rect lsp;
	Rect counts;
	Rect project;
	Rect mode;
	Rect folder;
	Rect selection;
}

fn HorizontalStatusLayout layout_horizontal_status(HorizontalStatusInput input)
{
	HorizontalStatusLayout layout = { };
	if (input.bar.width <= 0.0f || input.bar.height <= 0.0f) return layout;
	float height = row_height_for(input.bar);
	if (height <= 0.0f) return layout;
	float row_y     = input.bar.y + (input.bar.height - height) * 0.5f;
	float gap       = ui::pxf(STATUS_GAP);
	float inset     = ui::pxf(BAR_MIN_INSET);
	float margin    = ui::pxf(ZOOM_RIGHT_MARGIN);
	float bar_left  = input.bar.x;
	float bar_right = input.bar.x + input.bar.width;

	ZoomLayout zoom = layout_zoom_controls(input.bar, input.zoom_label_width);
	layout.zoom_out = zoom.out;
	layout.zoom_pct = zoom.pct;
	layout.zoom_in = zoom.in;
	bool has_zoom     = zoom.out.width > 0.0f || zoom.pct.width > 0.0f || zoom.in.width > 0.0f;
	float right_limit = bar_right - margin;
	if (has_zoom)
	{
		if (zoom.out.width > 0.0f)
		{
			right_limit = zoom.out.x;
		}
		else if (zoom.pct.width > 0.0f)
		{
			right_limit = zoom.pct.x;
		}
		else
		{
			right_limit = zoom.in.x;
		}
	}
	if (right_limit > bar_right - inset) right_limit = bar_right - inset;
	if (right_limit < bar_left + inset) right_limit = bar_left + inset;
	float left_limit = input.left_x;
	if (left_limit < bar_left + inset) left_limit = bar_left + inset;
	if (left_limit > bar_right) left_limit = bar_right;
	float content_right = has_zoom ? right_limit - gap : right_limit;
	float status_width  = content_right - left_limit;
	if (status_width <= 0.0f) return layout;

	bool has_lsp       = input.lsp_width > 0.0f;
	bool has_counts    = input.has_counts && input.counts_width > 0.0f;
	bool has_project   = input.has_project && input.project_width > 0.0f;
	bool has_mode      = input.mode_width > 0.0f;
	bool has_folder    = input.folder_width > 0.0f;
	bool has_selection = input.selection_width > 0.0f;
	bool has_left      = has_project || has_mode || has_folder || has_selection;
	float right_budget = has_left && (has_lsp || has_counts) ? status_width * 0.5f : status_width;
	float counts_w     = 0.0f;
	float lsp_w        = 0.0f;
	if (has_counts) counts_w = math::min(input.counts_width, right_budget);
	if (has_lsp)
	{
		if (counts_w > 0.0f)
		{
			float remaining = right_budget - counts_w;
			if (remaining > gap) lsp_w = math::min(input.lsp_width, remaining - gap);
		}
		else
		{
			lsp_w = math::min(input.lsp_width, right_budget);
		}
	}
	Rect lsp_rect    = { };
	Rect counts_rect = { };
	float cursor     = content_right;
	if (lsp_w > 0.0f)
	{
		lsp_rect = { .x = cursor - lsp_w, .y = row_y, .width = lsp_w, .height = height };
		cursor -= lsp_w;
	}
	if (counts_w > 0.0f)
	{
		float counts_x = lsp_w > 0.0f ? lsp_rect.x - gap - counts_w : cursor - counts_w;
		counts_rect = { .x = counts_x, .y = row_y, .width = counts_w, .height = height };
	}
	if (lsp_rect.x < left_limit) lsp_rect = { };
	if (counts_rect.x < left_limit) counts_rect = { };
	layout.lsp = lsp_rect;
	layout.counts = counts_rect;

	float left_right = right_limit;
	if (counts_rect.width > 0.0f)
	{
		left_right = counts_rect.x - gap;
	}
	else if (lsp_rect.width > 0.0f)
	{
		left_right = lsp_rect.x - gap;
	}
	float left_width = left_right - left_limit;
	if (left_width <= 0.0f) return layout;

	float[4] desired = { 0.0f, 0.0f, 0.0f, 0.0f };
	float[4] weights = { 0.0f, 0.0f, 0.0f, 0.0f };
	bool[4] active   = { false, false, false, false };
	float[4] budget  = { 0.0f, 0.0f, 0.0f, 0.0f };
	int active_count = 0;
	if (has_project)
	{
		desired[0] = input.project_width;
		weights[0] = 4.0f;
		active[0] = true;
		active_count++;
	}
	if (has_mode)
	{
		desired[1] = input.mode_width;
		weights[1] = 2.0f;
		active[1] = true;
		active_count++;
	}
	if (has_folder)
	{
		desired[2] = input.folder_width;
		weights[2] = 3.0f;
		active[2] = true;
		active_count++;
	}
	if (has_selection)
	{
		desired[3] = input.selection_width;
		weights[3] = 2.0f;
		active[3] = true;
		active_count++;
	}
	if (active_count == 0) return layout;
	float space = left_width - gap * (float)(active_count - 1);
	if (space <= 0.0f) return layout;

	bool[4] unresolved = { false, false, false, false };
	for (int i = 0; i < 4; i++) unresolved[i] = active[i];
	float remaining = space;
	for (int guard = 0; guard < 4; guard++)
	{
		float total_weight = 0.0f;
		int pending        = 0;
		for (int i = 0; i < 4; i++)
		{
			if (active[i] && unresolved[i])
			{
				total_weight += weights[i];
				pending++;
			}
		}
		if (pending == 0 || total_weight <= 0.0f || remaining <= 0.0f) break;
		float[4] shares = { 0.0f, 0.0f, 0.0f, 0.0f };
		for (int i = 0; i < 4; i++)
		{
			if (unresolved[i]) shares[i] = remaining * weights[i] / total_weight;
		}
		bool clamped = false;
		for (int i = 0; i < 4; i++)
		{
			if (!unresolved[i]) continue;
			if (desired[i] <= shares[i])
			{
				budget[i] = desired[i];
				remaining -= desired[i];
				if (remaining < 0.0f) remaining = 0.0f;
				unresolved[i] = false;
				clamped = true;
			}
		}
		if (!clamped)
		{
			for (int i = 0; i < 4; i++)
			{
				if (unresolved[i]) budget[i] = remaining * weights[i] / total_weight;
			}
			remaining = 0.0f;
			break;
		}
	}

	float x     = left_limit;
	bool placed = false;
	for (int i = 0; i < 4; i++)
	{
		if (!active[i] || budget[i] <= 0.0f) continue;
		if (placed) x += gap;
		float width = budget[i];
		if (x + width > left_right) width = math::max(0.0f, left_right - x);
		if (width <= 0.0f) break;
		Rect r = { .x = x, .y = row_y, .width = width, .height = height };
		if (i == 0)
		{
			layout.project = r;
		}
		else if (i == 1)
		{
			layout.mode = r;
		}
		else if (i == 2)
		{
			layout.folder = r;
		}
		else
		{
			layout.selection = r;
		}
		x += width;
		placed = true;
	}
	return layout;
}

struct VerticalStatusInput
{
	Rect bar;
	float padding_y;
	float top_y;
	float row_height;
	float project_width;
	float mode_width;
	float folder_width;
	float selection_width;
	float zoom_width;
	float lsp_width;
	float counts_width;
	bool has_project;
	bool has_counts;
}

struct VerticalStatusLayout
{
	Rect project;
	Rect mode;
	Rect folder;
	Rect selection;
	Rect zoom;
	Rect zoom_out;
	Rect zoom_pct;
	Rect zoom_in;
	Rect lsp;
	Rect counts;
}

fn VerticalStatusLayout layout_vertical_status(VerticalStatusInput input)
{
	VerticalStatusLayout layout = { };
	if (input.bar.width <= 0.0f || input.bar.height <= 0.0f || input.row_height <= 0.0f) return layout;
	float pad_x = ui::pxf(PADDING_X);
	float pad_y = input.padding_y > 0.0f ? input.padding_y : ui::pxf(PADDING_Y);
	float x     = input.bar.x + pad_x;
	float width = input.bar.width - pad_x * 2.0f;
	if (width <= 0.0f) return layout;
	float y      = math::max(input.top_y, input.bar.y + pad_y);
	float bottom = input.bar.y + input.bar.height - pad_y;
	if (bottom <= y) return layout;
	float row_height = input.row_height;

	bool has_project = input.has_project && input.project_width > 0.0f;
	if (has_project && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.project = { .x = x, .y = y, .width = width, .height = height };
		y += height;
	}
	if (input.mode_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.mode = { .x = x, .y = y, .width = width, .height = height };
		y += height;
	}
	if (input.folder_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.folder = { .x = x, .y = y, .width = width, .height = height };
		y += height;
	}
	if (input.selection_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.selection = { .x = x, .y = y, .width = width, .height = height };
		y += height;
	}
	if (input.zoom_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.zoom = { .x = x, .y = y, .width = width, .height = height };
		ZoomLayout zoom = layout_zoom_controls_centered(layout.zoom, input.zoom_width);
		layout.zoom_out = zoom.out;
		layout.zoom_pct = zoom.pct;
		layout.zoom_in = zoom.in;
		y += height;
	}
	if (input.lsp_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.lsp = { .x = x, .y = y, .width = width, .height = height };
		y += height;
	}
	if (input.has_counts && input.counts_width > 0.0f && y + row_height <= bottom + 0.001f)
	{
		float height = math::min(row_height, bottom - y);
		if (height < 0.0f) height = 0.0f;
		layout.counts = { .x = x, .y = y, .width = width, .height = height };
	}
	return layout;
}

fn bool contains_screen(RLVector2 screen)
{
	Rect bar = bar_rect();
	return screen[0] >= bar.x && screen[0] <= bar.x + bar.width && screen[1] >= bar.y
		&& screen[1] <= bar.y + bar.height;
}

fn float ease_expand(float t)
{
	t = math::clamp(t, 0.0f, 1.0f);
	return t * t * (3.0f - 2.0f * t);
}

fn float expand_step(float dt, bool reduced_motion)
{
	return reduced_motion ? 1.0f : dt / EXPAND_SECONDS;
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
	return collapsed + (expanded - collapsed) * ease_expand(self.expand[index]);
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

fn void TopBar.update_expansion(&self, RLVector2 mouse, bool focused)
{
	float step = expand_step(rl::get_frame_time(), ui::reduced_motion());
	usz count  = commands::bar_command_count();
	for (usz i = 0; i < count && i < MAX_BAR_SLOTS; i++)
	{
		Rect r = self.button_rect_for(g_position, i, (float)rl::get_screen_width(), (float)rl::get_screen_height());
		if (r.width <= 0.0f)
		{
			self.expand[i] = 0.0f;
			continue;
		}
		bool hovered  = horizontal_position(g_position) && ui::pointer_in(r, mouse);
		bool selected = focused && (int)i == self.selected;
		float target  = (hovered || selected) ? 1.0f : 0.0f;
		if (self.expand[i] < target)
		{
			self.expand[i] += step;
			if (self.expand[i] > target) self.expand[i] = target;
		}
		else if (self.expand[i] > target)
		{
			self.expand[i] -= step;
			if (self.expand[i] < target) self.expand[i] = target;
		}
	}
}

fn int TopBar.hit_button(&self, RLVector2 screen, bool has_project, bool has_buffer)
{
	for (usz i = 0; i < commands::bar_command_count(); i++)
	{
		CommandDef def = commands::bar_command(i);
		if (!commands::command_enabled(def.id, has_project, has_buffer)) continue;
		Rect r = self.button_rect_for(g_position, i, (float)rl::get_screen_width(), (float)rl::get_screen_height());
		if (r.width > 0.0f && screen[0] >= r.x && screen[0] <= r.x + r.width && screen[1] >= r.y
			&& screen[1] <= r.y + r.height) return (int)def.id;
	}
	return -1;
}

fn void TopBar.init(&self)
{
	self.active = -1;
	self.selected = 0;
	self.counter_hit = { };
	self.zoom_out_hit = { };
	self.zoom_pct_hit = { };
	self.zoom_in_hit = { };
	self.zoom_label_width = 0.0f;
	self.zoom_repeat = ui::hold_repeat();
	for (usz i = 0; i < MAX_BAR_SLOTS; i++) self.expand[i] = 0.0f;
}

fn bool button_enabled(usz index, bool has_project, bool has_buffer)
{
	CommandDef def = commands::bar_command(index);
	return commands::command_enabled(def.id, has_project, has_buffer);
}

fn bool TopBar.button_visible_for(&self, TopBarPosition position, usz index, float screen_w, float screen_h)
{
	if (index >= commands::bar_command_count() || index >= MAX_BAR_SLOTS) return false;
	Rect rect = self.button_rect_for(position, index, screen_w, screen_h);
	return rect.width > 0.0f && rect.height > 0.0f;
}

fn bool TopBar.button_selectable_for(
	&self,
	TopBarPosition position,
	usz index,
	bool has_project,
	bool has_buffer,
	float screen_w,
	float screen_h
)
{
	return button_enabled(
		index,
		has_project,
		has_buffer
	) && self.button_visible_for(position, index, screen_w, screen_h);
}

fn void TopBar.clamp_selection_for(&self, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0)
	{
		self.selected = 0;
		return;
	}
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= (int)count) self.selected = (int)count - 1;
	if (self.button_selectable_for(g_position, (usz)self.selected, has_project, has_buffer, screen_w, screen_h))
	{
		return;
	}
	for (usz i = 0; i < count; i++)
	{
		if (self.button_selectable_for(g_position, i, has_project, has_buffer, screen_w, screen_h))
		{
			self.selected = (int)i;
			return;
		}
	}
}

fn void TopBar.clamp_selection(&self, bool has_project, bool has_buffer)
{
	self.clamp_selection_for(has_project, has_buffer, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn void TopBar.move_selection_for(&self, int delta, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0) return;
	int step      = delta > 0 ? 1 : -1;
	int remaining = delta > 0 ? delta : -delta;
	int current   = self.selected;
	for (int i = 0; i < remaining; i++)
	{
		int next   = current;
		bool found = false;
		for (usz j = 0; j < count; j++)
		{
			next += step;
			if (next < 0) next = (int)count - 1;
			if (next >= (int)count) next = 0;
			if (self.button_selectable_for(g_position, (usz)next, has_project, has_buffer, screen_w, screen_h))
			{
				found = true;
				break;
			}
		}
		if (!found) break;
		current = next;
	}
	self.selected = current;
}

fn void TopBar.move_selection(&self, int delta, bool has_project, bool has_buffer)
{
	self.move_selection_for(
		delta,
		has_project,
		has_buffer,
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height()
	);
}

fn int TopBar.activate_for(&self, bool has_project, bool has_buffer, float screen_w, float screen_h)
{
	usz count = commands::bar_command_count();
	if (count == 0) return -1;
	if (self.selected < 0 || self.selected >= (int)count) return -1;
	CommandDef def = commands::bar_command((usz)self.selected);
	if (!commands::command_enabled(def.id, has_project, has_buffer)) return -1;
	if (!self.button_visible_for(g_position, (usz)self.selected, screen_w, screen_h)) return -1;
	return (int)def.id;
}

fn int TopBar.activate(&self, bool has_project, bool has_buffer)
{
	return self.activate_for(has_project, has_buffer, (float)rl::get_screen_width(), (float)rl::get_screen_height());
}

fn int TopBar.zoom_command_at(&self, RLVector2 screen)
{
	if (self.zoom_out_hit.width > 0.0f && self.zoom_out_hit.height > 0.0f && ui::pointer_in(
		self.zoom_out_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_OUT;
	if (self.zoom_in_hit.width > 0.0f && self.zoom_in_hit.height > 0.0f && ui::pointer_in(
		self.zoom_in_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_IN;
	if (self.zoom_pct_hit.width > 0.0f && self.zoom_pct_hit.height > 0.0f && ui::pointer_in(
		self.zoom_pct_hit,
		screen
	)) return (int)commands::CommandId.ZOOM_RESET;
	return -1;
}

fn int TopBar.zoom_update(&self, RLVector2 screen, bool mouse_pressed, bool mouse_down, double now)
{
	if (mouse_pressed)
	{
		int zoom_cmd = self.zoom_command_at(screen);
		if (zoom_cmd >= 0)
		{
			self.zoom_repeat.stop();
			if (zoom_cmd == (int)commands::CommandId.ZOOM_IN)
			{
				self.zoom_repeat.start(1, now);
			}
			else if (zoom_cmd == (int)commands::CommandId.ZOOM_OUT)
			{
				self.zoom_repeat.start(-1, now);
			}
			return zoom_cmd;
		}
		self.zoom_repeat.stop();
		return -1;
	}
	if (self.zoom_repeat.direction == 0) return -1;
	int held = 0;
	if (mouse_down)
	{
		int hovered = self.zoom_command_at(screen);
		if (hovered == (int)commands::CommandId.ZOOM_IN && self.zoom_repeat.direction > 0)
		{
			held = 1;
		}
		else if (hovered == (int)commands::CommandId.ZOOM_OUT && self.zoom_repeat.direction < 0)
		{
			held = -1;
		}
	}
	int dir = self.zoom_repeat.tick(held, now);
	if (dir > 0) return (int)commands::CommandId.ZOOM_IN;
	if (dir < 0) return (int)commands::CommandId.ZOOM_OUT;
	return -1;
}

fn int TopBar.update(&self, RLVector2 screen, bool has_project, bool has_buffer, double now)
{
	if (!contains_screen(screen))
	{
		self.active = -1;
		self.zoom_repeat.stop();
		return -1;
	}

	bool mouse_pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	bool mouse_down    = input::mouse_button_down(rl::RLMouseButton.LEFT);
	int zoom_cmd       = self.zoom_update(screen, mouse_pressed, mouse_down, now);
	if (zoom_cmd >= 0) return zoom_cmd;
	if (mouse_pressed && self.counter_hit.width > 0.0f && screen[0] >= self.counter_hit.x
		&& screen[0] <= self.counter_hit.x + self.counter_hit.width
		&& screen[1] >= self.counter_hit.y
		&& screen[1] <= self.counter_hit.y + self.counter_hit.height)
	{
		return (int)commands::CommandId.PROBLEMS;
	}

	if (mouse_pressed)
	{
		self.active = self.hit_button(screen, has_project, has_buffer);
	}
	if (input::mouse_button_released(rl::RLMouseButton.LEFT))
	{
		int index  = self.hit_button(screen, has_project, has_buffer);
		int active = self.active;
		self.active = -1;
		if (index >= 0 && index == active) return index;
	}
	return -1;
}

fn icons::IconKind icon_for_command(commands::CommandId id)
{
	switch (id)
	{
		case commands::CommandId.NEW_FILE:
			return icons::IconKind.NEW_FILE;
		case commands::CommandId.OPEN:
			return icons::IconKind.OPEN;
		case commands::CommandId.SAVE:
			return icons::IconKind.SAVE;
		case commands::CommandId.TOGGLE_SETTINGS:
			return icons::IconKind.SETTINGS;
		case commands::CommandId.TOGGLE_SCM:
			return icons::IconKind.GIT;
		case commands::CommandId.TOGGLE_CONSOLE:
			return icons::IconKind.CONSOLE;
		case commands::CommandId.TOGGLE_CONNECTIONS:
			return icons::IconKind.CONNECTIONS;
		case commands::CommandId.SEARCH_PROJECT:
		case commands::CommandId.SEARCH_REPLACE_PROJECT:
			return icons::IconKind.SEARCH;
		case commands::CommandId.TOGGLE_ARROWS_OVERLAY:
			return icons::IconKind.ARROWS;
		default:
			return icons::IconKind.SETTINGS;
	}
}

fn RLColor readable_text(
	RLColor foreground,
	RLColor background_a,
	RLColor background_b,
	RLColor background_c,
	float min_ratio
)
{
	Theme* t          = theme::current();
	RLColor theme_ink = theme::best_ink(t.window_bg);
	bool ink_is_light = theme::luminance(theme_ink) > 0.45f;
	RLColor light     = ink_is_light ? theme_ink : theme::best_ink(theme_ink);
	RLColor dark      = ink_is_light ? theme::best_ink(theme_ink) : theme_ink;
	float dark_min = math::min(
		theme::contrast(dark, background_a),
		math::min(theme::contrast(dark, background_b), theme::contrast(dark, background_c))
	);
	float light_min = math::min(
		theme::contrast(light, background_a),
		math::min(theme::contrast(light, background_b), theme::contrast(light, background_c))
	);
	RLColor target = dark_min >= light_min ? dark : light;
	for (int i = 0; i <= 32; i++)
	{
		RLColor candidate = i == 0 ? foreground : theme::mix(foreground, target, (float)i / 32.0f);
		candidate[3] = 255;
		if (theme::contrast(
			candidate,
			background_a
		) >= min_ratio && theme::contrast(
			candidate,
			background_b
		) >= min_ratio && theme::contrast(candidate, background_c) >= min_ratio) return candidate;
	}
	return target;
}

fn ui::ButtonStyle topbar_button_style()
{
	ui::ButtonStyle style = ui::button_style();
	Theme* t              = theme::current();
	style.normal = t.topbar_button;
	style.hover = t.topbar_hover;
	style.pressed = t.control_pressed;
	style.selected = t.panel_selected;
	style.toggled = t.control_toggled;
	style.disabled = t.control_disabled;
	style.text = readable_text(t.topbar_text, style.normal, style.hover, style.pressed, 4.5f);
	style.selected_text = readable_text(t.selection_text, style.selected, style.toggled, style.toggled, 4.5f);
	style.text_disabled = readable_text(t.topbar_disabled, style.disabled, style.normal, style.normal, 3.0f);
	style.border = t.topbar_border;
	return style;
}

fn void draw_topbar_button_chrome(Rect r, ui::ControlState state, ui::ButtonStyle style)
{
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	RLColor fill = ui::button_fill(state, style);
	if (fill[3] != 0) ui::rounded_rect(r, style.radius, fill);
	if (style.border_enabled) ui::rounded_rect_lines(r, style.radius, 1.0f, style.border);
	if (state == ui::ControlState.FOCUSED) ui::focus_ring(r);
}

fn Rect zoom_pct_inner_rect(Rect pct)
{
	float padding = ui::pxf(ZOOM_PCT_PADDING);
	return {
		.x = pct.x + padding,
		.y = pct.y,
		.width = math::max(0.0f, pct.width - padding * 2.0f),
		.height = pct.height,
	};
}

fn RLVector2 centered_text_position(Rect r, RLVector2 measured)
{
	return {
		r.x + (r.width - measured[0]) * 0.5f,
		r.y + (r.height - measured[1]) * 0.5f,
	};
}

fn void draw_text_centered(RLFont font, String text, Rect r, float text_size, RLColor color)
{
	if (text.len == 0 || r.width <= 0.0f || r.height <= 0.0f) return;
	@pool()
	{
		String shown = ui::elide_text(font, text, text_size, r.width);
		if (shown.len == 0) return;
		RLVector2 measured = ui::measure_text_size(font, shown, text_size);
		RLVector2 position = centered_text_position(r, measured);
		ui::text_draw(font, shown, position[0], position[1], text_size, color);
	};
}

fn void topbar_zoom_tooltip(Rect r, RLVector2 mouse, commands::CommandId id)
{
	if (r.width <= 0.0f || r.height <= 0.0f || !ui::pointer_in(r, mouse)) return;
	CommandDef def = commands::command_def(id);
	ui::tooltip_shortcut(def.label, def.shortcut);
}

fn Rect topbar_icon_box(Rect button, TopBarPosition position)
{
	Rect box = icons::icon_box(button, 16);
	if (!horizontal_position(position) && button.height > 0.0f)
	{
		float max_size = math::max(1.0f, button.height - ui::pxf(2.0f));
		if (box.width > max_size)
		{
			box.width = max_size;
			box.height = max_size;
			box.x = button.x + (button.width - max_size) * 0.5f;
			box.y = button.y + (button.height - max_size) * 0.5f;
		}
	}
	return box;
}

fn void draw_zoom_controls(
	Rect out_rect,
	Rect pct_rect,
	Rect in_rect,
	String zoom_text,
	RLFont font,
	float text_size,
	RLVector2 mouse,
	bool mouse_down,
	ui::ButtonStyle style
)
{
	ui::ControlState out_state = out_rect.width > 0.0f && out_rect.height > 0.0f
		? ui::control_state_full(out_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	ui::ControlState pct_state = pct_rect.width > 0.0f && pct_rect.height > 0.0f
		? ui::control_state_full(pct_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	ui::ControlState in_state  = in_rect.width > 0.0f && in_rect.height > 0.0f
		? ui::control_state_full(in_rect, mouse, mouse_down, true, false, false, false)
		: ui::ControlState.NORMAL;
	if (out_rect.width > 0.0f && out_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(out_rect, out_state, style);
		draw_text_centered(font, "-", out_rect, text_size, ui::button_text_color(out_state, style));
		if (ui::pointer_in(out_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(out_rect, mouse, commands::CommandId.ZOOM_OUT);
		}
	}
	if (pct_rect.width > 0.0f && pct_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(pct_rect, pct_state, style);
		Rect inner = zoom_pct_inner_rect(pct_rect);
		draw_text_centered(font, zoom_text, inner, text_size, ui::button_text_color(pct_state, style));
		if (ui::pointer_in(pct_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(pct_rect, mouse, commands::CommandId.ZOOM_RESET);
		}
	}
	if (in_rect.width > 0.0f && in_rect.height > 0.0f)
	{
		draw_topbar_button_chrome(in_rect, in_state, style);
		draw_text_centered(font, "+", in_rect, text_size, ui::button_text_color(in_state, style));
		if (ui::pointer_in(in_rect, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
			topbar_zoom_tooltip(in_rect, mouse, commands::CommandId.ZOOM_IN);
		}
	}
}

fn void TopBar.draw_horizontal_status(
	&self,
	bool has_project,
	String project_name,
	String mode,
	String folder,
	String selection,
	float zoom,
	String lsp_status,
	int errors,
	int warnings,
	RLFont font,
	Rect bar
)
{
	float text_size = (float)ui::tpx(16);
	float left_x    = self.status_start_for(
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height()
	) + ui::pxf(12.0f);
	@pool()
	{
		String zoom_text = string::format(tmem, "%d%%", (int)(zoom * 100.0f));
		String counts    = errors > 0 || warnings > 0 ? string::format(tmem, "E%d W%d", errors, warnings) : "";
		HorizontalStatusInput input = {
			.bar = bar,
			.left_x = left_x,
			.project_width = has_project ? ui::measure_text(font, project_name, text_size) : 0.0f,
			.mode_width = ui::measure_text(font, mode, text_size),
			.folder_width = ui::measure_text(font, folder, text_size),
			.selection_width = ui::measure_text(font, selection, text_size),
			.zoom_label_width = ui::measure_text(font, zoom_text, text_size),
			.lsp_width = ui::measure_text(font, lsp_status, text_size),
			.counts_width = counts.len > 0 ? ui::measure_text(font, counts, text_size) : 0.0f,
			.has_project = has_project,
			.has_counts = counts.len > 0,
		};
		self.zoom_label_width = input.zoom_label_width;
		HorizontalStatusLayout layout = layout_horizontal_status(input);
		self.zoom_out_hit = layout.zoom_out;
		self.zoom_pct_hit = layout.zoom_pct;
		self.zoom_in_hit = layout.zoom_in;
		self.counter_hit = layout.counts;

		ui::ButtonStyle style = topbar_button_style();
		RLVector2 mouse       = rl::get_mouse_position();
		bool mouse_down       = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
		draw_zoom_controls(
			layout.zoom_out,
			layout.zoom_pct,
			layout.zoom_in,
			zoom_text,
			font,
			text_size,
			mouse,
			mouse_down,
			style
		);

		draw_text_centered(font, project_name, layout.project, text_size, theme::current().topbar_name);
		draw_text_centered(font, mode, layout.mode, text_size, theme::current().topbar_name);
		draw_text_centered(font, folder, layout.folder, text_size, theme::current().topbar_disabled);
		draw_text_centered(font, selection, layout.selection, text_size, theme::current().topbar_disabled);
		draw_text_centered(font, lsp_status, layout.lsp, text_size, theme::current().topbar_disabled);
		if (counts.len > 0)
		{
			draw_text_centered(
				font,
				counts,
				layout.counts,
				text_size,
				errors > 0 ? theme::current().topbar_error : theme::current().topbar_warning
			);
		}
	};
}

fn void TopBar.draw_vertical_status(
	&self,
	bool has_project,
	String project_name,
	String mode,
	String folder,
	String selection,
	float zoom,
	String lsp_status,
	int errors,
	int warnings,
	RLFont font,
	Rect bar
)
{
	VerticalGeometry geometry = vertical_geometry_for(bar);
	float text_size           = geometry.text_size;
	RLVector2 mouse           = rl::get_mouse_position();
	bool mouse_down           = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ButtonStyle style     = topbar_button_style();
	@pool()
	{
		String zoom_text = string::format(tmem, "%d%%", (int)(zoom * 100.0f));
		String counts    = errors > 0 || warnings > 0 ? string::format(tmem, "E%d W%d", errors, warnings) : "";
		float zoom_width = ui::measure_text(font, zoom_text, text_size);
		self.zoom_label_width = zoom_width;
		VerticalStatusInput input = {
			.bar = bar,
			.padding_y = geometry.pad_y,
			.top_y = geometry.status_top,
			.row_height = geometry.row_height,
			.project_width = has_project ? ui::measure_text(font, project_name, text_size) : 0.0f,
			.mode_width = ui::measure_text(font, mode, text_size),
			.folder_width = ui::measure_text(font, folder, text_size),
			.selection_width = ui::measure_text(font, selection, text_size),
			.zoom_width = zoom_width,
			.lsp_width = ui::measure_text(font, lsp_status, text_size),
			.counts_width = counts.len > 0 ? ui::measure_text(font, counts, text_size) : 0.0f,
			.has_project = has_project,
			.has_counts = counts.len > 0,
		};
		VerticalStatusLayout layout = layout_vertical_status(input);
		self.counter_hit = layout.counts;
		self.zoom_out_hit = layout.zoom_out;
		self.zoom_pct_hit = layout.zoom_pct;
		self.zoom_in_hit = layout.zoom_in;
		draw_text_centered(font, project_name, layout.project, text_size, theme::current().topbar_name);
		draw_text_centered(font, mode, layout.mode, text_size, theme::current().topbar_name);
		draw_text_centered(font, folder, layout.folder, text_size, theme::current().topbar_disabled);
		draw_text_centered(font, selection, layout.selection, text_size, theme::current().topbar_disabled);
		draw_zoom_controls(
			layout.zoom_out,
			layout.zoom_pct,
			layout.zoom_in,
			zoom_text,
			font,
			text_size,
			mouse,
			mouse_down,
			style
		);
		draw_text_centered(font, lsp_status, layout.lsp, text_size, theme::current().topbar_disabled);
		if (counts.len > 0)
		{
			draw_text_centered(
				font,
				counts,
				layout.counts,
				text_size,
				errors > 0 ? theme::current().topbar_error : theme::current().topbar_warning
			);
		}
	};
}

fn void TopBar.draw(
	&self,
	bool has_project,
	bool has_buffer,
	String project_name,
	String mode,
	String folder,
	String selection,
	float zoom,
	String lsp_status,
	int errors,
	int warnings,
	RLFont font,
	bool focused
)
{
	Rect bar              = bar_rect();
	float screen_w        = (float)rl::get_screen_width();
	float screen_h        = (float)rl::get_screen_height();
	bool horizontal       = horizontal_position(g_position);
	RLColor topbar_fill   = theme::current().topbar_bg;
	RLColor topbar_border = theme::current().topbar_border;
	ui::surface_draw(bar, topbar_fill, 0.0f, skin::SurfaceId.TOPBAR);
	if (g_position == TopBarPosition.TOP)
	{
		rl::draw_line(0, (int)(bar.y + bar.height), (int)screen_w, (int)(bar.y + bar.height), topbar_border);
	}
	else if (g_position == TopBarPosition.BOTTOM)
	{
		rl::draw_line(0, (int)bar.y, (int)screen_w, (int)bar.y, topbar_border);
	}
	else if (g_position == TopBarPosition.LEFT)
	{
		rl::draw_line((int)(bar.x + bar.width), 0, (int)(bar.x + bar.width), (int)screen_h, topbar_border);
	}
	else
	{
		rl::draw_line((int)bar.x, 0, (int)bar.x, (int)screen_h, topbar_border);
	}

	@pool()
	{
		float zoom_size = status_text_size(g_position);
		self.zoom_label_width = ui::measure_text(font, string::format(tmem, "%d%%", (int)(zoom * 100.0f)), zoom_size);
	};
	RLVector2 mouse       = rl::get_mouse_position();
	bool mouse_down       = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ButtonStyle style = topbar_button_style();
	self.update_expansion(mouse, focused);
	for (usz i = 0; i < commands::bar_command_count(); i++)
	{
		CommandDef def = commands::bar_command(i);
		bool enabled   = commands::command_enabled(def.id, has_project, has_buffer);
		Rect r         = self.button_rect_for(g_position, i, screen_w, screen_h);
		if (r.width <= 0.0f) continue;
		bool hovered                  = ui::pointer_in(r, mouse);
		bool arrow_button             = def.id == commands::CommandId.TOGGLE_ARROWS_OVERLAY;
		imports::ArrowMode arrow_mode = arrow_button ? imports::mode() : imports::ArrowMode.OFF;
		bool toggled                  = arrow_button && arrow_mode != imports::ArrowMode.OFF;
		ui::ControlState state        = ui::control_state_full(r, mouse, mouse_down, enabled, false, false, toggled);
		RLColor fill                  = ui::button_fill(state, style);
		draw_topbar_button_chrome(r, state, style);
		if (hovered && enabled) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);

		RLColor arrow_color = arrow_mode == imports::ArrowMode.ALL || arrow_mode == imports::ArrowMode.ALL_ON_TOP
			? theme::current().topbar_warning
			: theme::current().card_focus;
		if (arrow_mode != imports::ArrowMode.OFF)
		{
			arrow_color = theme::ensure_contrast(arrow_color, fill, 3.0f);
		}
		String label           = def.bar_label.len > 0 ? def.bar_label : def.label;
		float button_text_size = (float)ui::tpx(15);
		float icon_size        = icons::icon_size(16);
		float gap              = (float)ui::px(6);
		RLColor color          = ui::button_text_color(state, style);
		if (arrow_button && arrow_mode == imports::ArrowMode.OFF)
		{
			color = style.text_disabled;
		}
		if (arrow_button && arrow_mode != imports::ArrowMode.OFF)
		{
			rl::draw_circle(
				(int)(r.x + r.width - (float)ui::px(6)),
				(int)(r.y + (float)ui::px(6)),
				(float)ui::px(2),
				arrow_color
			);
		}
		float expand = i < MAX_BAR_SLOTS ? ease_expand(self.expand[i]) : 0.0f;
		if (def.icon_only || !horizontal_position(g_position))
		{
			icons::draw(icon_for_command(def.id), topbar_icon_box(r, g_position), color);
			if (hovered) ui::tooltip_shortcut(
				arrow_button ? string::format(tmem, "Connections: %s", imports::mode_name()) : def.label,
				def.shortcut
			);
		}
		else
		{
			RLVector2 size = ui::measure_text_size(font, label, button_text_size);
			float start    = r.x + (r.width - icon_size) * 0.5f;
			if (expand > 0.0f)
			{
				float expanded_start = r.x + (float)ui::px(8);
				start = start + (expanded_start - start) * expand;
			}
			icons::draw(
				icon_for_command(def.id),
				{ .x = start, .y = r.y + (r.height - icon_size) * 0.5f, .width = icon_size, .height = icon_size },
				color
			);
			if (expand > 0.02f)
			{
				float label_x = start + icon_size + gap;
				float max_w   = r.x + r.width - (float)ui::px(8) - label_x;
				if (max_w > 0.0f)
				{
					String shown  = ui::elide_text(font, label, button_text_size, max_w);
					RLColor faded = color;
					faded.a = (char)((float)((int)color.a & 0xFF) * expand);
					ui::text_draw(font, shown, label_x, r.y + (r.height - size[1]) * 0.5f, button_text_size, faded);
				}
			}
			if (hovered) ui::tooltip_shortcut(label, def.shortcut);
		}
	}

	if (focused && self.selected >= 0 && self.selected < (int)commands::bar_command_count() && button_enabled(
		(usz)self.selected,
		has_project,
		has_buffer
	))
	{
		Rect selected_rect = self.button_rect_for(g_position, (usz)self.selected, screen_w, screen_h);
		if (selected_rect.width > 0.0f) ui::focus_ring(selected_rect);
	}

	if (horizontal)
	{
		self.draw_horizontal_status(
			has_project,
			project_name,
			mode,
			folder,
			selection,
			zoom,
			lsp_status,
			errors,
			warnings,
			font,
			bar
		);
	}
	else if (bar.width >= ui::pxf(120.0f))
	{
		self.draw_vertical_status(
			has_project,
			project_name,
			mode,
			folder,
			selection,
			zoom,
			lsp_status,
			errors,
			warnings,
			font,
			bar
		);
	}
	else
	{
		self.counter_hit = { };
		self.zoom_out_hit = { };
		self.zoom_pct_hit = { };
		self.zoom_in_hit = { };
	}
}