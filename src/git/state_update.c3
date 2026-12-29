module yun::git;

fn void State.handle_result(&self, GitResult* result)
{
	if (result.id != self.in_flight_id)
	{
		result.destroy(self.allocator);
		return;
	}
	self.in_flight_id = 0;
	self.refreshing = false;
	GitRequestKind kind = result.kind;
	switch (kind)
	{
		case GitRequestKind.DETECT:
			self.handle_detect(result);
		case GitRequestKind.STATUS:
			self.handle_status(result);
		case GitRequestKind.DIFF:
			self.handle_diff(result);
		case GitRequestKind.BRANCH_LIST:
			self.handle_branch_list(result);
		case GitRequestKind.STAGE:
		case GitRequestKind.UNSTAGE:
		case GitRequestKind.DISCARD:
		case GitRequestKind.COMMIT:
		case GitRequestKind.BRANCH_SWITCH:
		case GitRequestKind.BRANCH_CREATE:
		case GitRequestKind.FETCH:
		case GitRequestKind.PULL:
		case GitRequestKind.PUSH:
		case GitRequestKind.PUBLISH:
		case GitRequestKind.MERGE_ABORT:
		case GitRequestKind.APPLY_PATCH:
			self.handle_action(result);
		case GitRequestKind.LOG:
			self.handle_log(result);
		case GitRequestKind.COMMIT_FILES:
			self.handle_commit_files(result);
	}
	if (kind == GitRequestKind.APPLY_PATCH) self.clear_patch_file();
	result.destroy(self.allocator);
	self.in_flight_id = 0;
	self.refreshing = false;
	if (self.is_repo && (self.dirty || self.refresh_requested) && !self.busy) self.dirty_at = self.current_now;
}

fn void State.pump(&self)
{
	if (self.executor.results == null) return;
	for (int i = 0; i < 8; i++)
	{
		GitResult result;
		if (!self.executor.try_pop(&result)) break;
		self.handle_result(&result);
	}
}

fn void State.update(&self, String project_root, int cards_revision, double now, bool window_focused)
{
	if (self.project_root.len == 0 || self.project_root.compare_to(project_root) != 0) return;
	self.current_now = now;
	self.pump();

	String wanted_binary = g_git_settings.binary.len > 0 ? g_git_settings.binary : "git";
	if (self.binary.len == 0 || self.binary.compare_to(wanted_binary) != 0)
	{
		self.cancel_in_flight();
		if (self.binary.len > 0) self.binary.free(self.allocator);
		self.binary = wanted_binary.copy(self.allocator);
		self.checked = false;
		self.is_repo = false;
		self.clear_status();
		self.clear_branches();
		self.branches_loaded = false;
		if (self.repo_root.len > 0) self.repo_root.free(self.allocator);
		self.repo_root = "";
		self.error.clear();
		self.error_quiet = false;
		self.dirty = true;
		self.dirty_at = now;
	}

	if (self.last_focus != window_focused)
	{
		self.last_focus = window_focused;
		if (window_focused) self.mark_dirty(now);
	}
	if (cards_revision != self.last_cards_revision)
	{
		self.last_cards_revision = cards_revision;
		self.mark_dirty(now);
	}
	if (g_git_settings.auto_refresh && self.is_repo && !self.busy_or_refreshing()
		&& now - self.last_periodic >= PERIODIC_REFRESH)
	{
		self.last_periodic = now;
		self.mark_dirty(now);
	}

	if (self.busy_or_refreshing()) return;

	bool allowed = self.refresh_requested || (g_git_settings.auto_refresh && self.dirty);
	if (!allowed) return;
	double debounce = (double)g_git_settings.debounce_ms / 1000.0;
	if (!self.refresh_requested && now - self.dirty_at < debounce) return;

	if (!self.checked)
	{
		if (!git_find_marker(self.project_root))
		{
			self.checked = true;
			self.is_repo = false;
			self.dirty = false;
			self.refresh_requested = false;
			self.clear_status();
			self.clear_error();
			self.error_quiet = false;
			return;
		}
		self.dirty = false;
		self.refresh_requested = false;
		self.start_detect();
		return;
	}
	if (!self.is_repo)
	{
		self.dirty = false;
		self.refresh_requested = false;
		if (self.error.kind == GitErrorKind.NONE) self.error_quiet = false;
		return;
	}

	if (self.history_requested)
	{
		self.start_log();
		return;
	}
	if (self.commit_files_requested)
	{
		self.start_commit_files();
		return;
	}

	if (!self.branches_loaded)
	{
		self.dirty = false;
		self.refresh_requested = false;
		self.start_branch_list();
		return;
	}

	self.dirty = false;
	self.refresh_requested = false;
	self.start_status();
}

fn void State.request_branches(&self)
{
	self.branches_loaded = false;
	self.dirty = true;
	self.refresh_requested = true;
	self.dirty_at = 0.0;
}