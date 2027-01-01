module yun::editor;

import raylib6::rl;
import std::math::geometry;
import yun::card;
import yun::lsp;
import yun::render;
import yun::text;
import yun::ui;

struct InlineGhostView
{
	bool visible;
	String text;
	usz cursor;
}

struct InlineGhostOrigin
{
	float x;
	float y;
}

fn InlineGhostOrigin inline_ghost_origin(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	usz cursor,
	lsp::InlayHint[] hints,
	FoldSet* folds = null
)
{
	InlineGhostOrigin origin = { .x = area.x - scroll_x, .y = area.y - scroll_y };
	if (!table || metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return origin;
	usz length = table.length();
	if (cursor > length) cursor = length;
	usz line   = table.line_of(cursor);
	usz column = visual_column_for_offset(table, line, cursor, hints);
	usz row    = folds ? folds.visible_line_for(table.line_count(), line) : line;
	origin.x = area.x + (float)column * metrics.char_width - scroll_x;
	origin.y = area.y + (float)row * metrics.line_height - scroll_y;
	return origin;
}

fn int inline_ghost_line_count(String text)
{
	if (text.len == 0) return 0;
	int count = 1;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '\n') count++;
	}
	return count;
}

fn void inline_ghost_line_span(String text, int line_index, usz* start, usz* len)
{
	*start = 0;
	*len = 0;
	if (line_index < 0 || text.len == 0) return;
	int current = 0;
	usz pos     = 0;
	while (pos <= text.len)
	{
		usz end = pos;
		while (end < text.len && text[end] != '\n') end++;
		if (current == line_index)
		{
			*start = pos;
			*len = end - pos;
			return;
		}
		if (end >= text.len) return;
		current++;
		pos = end + 1;
	}
}

fn String inline_ghost_line_text(String text, int line_index, Allocator allocator)
{
	usz start = 0;
	usz len   = 0;
	inline_ghost_line_span(text, line_index, &start, &len);
	if (len == 0) return "";
	return text[start:len].copy(allocator);
}

fn Rect inline_ghost_clip_rect(Rect card_rect, EditorMetrics metrics, usz line_count)
{
	return text_rect(card_rect, metrics, line_count);
}

fn void draw_inline_ghost(
	PieceTable* table,
	Rect area,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	RLFont font,
	float font_size,
	usz cursor,
	String ghost,
	lsp::InlayHint[] hints,
	RLColor color,
	FoldSet* folds = null
)
{
	if (!table || ghost.len == 0 || metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return;
	InlineGhostOrigin origin = inline_ghost_origin(table, area, scroll_y, scroll_x, metrics, cursor, hints, folds);
	apply_scissor(area, camera);
	int tabs = tab_columns();
	@pool()
	{
		usz pos      = 0;
		int line     = 0;
		float bottom = area.y + area.height;
		while (pos <= ghost.len)
		{
			usz end = pos;
			while (end < ghost.len && ghost[end] != '\n') end++;
			usz len = end - pos;
			float y = origin.y + (float)line * metrics.line_height;
			if (len > 0 && y + metrics.line_height >= area.y && y <= bottom)
			{
				String raw = ghost[pos:len];
				String vis = expand_tabs(raw, tabs, tmem);
				float x    = line == 0 ? origin.x : area.x - scroll_x;
				float w    = (float)text_columns(vis) * metrics.char_width;
				if (x + w >= area.x && x <= area.x + area.width)
				{
					ui::text_draw_ex(font, vis.zstr_tcopy(), { x, y }, font_size, 0.0f, color);
				}
			}
			line++;
			if (end >= ghost.len) break;
			pos = end + 1;
		}
	};
	render::render_workspace_pop_clip();
}