module yun::git;

import std::collections::list;
import std::core::mem::alloc;
import std::math;
import yun::ui;
fn int Panel.message_prev(&self, int pos)
{
	if (pos <= 0) return 0;
	if (pos > self.message_len) pos = self.message_len;
	pos--;
	while (pos > 0 && (((int)self.message[pos] & 0xC0) == 0x80)) pos--;
	return pos;
}

fn int Panel.message_next(&self, int pos)
{
	if (pos >= self.message_len) return self.message_len;
	if (pos < 0) pos = 0;
	pos++;
	while (pos < self.message_len && (((int)self.message[pos] & 0xC0) == 0x80)) pos++;
	return pos;
}

fn void Panel.message_delete_range(&self, int start, int end)
{
	if (start < 0) start = 0;
	if (end > self.message_len) end = self.message_len;
	if (start >= end) return;
	int removed = end - start;
	for (int i = start; i < self.message_len - removed; i++)
	{
		self.message[i] = self.message[i + removed];
	}
	self.message_len -= removed;
	self.message[self.message_len] = 0;
	if (self.message_cursor >= end)
	{
		self.message_cursor -= removed;
	}
	else if (self.message_cursor > start)
	{
		self.message_cursor = start;
	}
	if (self.message_anchor >= end)
	{
		self.message_anchor -= removed;
	}
	else if (self.message_anchor > start)
	{
		self.message_anchor = start;
	}
}

fn void Panel.delete_message_selection(&self)
{
	int start = 0;
	int end   = 0;
	self.message_selection(&start, &end);
	if (start < end) self.message_delete_range(start, end);
}

fn void Panel.set_message(&self, String text)
{
	self.message_len = 0;
	for (usz i = 0; i < text.len && self.message_len < COMMIT_MAX - 1; i++)
	{
		char c = text[i];
		if (c == '\r') continue;
		self.message[self.message_len] = c;
		self.message_len++;
	}
	self.message[self.message_len] = 0;
	self.message_cursor = self.message_len;
	self.message_anchor = self.message_len;
	self.commit_scroll = 0;
}

fn void Panel.insert_char(&self, char c)
{
	if (self.message_has_selection()) self.delete_message_selection();
	if (self.message_len >= COMMIT_MAX - 1) return;
	for (int i = self.message_len; i > self.message_cursor; i--)
	{
		self.message[i] = self.message[i - 1];
	}
	self.message[self.message_cursor] = c;
	self.message_cursor++;
	self.message_anchor = self.message_cursor;
	self.message_len++;
	self.message[self.message_len] = 0;
}

fn void Panel.insert_text(&self, String text)
{
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '\r') continue;
		self.insert_char(c);
	}
}

fn void Panel.backspace(&self)
{
	if (self.message_has_selection())
	{
		self.delete_message_selection();
		return;
	}
	if (self.message_cursor <= 0) return;
	int prev = self.message_prev(self.message_cursor);
	self.message_delete_range(prev, self.message_cursor);
	self.message_cursor = prev;
	self.message_anchor = prev;
}

fn void Panel.delete_forward(&self)
{
	if (self.message_has_selection())
	{
		self.delete_message_selection();
		return;
	}
	if (self.message_cursor >= self.message_len) return;
	int next = self.message_next(self.message_cursor);
	self.message_delete_range(self.message_cursor, next);
	self.message_anchor = self.message_cursor;
}

fn void Panel.move_vertical(&self, int direction, bool select = false)
{
	int line_start = self.line_start(self.message_cursor);
	int column     = self.message_cursor - line_start;
	if (direction < 0)
	{
		if (line_start == 0) return;
		int prev_end   = line_start - 1;
		int prev_start = self.line_start(prev_end);
		int target     = prev_start + math::min(column, prev_end - prev_start);
		self.message_cursor = target;
		if (!select) self.message_anchor = target;
		return;
	}
	int line_end = self.line_end(self.message_cursor);
	if (line_end >= self.message_len) return;
	int next_start = line_end + 1;
	int next_end   = self.line_end(next_start);
	int target     = next_start + math::min(column, next_end - next_start);
	self.message_cursor = target;
	if (!select) self.message_anchor = target;
}

fn void Panel.message_move_left(&self, bool select)
{
	int target = self.message_prev(self.message_cursor);
	self.message_cursor = target;
	if (!select) self.message_anchor = target;
}

fn void Panel.message_move_right(&self, bool select)
{
	int target = self.message_next(self.message_cursor);
	self.message_cursor = target;
	if (!select) self.message_anchor = target;
}

fn void Panel.message_move_home(&self, bool select)
{
	int target = self.line_start(self.message_cursor);
	self.message_cursor = target;
	if (!select) self.message_anchor = target;
}

fn void Panel.message_move_end(&self, bool select)
{
	int target = self.line_end(self.message_cursor);
	self.message_cursor = target;
	if (!select) self.message_anchor = target;
}

fn String Panel.selected_path(&self, State* git)
{
	PanelRow* row = self.selected_row();
	if (!row) return "";
	GitEntry* entry = self.entry_for(git, row.entry);
	return entry ? entry.path : "";
}

fn bool Panel.selected_staged(&self, State* git)
{
	PanelRow* row = self.selected_row();
	return row && row.kind == PanelRowKind.FILE_STAGED;
}

fn void Panel.request_open(&self, State* git)
{
	PanelRow* row = self.selected_row();
	if (!row) return;
	GitEntry* entry = self.entry_for(git, row.entry);
	if (!entry) return;
	if (self.pending_open.len > 0) self.pending_open.free(self.allocator);
	self.pending_open = entry.abs_path.copy(self.allocator);
	self.open_pending = true;
}

fn void Panel.request_resolve(&self, State* git)
{
	PanelRow* row = self.selected_row();
	if (!row || row.kind != PanelRowKind.FILE_CONFLICT) return;
	GitEntry* entry = self.entry_for(git, row.entry);
	if (!entry) return;
	if (self.pending_resolve_rel.len > 0) self.pending_resolve_rel.free(self.allocator);
	if (self.pending_resolve_abs.len > 0) self.pending_resolve_abs.free(self.allocator);
	self.pending_resolve_rel = entry.path.copy(self.allocator);
	self.pending_resolve_abs = entry.abs_path.copy(self.allocator);
	self.resolve_pending = true;
}

fn void Panel.request_diff(&self, State* git)
{
	PanelRow* row = self.selected_row();
	if (!row) return;
	GitEntry* entry = self.entry_for(git, row.entry);
	if (!entry) return;
	bool staged = row.kind == PanelRowKind.FILE_STAGED;
	(void)git.request_diff(entry.path, entry.orig_path, staged, row.kind == PanelRowKind.FILE_UNTRACKED);
}

fn void Panel.stage_selected(&self, State* git, double now)
{
	PanelRow* row = self.selected_row();
	if (!row) return;
	GitEntry* entry = self.entry_for(git, row.entry);
	if (!entry) return;
	@pool()
	{
		String[] paths = alloc::new_array(tmem, String, 1);
		paths[0] = entry.path;
		if (row.kind == PanelRowKind.FILE_STAGED)
		{
			(void)git.unstage(paths);
		}
		else if (row.kind == PanelRowKind.FILE_UNSTAGED || row.kind == PanelRowKind.FILE_UNTRACKED)
		{
			(void)git.stage(paths);
		}
	};
	git.mark_dirty(now);
}

fn String[] collect_paths(State* git, bool staged)
{
	@pool()
	{
		List{String} list;
		list.init(tmem);
		for (sz i = 0; i < git.status.entries.len(); i++)
		{
			GitEntry* entry = &git.status.entries[i];
			if (entry.conflicted) continue;
			if (staged && entry_has_staged(entry)) list.push(entry.path);
			if (!staged && (entry_has_unstaged(entry) || entry.untracked)) list.push(entry.path);
		}
		return alloc::new_array(tmem, String, (sz)list.len());
	};
}

fn int count_paths(State* git, bool staged)
{
	int count = 0;
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (entry.conflicted) continue;
		if (staged && entry_has_staged(entry)) count++;
		if (!staged && (entry_has_unstaged(entry) || entry.untracked)) count++;
	}
	return count;
}

fn void fill_paths(State* git, bool staged, String[] out)
{
	int at = 0;
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (entry.conflicted) continue;
		if (staged && entry_has_staged(entry)) out[at++] = entry.path;
		if (!staged && (entry_has_unstaged(entry) || entry.untracked)) out[at++] = entry.path;
	}
}

fn void Panel.stage_all(&self, State* git, double now, bool staged)
{
	int count = count_paths(git, staged);
	if (count == 0) return;
	@pool()
	{
		String[] paths = alloc::new_array(tmem, String, count);
		fill_paths(git, staged, paths);
		if (staged)
		{
			(void)git.unstage(paths);
		}
		else
		{
			(void)git.stage(paths);
		}
	};
	git.mark_dirty(now);
}

fn bool Panel.can_commit(&self, State* git)
{
	if (git.busy_or_refreshing() || !git.has_status || self.message_len == 0) return false;
	for (sz i = 0; i < git.status.entries.len(); i++)
	{
		GitEntry* entry = &git.status.entries[i];
		if (!entry.conflicted && entry_has_staged(entry)) return true;
	}
	return false;
}

fn void Panel.commit(&self, State* git)
{
	if (!self.can_commit(git)) return;
	(void)git.commit(self.message_view(), false);
}

fn void Panel.amend(&self, State* git)
{
	if (git.busy || !git.has_status || git.status.initial || self.message_len == 0) return;
	(void)git.commit(self.message_view(), true);
}

fn void Panel.begin_discard(&self, State* git, double now)
{
	PanelRow* row = self.selected_row();
	if (!row) return;
	if (row.kind != PanelRowKind.FILE_UNSTAGED && row.kind != PanelRowKind.FILE_UNTRACKED) return;
	self.confirm_row = self.selected;
	if (!g_git_settings.confirm_discard)
	{
		self.open_confirm_modal();
		self.confirm_discard(git, now);
		return;
	}
	self.open_confirm_modal();
}

fn void Panel.confirm_discard(&self, State* git, double now)
{
	if (!self.confirm_open) return;
	if (self.confirm_row < 0 || self.confirm_row >= (int)self.rows.len())
	{
		self.close_confirm_modal();
		return;
	}
	PanelRow row    = self.rows[self.confirm_row];
	GitEntry* entry = self.entry_for(git, row.entry);
	if (entry)
	{
		if (row.kind == PanelRowKind.FILE_UNTRACKED)
		{
			(void)git.discard_untracked(entry.abs_path, now);
		}
		else if (row.kind == PanelRowKind.FILE_UNSTAGED)
		{
			@pool()
			{
				String[] paths = alloc::new_array(tmem, String, 1);
				paths[0] = entry.path;
				(void)git.discard(paths);
			};
		}
	}
	self.close_confirm_modal();
	self.confirm_row = -1;
	if (self.error_open) self.close_error_modal();
	git.mark_dirty(now);
}

fn void Panel.sync_actions(&self, State* git)
{
	if (git.error.kind == GitErrorKind.NONE && self.error_open) self.close_error_modal();
	if (git.action_revision == self.action_seen) return;
	self.action_seen = git.action_revision;
	if (git.action.success && git.action.kind == GitRequestKind.COMMIT) self.clear_message();
	if (git.action.success
		&& (git.action.kind == GitRequestKind.BRANCH_SWITCH || git.action.kind == GitRequestKind.BRANCH_CREATE))
	{
		self.close_branch_modal();
		self.branch_input_clear();
	}
}

fn void Panel.open_branch_picker(&self, State* git)
{
	self.branch_open = true;
	self.branch_create = false;
	if (self.branch_focus_capture == 0) self.branch_focus_capture = ui::interaction_focus_capture_overlay();
	self.branch_input_len = 0;
	self.branch_input[0] = 0;
	self.branch_scroll = 0;
	self.branch_selected = -1;
	if (self.branch_warning.len > 0)
	{
		self.branch_warning.free(self.allocator);
		self.branch_warning = "";
	}
	for (sz i = 0; i < git.branches.len(); i++)
	{
		if (git.branches[i].current)
		{
			self.branch_selected = (int)i;
			break;
		}
	}
	if (self.branch_selected < 0 && git.branches.len() > 0) self.branch_selected = 0;
	git.request_branches();
}

fn void Panel.branch_input_clear(&self)
{
	self.branch_input_len = 0;
	self.branch_input[0] = 0;
}

fn void Panel.branch_input_append(&self, char c)
{
	if (self.branch_input_len >= BRANCH_NAME_MAX - 1) return;
	self.branch_input[self.branch_input_len] = c;
	self.branch_input_len++;
	self.branch_input[self.branch_input_len] = 0;
}

fn void Panel.branch_input_backspace(&self)
{
	if (self.branch_input_len == 0) return;
	self.branch_input_len--;
	while (self.branch_input_len > 0 && (((int)self.branch_input[self.branch_input_len] & 0xC0) == 0x80))
	{
		self.branch_input_len--;
	}
	self.branch_input[self.branch_input_len] = 0;
}

fn String Panel.branch_input_view(&self)
{
	return (String)self.branch_input[0:self.branch_input_len];
}

fn void Panel.switch_selected_branch(&self, State* git)
{
	if (self.branch_selected < 0 || self.branch_selected >= (int)git.branches.len()) return;
	GitBranch* branch = &git.branches[self.branch_selected];
	if (branch.current) return;
	if (self.editors_dirty)
	{
		if (self.branch_warning.len > 0) self.branch_warning.free(self.allocator);
		self.branch_warning = "Save or discard unsaved editors first.".copy(self.allocator);
		return;
	}
	(void)git.switch_branch(branch.name);
}

fn void Panel.create_branch_from_input(&self, State* git)
{
	if (self.branch_input_len == 0) return;
	(void)git.create_branch(self.branch_input_view());
}

fn bool Panel.can_remote(&self, State* git)
{
	return !git.busy_or_refreshing() && git.is_repo && git.has_status;
}

fn bool Panel.can_push(&self, State* git)
{
	return self.can_remote(git) && git.status.branch.len > 0;
}

fn bool Panel.needs_publish(&self, State* git)
{
	return git.has_status && git.status.upstream.len == 0;
}

fn bool Panel.can_pull(&self, State* git)
{
	return self.can_push(git) && git.status.upstream.len > 0 && !self.editors_dirty;
}

fn void Panel.start_sync(&self, State* git)
{
	if (!self.can_pull(git)) return;
	(void)git.sync();
}