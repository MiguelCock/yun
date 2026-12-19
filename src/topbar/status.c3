module yun::topbar;

import raylib6::rl;
import std::math;
import yun::theme;
import yun::ui;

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