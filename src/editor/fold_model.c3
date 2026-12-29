module yun::editor;

import std::collections::list;
import std::core::mem::alloc;
import tree_sitter;
import yun::card;
import yun::highlight;
import yun::text;

fn FoldSet* fold_set_create(Allocator allocator)
{
	FoldSet* set = alloc::new(allocator, FoldSet);
	set.allocator = allocator;
	set.folded.init(allocator);
	set.candidates.init(allocator);
	set.parsed_table_id = 0;
	set.parsed_edit_count = 0;
	set.candidates_valid = false;
	return set;
}

fn FoldSet* fold_set_ensure(FileCard* card, Allocator allocator)
{
	if (!card) return null;
	if (!card.folds) card.folds = fold_set_create(allocator);
	return card.folds;
}

fn void destroy_folds(FileCard* card, Allocator allocator)
{
	if (!card || !card.folds) return;
	FoldSet* set = card.folds;
	set.folded.free();
	set.candidates.free();
	alloc::free(allocator, set);
	card.folds = null;
}

fn void FoldSet.sort_folded(&self)
{
	fold_sort_ranges(&self.folded);
}

fn bool FoldSet.has_candidate(&self, usz start_line, usz end_line)
{
	for (sz i = 0; i < self.candidates.len(); i++)
	{
		if (self.candidates.entries[i].start_line == start_line && self.candidates.entries[i].end_line == end_line)
		{
			return true;
		}
	}
	return false;
}

fn bool FoldSet.is_folded_range(&self, usz start_line, usz end_line)
{
	for (sz i = 0; i < self.folded.len(); i++)
	{
		if (self.folded.entries[i].start_line == start_line && self.folded.entries[i].end_line == end_line) return true;
	}
	return false;
}

fn void FoldSet.reconcile_folded(&self, usz line_count)
{
	for (sz i = self.folded.len(); i > 0; i--)
	{
		sz idx          = i - 1;
		FoldRange range = self.folded.entries[idx];
		bool valid      = range.end_line > range.start_line && range.end_line < line_count && self.has_candidate(
			range.start_line,
			range.end_line
		);
		if (!valid)
		{
			self.folded.remove_at(idx);
		}
	}
	self.sort_folded();
}

fn void FoldSet.rebuild_candidates(&self, FileCard* card)
{
	self.candidates.clear();
	if (!card || !card.buffer) return;
	PieceTable* table = card.buffer;
	usz line_count    = table.line_count();
	if (line_count < 2) return;
	@pool()
	{
		String text = table.slice(0, table.length(), tmem);
		List{FoldByteRange} skips;
		skips.init(tmem);
		if (card.highlight)
		{
			TSTree* tree = card.highlight.tree_for_folding();
			if (tree)
			{
				TSNode root     = tree_sitter::ts_tree_root_node(tree);
				uint root_start = tree_sitter::ts_node_start_point(root).row;
				fold_walk_tree(root, root_start, false, text, &skips, &self.candidates);
			}
		}
		// sort skips by start so delimiter scanner can skip comments/strings efficiently
		for (sz i = 1; i < skips.len(); i++)
		{
			FoldByteRange cur = skips.entries[i];
			sz j              = i - 1;
			while (j >= 0 && skips.entries[j].start > cur.start)
			{
				skips.entries[j + 1] = skips.entries[j];
				j--;
			}
			skips.entries[j + 1] = cur;
		}
		fold_scan_delimiters(text, &skips, &self.candidates);
		for (sz i = 0; i < self.candidates.len(); i++)
		{
			FoldRange r = self.candidates.entries[i];
			if (r.start_line >= line_count) r.start_line = line_count - 1;
			if (r.end_line >= line_count) r.end_line = line_count - 1;
			self.candidates.entries[i] = r;
		}
		fold_sort_ranges(&self.candidates);
		fold_dedupe_candidates(&self.candidates);
		self.reconcile_folded(line_count);
	};
}