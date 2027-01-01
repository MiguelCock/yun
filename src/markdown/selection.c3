module yun::markdown;

import std::collections::list;
import std::math;
import std::math::geometry;
import std::sort;
import yun::theme;
import yun::ui;

const String MD_SELECTION_SPACES = "                                                                ";

struct MdSelectionMetricsCtx
{
	float char_width;
	float font_size;
}

struct MdViewSelection
{
	ui::SelectableTextLayout layout;
	ui::SelectableTextState state;
	MdSelectionMetricsCtx metrics_ctx;
	bool layout_ready;
	bool focused;
	bool pointer_down;
	bool pointer_moved;
	bool click_to_editor;
	float press_x;
	float press_y;
	usz press_offset;
}

fn float md_selection_measure(void* ctx, String text, float size, bool bold)
{
	(void)bold;
	MdSelectionMetricsCtx* metrics = (MdSelectionMetricsCtx*)ctx;
	float base_size                = metrics.font_size > 0.001f ? metrics.font_size : 1.0f;
	float scale                    = size > 0.0f ? size / base_size : 1.0f;
	return (float)ui::text_utf8_count(text) * metrics.char_width * scale;
}

fn int md_selection_run_cmp(MdRun a, MdRun b)
{
	if (a.y < b.y) return -1;
	if (a.y > b.y) return 1;
	if (a.x < b.x) return -1;
	if (a.x > b.x) return 1;
	return 0;
}

fn void view_selection_reset(View* view)
{
	if (!view) return;
	if (view.selection.layout_ready)
	{
		ui::selectable_text_layout_destroy(&view.selection.layout);
		view.selection.layout_ready = false;
	}
	ui::selectable_text_state_clear(&view.selection.state);
	view.selection.focused = false;
	view.selection.pointer_down = false;
	view.selection.pointer_moved = false;
	view.selection.click_to_editor = false;
	view.selection.press_x = 0.0f;
	view.selection.press_y = 0.0f;
	view.selection.press_offset = 0;
}

fn void md_selection_push_spaces(
	List{ui::SelectableTextPositionedRun}* runs,
	int spaces,
	float x,
	float width,
	ui::SelectableTextStyle style
)
{
	if (spaces <= 0) return;
	float remaining_width = width;
	int remaining         = spaces;
	float cursor          = x;
	while (remaining > 0)
	{
		usz take = (usz)remaining;
		if (take > MD_SELECTION_SPACES.len) take = MD_SELECTION_SPACES.len;
		float w = remaining == (int)take ? remaining_width : width * (float)take / (float)spaces;
		if (w < 0.0f) w = 0.0f;
		runs.push(
			{
				.text = MD_SELECTION_SPACES[0:take],
				.style = style,
				.x = cursor,
				.width = w,
			}
		);
		cursor += w;
		remaining_width -= w;
		remaining -= (int)take;
	}
}

fn void view_selection_build(View* view)
{
	if (!view || view.selection.layout_ready) return;
	MdLayout* layout = view.layout;
	if (!layout) return;
	view.selection.metrics_ctx = {
		.char_width = view.layout_char_width,
		.font_size = view.layout_font_size > 0.001f ? view.layout_font_size : 1.0f,
	};
	ui::selectable_text_layout_init(
		&view.selection.layout,
		view.allocator,
		{
			.ctx = &view.selection.metrics_ctx,
			.measure = &md_selection_measure,
		},
		1000000.0f,
		view.layout_font_size,
		1.0f,
		0.0f,
		false
	);
	view.selection.layout_ready = true;
	List{MdRun} sorted;
	sorted.init(view.allocator);
	for (sz i = 0; i < layout.runs.len(); i++) sorted.push(layout.runs.get(i));
	MdRun[] sorted_runs = sorted.array_view();
	if (sorted_runs.len > 1) sort::quicksort(sorted_runs, &md_selection_run_cmp);
	List{ui::SelectableTextPositionedRun} runs;
	runs.init(view.allocator);
	float base_size = view.layout_font_size > 0.001f ? view.layout_font_size : 1.0f;
	usz i           = 0;
	while (i < sorted_runs.len)
	{
		float line_y = sorted_runs[i].y;
		usz j        = i + 1;
		while (j < sorted_runs.len && sorted_runs[j].y == line_y) j++;
		float max_size   = sorted_runs[i].size;
		bool have_prev   = false;
		MdRun prev       = { };
		float prev_x     = 0.0f;
		float prev_width = 0.0f;
		float prev_end   = 0.0f;
		usz prev_index   = 0;
		for (usz k = i; k < j; k++)
		{
			MdRun run = sorted_runs[k];
			if (run.size > max_size) max_size = run.size;
			float char_w = view.layout_char_width * (run.size / base_size);
			if (char_w <= 0.001f) char_w = view.layout_char_width > 0.001f ? view.layout_char_width : 1.0f;
			ui::SelectableTextStyle style = {
				.fg = style_color(run.style),
				.size = run.size,
				.bold = run.bold,
			};
			ui::SelectableTextStyle space_style = {
				.fg = style_color(run.style),
				.size = run.size,
			};
			float measured = (float)ui::text_utf8_count(run.text) * char_w;
			if (!have_prev)
			{
				if (run.x > char_w * 0.5f)
				{
					int spaces = (int)math::round(run.x / char_w);
					if (spaces > 0) md_selection_push_spaces(&runs, spaces, 0.0f, run.x, space_style);
				}
			}
			else if (prev.list_marker && run.x >= prev_x)
			{
				float gap        = run.x - prev_end;
				bool added_space = false;
				if (gap > 0.0f)
				{
					int spaces = (int)math::round(gap / char_w);
					if (spaces > 0)
					{
						md_selection_push_spaces(&runs, spaces, prev_end, gap, space_style);
						added_space = true;
					}
				}
				else
				{
					float trimmed = math::max(0.0f, run.x - prev_x);
					if (trimmed < prev_width)
					{
						runs.get_ref((sz)prev_index).width = trimmed;
						prev_width = trimmed;
						prev_end = prev_x + trimmed;
					}
				}
				if (!added_space)
				{
					ui::SelectableTextStyle marker_space_style = {
						.fg = style_color(prev.style),
						.size = prev.size,
					};
					md_selection_push_spaces(&runs, 1, run.x, 0.0f, marker_space_style);
					prev_end = run.x;
				}
			}
			else
			{
				float gap = run.x - prev_end;
				if (gap > 0.0f)
				{
					int spaces = (int)math::round(gap / char_w);
					if (spaces > 0) md_selection_push_spaces(&runs, spaces, prev_end, gap, space_style);
				}
				else if (gap < 0.0f && run.x > prev_x)
				{
					float trimmed = math::max(0.0f, run.x - prev_x);
					if (trimmed < prev_width)
					{
						runs.get_ref((sz)prev_index).width = trimmed;
						prev_width = trimmed;
						prev_end = prev_x + trimmed;
					}
				}
			}
			runs.push({ .text = run.text, .style = style, .x = run.x, .width = measured });
			prev_index = (usz)runs.len() - 1;
			prev = run;
			prev_x = run.x;
			prev_width = measured;
			prev_end = run.x + measured;
			have_prev = true;
		}
		if (runs.len() > 0)
		{
			float height = view.layout_line_height * (max_size / base_size);
			if (height < 1.0f) height = 1.0f;
			ui::selectable_text_layout_add_line_positioned_at(
				&view.selection.layout,
				line_y,
				height,
				runs.array_view()
			);
			runs.clear();
		}
		i = j;
	}
	runs.free();
	sorted.free();
	if (layout.height > view.selection.layout.height) view.selection.layout.height = layout.height;
}

fn bool view_selection_has(View* view)
{
	if (!view || !view.selection.layout_ready) return false;
	return ui::selectable_text_state_has_selection(&view.selection.state, &view.selection.layout);
}

fn void view_selection_clear(View* view)
{
	if (!view) return;
	ui::selectable_text_state_clear_selection(&view.selection.state);
	view.selection.focused = false;
	view.selection.pointer_down = false;
	view.selection.pointer_moved = false;
	view.selection.click_to_editor = false;
}

fn void view_selection_select_all(View* view)
{
	if (!view) return;
	view_selection_build(view);
	if (!view.selection.layout_ready) return;
	ui::selectable_text_state_select_all(&view.selection.state, &view.selection.layout);
	view.selection.focused = view_selection_has(view);
}

fn String view_selection_text(View* view, Allocator allocator)
{
	if (!view || !view.selection.layout_ready) return "";
	return ui::selectable_text_copy_selection(&view.selection.layout, &view.selection.state, allocator);
}

fn usz view_selection_offset_at(View* view, float x, float y)
{
	if (!view) return 0;
	view_selection_build(view);
	if (!view.selection.layout_ready) return 0;
	return ui::selectable_text_offset_at(&view.selection.layout, x, y);
}

fn bool view_selection_pointer_active(View* view)
{
	return view != null && view.selection.pointer_down;
}

fn bool view_selection_pointer_begin(View* view, float x, float y, int click_count, bool shift)
{
	if (!view) return false;
	view_selection_build(view);
	if (!view.selection.layout_ready) return false;
	usz offset = ui::selectable_text_offset_at(&view.selection.layout, x, y);
	view.selection.pointer_down = false;
	view.selection.pointer_moved = false;
	view.selection.click_to_editor = false;
	view.selection.press_x = x;
	view.selection.press_y = y;
	view.selection.press_offset = offset;
	if (click_count >= 3)
	{
		ui::selectable_text_state_select_line(&view.selection.state, &view.selection.layout, offset);
		view.selection.focused = view_selection_has(view);
		return true;
	}
	if (click_count == 2)
	{
		ui::selectable_text_state_select_word(&view.selection.state, &view.selection.layout, offset);
		view.selection.focused = view_selection_has(view);
		return true;
	}
	if (shift)
	{
		usz anchor = ui::text_selection_has(view.selection.state.selection)
			? view.selection.state.selection.anchor
			: view.selection.state.selection.focus;
		ui::text_selection_set(
			&view.selection.state.selection,
			view.selection.layout.buffer.str_view(),
			anchor,
			offset
		);
		view.selection.state.has_preferred_x = false;
		view.selection.focused = view_selection_has(view);
		return true;
	}
	ui::selectable_text_state_set(&view.selection.state, &view.selection.layout, offset, offset);
	view.selection.focused = false;
	view.selection.pointer_down = true;
	view.selection.click_to_editor = true;
	return false;
}

fn bool view_selection_pointer_drag(View* view, float x, float y, float threshold)
{
	if (!view || !view.selection.pointer_down || !view.selection.layout_ready) return false;
	if (!view.selection.pointer_moved)
	{
		float dx = x - view.selection.press_x;
		float dy = y - view.selection.press_y;
		if (dx * dx + dy * dy < threshold * threshold) return false;
		view.selection.pointer_moved = true;
		view.selection.click_to_editor = false;
	}
	usz offset = ui::selectable_text_offset_at(&view.selection.layout, x, y);
	ui::text_selection_set(
		&view.selection.state.selection,
		view.selection.layout.buffer.str_view(),
		view.selection.press_offset,
		offset
	);
	view.selection.state.has_preferred_x = false;
	view.selection.focused = view_selection_has(view);
	return true;
}

fn bool view_selection_click_to_editor_pending(View* view)
{
	return view != null && view.selection.pointer_down && view.selection.click_to_editor;
}

fn bool view_selection_pointer_release(View* view, float x, float y, float threshold)
{
	if (!view || !view.selection.pointer_down) return false;
	if (!view.selection.pointer_moved) view_selection_pointer_drag(view, x, y, threshold);
	bool moved = view.selection.pointer_moved;
	view.selection.pointer_down = false;
	view.selection.pointer_moved = false;
	view.selection.click_to_editor = false;
	if (!moved)
	{
		ui::selectable_text_state_clear_selection(&view.selection.state);
		view.selection.focused = false;
	}
	return moved;
}

fn ui::SelectableTextKeyResult view_selection_handle_keyboard(View* view)
{
	ui::SelectableTextKeyResult result = { };
	if (!view) return result;
	view_selection_build(view);
	if (!view.selection.layout_ready) return result;
	result = ui::selectable_text_handle_keyboard(&view.selection.state, &view.selection.layout, true, true);
	if (result.handled) view.selection.focused = view_selection_has(view);
	return result;
}

fn void view_selection_draw(View* view, Rect area, float scroll)
{
	if (!view || !view.selection.layout_ready || !view_selection_has(view)) return;
	ui::selectable_text_draw_selection(
		&view.selection.layout,
		&view.selection.state,
		area,
		scroll,
		area,
		theme::current().editor_selection
	);
}