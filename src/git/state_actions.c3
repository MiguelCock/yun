module yun::git;

import std::core::mem::alloc;
import std::io::file;
import std::io::path;

fn bool State.switch_branch(&self, String name)
{
	if (self.busy_or_refreshing() || !self.is_repo || name.len == 0) return false;
	String[] argv = git_branch_switch_argv(self.allocator, self.binary, self.repo_root, name);
	self.busy = true;
	if (!self.send(GitRequestKind.BRANCH_SWITCH, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.create_branch(&self, String name)
{
	if (self.busy_or_refreshing() || !self.is_repo || name.len == 0) return false;
	String[] argv = git_branch_create_argv(self.allocator, self.binary, self.repo_root, name);
	self.busy = true;
	if (!self.send(GitRequestKind.BRANCH_CREATE, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn String State.default_remote(&self)
{
	return g_git_settings.default_remote.len > 0 ? g_git_settings.default_remote : "origin";
}

fn bool State.sync(&self)
{
	if (!self.has_status || self.status.upstream.len == 0 || !self.pull()) return false;
	self.sync_pending = true;
	return true;
}

fn bool State.fetch(&self)
{
	if (self.busy_or_refreshing() || !self.is_repo) return false;
	String[] argv = git_fetch_argv(self.allocator, self.binary, self.repo_root, self.default_remote());
	self.busy = true;
	if (!self.send(GitRequestKind.FETCH, argv, REMOTE_TIMEOUT_MS, REMOTE_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.pull(&self)
{
	if (self.busy_or_refreshing() || !self.is_repo || !self.has_status || self.status.branch.len == 0)
	{
		return false;
	}
	String[] argv = git_pull_argv(self.allocator, self.binary, self.repo_root);
	self.busy = true;
	if (!self.send(GitRequestKind.PULL, argv, REMOTE_TIMEOUT_MS, REMOTE_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.push(&self, bool publish)
{
	if (self.busy_or_refreshing() || !self.is_repo || !self.has_status || self.status.branch.len == 0)
	{
		return false;
	}
	String[] argv = git_push_argv(
		self.allocator,
		self.binary,
		self.repo_root,
		self.default_remote(),
		self.status.branch,
		publish
	);
	self.busy = true;
	if (!self.send(
		publish ? GitRequestKind.PUBLISH : GitRequestKind.PUSH,
		argv,
		REMOTE_TIMEOUT_MS,
		REMOTE_OUTPUT_CAP,
		"",
		"",
		false,
		false
	))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.abort_merge(&self)
{
	if (self.busy_or_refreshing() || !self.is_repo) return false;
	String[] argv = git_merge_abort_argv(self.allocator, self.binary, self.repo_root);
	self.busy = true;
	if (!self.send(GitRequestKind.MERGE_ABORT, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn void State.request_history(&self, String path)
{
	if (self.pending_history_path.len > 0) self.pending_history_path.free(self.allocator);
	self.pending_history_path = path.len > 0 ? path.copy(self.allocator) : "";
	self.history_requested = true;
	self.refresh_requested = true;
}

fn void State.request_commit_files(&self, String hash)
{
	if (self.pending_commit_hash.len > 0) self.pending_commit_hash.free(self.allocator);
	self.pending_commit_hash = hash.len > 0 ? hash.copy(self.allocator) : "";
	self.commit_files_requested = true;
	self.refresh_requested = true;
}

fn bool State.apply_patch(&self, String patch, bool reverse)
{
	if (self.busy_or_refreshing() || !self.is_repo || patch.len == 0) return false;
	Path? temp = path::temp_directory(tmem);
	if (catch err = temp) return false;
	String patch_file = string::format(self.allocator, "%s/yun_git_patch_%d.patch", (String)temp, (long)self.next_id);
	if (catch err = file::save(patch_file, patch))
	{
		patch_file.free(self.allocator);
		return false;
	}
	self.clear_patch_file();
	self.patch_file = patch_file;
	String[] argv = git_apply_patch_argv(self.allocator, self.binary, self.repo_root, self.patch_file, reverse);
	self.busy = true;
	if (!self.send(GitRequestKind.APPLY_PATCH, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.clear_patch_file();
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.request_commit_diff(&self, String rev, String path, String orig_path)
{
	if (self.busy_or_refreshing() || !self.is_repo || rev.len == 0) return false;
	String[] argv = git_show_diff_argv(self.allocator, self.binary, self.repo_root, rev, path, orig_path);
	if (!self.send(GitRequestKind.DIFF, argv, DIFF_TIMEOUT_MS, DIFF_OUTPUT_CAP, path, orig_path, false, false, rev))
	{
		return false;
	}
	self.refreshing = true;
	return true;
}

fn bool State.request_diff(&self, String path, String orig_path, bool staged, bool untracked)
{
	if (self.busy_or_refreshing() || !self.is_repo) return false;
	String[] argv = git_diff_argv(self.allocator, self.binary, self.repo_root, path, orig_path, staged, untracked);
	if (!self.send(GitRequestKind.DIFF, argv, DIFF_TIMEOUT_MS, DIFF_OUTPUT_CAP, path, orig_path, staged, untracked))
	{
		return false;
	}
	self.refreshing = true;
	return true;
}

fn bool State.stage(&self, String[] paths)
{
	if (self.busy_or_refreshing() || !self.is_repo || paths.len == 0) return false;
	String[] argv = git_stage_argv(self.allocator, self.binary, self.repo_root, paths);
	self.busy = true;
	if (!self.send(GitRequestKind.STAGE, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.unstage(&self, String[] paths)
{
	if (self.busy_or_refreshing() || !self.is_repo || paths.len == 0) return false;
	bool initial  = self.has_status && self.status.initial;
	String[] argv = git_unstage_argv(self.allocator, self.binary, self.repo_root, paths, initial);
	self.busy = true;
	if (!self.send(GitRequestKind.UNSTAGE, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.discard(&self, String[] paths)
{
	if (self.busy_or_refreshing() || !self.is_repo || paths.len == 0) return false;
	String[] argv = git_discard_argv(self.allocator, self.binary, self.repo_root, paths);
	self.busy = true;
	if (!self.send(GitRequestKind.DISCARD, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}

fn bool State.discard_untracked(&self, String abs_path, double now)
{
	if (catch err = file::delete(abs_path)) return false;
	self.mark_dirty(now);
	self.refresh_requested = true;
	return true;
}

fn bool State.commit(&self, String message, bool amend)
{
	if (self.busy_or_refreshing() || !self.is_repo || message.len == 0) return false;
	String[] argv = git_commit_argv(self.allocator, self.binary, self.repo_root, message, amend);
	self.busy = true;
	if (!self.send(GitRequestKind.COMMIT, argv, ACTION_TIMEOUT_MS, ACTION_OUTPUT_CAP, "", "", false, false))
	{
		self.busy = false;
		return false;
	}
	return true;
}