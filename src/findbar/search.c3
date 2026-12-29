module yun::findbar;

import std::collections::list;
import yun::find;
import yun::text;
import yun::vim;

fn void FindBar.research(&self, PieceTable* table)
{
	usz count = find::collect_matches(
		table,
		self.query_view(),
		self.case_sensitive,
		self.whole_word,
		find::MATCH_COUNT_CAP,
		&self.starts
	);
	self.total = (int)count;
	self.capped = count >= find::MATCH_COUNT_CAP;
	self.current = self.backward && self.total > 0 ? self.total - 1 : 0;
	if (self.vim_search && self.total > 0)
	{
		if (self.backward)
		{
			for (int i = self.total - 1; i >= 0; i--)
			{
				if (self.starts[(sz)i] < self.origin)
				{
					self.current = i;
					break;
				}
			}
		}
		else
		{
			for (int i = 0; i < self.total; i++)
			{
				if (self.starts[(sz)i] >= self.origin)
				{
					self.current = i;
					break;
				}
			}
		}
	}
	self.needs_search = false;
}

fn bool FindBar.repeat(&self, PieceTable* table, usz cursor, bool opposite, usz* out_start)
{
	if (self.query_len == 0) return false;
	bool backward = self.backward ^ opposite;
	usz start     = 0;
	if (backward)
	{
		if (!find::prev_match(table, cursor, self.query_view(), self.case_sensitive, self.whole_word, &start))
		{
			return false;
		}
	}
	else
	{
		usz from = cursor < table.length() ? cursor + 1 : cursor;
		if (!find::next_match(table, from, self.query_view(), self.case_sensitive, self.whole_word, &start))
		{
			return false;
		}
	}
	*out_start = start;
	return true;
}

fn usz FindBar.current_start(&self)
{
	if (self.current < 0 || self.current >= (int)self.starts.len()) return 0;
	return self.starts[self.current];
}

fn bool FindBar.move_next(&self)
{
	if (self.total == 0) return false;
	self.current++;
	if (self.current >= self.total) self.current = 0;
	return true;
}

fn bool FindBar.move_prev(&self)
{
	if (self.total == 0) return false;
	self.current--;
	if (self.current < 0) self.current = self.total - 1;
	return true;
}

fn void FindBar.mark_dirty(&self)
{
	self.needs_search = true;
}

fn void remap_find_position(usz* position, usz start, usz old_len, usz new_len)
{
	usz pos = *position;
	if (pos <= start) return;
	if (pos < start + old_len)
	{
		*position = start + new_len;
		return;
	}
	*position = pos - old_len + new_len;
}

fn bool FindBar.replace_current(
	&self,
	PieceTable* table,
	History* history,
	double now,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null
)
{
	if (self.total == 0 || self.needs_search) return false;
	usz start       =  self.current_start();
	usz query_len   =  self.query_view().len;
	usz replace_len =  self.replace_view().len;
	sz history_mark = -1;
	if (vim_state) history_mark = vim_state.begin_external_history_edit(history);
	find::replace_at(table, history, start, query_len, self.replace_view(), now);
	if (vim_state) vim_state.end_external_history_edit(history, history_mark);
	if (cursor) remap_find_position(cursor, start, query_len, replace_len);
	if (selection_anchor) remap_find_position(selection_anchor, start, query_len, replace_len);
	self.needs_search = true;
	return true;
}

fn usz FindBar.replace_all(
	&self,
	PieceTable* table,
	History* history,
	double now,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null
)
{
	if (self.query_len == 0) return 0;
	List{usz} matches;
	matches.init(self.allocator);
	defer matches.free();
	(void)find::collect_matches(
		table,
		self.query_view(),
		self.case_sensitive,
		self.whole_word,
		find::MATCH_COUNT_CAP,
		&matches
	);
	usz query_len   =  self.query_view().len;
	usz replace_len =  self.replace_view().len;
	sz history_mark = -1;
	if (vim_state && matches.len() > 0) history_mark = vim_state.begin_external_history_edit(history);
	history.break_coalescing();
	for (sz i = matches.len(); i > 0; i--)
	{
		usz start = matches[i - 1];
		(void)history.replace(table, start, query_len, self.replace_view(), now);
		if (cursor) remap_find_position(cursor, start, query_len, replace_len);
		if (selection_anchor) remap_find_position(selection_anchor, start, query_len, replace_len);
	}
	if (vim_state && matches.len() > 0) vim_state.end_external_history_edit(history, history_mark);
	self.needs_search = true;
	return (usz)matches.len();
}