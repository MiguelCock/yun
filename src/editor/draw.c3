module yun::editor;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::highlight;
import yun::lsp;
import yun::text;
import yun::theme;
import yun::ui;

fn void apply_scissor(Rect area, RLCamera2D camera)
{
	Rect screen = world_rect_to_screen(area, camera);
	rl::begin_scissor_mode((int)screen.x, (int)screen.y, (int)screen.width, (int)screen.height);
}

fn void draw_folded_placeholder(
	RLFont font,
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	float font_size,
	lsp::InlayHint[] hints,
	usz doc_line,
	usz row,
	FoldRange range,
	RLColor color,
	Allocator allocator
)
{
	usz line_start = table.line_start(doc_line);
	usz len        = line_length_bytes(table, doc_line);
	usz col        = visual_column_for_offset(table, doc_line, line_start + len, hints);
	float x        = area.x + (float)(col + 2) * metrics.char_width - scroll_x;
	if (x > area.x + area.width - metrics.char_width * 4.0f) return;
	float y = area.y + (float)row * metrics.line_height - scroll_y;
	@pool()
	{
		String label = string::format(tmem, "... %d lines", (long)(range.end_line - range.start_line));
		rl::draw_text_ex(font, label.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
	};
}

fn void draw_text(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	RLColor color,
	FoldSet* folds = null
)
{
	if (table.length() == 0 || metrics.line_height <= 0.0f) return;
	apply_scissor(area, camera);
	@pool()
	{
		usz line_count     = table.line_count();
		usz vis_count      = folds ? folds.visible_count(line_count) : line_count;
		VisibleRange range = visible_lines(vis_count, scroll_y, area.height, metrics.line_height);
		for (usz row = range.first; row < range.last; row++)
		{
			usz line    = folds ? folds.doc_line_for_row(line_count, row) : row;
			String text = line_text(table, line, tmem);
			if (text.len > 0)
			{
				String vis = expand_tabs(text, tab_columns(), tmem);
				float y    = area.y + (float)row * metrics.line_height - scroll_y;
				rl::draw_text_ex(font, vis.zstr_tcopy(), { area.x - scroll_x, y }, font_size, 0.0f, color);
			}
			if (folds)
			{
				FoldRange fr;
				if (folds.folded_for_line(line, &fr))
				{
					draw_folded_placeholder(
						font,
						table,
						area,
						scroll_y,
						scroll_x,
						metrics,
						font_size,
						lsp::NO_INLAY_HINTS,
						line,
						row,
						fr,
						color,
						tmem
					);
				}
			}
		}
	};
	rl::end_scissor_mode();
}

fn void draw_span_text(
	RLFont font,
	char* raw,
	String text,
	usz start,
	usz end,
	float x,
	float y,
	float font_size,
	RLColor color,
	bool has_tab,
	int tabs,
	Allocator allocator
)
{
	if (end <= start) return;
	if (has_tab)
	{
		String span = text[start:end - start];
		String vis  = expand_tabs(span, tabs, allocator);
		rl::draw_text_ex(font, vis.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
	}
	else
	{
		char saved = raw[end];
		raw[end] = 0;
		rl::draw_text_ex(font, (ZString)&raw[start], { x, y }, font_size, 0.0f, color);
		raw[end] = saved;
	}
}

fn void draw_text_highlighted(
	highlight::Highlighter* highlighter,
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	lsp::InlayHint[] hints,
	RLColor base,
	FoldSet* folds = null
)
{
	if (!highlighter || table.length() == 0 || metrics.line_height <= 0.0f || !highlight_allowed(table))
	{
		draw_text(table, area, scroll_y, scroll_x, metrics, camera, font, font_size, base, folds);
		return;
	}

	highlighter.ensure_parsed();
	String source   = "";
	bool use_source = highlighter.source_matches(table);
	if (use_source) source = highlighter.source;
	apply_scissor(area, camera);
	@pool()
	{
		usz line_count     = table.line_count();
		usz vis_count      = folds ? folds.visible_count(line_count) : line_count;
		VisibleRange range = visible_lines(vis_count, scroll_y, area.height, metrics.line_height);
		List{highlight::Span} runs;
		runs.init(tmem);
		highlighter.begin_runs();
		bool has_hints = hints.len > 0;
		for (usz row = range.first; row < range.last; row++)
		{
			usz line       = folds ? folds.doc_line_for_row(line_count, row) : row;
			usz line_start = table.line_start(line);
			usz len        = line_length_bytes(table, line);
			if (len == 0)
			{
				if (folds)
				{
					FoldRange fr;
					if (folds.folded_for_line(line, &fr))
					{
						draw_folded_placeholder(
							font,
							table,
							area,
							scroll_y,
							scroll_x,
							metrics,
							font_size,
							hints,
							line,
							row,
							fr,
							highlight::role_color(highlight::SyntaxRole.COMMENT),
							tmem
						);
					}
				}
				continue;
			}

			String text  = use_source ? source[line_start:len] : table.slice(line_start, len, tmem);
			char* raw    = text.ptr;
			bool has_tab = false;
			for (usz k = 0; k < len; k++)
			{
				if (raw[k] == '\t')
				{
					has_tab = true;
					break;
				}
			}
			highlighter.runs_for_line(line_start, line_start + len, &runs);

			float y  = area.y + (float)row * metrics.line_height - scroll_y;
			int tabs = tab_columns();
			usz pos  = 0;
			usz col  = 0;
			foreach (highlight::Span run : runs)
			{
				usz start = run.start - line_start;
				usz end   = run.end - line_start;
				col = advance_columns(text, pos, start, tabs, col);
				pos = start;
				if (!has_hints)
				{
					float x = area.x + (float)col * metrics.char_width - scroll_x;
					draw_span_text(
						font,
						raw,
						text,
						start,
						end,
						x,
						y,
						font_size,
						highlight::role_color(run.role),
						has_tab,
						tabs,
						tmem
					);
				}
				else
				{
					usz visual_col = visual_column_for_offset(table, line, line_start + start, hints);
					float x        = area.x + (float)visual_col * metrics.char_width - scroll_x;
					RLColor color  = highlight::role_color(run.role);
					sz hidden      = hint_hidden_in_range(table, hints, line, line_start + start, line_start + end);
					if (hidden >= 0)
					{
						usz hs = (usz)hidden - line_start;
						draw_span_text(font, raw, text, start, hs, x, y, font_size, color, has_tab, tabs, tmem);
						usz second_col = visual_column_for_offset(table, line, (usz)hidden + 1, hints);
						draw_span_text(
							font,
							raw,
							text,
							hs + 1,
							end,
							area.x + (float)second_col * metrics.char_width - scroll_x,
							y,
							font_size,
							color,
							has_tab,
							tabs,
							tmem
						);
					}
					else
					{
						draw_span_text(font, raw, text, start, end, x, y, font_size, color, has_tab, tabs, tmem);
					}
				}
				col = advance_columns(text, pos, end, tabs, col);
				pos = end;
			}
			if (has_hints)
			{
				for (usz h = 0; h < hints.len; h++)
				{
					lsp::InlayHint hint = hints[h];
					if ((usz)hint.line != line) continue;
					usz at = inlay_offset(table, hint);
					if (at < line_start || at > line_start + len) continue;
					usz hint_col = column_for_offset(
						table,
						line,
						at
					) + hint_columns_before(table, hints, line, at, false);
					RLVector2 hint_at = {
						area.x + (float)hint_col * metrics.char_width - scroll_x,
						y,
					};
					rl::draw_text_ex(
						font,
						hint.label.zstr_tcopy(),
						hint_at,
						font_size,
						0.0f,
						highlight::role_color(highlight::SyntaxRole.COMMENT)
					);
				}
			}
			if (folds)
			{
				FoldRange fr;
				if (folds.folded_for_line(line, &fr))
				{
					draw_folded_placeholder(
						font,
						table,
						area,
						scroll_y,
						scroll_x,
						metrics,
						font_size,
						hints,
						line,
						row,
						fr,
						highlight::role_color(highlight::SyntaxRole.COMMENT),
						tmem
					);
				}
			}
		}
		runs.free();
	};
	rl::end_scissor_mode();
}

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
	rl::gl_set_texture(rl::gl_get_texture_id_default());
	rl::gl_begin(rl::RL_QUADS);
	rl::gl_color4ub(color[0], color[1], color[2], color[3]);
	rl::gl_tex_coord2f(0.5f, 0.5f);
	for (int i = 0; i < lines; i++)
	{
		float y     = area.y + (float)i * metrics.line_height + metrics.line_height * 0.25f;
		float width = placeholder_bar_width(i, area.width, metrics.char_width);
		float y0    = (float)(int)y;
		float y1    = (float)((int)y + h);
		float x1    = (float)(x0 + (int)width);
		float fx0   = (float)x0;
		rl::gl_vertex2f(fx0, y0);
		rl::gl_vertex2f(fx0, y1);
		rl::gl_vertex2f(x1, y1);
		rl::gl_vertex2f(x1, y0);
	}
	rl::gl_end();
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
		rl::draw_rectangle_rec(r, i == current ? selected : normal);
	}
	rl::end_scissor_mode();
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
		rl::draw_rectangle_rec(r, color);
	}
	rl::end_scissor_mode();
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
		rl::draw_line_ex({ x, ay }, { next, by }, thickness, color);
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
	rl::end_scissor_mode();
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
	rl::draw_rectangle_rec(caret_rect(table, area, scroll_y, scroll_x, metrics, cursor, hints, folds), color);
	rl::end_scissor_mode();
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
	rl::draw_rectangle_rec(current_line_rect(table, area, scroll_y, metrics, cursor, folds), color);
	rl::end_scissor_mode();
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
	rl::draw_rectangle_rec(r, color);
	rl::end_scissor_mode();
}

fn void draw_gutter(
	PieceTable* table,
	Rect area,
	float scroll_y,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	RLColor text_color,
	FoldSet* folds = null
)
{
	if (!g_editor_settings.show_line_numbers) return;
	apply_scissor(area, camera);
	char[24] buffer;
	usz line_count     = table.line_count();
	usz visible        = folds ? folds.visible_count(line_count) : line_count;
	VisibleRange range = visible_lines(visible, scroll_y, area.height, metrics.line_height);
	for (usz row = range.first; row < range.last; row++)
	{
		usz line   = folds ? folds.doc_line_for_row(line_count, row) : row;
		usz value  = line + 1;
		usz digits = 1;
		for (usz probe = value; probe >= 10; probe /= 10) digits++;
		usz end = digits;
		buffer[end] = 0;
		usz rest = value;
		for (usz k = end; k > 0; k--)
		{
			buffer[k - 1] = (char)('0' + (char)(rest % 10));
			rest /= 10;
		}
		float x = area.x + area.width - metrics.padding_x * 0.5f - (float)digits * metrics.char_width;
		float y = area.y + (float)row * metrics.line_height - scroll_y;
		if (folds)
		{
			FoldRange candidate;
			if (folds.candidate_for_line(line, &candidate))
			{
				bool folded          = folds.is_folded_range(candidate.start_line, candidate.end_line);
				float cx             = area.x + metrics.char_width * 0.55f;
				float cy             = y + metrics.line_height * 0.5f;
				float s              = metrics.char_width * 0.36f;
				RLColor marker_color = folded ? theme::current().card_focus : theme::current().editor_text;
				float thick          = math::max(metrics.char_width * 0.14f, 1.0f);
				if (folded)
				{
					// right-pointing chevron for a collapsed fold
					rl::draw_line_ex({ cx - s * 0.75f, cy - s }, { cx + s * 0.75f, cy }, thick, marker_color);
					rl::draw_line_ex({ cx + s * 0.75f, cy }, { cx - s * 0.75f, cy + s }, thick, marker_color);
				}
				else
				{
					rl::draw_line_ex({ cx - s, cy - s * 0.6f }, { cx, cy + s * 0.6f }, thick, marker_color);
					rl::draw_line_ex({ cx, cy + s * 0.6f }, { cx + s, cy - s * 0.6f }, thick, marker_color);
				}
			}
		}
		rl::draw_text_ex(font, (ZString)&buffer[0], { x, y }, font_size, 0.0f, text_color);
	}
	rl::end_scissor_mode();
}

fn void draw_gutter_separator(Rect area, RLCamera2D camera, RLColor color)
{
	if (!g_editor_settings.show_line_numbers) return;
	float zoom  = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	float width = 1.0f / zoom;
	Rect line = {
		.x = area.x + area.width - width,
		.y = area.y,
		.width = width,
		.height = area.height,
	};
	apply_scissor(area, camera);
	rl::draw_rectangle_rec(line, color);
	rl::end_scissor_mode();
}

fn void draw_scrollbar(Rect area, float content_height, float scroll_y, RLCamera2D camera, RLColor color)
{
	if (content_height <= area.height) return;
	apply_scissor(area, camera);
	ui::rounded_rect(scrollbar_thumb(area, content_height, scroll_y), ui::row_radius(), color);
	rl::end_scissor_mode();
}