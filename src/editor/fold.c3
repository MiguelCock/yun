module yun::editor;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::card;
import yun::text;

fn void fold_clamp_cursor(FileCard* card)
{
	if (!card || !card.buffer || !card.folds) return;
	FoldSet* set = card.folds;
	usz line     = card.buffer.line_of(card.cursor);
	FoldRange hidden;
	if (!set.hidden_range_for_line(line, &hidden)) return;
	card.cursor = card.buffer.line_start(hidden.start_line);
	card.selection_anchor = card.cursor;
	usz cursor_line = hidden.start_line;
	card.preferred_column = column_for_offset(card.buffer, cursor_line, card.cursor);
}

fn void fold_skip_hidden_cursor(FileCard* card, bool down)
{
	if (!card || !card.buffer || !card.folds) return;
	PieceTable* table = card.buffer;
	FoldSet* set      = card.folds;
	usz line_count    = table.line_count();
	if (line_count == 0) return;
	for (int guard = 0; guard < 64; guard++)
	{
		usz line = table.line_of(card.cursor);
		FoldRange hidden;
		if (!set.hidden_range_for_line(line, &hidden)) break;
		usz target = line;
		if (down)
		{
			if (hidden.end_line + 1 < line_count)
			{
				target = hidden.end_line + 1;
			}
			else
			{
				usz visible = set.visible_count(line_count);
				target = visible > 0 ? set.doc_line_for_row(line_count, visible - 1) : line;
			}
		}
		else
		{
			target = hidden.start_line;
		}
		card.cursor = offset_for_column(table, target, card.preferred_column);
		card.selection_anchor = card.cursor;
		card.preferred_column = column_for_offset(table, target, card.cursor);
	}
}

fn void fold_reveal_line(FileCard* card, Allocator allocator, usz line)
{
	if (!card || !card.buffer) return;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set) return;
	FoldRange hidden;
	while (set.hidden_range_for_line(line, &hidden))
	{
		set.deactivate(hidden.start_line, hidden.end_line);
	}
}

fn bool fold_toggle_at_cursor(FileCard* card, Allocator allocator, usz* cursor_line)
{
	if (!card || !card.buffer) return false;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set) return false;
	usz line = card.buffer.line_of(card.cursor);
	if (cursor_line) *cursor_line = line;
	if (!set.toggle_at_line(line)) return false;
	fold_clamp_cursor(card);
	return true;
}

fn bool fold_close_at_cursor(FileCard* card, Allocator allocator)
{
	if (!card || !card.buffer) return false;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set) return false;
	bool changed = set.close_at_line(card.buffer.line_of(card.cursor));
	if (changed) fold_clamp_cursor(card);
	return changed;
}

fn bool fold_open_at_cursor(FileCard* card, Allocator allocator)
{
	if (!card || !card.buffer) return false;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set) return false;
	bool changed = set.open_at_line(card.buffer.line_of(card.cursor));
	if (changed) fold_clamp_cursor(card);
	return changed;
}

fn bool fold_fold_all(FileCard* card, Allocator allocator)
{
	if (!card || !card.buffer) return false;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set || set.candidates.len() == 0) return false;
	set.fold_all();
	fold_clamp_cursor(card);
	return true;
}

fn bool fold_unfold_all(FileCard* card, Allocator allocator)
{
	if (!card || !card.buffer) return false;
	fold_sync_card(card, allocator);
	FoldSet* set = card.folds;
	if (!set || set.folded.len() == 0) return false;
	set.unfold_all();
	return true;
}

fn void fold_load_begin(FileCard* card, Allocator allocator)
{
	if (!card) return;
	FoldSet* set = fold_set_ensure(card, allocator);
	set.folded.clear();
	set.candidates.clear();
	set.candidates_valid = false;
}

fn void fold_load_range(FileCard* card, usz start_line, usz end_line)
{
	if (!card || !card.folds) return;
	if (end_line <= start_line) return;
	card.folds.folded.push({ .start_line = start_line, .end_line = end_line });
	card.folds.sort_folded();
}

fn bool fold_toggle_gutter_point(
	FileCard* card,
	Rect card_rect,
	EditorMetrics metrics,
	RLVector2 world,
	float bottom_reserve
)
{
	if (!card || !card.buffer || !card.folds) return false;
	FoldSet* set   = card.folds;
	usz line_count = card.buffer.line_count();
	usz visible    = set.visible_count(line_count);
	if (visible == 0) return false;
	Rect gutter = gutter_rect(card_rect, metrics, line_count, bottom_reserve);
	if (world[0] < gutter.x || world[0] > gutter.x + metrics.char_width) return false;
	float y = world[1] - gutter.y + card.scroll;
	if (y < 0.0f) return false;
	usz row = (usz)math::floor(y / metrics.line_height);
	if (row >= visible) return false;
	usz doc_line = set.doc_line_for_row(line_count, row);
	FoldRange cand;
	if (!set.candidate_for_line(doc_line, &cand)) return false;
	if (!set.toggle_at_line(doc_line)) return false;
	fold_clamp_cursor(card);
	return true;
}