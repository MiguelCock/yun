module yun::editor;

import std::math;
import yun::card;
import yun::lsp;
import yun::text;

fn uint text_columns(String text)
{
	uint columns = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (((int)text[i] & 0xC0) != 0x80) columns++;
	}
	return columns;
}

fn usz inlay_offset(PieceTable* table, lsp::InlayHint hint)
{
	return lsp::offset_from_position(table, hint.line, hint.character);
}

fn uint hint_columns_before(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset, bool inclusive)
{
	uint columns = 0;
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		usz at = inlay_offset(table, hint);
		if (inclusive ? at <= offset : at < offset) columns += text_columns(hint.label);
	}
	return columns;
}

fn sz hint_hidden_offset(PieceTable* table, lsp::InlayHint hint)
{
	if (hint.kind != 1) return -1;
	usz len = table.length();
	usz pos = inlay_offset(table, hint);
	while (pos < len && (table.byte_at(pos) == ' ' || table.byte_at(pos) == '\t')) pos++;
	if (pos + 1 >= len) return -1;
	if (table.byte_at(pos) != ':') return -1;
	char next = table.byte_at(pos + 1);
	if (next != '=' && next != ':') return -1;
	return (sz)pos;
}

fn uint hidden_columns_before(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset, bool inclusive)
{
	uint columns = 0;
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden < 0) continue;
		usz at = (usz)hidden;
		if (inclusive ? at <= offset : at < offset) columns++;
	}
	return columns;
}

fn bool is_hidden_offset(PieceTable* table, lsp::InlayHint[] hints, usz line, usz offset)
{
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden >= 0 && (usz)hidden == offset) return true;
	}
	return false;
}

fn sz hint_hidden_in_range(PieceTable* table, lsp::InlayHint[] hints, usz line, usz start, usz end)
{
	for (usz i = 0; i < hints.len; i++)
	{
		lsp::InlayHint hint = hints[i];
		if ((usz)hint.line != line) continue;
		sz hidden = hint_hidden_offset(table, hint);
		if (hidden < 0) continue;
		usz at = (usz)hidden;
		if (at >= start && at < end) return hidden;
	}
	return -1;
}

fn usz visual_column_for_offset(PieceTable* table, usz line, usz offset, lsp::InlayHint[] hints)
{
	return column_for_offset(
		table,
		line,
		offset
	) + hint_columns_before(
		table,
		hints,
		line,
		offset,
		true
	) - hidden_columns_before(table, hints, line, offset, false);
}

fn usz offset_for_visual_column(PieceTable* table, usz line, usz target, lsp::InlayHint[] hints)
{
	usz start  = table.line_start(line);
	usz end    = start + line_length_bytes(table, line);
	usz pos    = start;
	usz visual = 0;
	int tabs   = tab_columns();
	while (pos < end)
	{
		if (is_hidden_offset(table, hints, line, pos))
		{
			pos = table.next_boundary(pos);
			continue;
		}
		uint before = hint_columns_before(table, hints, line, pos, false);
		uint gap    = hint_columns_before(table, hints, line, pos, true) - before;
		if (gap > 0)
		{
			if (target < visual + gap) return pos;
			visual += gap;
		}
		uint width = table.byte_at(pos) == '\t' ? (uint)tabs : 1u;
		if (target < visual + width) return pos;
		visual += width;
		pos = table.next_boundary(pos);
	}
	return end;
}

fn usz offset_for_point(
	PieceTable* table,
	float local_x,
	float local_y,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	lsp::InlayHint[] hints,
	FoldSet* folds = null
)
{
	if (metrics.line_height <= 0.0f || metrics.char_width <= 0.0f) return 0;
	usz line_count = table.line_count();
	if (line_count == 0) return 0;

	float content_y = local_y + scroll_y - metrics.padding_y;
	sz row          = (sz)math::floor(content_y / metrics.line_height);
	usz visible     = folds ? folds.visible_count(line_count) : line_count;
	if (visible == 0) return 0;
	if (row < 0) row = 0;
	if ((usz)row >= visible) row = (sz)(visible - 1);
	usz line = folds ? folds.doc_line_for_row(line_count, (usz)row) : (usz)row;

	float content_x = local_x + scroll_x - metrics.padding_x;
	sz column       = (sz)math::round(content_x / metrics.char_width);
	if (column < 0) column = 0;

	return offset_for_visual_column(table, line, (usz)column, hints);
}