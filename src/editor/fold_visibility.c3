module yun::editor;

import yun::card;
import yun::text;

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