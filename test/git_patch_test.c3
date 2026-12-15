module yun::git @test;

import std::io::path;
import yun::test_support;

fn void test_hunk_patch_builder()
{
	DiffFile diff;
	diff.init(mem);
	defer diff.destroy();
	String data = "diff --git a/file.c3 b/file.c3\n"
		"--- a/file.c3\n"
		"+++ b/file.c3\n"
		"@@ -1,3 +1,3 @@\n"
		" module test;\n"
		"-int value = 1;\n"
		"+int value = 2;\n"
		" \n";
	assert(diff.parse(data));
	String patch = build_hunk_patch(mem, &diff, 0, "file.c3");
	defer patch.free(mem);
	assert(patch.contains("diff --git a/file.c3 b/file.c3\n"));
	assert(patch.contains("--- a/file.c3\n"));
	assert(patch.contains("+++ b/file.c3\n"));
	assert(patch.contains("@@ -1,3 +1,3 @@\n"));
	assert(patch.contains("-int value = 1;\n"));
	assert(patch.contains("+int value = 2;\n"));
}

fn void test_hunk_apply_integration()
{
	test_support::require_tool("git");
	test_support::TempDir repo = test_support::temp_dir(tmem, "git-patch");
	defer test_support::temp_dir_cleanup(&repo);
	String content = "module test;\n";
	for (int i = 0; i < 10; i++) content = string::format(tmem, "%sint line%d = 0;\n", content, i);
	content = string::format(tmem, "%sint top = 1;\n", content);
	for (int i = 0; i < 10; i++) content = string::format(tmem, "%sint more%d = 0;\n", content, i);
	content = string::format(tmem, "%sint bottom = 1;\n", content);
	(void)repo.write_text(tmem, "file.c3", content);
	test_support::git_init_repo(repo.path);
	test_support::git_commit_all(repo.path, "base");

	String modified = "module test;\n";
	for (int i = 0; i < 10; i++) modified = string::format(tmem, "%sint line%d = 0;\n", modified, i);
	modified = string::format(tmem, "%sint top = 2;\n", modified);
	for (int i = 0; i < 10; i++) modified = string::format(tmem, "%sint more%d = 0;\n", modified, i);
	modified = string::format(tmem, "%sint bottom = 2;\n", modified);
	(void)repo.write_text(tmem, "file.c3", modified);

	String[] diff_args = { "diff", "--no-color", "--no-ext-diff", "--unified=3", "--", "file.c3" };
	String diff_text   = test_support::git_output(tmem, repo.path, diff_args);
	defer diff_text.free(tmem);
	DiffFile diff;
	diff.init(mem);
	defer diff.destroy();
	assert(diff.parse(diff_text));
	assert(diff.hunks.len() == 2);
	String patch = build_hunk_patch(mem, &diff, 0, "file.c3");
	defer patch.free(mem);
	assert(patch.len > 0);
	Path patch_file = repo.write_text(tmem, "selected.patch", patch);
	String[] apply  = { "apply", "--cached", (String)patch_file };
	test_support::git_run(repo.path, apply);
	String[] staged_args = { "diff", "--cached", "--", "file.c3" };
	String staged        = test_support::git_output(tmem, repo.path, staged_args);
	defer staged.free(tmem);
	assert(staged.contains("int top = 2;"));
	assert(!staged.contains("int bottom = 2;"));
	String[] unstaged_args = { "diff", "--", "file.c3" };
	String unstaged        = test_support::git_output(tmem, repo.path, unstaged_args);
	defer unstaged.free(tmem);
	assert(unstaged.contains("int bottom = 2;"));
	assert(!unstaged.contains("int top = 2;"));
}