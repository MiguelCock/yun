module yun::git;

import std::collections::list;
import std::core::mem::alloc;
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
		self.confirm_open = true;
		self.confirm_discard(git, now);
		return;
	}
	self.confirm_open = true;
}

fn void Panel.confirm_discard(&self, State* git, double now)
{
	if (!self.confirm_open) return;
	if (self.confirm_row < 0 || self.confirm_row >= (int)self.rows.len())
	{
		self.confirm_open = false;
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
	self.confirm_open = false;
	self.confirm_row = -1;
	self.error_open = false;
	git.mark_dirty(now);
}

fn void Panel.sync_actions(&self, State* git)
{
	if (git.error.kind == GitErrorKind.NONE) self.error_open = false;
	if (git.action_revision == self.action_seen) return;
	self.action_seen = git.action_revision;
	if (git.action.success && git.action.kind == GitRequestKind.COMMIT) self.clear_message();
	if (git.action.success
		&& (git.action.kind == GitRequestKind.BRANCH_SWITCH || git.action.kind == GitRequestKind.BRANCH_CREATE))
	{
		self.branch_open = false;
		self.branch_create = false;
		self.branch_input_clear();
	}
}

fn void Panel.open_branch_picker(&self, State* git)
{
	self.branch_open = true;
	self.branch_create = false;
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