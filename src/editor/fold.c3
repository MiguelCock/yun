module yun::editor;

import libc;
import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math;
import std::math::geometry;
import tree_sitter;
import yun::card;
import yun::highlight;
import yun::text;

struct FoldByteRange
{
	uint start;
	uint end;
}

fn String fold_node_type(TSNode node)
{
	char* raw = tree_sitter::ts_node_type(node);
	if (!raw) return "";
	usz len = 0;
	while (raw[len] != 0) len++;
	return (String)raw[0:len];
}

fn bool fold_skip_node(String type)
{
	return type.contains(
		"comment"
	) || type.contains(
		"string"
	) || type.contains("char_literal") || type.contains("character_literal") || type.contains("regex");
}

fn bool fold_block_node(String type)
{
	if (type.compare_to("block") == 0) return true;
	if (type.ends_with("_block")) return true;
	if (type.ends_with("_body")) return true;
	if (type.ends_with("_list") && (type.contains("declaration") || type.contains("statement")))
	{
		return true;
	}
	return false;
}

fn void fold_walk_tree(
	TSNode node,
	uint parent_start_row,
	bool has_parent,
	String text,
	List{FoldByteRange}* skips,
	List{FoldRange}* out
)
{
	if (tree_sitter::ts_node_is_null(node)) return;
	String type      = fold_node_type(node);
	uint start_byte  = tree_sitter::ts_node_start_byte(node);
	uint end_byte    = tree_sitter::ts_node_end_byte(node);
	TSPoint start_pt = tree_sitter::ts_node_start_point(node);
	TSPoint end_pt   = tree_sitter::ts_node_end_point(node);
	if (fold_skip_node(type))
	{
		if (end_byte > start_byte && start_byte < text.len && end_byte <= text.len)
		{
			skips.push({ .start = start_byte, .end = end_byte });
		}
		return;
	}
	if (fold_block_node(type) && end_byte > start_byte && start_byte < text.len && end_byte <= text.len)
	{
		char first           = text[start_byte];
		bool delimiter_block = first == '{' || first == '[' || first == '(';
		if (!delimiter_block)
		{
			usz start_line = has_parent && parent_start_row < start_pt.row ? (usz)parent_start_row : (usz)start_pt.row;
			usz end_line   = (usz)end_pt.row;
			if (end_pt.column == 0 && end_line > start_line) end_line--;
			if (end_line > start_line) out.push({ .start_line = start_line, .end_line = end_line });
		}
	}
	uint count = tree_sitter::ts_node_named_child_count(node);
	for (uint i = 0; i < count; i++)
	{
		TSNode child = tree_sitter::ts_node_named_child(node, i);
		fold_walk_tree(child, start_pt.row, true, text, skips, out);
	}
}

fn void fold_push_delimiter(List{FoldRange}* out, usz start_line, usz end_line)
{
	if (end_line > start_line) out.push({ .start_line = start_line, .end_line = end_line });
}

fn void fold_scan_delimiters(String text, List{FoldByteRange}* skips, List{FoldRange}* out)
{
	char[512] stack_char;
	usz[512] stack_line;
	usz depth = 0;
	usz line  = 0;
	usz si    = 0;
	for (usz i = 0; i < text.len; i++)
	{
		char c       = text[i];
		bool skipped = false;
		while (si < (usz)skips.len() && skips.entries[si].end <= (uint)i) si++;
		if (si < (usz)skips.len() && skips.entries[si].start <= (uint)i
			&& (uint)i < skips.entries[si].end) skipped = true;
		if (c == '\n')
		{
			line++;
			continue;
		}
		if (skipped) continue;
		if (c == '{' || c == '[' || c == '(')
		{
			if (depth < stack_char.len)
			{
				stack_char[depth] = c;
				stack_line[depth] = line;
				depth++;
			}
			continue;
		}
		if (c == '}' || c == ']' || c == ')')
		{
			if (depth == 0) continue;
			char open    = stack_char[depth - 1];
			bool matches = (open == '{' && c == '}') || (open == '[' && c == ']') || (open == '(' && c == ')');
			if (!matches) continue;
			depth--;
			fold_push_delimiter(out, stack_line[depth], line);
		}
	}
}

fn void fold_sort_candidates(List{FoldRange}* list)
{
	for (sz i = 1; i < list.len(); i++)
	{
		FoldRange cur = list.entries[i];
		sz j          = i - 1;
		while (j >= 0)
		{
			FoldRange prev = list.entries[j];
			bool after     = prev.start_line > cur.start_line
				|| (prev.start_line == cur.start_line && prev.end_line < cur.end_line);
			if (!after) break;
			list.entries[j + 1] = prev;
			j--;
		}
		list.entries[j + 1] = cur;
	}
}

fn void fold_dedupe_candidates(List{FoldRange}* list)
{
	sz write = 0;
	for (sz i = 0; i < list.len(); i++)
	{
		if (write > 0)
		{
			FoldRange prev = list.entries[write - 1];
			FoldRange cur  = list.entries[i];
			if (prev.start_line == cur.start_line && prev.end_line == cur.end_line) continue;
		}
		list.entries[write] = list.entries[i];
		write++;
	}
	list.size = write;
}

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
	for (sz i = 1; i < self.folded.len(); i++)
	{
		FoldRange cur = self.folded.entries[i];
		sz j          = i - 1;
		while (j >= 0)
		{
			FoldRange prev = self.folded.entries[j];
			bool after     = prev.start_line > cur.start_line
				|| (prev.start_line == cur.start_line && prev.end_line < cur.end_line);
			if (!after) break;
			self.folded.entries[j + 1] = prev;
			j--;
		}
		self.folded.entries[j + 1] = cur;
	}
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
		fold_sort_candidates(&self.candidates);
		fold_dedupe_candidates(&self.candidates);
		self.reconcile_folded(line_count);
	};
}

fn void FoldSet.shift_folded_after_edit(&self, TextEditInfo edit)
{
	sz new_rows   = (sz)edit.new_end_row;
	sz old_rows   = (sz)edit.old_end_row;
	sz delta      = new_rows - old_rows;
	usz start_row = (usz)edit.start_row;
	for (sz i = 0; i < self.folded.len();)
	{
		FoldRange r  = self.folded.entries[i];
		bool removed = false;
		if (edit.old_end_row < r.start_line
			|| (edit.old_end_row == r.start_line && edit.start_row == r.start_line && delta != 0
				&& edit.start_column == 0))
		{
			r.start_line = (usz)((sz)r.start_line + delta);
			r.end_line = (usz)((sz)r.end_line + delta);
		}
		else if (start_row > r.end_line)
		{
		}
		else if (edit.old_end_row >= r.start_line && edit.start_row >= r.start_line && edit.start_row <= r.end_line)
		{
			sz shifted = (sz)r.end_line + delta;
			if (shifted <= (sz)r.start_line)
			{
				self.folded.remove_at(i);
				removed = true;
			}
			else
			{
				r.end_line = (usz)shifted;
			}
		}
		else if (edit.old_end_row >= r.start_line && edit.old_end_row <= r.end_line)
		{
			sz shifted = (sz)r.end_line + delta;
			if (shifted <= (sz)r.start_line)
			{
				self.folded.remove_at(i);
				removed = true;
			}
			else
			{
				r.end_line = (usz)shifted;
			}
		}
		if (!removed)
		{
			self.folded.entries[i] = r;
			i++;
		}
	}
	self.sort_folded();
}

fn void fold_sync_card(FileCard* card, Allocator allocator)
{
	if (!card || !card.buffer) return;
	FoldSet* set      = fold_set_ensure(card, allocator);
	PieceTable* table = card.buffer;
	if (!set.candidates_valid)
	{
		set.parsed_table_id = table.identity;
		set.parsed_edit_count = table.edit_count;
		set.rebuild_candidates(card);
		set.candidates_valid = true;
		return;
	}
	if (set.parsed_table_id != table.identity)
	{
		set.parsed_table_id = table.identity;
		set.parsed_edit_count = table.edit_count;
		set.folded.clear();
		set.rebuild_candidates(card);
		return;
	}
	if (set.parsed_edit_count == table.edit_count) return;
	if (table.edit_count == set.parsed_edit_count + 1)
	{
		set.shift_folded_after_edit(table.last_edit);
	}
	set.parsed_edit_count = table.edit_count;
	set.rebuild_candidates(card);
	set.parsed_table_id = table.identity;
}

fn usz FoldSet.visible_count(&self, usz line_count)
{
	if (line_count == 0) return 0;
	sz hidden = 0;
	usz cur_s = line_count;
	usz cur_e = line_count;
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (f.start_line + 1 >= line_count || f.end_line <= f.start_line) continue;
		usz s = f.start_line + 1;
		usz e = f.end_line < line_count ? f.end_line : line_count - 1;
		if (s > e) continue;
		if (cur_s != line_count && s <= cur_e + 1)
		{
			if (e > cur_e) cur_e = e;
		}
		else
		{
			if (cur_s != line_count) hidden += (sz)(cur_e - cur_s + 1);
			cur_s = s;
			cur_e = e;
		}
	}
	if (cur_s != line_count) hidden += (sz)(cur_e - cur_s + 1);
	sz visible = (sz)line_count - hidden;
	return visible > 0 ? (usz)visible : 0;
}

fn bool FoldSet.line_hidden(&self, usz line)
{
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (line > f.start_line && line <= f.end_line) return true;
	}
	return false;
}

fn usz FoldSet.visible_line_for(&self, usz line_count, usz line)
{
	if (line_count == 0) return 0;
	if (line >= line_count) line = line_count - 1;
	usz doc = line;
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (line > f.start_line && line <= f.end_line)
		{
			doc = f.start_line;
			break;
		}
	}
	// count hidden lines strictly before doc
	sz hidden = 0;
	usz cur_s = line_count;
	usz cur_e = line_count;
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (f.start_line + 1 >= line_count || f.end_line <= f.start_line) continue;
		usz s = f.start_line + 1;
		usz e = f.end_line < line_count ? f.end_line : line_count - 1;
		if (s >= doc) continue;
		if (e >= doc) e = doc - 1;
		if (s > e) continue;
		if (cur_s != line_count && s <= cur_e + 1)
		{
			if (e > cur_e) cur_e = e;
		}
		else
		{
			if (cur_s != line_count) hidden += (sz)(cur_e - cur_s + 1);
			cur_s = s;
			cur_e = e;
		}
	}
	if (cur_s != line_count) hidden += (sz)(cur_e - cur_s + 1);
	sz row = (sz)doc - hidden;
	return row > 0 ? (usz)row : 0;
}

fn usz FoldSet.doc_line_for_row(&self, usz line_count, usz row)
{
	if (line_count == 0) return 0;
	sz doc = (sz)row;
	if (doc >= (sz)line_count) doc = (sz)line_count - 1;
	usz cur_s = line_count;
	usz cur_e = line_count;
	for (sz i = 0; i <= self.folded.len(); i++)
	{
		bool flush = i == self.folded.len();
		usz s      = line_count;
		usz e      = line_count;
		if (!flush)
		{
			FoldRange f = self.folded.entries[i];
			if (f.start_line + 1 < line_count && f.end_line > f.start_line)
			{
				s = f.start_line + 1;
				e = f.end_line < line_count ? f.end_line : line_count - 1;
			}
		}
		if (!flush && s == line_count) continue;
		if (!flush && cur_s != line_count && s <= cur_e + 1)
		{
			if (e > cur_e) cur_e = e;
			continue;
		}
		if (cur_s != line_count)
		{
			if (doc >= (sz)cur_s)
			{
				doc += (sz)(cur_e - cur_s + 1);
			}
			else
			{
				return doc > 0 ? (usz)doc : 0;
			}
			cur_s = line_count;
		}
		if (!flush)
		{
			cur_s = s;
			cur_e = e;
		}
	}
	if (doc < 0) doc = 0;
	if (doc >= (sz)line_count) doc = (sz)line_count - 1;
	return (usz)doc;
}

fn bool FoldSet.candidate_for_line(&self, usz line, FoldRange* out)
{
	bool found     = false;
	FoldRange best = { };
	for (sz i = 0; i < self.candidates.len(); i++)
	{
		FoldRange c = self.candidates.entries[i];
		if (c.start_line != line) continue;
		if (!found || c.end_line > best.end_line)
		{
			best = c;
			found = true;
		}
	}
	if (found) *out = best;
	return found;
}

fn bool FoldSet.folded_for_line(&self, usz line, FoldRange* out)
{
	bool found     = false;
	FoldRange best = { };
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (f.start_line != line) continue;
		if (!found || f.end_line > best.end_line)
		{
			best = f;
			found = true;
		}
	}
	if (found) *out = best;
	return found;
}

fn bool FoldSet.active_for_line(&self, usz line, FoldRange* out)
{
	return self.folded_for_line(line, out);
}

fn bool FoldSet.hidden_range_for_line(&self, usz line, FoldRange* out)
{
	bool found     = false;
	FoldRange best = { };
	for (sz i = 0; i < self.folded.len(); i++)
	{
		FoldRange f = self.folded.entries[i];
		if (!(line > f.start_line && line <= f.end_line)) continue;
		if (!found || f.start_line < best.start_line)
		{
			best = f;
			found = true;
		}
	}
	if (found) *out = best;
	return found;
}

fn void FoldSet.activate(&self, FoldRange range)
{
	if (self.is_folded_range(range.start_line, range.end_line)) return;
	self.folded.push(range);
	self.sort_folded();
}

fn void FoldSet.deactivate(&self, usz start_line, usz end_line)
{
	for (sz i = self.folded.len(); i > 0; i--)
	{
		sz idx = i - 1;
		if (self.folded.entries[idx].start_line == start_line && self.folded.entries[idx].end_line == end_line)
		{
			self.folded.remove_at(idx);
		}
	}
}

fn bool FoldSet.toggle_at_line(&self, usz line)
{
	FoldRange cand;
	if (self.candidate_for_line(line, &cand))
	{
		if (self.is_folded_range(cand.start_line, cand.end_line))
		{
			self.deactivate(cand.start_line, cand.end_line);
		}
		else
		{
			self.activate(cand);
		}
		return true;
	}
	FoldRange hidden;
	if (self.hidden_range_for_line(line, &hidden))
	{
		self.deactivate(hidden.start_line, hidden.end_line);
		return true;
	}
	return false;
}

fn bool FoldSet.close_at_line(&self, usz line)
{
	FoldRange cand;
	if (self.candidate_for_line(line, &cand))
	{
		if (!self.is_folded_range(cand.start_line, cand.end_line)) self.activate(cand);
		return true;
	}
	return false;
}

fn bool FoldSet.open_at_line(&self, usz line)
{
	FoldRange active;
	if (self.folded_for_line(line, &active))
	{
		self.deactivate(active.start_line, active.end_line);
		return true;
	}
	FoldRange hidden;
	if (self.hidden_range_for_line(line, &hidden))
	{
		self.deactivate(hidden.start_line, hidden.end_line);
		return true;
	}
	return false;
}

fn void FoldSet.fold_all(&self)
{
	self.folded.clear();
	for (sz i = 0; i < self.candidates.len(); i++) self.folded.push(self.candidates.entries[i]);
	self.sort_folded();
}

fn void FoldSet.unfold_all(&self)
{
	self.folded.clear();
}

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