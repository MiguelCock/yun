module yun::editor;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::highlight;
import yun::lsp;
import yun::render;
import yun::text;
import yun::ui;

fn void apply_scissor(Rect area, RLCamera2D camera)
{
	Rect screen = world_rect_to_screen(area, camera);
	Rect clip = {
		.x = (float)(int)screen.x,
		.y = (float)(int)screen.y,
		.width = (float)(int)screen.width,
		.height = (float)(int)screen.height,
	};
	render::render_workspace_push_clip(clip);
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
		ui::text_draw_ex(font, label.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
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
				ui::text_draw_ex(font, vis.zstr_tcopy(), { area.x - scroll_x, y }, font_size, 0.0f, color);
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
	render::render_workspace_pop_clip();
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
		ui::text_draw_ex(font, vis.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
	}
	else
	{
		char saved = raw[end];
		raw[end] = 0;
		ui::text_draw_ex(font, (ZString)&raw[start], { x, y }, font_size, 0.0f, color);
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
					ui::text_draw_ex(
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
	render::render_workspace_pop_clip();
}