module yun::git @test;

import std::io::path;
import yun::git_test_helpers;
import yun::test_support;

fn void test_conflict_resolution_integration()
{
	test_support::require_tool("git");
	test_support::TempDir repo = test_support::temp_dir(tmem, "git-conflict");
	defer test_support::temp_dir_cleanup(&repo);
	String root = (String)repo.path;
	Path file   = repo.write_text(tmem, "file.c3", "module test;\nint value = 1;\n");
	test_support::git_init_repo(repo.path);
	test_support::git_commit_all(repo.path, "base");
	test_support::git_run(repo.path, { "switch", "-c", "other" });
	(void)repo.write_text(tmem, "file.c3", "module test;\nint value = 2;\n");
	test_support::git_commit_all(repo.path, "other");
	test_support::git_run(repo.path, { "switch", "main" });
	(void)repo.write_text(tmem, "file.c3", "module test;\nint value = 3;\n");
	test_support::git_commit_all(repo.path, "main");
	String[] merge = { "git", "-C", root, "merge", "other" };
	assert(!test_support::command_ok(merge));

	test_support::reset_git();
	defer test_support::reset_git();
	GitSettings fast = settings();
	fast.debounce_ms = 0;
	set_settings(fast);

	State state;
	state.init(mem);
	defer state.destroy();
	state.set_project(root);
	assert(git_test_helpers::wait_for_status(&state, root, 5000));
	GitEntry* entry = state.status.find_abs((String)file);
	assert(entry != null);
	assert(entry.conflicted);

	ConflictView view;
	view.init(mem);
	defer view.destroy();
	view.open_file(entry.path, entry.abs_path);
	assert(view.blocks.len() == 1);
	view.choices.set(0, ConflictChoice.CURRENT);
	ulong revision        = state.action_revision;
	ulong status_revision = state.status_revision;
	view.save(&state);
	assert(git_test_helpers::wait_action(&state, root, revision, 5000));
	assert(state.action.success);
	view.sync_action(&state);
	assert(git_test_helpers::wait_status_revision(&state, root, status_revision, 5000));
	for (sz i = 0; i < state.status.entries.len(); i++)
	{
		assert(!state.status.entries[i].conflicted);
	}

	assert(git_test_helpers::wait_idle(&state, root, 5000));
	revision = state.action_revision;
	assert(state.abort_merge());
	assert(git_test_helpers::wait_action(&state, root, revision, 5000));
	assert(state.action.success);
	assert(git_test_helpers::wait_idle(&state, root, 5000));
	assert(git_test_helpers::wait_for_status(&state, root, 5000));
	GitEntry* aborted = state.status.find_abs((String)file);
	assert(aborted == null || !aborted.conflicted);
}