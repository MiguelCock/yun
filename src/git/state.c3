module yun::git;

import std::collections::list;
import std::core::mem::alloc;
import std::io::file;

const int STATUS_TIMEOUT_MS   = 30000;
const int DETECT_TIMEOUT_MS   = 10000;
const int DIFF_TIMEOUT_MS     = 60000;
const int ACTION_TIMEOUT_MS   = 120000;
const int BRANCH_TIMEOUT_MS   = 15000;
const int REMOTE_TIMEOUT_MS   = 300000;
const int HISTORY_TIMEOUT_MS  = 30000;
const usz STATUS_OUTPUT_CAP   = 4 * 1024 * 1024;
const usz DETECT_OUTPUT_CAP   = 64 * 1024;
const usz DIFF_OUTPUT_CAP     = 16 * 1024 * 1024;
const usz ACTION_OUTPUT_CAP   = 4 * 1024 * 1024;
const usz BRANCH_OUTPUT_CAP   = 512 * 1024;
const usz REMOTE_OUTPUT_CAP   = 2 * 1024 * 1024;
const usz HISTORY_OUTPUT_CAP  = 4 * 1024 * 1024;
const double PERIODIC_REFRESH = 5.0;

struct GitSettings
{
	String binary;
	bool auto_refresh;
	int debounce_ms;
	bool confirm_discard;
	String default_remote;
}

const GitSettings DEFAULT_SETTINGS = {
	.binary = "git",
	.auto_refresh = true,
	.debounce_ms = 250,
	.confirm_discard = true,
	.default_remote = "origin",
};

GitSettings g_git_settings = DEFAULT_SETTINGS;

fn GitSettings settings()
{
	return g_git_settings;
}

fn void reset_settings()
{
	g_git_settings = DEFAULT_SETTINGS;
}

fn void set_settings(GitSettings value)
{
	if (value.binary.len == 0) value.binary = "git";
	if (value.debounce_ms < 0) value.debounce_ms = 0;
	if (value.debounce_ms > 5000) value.debounce_ms = 5000;
	if (value.default_remote.len == 0) value.default_remote = "origin";
	g_git_settings = value;
}

struct State
{
	Allocator allocator;
	GitExecutor executor;
	String project_root;
	String repo_root;
	String binary;
	GitStatus status;
	bool has_status;
	ulong status_revision;
	List{GitBranch} branches;
	ulong branches_revision;
	bool branches_loaded;
	bool is_repo;
	bool checked;
	bool dirty;
	double dirty_at;
	bool refresh_requested;
	bool refreshing;
	ulong next_id;
	ulong in_flight_id;
	GitRequestKind in_flight_kind;
	GitError error;
	ulong error_revision;
	bool error_quiet;
	GitAction action;
	ulong action_revision;
	bool busy;
	bool sync_pending;
	GitDiffResult diff;
	ulong diff_revision;
	int last_cards_revision;
	double last_periodic;
	bool last_focus;
	double current_now;
	String patch_file;
	List{GitCommit} commits;
	ulong commits_revision;
	bool history_requested;
	String pending_history_path;
	List{GitCommitFile} commit_files;
	ulong commit_files_revision;
	bool commit_files_requested;
	String pending_commit_hash;
}

fn void State.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.executor.init(allocator);
	self.project_root = "";
	self.repo_root = "";
	self.binary = "";
	self.status.init(allocator);
	self.has_status = false;
	self.status_revision = 0;
	self.branches.init(allocator);
	self.branches_revision = 0;
	self.branches_loaded = false;
	self.is_repo = false;
	self.checked = false;
	self.dirty = false;
	self.dirty_at = 0.0;
	self.refresh_requested = false;
	self.refreshing = false;
	self.next_id = 1;
	self.in_flight_id = 0;
	self.in_flight_kind = GitRequestKind.STATUS;
	self.error.init(allocator);
	self.error_revision = 0;
	self.error_quiet = false;
	self.action.init(allocator);
	self.action_revision = 0;
	self.busy = false;
	self.sync_pending = false;
	self.diff.init(allocator);
	self.diff_revision = 0;
	self.last_cards_revision = -1;
	self.last_periodic = 0.0;
	self.last_focus = false;
	self.current_now = 0.0;
	self.patch_file = "";
	self.commits.init(allocator);
	self.commits_revision = 0;
	self.history_requested = false;
	self.pending_history_path = "";
	self.commit_files.init(allocator);
	self.commit_files_revision = 0;
	self.commit_files_requested = false;
	self.pending_commit_hash = "";
}

fn void State.destroy(&self)
{
	if (self.in_flight_id != 0) self.executor.cancel(self.in_flight_id);
	self.executor.stop();
	if (self.project_root.len > 0) self.project_root.free(self.allocator);
	if (self.repo_root.len > 0) self.repo_root.free(self.allocator);
	if (self.binary.len > 0) self.binary.free(self.allocator);
	self.clear_patch_file();
	self.clear_history();
	self.commits.free();
	self.commit_files.free();
	self.status.destroy();
	self.clear_branches();
	self.branches.free();
	self.error.clear();
	self.action.destroy();
	self.diff.destroy();
}

fn void State.clear_patch_file(&self)
{
	if (self.patch_file.len == 0) return;
	(void)file::delete(self.patch_file);
	self.patch_file.free(self.allocator);
	self.patch_file = "";
}

fn void State.clear_history(&self)
{
	for (sz i = 0; i < self.commits.len(); i++) self.commits[i].destroy(self.allocator);
	self.commits.clear();
	for (sz i = 0; i < self.commit_files.len(); i++) self.commit_files[i].destroy(self.allocator);
	self.commit_files.clear();
	if (self.pending_history_path.len > 0) self.pending_history_path.free(self.allocator);
	if (self.pending_commit_hash.len > 0) self.pending_commit_hash.free(self.allocator);
	self.pending_history_path = "";
	self.pending_commit_hash = "";
	self.history_requested = false;
	self.commit_files_requested = false;
}

fn void State.clear_branches(&self)
{
	for (sz i = 0; i < self.branches.len(); i++)
	{
		self.branches[i].destroy(self.allocator);
	}
	self.branches.clear();
	self.branches_revision++;
}

fn void State.clear_status(&self)
{
	GitStatus fresh;
	fresh.init(self.allocator);
	self.status.destroy();
	self.status = fresh;
	self.has_status = false;
	self.status_revision++;
}

fn void State.cancel_in_flight(&self)
{
	if (self.in_flight_id != 0) self.executor.cancel(self.in_flight_id);
	self.in_flight_id = 0;
	self.refreshing = false;
	self.busy = false;
	self.clear_patch_file();
}

fn void State.clear_diff(&self)
{
	self.diff.destroy();
	self.diff.init(self.allocator);
}

fn void State.set_project(&self, String root)
{
	self.cancel_in_flight();
	if (self.project_root.len > 0) self.project_root.free(self.allocator);
	self.project_root = root.len > 0 ? root.copy(self.allocator) : "";
	if (self.repo_root.len > 0) self.repo_root.free(self.allocator);
	self.repo_root = "";
	self.clear_diff();
	self.clear_status();
	self.clear_branches();
	self.clear_history();
	self.branches_loaded = false;
	self.checked = false;
	self.is_repo = false;
	self.dirty = root.len > 0;
	self.dirty_at = 0.0;
	self.refresh_requested = false;
	self.last_cards_revision = -1;
	self.last_periodic = 0.0;
	self.error.clear();
	self.error_quiet = false;
}

fn void State.mark_dirty(&self, double now)
{
	if (self.project_root.len == 0) return;
	self.dirty = true;
	self.dirty_at = now;
}

fn void State.refresh_now(&self, double now)
{
	if (self.project_root.len == 0) return;
	self.refresh_requested = true;
	self.dirty = true;
	self.dirty_at = now - 10.0;
}

fn bool State.busy_or_refreshing(&self)
{
	return self.busy || self.refreshing || self.in_flight_id != 0;
}

fn bool State.send(
	&self,
	GitRequestKind kind,
	String[] argv,
	int timeout_ms,
	usz output_cap,
	String path,
	String orig_path,
	bool staged,
	bool untracked,
	String rev = ""
)
{
	GitRequest request = {
		.id = self.next_id++,
		.kind = kind,
		.argv = argv,
		.timeout_ms = timeout_ms,
		.output_cap = output_cap,
		.staged = staged,
		.untracked = untracked,
		.rev = rev.len > 0 ? rev.copy(self.allocator) : "",
		.path = path.len > 0 ? path.copy(self.allocator) : "",
		.orig_path = orig_path.len > 0 ? orig_path.copy(self.allocator) : "",
	};
	if (!self.executor.submit(&request))
	{
		self.set_error(GitErrorKind.NOT_FOUND, "Could not start Git. Check the git.binary setting.", "");
		return false;
	}
	self.in_flight_id = request.id;
	self.in_flight_kind = kind;
	return true;
}

fn String first_line(String value)
{
	usz end = 0;
	while (end < value.len && value[end] != '\n' && value[end] != '\r') end++;
	return value[0:end];
}

fn bool contains_ci(String haystack, String needle)
{
	if (needle.len == 0 || haystack.len < needle.len) return false;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			char a = haystack[i + j];
			char b = needle[j];
			if (a >= 'A' && a <= 'Z') a = (char)(a + ('a' - 'A'));
			if (b >= 'A' && b <= 'Z') b = (char)(b + ('a' - 'A'));
			if (a != b)
			{
				match = false;
				break;
			}
		}
		if (match) return true;
	}
	return false;
}

fn GitErrorKind classify_error(String detail)
{
	if (contains_ci(detail, "index.lock") || contains_ci(detail, "unable to create") && contains_ci(detail, ".lock"))
	{
		return GitErrorKind.LOCKED;
	}
	if (contains_ci(
		detail,
		"authentication failed"
	) || contains_ci(
		detail,
		"could not read username"
	) || contains_ci(detail, "permission denied (publickey)") || contains_ci(detail, "terminal prompts disabled"))
	{
		return GitErrorKind.AUTH;
	}
	if (contains_ci(
		detail,
		"could not resolve host"
	) || contains_ci(
		detail,
		"unable to access"
	) || contains_ci(detail, "connection refused") || contains_ci(detail, "network is unreachable"))
	{
		return GitErrorKind.NETWORK;
	}
	if (contains_ci(detail, "conflict") || contains_ci(detail, "unmerged")) return GitErrorKind.CONFLICT;
	return GitErrorKind.COMMAND_FAILED;
}

fn String error_message(GitErrorKind kind, String detail)
{
	switch (kind)
	{
		case GitErrorKind.NOT_FOUND:
			return "Git is not installed or not on PATH.";
		case GitErrorKind.NOT_REPO:
			return "Not a Git repository.";
		case GitErrorKind.TIMEOUT:
			return "Git did not finish in time.";
		case GitErrorKind.LOCKED:
			return "The Git index is locked by another process.";
		case GitErrorKind.AUTH:
			return "Git authentication failed.";
		case GitErrorKind.NETWORK:
			return "Could not reach the Git remote.";
		case GitErrorKind.CONFLICT:
			return "Git reported unresolved conflicts.";
		case GitErrorKind.COMMAND_FAILED:
			break;
		case GitErrorKind.NONE:
			return "";
	}
	String line = first_line(detail);
	if (line.len == 0) return "Git command failed.";
	return line;
}

fn void State.set_error(&self, GitErrorKind kind, String message, String detail)
{
	if (self.error.kind == kind && self.error.message.compare_to(message) == 0) return;
	self.error.set(kind, message, detail);
	self.error_revision++;
}

fn void State.clear_error(&self)
{
	if (self.error.kind == GitErrorKind.NONE) return;
	self.error.clear();
	self.error_quiet = false;
	self.error_revision++;
}