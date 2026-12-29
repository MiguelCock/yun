module yun::git;

import std::collections::list;
import std::core::dstring;
import std::core::mem::alloc;

fn void State.start_detect(&self)
{
	if (self.busy_or_refreshing()) return;
	String[] argv = git_detect_argv(self.allocator, self.binary, self.project_root);
	if (!self.send(GitRequestKind.DETECT, argv, DETECT_TIMEOUT_MS, DETECT_OUTPUT_CAP, "", "", false, false))
	{
		self.checked = true;
		self.is_repo = false;
		self.dirty = false;
		return;
	}
	self.refreshing = true;
}

fn void State.start_status(&self)
{
	if (self.busy_or_refreshing()) return;
	String[] argv = git_status_argv(self.allocator, self.binary, self.repo_root);
	if (!self.send(GitRequestKind.STATUS, argv, STATUS_TIMEOUT_MS, STATUS_OUTPUT_CAP, "", "", false, false))
	{
		self.dirty = false;
		return;
	}
	self.refreshing = true;
}

fn void State.start_branch_list(&self)
{
	if (self.busy_or_refreshing()) return;
	String[] argv = git_branch_list_argv(self.allocator, self.binary, self.repo_root);
	if (!self.send(GitRequestKind.BRANCH_LIST, argv, BRANCH_TIMEOUT_MS, BRANCH_OUTPUT_CAP, "", "", false, false))
	{
		self.branches_loaded = true;
		self.dirty = false;
		return;
	}
	self.refreshing = true;
}

fn void State.start_log(&self)
{
	if (self.busy_or_refreshing()) return;
	String[] argv = git_log_argv(self.allocator, self.binary, self.repo_root, self.pending_history_path);
	self.history_requested = false;
	self.refreshing = true;
	if (!self.send(GitRequestKind.LOG, argv, HISTORY_TIMEOUT_MS, HISTORY_OUTPUT_CAP, "", "", false, false))
	{
		self.refreshing = false;
		return;
	}
}

fn void State.start_commit_files(&self)
{
	if (self.busy_or_refreshing()) return;
	String[] argv = git_commit_files_argv(self.allocator, self.binary, self.repo_root, self.pending_commit_hash);
	self.commit_files_requested = false;
	self.refreshing = true;
	if (!self.send(GitRequestKind.COMMIT_FILES, argv, HISTORY_TIMEOUT_MS, HISTORY_OUTPUT_CAP, "", "", false, false))
	{
		self.refreshing = false;
		return;
	}
}

fn void State.handle_log(&self, GitResult* result)
{
	if (result.exit_code != 0)
	{
		self.set_error(GitErrorKind.COMMAND_FAILED, "Could not load Git history.", result.error.str_view());
		return;
	}
	List{GitCommit} next;
	next.init(self.allocator);
	parse_log(self.allocator, result.output.str_view(), &next);
	for (sz i = 0; i < self.commits.len(); i++) self.commits[i].destroy(self.allocator);
	self.commits.free();
	self.commits = next;
	self.commits_revision++;
}

fn void State.handle_commit_files(&self, GitResult* result)
{
	if (result.exit_code != 0)
	{
		self.set_error(GitErrorKind.COMMAND_FAILED, "Could not load commit details.", result.error.str_view());
		return;
	}
	List{GitCommitFile} next;
	next.init(self.allocator);
	parse_commit_files(self.allocator, result.output.str_view(), &next);
	for (sz i = 0; i < self.commit_files.len(); i++) self.commit_files[i].destroy(self.allocator);
	self.commit_files.free();
	self.commit_files = next;
	self.commit_files_revision++;
}

fn void State.handle_detect(&self, GitResult* result)
{
	if (result.spawn_failed)
	{
		self.checked = true;
		self.is_repo = false;
		self.dirty = false;
		self.set_error(GitErrorKind.NOT_FOUND, "Git is not installed or not on PATH.", "");
		self.error_quiet = false;
		return;
	}
	if (result.timed_out)
	{
		self.checked = true;
		self.is_repo = false;
		self.dirty = false;
		self.set_error(GitErrorKind.TIMEOUT, "Git did not respond while detecting the repository.", "");
		return;
	}
	if (result.exit_code != 0)
	{
		self.checked = true;
		self.is_repo = false;
		self.dirty = false;
		self.set_error(GitErrorKind.NOT_REPO, "Not a Git repository.", result.error.str_view());
		self.error_quiet = true;
		return;
	}
	String raw = result.output.str_view();
	usz end    = 0;
	while (end < raw.len && raw[end] != '\n' && raw[end] != '\r') end++;
	String root = trim_eol(raw[0:end]);
	if (root.len == 0)
	{
		self.checked = true;
		self.is_repo = false;
		self.dirty = false;
		self.set_error(GitErrorKind.NOT_REPO, "Not a Git repository.", "");
		self.error_quiet = true;
		return;
	}
	if (self.repo_root.len > 0) self.repo_root.free(self.allocator);
	self.repo_root = root.copy(self.allocator);
	self.checked = true;
	self.is_repo = true;
	self.branches_loaded = false;
	self.clear_branches();
	self.clear_error();
	self.dirty = true;
	self.dirty_at = 0.0;
}

fn void State.handle_status(&self, GitResult* result)
{
	if (result.spawn_failed)
	{
		self.dirty = false;
		self.set_error(GitErrorKind.NOT_FOUND, "Git is not installed or not on PATH.", "");
		return;
	}
	if (result.timed_out)
	{
		self.dirty = false;
		self.set_error(GitErrorKind.TIMEOUT, "Git status did not finish in time.", "");
		return;
	}
	if (result.exit_code != 0)
	{
		self.dirty = false;
		GitErrorKind kind = classify_error(result.error.str_view());
		self.set_error(kind, error_message(kind, result.error.str_view()), result.error.str_view());
		return;
	}

	GitStatus next;
	next.init(self.allocator);
	String data = result.output.str_view();
	if (!next.parse(self.repo_root, data))
	{
		next.destroy();
		self.dirty = false;
		self.set_error(GitErrorKind.COMMAND_FAILED, "Could not parse Git status.", "");
		return;
	}
	self.status.destroy();
	self.status = next;
	self.has_status = true;
	self.status_revision++;
	self.is_repo = true;
	self.checked = true;
	self.clear_error();
	if (self.dirty) self.dirty_at = 0.0;
}

fn void State.handle_diff(&self, GitResult* result)
{
	self.diff.destroy();
	self.diff.init(self.allocator);
	self.diff.valid = true;
	self.diff.staged = result.staged;
	self.diff.untracked = result.untracked;
	self.diff.rev = result.rev.len > 0 ? result.rev.copy(self.allocator) : "";
	self.diff.path = result.path.len > 0 ? result.path.copy(self.allocator) : "";
	self.diff.orig_path = result.orig_path.len > 0 ? result.orig_path.copy(self.allocator) : "";
	self.diff.exit_code = result.exit_code;
	self.diff.output = result.output.len() > 0 ? result.output.copy_str(self.allocator) : "";
	self.diff.error = result.error.len() > 0 ? result.error.copy_str(self.allocator) : "";
	self.diff.truncated = result.truncated;
	if (result.spawn_failed)
	{
		if (self.diff.error.len > 0) self.diff.error.free(self.allocator);
		self.diff.error = "Could not start Git".copy(self.allocator);
	}
	self.diff_revision++;
}

fn void State.handle_action(&self, GitResult* result)
{
	self.action.destroy();
	self.action.init(self.allocator);
	self.action.kind = result.kind;
	self.action.success = result.exit_code == 0 && !result.spawn_failed && !result.timed_out && !result.cancelled;
	self.action.output = result.output.len() > 0 ? result.output.copy_str(self.allocator) : "";
	self.action.error = result.error.len() > 0 ? result.error.copy_str(self.allocator) : "";
	if (result.spawn_failed || result.timed_out || result.cancelled)
	{
		if (self.action.error.len > 0) self.action.error.free(self.allocator);
		if (result.spawn_failed)
		{
			self.action.error = "Could not start Git".copy(self.allocator);
		}
		else if (result.timed_out)
		{
			self.action.error = "Git did not finish in time.".copy(self.allocator);
		}
		else
		{
			self.action.error = "Git command was cancelled.".copy(self.allocator);
		}
	}
	self.action_revision++;
	self.busy = false;
	if (self.action.success)
	{
		self.clear_error();
		if (self.action.kind == GitRequestKind.BRANCH_SWITCH || self.action.kind == GitRequestKind.BRANCH_CREATE)
		{
			self.branches_loaded = false;
			self.clear_status();
		}
	}
	else
	{
		GitErrorKind kind = classify_error(self.action.error);
		self.set_error(kind, error_message(kind, self.action.error), self.action.error);
	}
	if (self.sync_pending)
	{
		if (result.kind == GitRequestKind.PULL && self.action.success)
		{
			self.sync_pending = false;
			(void)self.push(false);
		}
		else if (!self.action.success)
		{
			self.sync_pending = false;
		}
	}
	self.mark_dirty(self.current_now);
}

fn void State.handle_branch_list(&self, GitResult* result)
{
	self.branches_loaded = true;
	if (result.spawn_failed)
	{
		self.dirty = false;
		self.set_error(GitErrorKind.NOT_FOUND, "Git is not installed or not on PATH.", "");
		return;
	}
	if (result.timed_out)
	{
		self.dirty = false;
		self.set_error(GitErrorKind.TIMEOUT, "Git did not finish listing branches.", "");
		return;
	}
	if (result.exit_code != 0)
	{
		self.dirty = false;
		GitErrorKind kind = classify_error(result.error.str_view());
		self.set_error(kind, error_message(kind, result.error.str_view()), result.error.str_view());
		return;
	}
	List{GitBranch} next;
	next.init(self.allocator);
	if (!parse_branches(self.allocator, result.output.str_view(), &next))
	{
		for (sz i = 0; i < next.len(); i++) next[i].destroy(self.allocator);
		next.free();
		self.dirty = false;
		self.set_error(GitErrorKind.COMMAND_FAILED, "Could not parse Git branches.", "");
		return;
	}
	self.clear_branches();
	self.branches.free();
	self.branches = next;
	self.branches_revision++;
	self.clear_error();
	self.dirty = true;
	self.dirty_at = 0.0;
}