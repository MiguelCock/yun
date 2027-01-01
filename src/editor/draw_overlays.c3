module yun::editor;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::lsp;
import yun::render;
import yun::text;
import yun::theme;

fn float placeholder_bar_width(int line_index, float max_width, float char_width)
{
	if (char_width <= 0.0f) return max_width;
	int columns = (int)(max_width / char_width);
	if (columns <= 1) return max_width;
	int[5] pattern = { 32, 20, 28, 12, 24 };
	int target     = pattern[line_index % 5];
	if (target > columns) target = columns;
	return (float)target * char_width;
}

fn void draw_placeholder(Rect area, EditorMetrics metrics, RLCamera2D camera, RLColor color)
{
	if (metrics.line_height <= 0.0f) return;
	int lines = (int)(area.height / metrics.line_height);
	int x0    = (int)area.x;
	int h     = (int)(metrics.line_height * 0.5f);
	List{RenderQuad} quads;
	quads.init(tmem);
	defer quads.free();
	for (int i = 0; i < lines; i++)
	{
		float y     = area.y + (float)i * metrics.line_height + metrics.line_height * 0.25f;
		float width = placeholder_bar_width(i, area.width, metrics.char_width);
		float y0    = (float)(int)y;
		float y1    = (float)((int)y + h);
		float x1    = (float)(x0 + (int)width);
		float fx0   = (float)x0;
		RenderQuad quad;
		quad.positions[0] = { fx0, y0 };
		quad.positions[1] = { fx0, y1 };
		quad.positions[2] = { x1, y1 };
		quad.positions[3] = { x1, y0 };
		for (int c = 0; c < 4; c++) quad.colors[c] = color;
		quads.push(quad);
	}
	render::render_workspace_quads(quads.array_view());
}

fn void draw_matches(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz[] starts,
	usz count,
	usz query_len,
	usz current,
	lsp::InlayHint[] hints,
	RLColor normal,
	RLColor selected,
	FoldSet* folds = null
)
{
	if (count == 0 || query_len == 0 || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	usz line_count     = table.line_count();
	usz visible        = folds ? folds.visible_count(line_count) : line_count;
	VisibleRange range = visible_lines(visible, scroll_y, area.height, metrics.line_height);
	for (usz i = 0; i < count; i++)
	{
		usz start = starts[i];
		usz line  = table.line_of(start);
		if (folds && folds.line_hidden(line)) continue;
		usz row = folds ? folds.visible_line_for(line_count, line) : line;
		if (row < range.first || row >= range.last) continue;
		Rect r = match_rect(table, area, scroll_y, scroll_x, metrics, start, start + query_len, hints, folds);
		render::render_workspace_rect(r, i == current ? selected : normal);
	}
	render::render_workspace_pop_clip();
}

fn void draw_selection(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz start,
	usz end,
	lsp::InlayHint[] hints,
	RLColor color,
	FoldSet* folds = null
)
{
	if (start >= end || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	usz first_line     = table.line_of(start);
	usz last_line      = table.line_of(end);
	usz line_count     = table.line_count();
	usz visible        = folds ? folds.visible_count(line_count) : line_count;
	VisibleRange range = visible_lines(visible, scroll_y, area.height, metrics.line_height);
	for (usz row = range.first; row < range.last; row++)
	{
		usz line = folds ? folds.doc_line_for_row(line_count, row) : row;
		if (line < first_line || line > last_line) continue;
		usz line_start = table.line_start(line);
		usz line_end   = line_start + line_length_bytes(table, line);
		usz s          = start > line_start ? start : line_start;
		usz e          = end < line_end ? end : line_end;
		usz start_col  = visual_column_for_offset(table, line, s, hints);
		usz end_col    = visual_column_for_offset(table, line, e, hints);
		Rect r         = selection_rect_for_line(start_col, end_col, row, area, scroll_y, scroll_x, metrics);
		if (end > line_end) r.width = area.x + area.width - r.x;
		render::render_workspace_rect(r, color);
	}
	render::render_workspace_pop_clip();
}

fn RLColor diagnostic_color(int severity)
{
	switch (severity)
	{
		case lsp::DIAGNOSTIC_ERROR:
			return theme::current().diag_error;
		case lsp::DIAGNOSTIC_WARNING:
			return theme::current().diag_warning;
		case lsp::DIAGNOSTIC_INFO:
			return theme::current().diag_info;
		default:
			return theme::current().diag_hint;
	}
}

fn void draw_squiggle(float x0, float x1, float y, float zoom, RLColor color)
{
	if (x1 <= x0) return;
	float amplitude = 2.0f / zoom;
	float step      = 4.0f / zoom;
	float thickness = 1.0f / zoom;
	float x         = x0;
	bool up         = true;
	while (x < x1)
	{
		float next = x + step;
		if (next > x1) next = x1;
		float ay = y + (up ? -amplitude : amplitude);
		float by = y + (up ? amplitude : -amplitude);
		render::render_workspace_line({ x, ay }, { next, by }, thickness, color);
		x = next;
		up = !up;
	}
}

fn void draw_diagnostics(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	lsp::InlayHint[] hints,
	lsp::LspDiagnostic[] diags,
	FoldSet* folds = null
)
{
	if (diags.len == 0 || metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return;
	apply_scissor(area, camera);
	usz line_count     = table.line_count();
	usz visible        = folds ? folds.visible_count(line_count) : line_count;
	VisibleRange range = visible_lines(visible, scroll_y, area.height, metrics.line_height);
	int segments       = 0;
	int segment_limit  = g_editor_settings.diagnostic_segments > 0
		? g_editor_settings.diagnostic_segments
		: MAX_DIAGNOSTIC_SEGMENTS;
	for (usz i = 0; i < diags.len && segments < segment_limit; i++)
	{
		lsp::LspDiagnostic diag = diags[i];
		usz diag_first          = (usz)diag.start_line;
		usz diag_last           = (usz)diag.end_line;
		if (line_count > 0)
		{
			if (diag_first >= line_count) diag_first = line_count - 1;
			if (diag_last >= line_count) diag_last = line_count - 1;
		}
		if (diag_last < diag_first) diag_last = diag_first;
		usz start = 0;
		usz end   = 0;
		diagnostic_offsets(table, diag, &start, &end);
		usz first_line = table.line_of(start);
		usz last_line  = table.line_of(end);
		for (usz line = first_line; line <= last_line && segments < segment_limit; line++)
		{
			if (folds && folds.line_hidden(line)) continue;
			usz row = folds ? folds.visible_line_for(line_count, line) : line;
			if (row < range.first || row >= range.last) continue;
			usz line_start = table.line_start(line);
			usz line_end   = line_start + line_length_bytes(table, line);
			usz s          = start > line_start ? start : line_start;
			usz e          = end < line_end ? end : line_end;
			usz start_col  = visual_column_for_offset(table, line, s, hints);
			usz end_col    = visual_column_for_offset(table, line, e, hints);
			float x0       = area.x + (float)start_col * metrics.char_width - scroll_x;
			float x1       = area.x + (float)end_col * metrics.char_width - scroll_x;
			if (e >= line_end || end_col <= start_col) x1 = x0 + metrics.char_width;
			if (x1 < area.x || x0 > area.x + area.width) continue;
			if (x0 < area.x) x0 = area.x;
			if (x1 > area.x + area.width) x1 = area.x + area.width;
			float y = area.y + (float)row * metrics.line_height - scroll_y + metrics.line_height - 2.0f;
			draw_squiggle(x0, x1, y, camera.zoom, diagnostic_color(diag.severity));
			segments++;
		}
	}
	render::render_workspace_pop_clip();
}

fn void draw_caret(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz cursor,
	lsp::InlayHint[] hints,
	RLColor color,
	FoldSet* folds = null
)
{
	apply_scissor(area, camera);
	render::render_workspace_rect(caret_rect(table, area, scroll_y, scroll_x, metrics, cursor, hints, folds), color);
	render::render_workspace_pop_clip();
}

fn void draw_current_line(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	usz cursor,
	RLColor color,
	FoldSet* folds = null
)
{
	apply_scissor(area, camera);
	render::render_workspace_rect(current_line_rect(table, area, scroll_y, metrics, cursor, folds), color);
	render::render_workspace_pop_clip();
}

fn void draw_line_highlight(
	Rect area,
	usz line,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLColor color,
	FoldSet* folds = null,
	usz line_count = 0
)
{
	apply_scissor(area, camera);
	usz row = folds && line_count > 0 ? folds.visible_line_for(line_count, line) : line;
	Rect r = {
		.x = area.x,
		.y = area.y + line_top_y(row, scroll_y, metrics),
		.width = area.width,
		.height = metrics.line_height,
	};
	render::render_workspace_rect(r, color);
	render::render_workspace_pop_clip();
}