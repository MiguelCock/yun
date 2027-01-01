module yun::test_support;

import std::collections::list;
import std::io::path;
import std::os::process;
import yun::accessibility;
import yun::canvas;
import yun::console;
import yun::editor;
import yun::git;
import yun::imports;
import yun::input;
import yun::lsp;
import yun::minimap;
import yun::mods;
import yun::notify;
import yun::project;
import yun::search;
import yun::settings;
import yun::skin;
import yun::theme;
import yun::topbar;
import yun::ui;
import yun::workspace;

fn void init_project(project::Project* project, Allocator allocator, Path root)
{
	project.init(allocator);
	if (((String)project.root).len) ((String)project.root).free(allocator);
	project.root = (Path)root.copy(allocator);
}

fn int project_add_file(project::Project* project, TempDir* dir, String relative, String content)
{
	int index = -1;
	@pool()
	{
		Path file = dir.write_text(tmem, relative, content);
		index = project.append_card((String)file, { 0.0f, 0.0f });
	};
	return index;
}

fn void write_mod(TempDir* dir, String relative, String content)
{
	@pool()
	{
		String path = string::format(tmem, ".yun/mods/%s", relative);
		(void)dir.write_text(tmem, path, content);
	};
}

fn void init_mods(mods::Mods* registry, project::Project* project, notify::Notifier* notifier, bool* project_open)
{
	registry.init(
		mem,
		{
			.project = project,
			.notifier = notifier,
			.config = null,
			.project_open = project_open,
		}
	);
}

fn void git_run(Path root, String[] args)
{
	@pool()
	{
		List{String} command;
		command.init(tmem, args.len + 3);
		command.push("git");
		command.push("-C");
		command.push((String)root);
		foreach (String arg : args) command.push(arg);
		require_command(command.array_view(), "git");
	};
}

<*
 Initialize a deterministic Git repository with a `main` branch and test identity.
 Fails fast if `git` is missing or any setup command fails.
*>
fn void git_set_identity(Path root)
{
	String[] name = { "config", "user.name", "Yun Test" };
	git_run(root, name);
	String[] email = { "config", "user.email", "yun@example.com" };
	git_run(root, email);
}

fn void git_init_repo(Path root)
{
	String root_text = (String)root;
	String[] init    = { "git", "init", "-q", root_text };
	require_command(init, "git init");
	git_set_identity(root);
	String[] branch = { "symbolic-ref", "HEAD", "refs/heads/main" };
	git_run(root, branch);
}

fn void git_commit_all(Path root, String message)
{
	String[] add = { "add", "-A" };
	git_run(root, add);
	String[] commit = { "commit", "-q", "-m", message };
	git_run(root, commit);
}

fn String git_output(Allocator allocator, Path root, String[] args)
{
	String result = "";
	@pool()
	{
		List{String} command;
		command.init(tmem, args.len + 3);
		command.push("git");
		command.push("-C");
		command.push((String)root);
		foreach (String arg : args) command.push(arg);
		char[65536] buffer;
		String? output = process::run_capture_stdout(
			&buffer,
			command.array_view(),
			process::SpawnOptions.INHERIT_ENV | process::SpawnOptions.STDERR_TO_STDOUT
		);
		if (catch err = output) unreachable("test setup: could not run git");
		result = ((String)output).copy(allocator);
	};
	return result;
}

fn void reset_ui()
{
	input::clipboard_reset();
	accessibility::accessibility_bridge_reset_with_environment({ .no_at_bridge = false, .session_bus = false });
	ui::reset();
}

fn void reset_theme()
{
	theme::reset();
}

<*
 Reinitialize headless skin state and its global layers using `allocator`, clearing any
 previous overrides. Call inside `@pool` (typically with `tmem`) before skin-dependent
 tests and `defer skin::shutdown()` when you want to release the state within the test.
*>
fn void reset_skin(Allocator allocator)
{
	skin::init_headless(allocator);
}

fn void reset_settings()
{
	settings::reset();
}

fn void reset_topbar()
{
	topbar::reset();
}

fn void reset_canvas()
{
	canvas::reset_settings();
}

fn void reset_imports()
{
	imports::reset_settings();
}

fn void reset_editor()
{
	editor::reset_settings();
}

fn void reset_console()
{
	console::reset_settings();
}

fn void reset_git()
{
	git::reset_settings();
}

fn void reset_lsp()
{
	lsp::reset_globals();
}

<*
 Mods has no module-level mutable globals; each test owns its `mods::Mods` instance and
 must call `destroy()` (use `init_mods`/`write_mod` for fixtures). This reset exists so
 callers can use a uniform reset surface.
*>
fn void reset_mods()
{
}

fn void reset_search()
{
	search::reset_settings();
}

fn void reset_minimap()
{
	minimap::reset_settings();
}

fn void reset_workspace()
{
	workspace::reset_migrated();
}

<*
 Reset all module-level mutable test state. `settings` and `mods` are instance-owned and
 have no singleton objects; their module-level overrides are cleared here. Per-test
 `Config`/`Settings`/`Mods`/`Project` instances still need their own `destroy()` calls.
*>
fn void reset_all(Allocator allocator)
{
	reset_ui();
	reset_theme();
	reset_skin(allocator);
	reset_settings();
	reset_topbar();
	reset_canvas();
	reset_imports();
	reset_editor();
	reset_console();
	reset_git();
	reset_lsp();
	reset_mods();
	reset_search();
	reset_minimap();
	reset_workspace();
}