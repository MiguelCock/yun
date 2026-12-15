module yun::git @test;

import std::io::path;
import yun::git_test_helpers;
import yun::test_support;

fn void test_remote_commands()
{
	String[] fetch = git_fetch_argv(mem, "git", "/repo", "origin");
	defer git_free_argv(mem, fetch);
	assert(fetch.len == 8);
	assert(fetch[1].compare_to("-c") == 0);
	assert(fetch[2].compare_to("credential.interactive=false") == 0);
	assert(fetch[6].compare_to("fetch") == 0);
	assert(fetch[7].compare_to("origin") == 0);

	String[] pull = git_pull_argv(mem, "git", "/repo");
	defer git_free_argv(mem, pull);
	assert(pull.len == 8);
	assert(pull[6].compare_to("pull") == 0);
	assert(pull[7].compare_to("--ff-only") == 0);

	String[] push = git_push_argv(mem, "git", "/repo", "origin", "main", false);
	defer git_free_argv(mem, push);
	assert(push.len == 9);
	assert(push[6].compare_to("push") == 0);
	assert(push[7].compare_to("origin") == 0);
	assert(push[8].compare_to("main") == 0);
	for (sz i = 0; i < push.len; i++) assert(!push[i].contains("--force"));

	String[] publish = git_push_argv(mem, "git", "/repo", "origin", "topic", true);
	defer git_free_argv(mem, publish);
	assert(publish.len == 10);
	assert(publish[7].compare_to("-u") == 0);
}


fn void test_remote_integration()
{
	test_support::require_tool("git");
	test_support::TempDir repo = test_support::temp_dir(tmem, "git-remote");
	defer test_support::temp_dir_cleanup(&repo);
	Path bare_path   = repo.child(tmem, "remote.git");
	Path work_path   = repo.child(tmem, "work");
	Path second_path = repo.child(tmem, "second");
	String bare      = (String)bare_path;
	String work      = (String)work_path;
	String second    = (String)second_path;

	String[] init_bare = { "git", "init", "-q", "--bare", bare };
	test_support::require_command(init_bare, "git init --bare");
	test_support::git_run(bare_path, { "symbolic-ref", "HEAD", "refs/heads/main" });
	test_support::git_init_repo(work_path);
	Path file = repo.write_text(tmem, "work/file.c3", "module test;\n");
	test_support::git_commit_all(work_path, "init");
	test_support::git_run(work_path, { "remote", "add", "origin", bare });
	test_support::git_run(work_path, { "push", "-q", "-u", "origin", "HEAD" });

	test_support::reset_git();
	defer test_support::reset_git();
	GitSettings fast = settings();
	fast.debounce_ms = 0;
	set_settings(fast);

	State state;
	state.init(mem);
	defer state.destroy();
	state.set_project(work);
	assert(git_test_helpers::wait_for_status(&state, work, 5000));
	assert(state.branches_loaded);
	assert(state.status.upstream.len > 0);

	ulong revision = state.action_revision;
	assert(state.fetch());
	assert(git_test_helpers::wait_action(&state, work, revision, 10000));
	assert(state.action.success);

	// A second clone creates a commit that the first worktree can pull.
	String[] clone = { "git", "clone", "-q", bare, second };
	test_support::require_command(clone, "git clone");
	test_support::git_run(second_path, { "config", "user.name", "Yun Test" });
	test_support::git_run(second_path, { "config", "user.email", "yun@example.com" });
	(void)repo.write_text(tmem, "second/file.c3", "module test;\n// remote change\n");
	test_support::git_commit_all(second_path, "remote change");
	test_support::git_run(second_path, { "push", "-q" });

	assert(git_test_helpers::wait_idle(&state, work, 5000));
	revision = state.action_revision;
	assert(state.pull());
	assert(git_test_helpers::wait_action(&state, work, revision, 15000));
	assert(state.action.success);
	char[] loaded = test_support::read_file(tmem, file);
	String pulled = (String)loaded;
	assert(pulled.contains("remote change"));

	assert(git_test_helpers::wait_idle(&state, work, 5000));
	assert(state.create_branch("topic"));
	assert(git_test_helpers::wait_branch(&state, work, "topic", 5000));
	(void)repo.write_text(tmem, "work/file.c3", "module test;\n// topic\n");
	test_support::git_commit_all(work_path, "topic");
	assert(git_test_helpers::wait_idle(&state, work, 5000));
	revision = state.action_revision;
	assert(state.push(true));
	assert(git_test_helpers::wait_action(&state, work, revision, 15000));
	assert(state.action.success);
	test_support::git_run(bare_path, { "rev-parse", "--verify", "topic" });
}