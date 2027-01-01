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

fn void md_selection_add_spaces(View* view, List{ui::SelectableTextRun}* runs, int count, ui::SelectableTextStyle style)
{
	int remaining = count;
	while (remaining > 0)
	{
		usz take = (usz)remaining;
		if (take > MD_SELECTION_SPACES.len) take = MD_SELECTION_SPACES.len;
		runs.push({ .text = MD_SELECTION_SPACES[0:take], .style = style });
		remaining -= (int)take;
	}
}

fn void md_selection_flush_line(View* view, List{ui::SelectableTextRun}* runs, float line_y, float line_h)
{
	if (runs.len() == 0) return;
	ui::selectable_text_layout_add_line_at(&view.selection.layout, 0.0f, line_y, line_h, runs.array_view());
	runs.clear();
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
	List{ui::SelectableTextRun} runs;
	runs.init(view.allocator);
	float line_y    = 0.0f;
	float cursor_x  = 0.0f;
	float max_size  = view.layout_font_size > 0.0f ? view.layout_font_size : 1.0f;
	bool have_line  = false;
	float base_size = view.layout_font_size > 0.001f ? view.layout_font_size : 1.0f;
	for (usz i = 0; i < sorted_runs.len; i++)
	{
		MdRun run = sorted_runs[i];
		if (!have_line || run.y != line_y)
		{
			if (have_line)
			{
				float height = view.layout_line_height * (max_size / base_size);
				if (height < 1.0f) height = 1.0f;
				md_selection_flush_line(view, &runs, line_y, height);
			}
			have_line = true;
			line_y = run.y;
			cursor_x = 0.0f;
			max_size = run.size;
		}
		if (run.size > max_size) max_size = run.size;
		float char_w = view.layout_char_width * (run.size / base_size);
		if (char_w <= 0.001f) char_w = view.layout_char_width > 0.001f ? view.layout_char_width : 1.0f;
		float gap = run.x - cursor_x;
		if (gap > char_w * 0.5f)
		{
			int spaces = (int)math::round(gap / char_w);
			if (spaces > 0)
			{
				ui::SelectableTextStyle space_style = {
					.fg = style_color(run.style),
					.size = run.size,
				};
				md_selection_add_spaces(view, &runs, spaces, space_style);
				cursor_x += (float)spaces * char_w;
			}
		}
		ui::SelectableTextStyle style = {
			.fg = style_color(run.style),
			.size = run.size,
			.bold = run.bold,
		};
		runs.push({ .text = run.text, .style = style });
		cursor_x = run.x + (float)ui::text_utf8_count(run.text) * char_w;
	}
	if (have_line)
	{
		float height = view.layout_line_height * (max_size / base_size);
		if (height < 1.0f) height = 1.0f;
		md_selection_flush_line(view, &runs, line_y, height);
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