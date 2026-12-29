module yun::test_support;

import libc;
import raylib6::rl;
import std::collections::list;
import std::encoding::base64;
import std::io::file;
import std::io::path;
import std::math::geometry;
import std::os::posix;
import std::os::process;
import std::os::win32;
import std::time;
import std::time::clock;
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

const String TINY_PNG_BASE64  = "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR42mP4z8DAAMIM/////w8AH+4F+2BscPIAAAAASUVORK5CYII=";
const String TINY_JPEG_BASE64 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAACAAIDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAABgj/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCdABykX//Z";

extern fn CInt test_support_chmod_fn(ZString path, uint mode) @cname("chmod") @feat(!WIN32);
extern fn CInt test_support_symlink_fn(ZString target, ZString link) @cname("symlink") @feat(!WIN32);
extern fn CInt test_support_fcntl_fn(CInt fd, CInt cmd, ...) @cname("fcntl") @feat(LINUX, MACOS);

int g_temp_counter;

<*
 Test support foundation for unique fixtures, fail-fast setup, tool probes, and singleton
 resets.

 Temporary directories:
 `TempDir tmp = test_support::temp_dir(tmem, "feature");`
 `defer test_support::temp_dir_cleanup(&tmp);`
 C3 has no RAII destructors, so cleanup is an explicit helper. `defer` runs on regular
 scope exits; if a test panics, the unique path is left behind rather than colliding with
 another test.

 Setup failures use `fail`, `require`, `require_command`, or `require_tool`, which panic
 through an assertion-like message instead of silently returning. `skip(reason)` writes an
 explicit `[SKIP]` line directly to process stderr and returns; callers must return after it.

 Singleton resets: `reset_ui`, `reset_theme`, `reset_skin(allocator)`, `reset_settings`,
 `reset_topbar`, `reset_canvas`, `reset_imports`, `reset_editor`, `reset_console`,
 `reset_git`, `reset_lsp`, `reset_mods`, `reset_search`, `reset_minimap`,
 `reset_workspace`, and `reset_all(allocator)`. Per-test instances (`Config`, `Settings`,
 `Project`, `Notifier`, `Mods`, `Lsp`, `Canvas`, consoles) are caller-owned; destroy them
 with their own `destroy()` calls.
*>
struct TempDir
{
	Path path;
	Allocator allocator;
	bool active;
}

fn ulong temp_process_id()
{
	$if env::WIN32:
		return (ulong)win32::getCurrentProcessId();
	$else
		return (ulong)posix::getpid();
	$endif
}

<*
 Create a unique temporary directory under the platform temp directory.
 Never uses a fixed name or `/tmp/opencode`. Fails the test if creation fails.
*>
fn CInt chmod_path(String path, uint mode)
{
	$if env::WIN32:
		(void)path;
		(void)mode;
		return -1;
	$else
		return test_support_chmod_fn(path.zstr_tcopy(), mode);
	$endif
}

fn CInt symlink_path(String target, String link)
{
	$if env::WIN32:
		(void)target;
		(void)link;
		return -1;
	$else
		return test_support_symlink_fn(target.zstr_tcopy(), link.zstr_tcopy());
	$endif
}

fn CInt fcntl_fd(CInt fd, CInt cmd, CInt arg)
{
	$if env::LINUX || env::DARWIN:
		return test_support_fcntl_fn(fd, cmd, arg);
	$else
		(void)fd;
		(void)cmd;
		(void)arg;
		return -1;
	$endif
}

fn TempDir temp_dir(Allocator allocator, String prefix = "yun-test")
{
	Path? base_opt = path::temp_directory(tmem);
	if (catch err = base_opt) unreachable("test setup: system temp directory unavailable");
	Path base = base_opt;
	for (int attempt = 0; attempt < 16; attempt++)
	{
		g_temp_counter++;
		String name = string::format(
			tmem,
			"%s-%d-%d-%d-%d",
			prefix,
			(long)temp_process_id(),
			(long)time::now(),
			(long)clock::now(),
			(long)g_temp_counter
		);
		Path? candidate_opt = base.append(tmem, name);
		if (catch err = candidate_opt) unreachable("test setup: temp path too long for %s", prefix);
		Path candidate = candidate_opt;
		bool? made     = path::mkdir(candidate, recursive: true);
		if (catch err = made) unreachable("test setup: could not create temp directory %s", (String)candidate);
		if (!(bool)made) continue;
		Path owned = (Path)((String)candidate).copy(allocator);
		return { .path = owned, .allocator = allocator, .active = true };
	}
	unreachable("test setup: could not create a unique temp directory for %s", prefix);
	return { };
}

<*
 Recursively remove a TempDir and release its path. Safe to call twice.
*>
fn void temp_dir_cleanup(TempDir* dir)
{
	if (!dir.active) return;
	(void)path::rmtree(dir.path);
	if (((String)dir.path).len) ((String)dir.path).free(dir.allocator);
	dir.path = (Path)"";
	dir.active = false;
}

fn Path join_path(Allocator allocator, Path base, String relative)
{
	Path? joined = base.append(allocator, relative);
	if (catch err = joined) unreachable("test setup: invalid path %s + %s", (String)base, relative);
	Path result = joined;
	return result;
}

fn Path TempDir.child(&self, Allocator allocator, String relative)
{
	return join_path(allocator, self.path, relative);
}

fn Path TempDir.make_dir(&self, Allocator allocator, String relative)
{
	Path full = join_path(allocator, self.path, relative);
	if (path::is_dir(full)) return full;
	if (catch err = path::mkdir(
		full,
		recursive: true
	)) unreachable("test setup: could not create directory %s", (String)full);
	assert(path::is_dir(full), "test setup: directory was not created: %s", (String)full);
	return full;
}

<*
 Write a file under the TempDir, creating parent directories as needed.
 Fails the test if the directory or file cannot be created.
*>
fn Path TempDir.write_bytes(&self, Allocator allocator, String relative, char[] content)
{
	Path full        = join_path(allocator, self.path, relative);
	Path? parent_opt = full.parent();
	if (try parent = parent_opt)
	{
		if (!path::is_dir(parent))
		{
			if (catch err = path::mkdir(
				parent,
				recursive: true
			)) unreachable("test setup: could not create directory %s", (String)parent);
			assert(path::is_dir(parent), "test setup: directory was not created: %s", (String)parent);
		}
	}
	if (catch err = file::save(full, content)) unreachable("test setup: could not write %s", (String)full);
	return full;
}

fn Path TempDir.write_text(&self, Allocator allocator, String relative, String content)
{
	return self.write_bytes(allocator, relative, content);
}

fn char[] read_file(Allocator allocator, Path path)
{
	char[]? data = file::load(allocator, (String)path);
	if (catch err = data) unreachable("test setup: could not read %s", (String)path);
	char[] result = data;
	return result;
}

fn long read_trimmed_long(Allocator allocator, Path path)
{
	char[]? data = file::load(allocator, (String)path);
	if (catch err = data) return -1;
	String text  = ((String)data).trim();
	long? parsed = text.to_long();
	if (catch err = parsed) return -1;
	return (long)parsed;
}

fn int read_pid_file(Allocator allocator, Path path)
{
	return (int)read_trimmed_long(allocator, path);
}

fn bool color_same_rgba(RLColor a, RLColor b)
{
	return (((int)a[0] & 0xFF) == ((int)b[0] & 0xFF)) && (((int)a[1] & 0xFF) == ((int)b[1] & 0xFF))
		&& (((int)a[2] & 0xFF) == ((int)b[2] & 0xFF))
		&& (((int)a[3] & 0xFF) == ((int)b[3] & 0xFF));
}

fn bool color_same_rgb(RLColor a, RLColor b)
{
	return (((int)a[0] & 0xFF) == ((int)b[0] & 0xFF)) && (((int)a[1] & 0xFF) == ((int)b[1] & 0xFF))
		&& (((int)a[2] & 0xFF) == ((int)b[2] & 0xFF));
}

fn bool color_is_rgb(RLColor color, int r, int g, int b)
{
	return (((int)color[0] & 0xFF) == r) && (((int)color[1] & 0xFF) == g) && (((int)color[2] & 0xFF) == b);
}

fn bool rects_overlap(Rect a, Rect b)
{
	float eps = 0.001f;
	return a.x + a.width > b.x + eps && b.x + b.width > a.x + eps && a.y + a.height > b.y + eps
		&& b.y + b.height > a.y + eps;
}

fn bool rect_visible(Rect r)
{
	return r.width > 0.0f && r.height > 0.0f;
}

fn bool rect_inside(Rect r, Rect bounds)
{
	return !rect_visible(
		r
	) || (r.x >= bounds.x - 0.001f && r.y >= bounds.y - 0.001f && r.x + r.width <= bounds.x + bounds.width + 0.001f
		&& r.y + r.height <= bounds.y + bounds.height + 0.001f);
}

fn bool rects_intersect(Rect a, Rect b)
{
	return rect_visible(
		a
	) && rect_visible(
		b
	) && a.x < b.x + b.width
		- 0.001f && b.x < a.x + a.width - 0.001f && a.y < b.y + b.height - 0.001f && b.y < a.y + a.height - 0.001f;
}

fn void assert_rect_inside(Rect inner, Rect outer)
{
	float eps = 0.01f;
	assert(inner.width >= -eps && inner.height >= -eps);
	assert(inner.x >= outer.x - eps && inner.y >= outer.y - eps);
	assert(inner.x + inner.width <= outer.x + outer.width + eps);
	assert(inner.y + inner.height <= outer.y + outer.height + eps);
}

fn void input_frame(String text, rl::RLKeyboardKey key, bool ctrl = false, bool shift = false, bool alt = false)
{
	input::InputState previous;
	previous.reset();
	input::InputState current;
	current.reset();
	if (text.len > 0) assert(current.push_text_utf8(text));
	if (ctrl) assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	if (shift) assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
	if (alt) assert(current.set_key(rl::RLKeyboardKey.LEFT_ALT, true));
	if (key != rl::RLKeyboardKey.NONE) assert(current.set_key(key, true));
	input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snapshot);
}

fn void input_press_key(rl::RLKeyboardKey key, bool ctrl = false, bool shift = false, bool alt = false)
{
	assert(key != rl::RLKeyboardKey.NONE);
	input_frame("", key, ctrl, shift, alt);
}

fn void input_type_text(String text)
{
	input_frame(text, rl::RLKeyboardKey.NONE);
}

<*
 Fail the current test immediately with a setup message.
*>
fn void fail(String message)
{
	unreachable("%s", message);
}

fn void require(bool condition, String message)
{
	if (!condition) fail(message);
}

<*
 Explicitly report a skipped test path. C3's test runner has no skip primitive, so this
 writes a `[SKIP]` line directly to process stderr (bypassing test output capture) and
 returns. Callers should `return` immediately after calling this.
*>
fn void skip(String reason)
{
	@pool()
	{
		String prefix  = "[SKIP] ";
		String newline = "\n";
		(void)libc::fputs(prefix.zstr_tcopy(), libc::stderr());
		(void)libc::fputs(reason.zstr_tcopy(), libc::stderr());
		(void)libc::fputs(newline.zstr_tcopy(), libc::stderr());
		(void)libc::fflush(libc::stderr());
	};
}

fn int run_process_code(String[] argv)
{
	int? code =  process::run(argv, { }, { }, process::CAPTURE, process::CAPTURE, process::CAPTURE);
	int value = -1;
	if (try result = code) value = result;
	return value;
}

fn bool command_ok(String[] argv)
{
	return run_process_code(argv) == 0;
}

fn void require_command(String[] argv, String context)
{
	int? code    =  process::run(argv, { }, { }, process::CAPTURE, process::CAPTURE, process::CAPTURE);
	int value    = -1;
	bool started =  false;
	if (try result = code)
	{
		value = result;
		started = true;
	}
	assert(started, "test setup: could not start %s (%s)", context, argv[0]);
	assert(value == 0, "test setup: %s failed with exit code %d", context, (long)value);
}

fn bool tool_available(String name)
{
	String[] probe = { name, "--version" };
	return command_ok(probe);
}

fn void require_tool(String name)
{
	if (!tool_available(name)) unreachable("test setup: required tool '%s' is not available", name);
}

<*
 Write a tiny real 2x2 PNG image under the TempDir.
*>
fn Path TempDir.write_small_png(&self, Allocator allocator, String name = "tiny.png")
{
	char[]? bytes = base64::decode(tmem, (char[])TINY_PNG_BASE64);
	if (catch err = bytes) unreachable("test setup: invalid embedded PNG fixture");
	char[] data = bytes;
	return self.write_bytes(allocator, name, data);
}

<*
 Write a tiny real 2x2 JPEG image under the TempDir.
*>
fn Path TempDir.write_small_jpeg(&self, Allocator allocator, String name = "tiny.jpg")
{
	char[]? bytes = base64::decode(tmem, (char[])TINY_JPEG_BASE64);
	if (catch err = bytes) unreachable("test setup: invalid embedded JPEG fixture");
	char[] data = bytes;
	return self.write_bytes(allocator, name, data);
}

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