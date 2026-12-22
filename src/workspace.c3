module yun::workspace;

import libc;
import std::collections::list;
import std::collections::map;
import std::encoding::json;
import std::io::file;
import std::io::path;
import std::math;
import yun::canvas;
import yun::card;
import yun::console;
import yun::editor;
import yun::project;
import yun::ui;

const String WORKSPACE_VERSION = "6";
const String WORKSPACE_DIR     = ".yun";
const String WORKSPACE_FILE    = "workspace.json";
const String WORKSPACE_TMP     = "workspace.tmp";
bool g_migrated;

struct CameraState
{
	float target_x;
	float target_y;
	float zoom;
}

struct FoldLineState
{
	int start;
	int end;
}

struct CardState
{
	String path;
	float x;
	float y;
	float w;
	float h;
	bool open;
	bool preview;
	String color;
	FoldLineState[] folds;
}

struct FolderState
{
	String path;
	bool collapsed;
	float x;
	float y;
	float w;
	float h;
	String color;
}

struct ConsoleSessionState
{
	String title;
	String cwd;
	String terminal_title;
	String[] history;
}

struct ConsoleState
{
	bool visible;
	float height;
	int active;
	ConsoleSessionState[] sessions;
}

struct ExplorerState
{
	String[] collapsed;
}

struct WorkspaceState
{
	String version;
	CameraState camera;
	CardState[] cards;
	FolderState[] folders;
	ExplorerState explorer;
	ConsoleState console;
}

fn String relative_path(Allocator allocator, String root, String abs)
{
	if (!project::path_is_inside(root, abs)) return abs.copy(allocator);
	String trimmed_root = project::path_trim_trailing_separators(root);
	if (abs.len <= trimmed_root.len) return "".copy(allocator);
	usz start = trimmed_root.len;
	char last = trimmed_root[trimmed_root.len - 1];
	if (last != '/' && last != '\\') start++;
	return abs[start..].copy(allocator);
}

fn String console_cwd_for_workspace(Allocator allocator, String root, String cwd)
{
	if (cwd.len == 0) return "";
	if (root.len > 0 && project::path_is_inside(root, cwd))
	{
		String rel = relative_path(allocator, root, cwd);
		if (rel.len == 0) return ".".copy(allocator);
		return rel;
	}
	return cwd.copy(allocator);
}

fn Path? absolute_path(Allocator allocator, String root, String rel)
{
	String trimmed_root = project::path_trim_trailing_separators(root);
	if (rel.len == 0) return (Path)trimmed_root.copy(allocator);
	return ((Path)trimmed_root).append(allocator, rel);
}

fn bool save(project::Project* project, canvas::Canvas* canvas, console::ConsoleManager* console_manager = null)
{
	if (project.root.len == 0) return false;
	@pool()
	{
		Path? dir = ((Path)(String)project.root).append(tmem, WORKSPACE_DIR);
		if (catch err = dir) return false;
		return save_at(project, canvas, console_manager, dir);
	};
}

fn bool save_at(project::Project* project, canvas::Canvas* canvas, console::ConsoleManager* console_manager, Path dir)
{
	if (project.root.len == 0) return false;

	@pool()
	{
		WorkspaceState state;
		state.version = WORKSPACE_VERSION;
		state.camera = {
			.target_x = canvas.camera.target[0],
			.target_y = canvas.camera.target[1],
			.zoom = canvas.camera.zoom,
		};

		List{CardState} cards;
		cards.init(tmem);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			FileCard card         = project.cards[i];
			usz fold_count        = card.folds ? (usz)card.folds.folded.len() : 0;
			FoldLineState[] folds = alloc::new_array(tmem, FoldLineState, (sz)fold_count);
			usz fold_len          = 0;
			for (usz f = 0; f < fold_count; f++)
			{
				FoldRange range = card.folds.folded.entries[f];
				if (range.end_line <= range.start_line) continue;
				folds[fold_len] = {
					.start = (int)range.start_line,
					.end = (int)range.end_line,
				};
				fold_len++;
			}
			cards.push(
				{
					.path = relative_path(tmem, (String)project.root, (String)card.path),
					.x = card.rect.x,
					.y = card.rect.y,
					.w = card.rect.width,
					.h = card.rect.height,
					.open = card.open,
					.preview = card.preview,
					.color = card::color_tag_key(card.color),
					.folds = folds[0:fold_len],
				}
			);
		}
		state.cards = cards.entries[0:cards.len()];

		List{FolderState} folders;
		folders.init(tmem);
		for (sz i = 0; i < project.folders.len(); i++)
		{
			Rect body = project.folders[i].body;
			folders.push(
				{
					.path = relative_path(tmem, (String)project.root, (String)project.folders[i].path),
					.collapsed = project.folders[i].collapsed,
					.x = body.x,
					.y = body.y,
					.w = body.width,
					.h = body.height,
					.color = card::color_tag_key(project.folders[i].color),
				}
			);
		}
		state.folders = folders.entries[0:folders.len()];

		ConsoleState console_state;
		console_state.visible = false;
		console_state.height = 220.0f;
		console_state.active = 0;
		console_state.sessions = alloc::new_array(tmem, ConsoleSessionState, 0);
		if (console_manager && console_manager.sessions.len() > 0)
		{
			console_state.visible = console_manager.visible;
			console_state.height = console_manager.height;
			console_state.active = console_manager.active;
			bool restore_sessions = console::settings().restore_sessions;
			bool persist_history  = console::settings().persist_history;
			if (restore_sessions)
			{
				ConsoleSessionState[] sessions = alloc::new_array(
					tmem,
					ConsoleSessionState,
					(usz)console_manager.sessions.len()
				);
				for (sz i = 0; i < console_manager.sessions.len(); i++)
				{
					ConsoleSession* session = console_manager.sessions[i];
					usz history_count       = persist_history ? (usz)session.console.history.entries.len() : 0;
					String[] history        = alloc::new_array(tmem, String, (sz)history_count);
					for (usz h = 0; h < history_count; h++)
					{
						history[h] = session.console.history.entries[(sz)h];
					}
					sessions[(usz)i] = {
						.title = session.title,
						.cwd = console_cwd_for_workspace(tmem, (String)project.root, session.console.cwd),
						.terminal_title = session.console.title,
						.history = history,
					};
				}
				console_state.sessions = sessions;
			}
		}
		String[] collapsed = alloc::new_array(tmem, String, (sz)project.explorer_collapsed.len());
		for (usz i = 0; i < (usz)project.explorer_collapsed.len(); i++)
		{
			collapsed[i] = relative_path(tmem, (String)project.root, project.explorer_collapsed[(sz)i]);
		}
		state.explorer = { .collapsed = collapsed };
		state.console = console_state;

		String json = json::marshal(tmem, state, JsonIndent.SPACE_2);

		if (catch err = path::mkdir(dir, recursive: true)) return false;

		Path? tmp = dir.append(tmem, WORKSPACE_TMP);
		if (catch err = tmp) return false;
		Path? target = dir.append(tmem, WORKSPACE_FILE);
		if (catch err = target) return false;

		if (catch err = file::save(tmp, json.ptr[0:json.len])) return false;
		if (libc::rename((ZString)tmp.ptr, (ZString)target.ptr) != 0) return false;
	};
	return true;
}

fn bool migrated()
{
	return g_migrated;
}

fn void reset_migrated()
{
	g_migrated = false;
}

fn bool load(project::Project* project, canvas::Canvas* canvas, console::ConsoleManager* console_manager = null)
{
	if (project.root.len == 0) return false;
	@pool()
	{
		Path? dir = ((Path)(String)project.root).append(tmem, WORKSPACE_DIR);
		if (catch err = dir) return false;
		return load_at(project, canvas, console_manager, dir);
	};
}

fn bool load_at(project::Project* project, canvas::Canvas* canvas, console::ConsoleManager* console_manager, Path dir)
{
	g_migrated = false;
	if (project.root.len == 0) return false;
	@pool()
	{
		Path? file_path = dir.append(tmem, WORKSPACE_FILE);
		if (catch err = file_path) return false;
		if (!path::exists(file_path)) return false;

		char[]? data = file::load(tmem, file_path);
		if (catch err = data) return false;

		WorkspaceState? parsed = json::unmarshal(tmem, (String)data, WorkspaceState);
		if (catch err = parsed) return false;
		WorkspaceState state = parsed;
		if (state.version.compare_to(
			"3"
		) != 0 && state.version.compare_to(
			"4"
		) != 0 && state.version.compare_to("5") != 0 && state.version.compare_to(WORKSPACE_VERSION) != 0) return false;
		g_migrated = state.version.compare_to(WORKSPACE_VERSION) != 0;

		HashMap{String, int} card_index;
		card_index.init(tmem, (sz)project.cards.len() + 1);
		defer card_index.free();
		for (sz i = 0; i < project.cards.len(); i++)
		{
			String card_path = (String)project.cards[i].path;
			if (card_index.has_key(card_path)) continue;
			card_index.set(card_path, (int)i);
		}

		project.clear_explorer_collapsed();
		for (usz i = 0; i < state.explorer.collapsed.len; i++)
		{
			String rel = state.explorer.collapsed[i];
			if (rel.len == 0) continue;
			Path? abs = absolute_path(tmem, (String)project.root, rel);
			if (catch err = abs) continue;
			project.set_explorer_collapsed((String)abs, true);
		}

		bool changed = false;
		for (usz i = 0; i < state.cards.len; i++)
		{
			CardState saved = state.cards[i];
			if (!math::is_finite(
				saved.x
			) || !math::is_finite(
				saved.y
			) || !math::is_finite(saved.w) || !math::is_finite(saved.h) || saved.w <= 0.0f || saved.h <= 0.0f) continue;
			Path? abs = absolute_path(tmem, (String)project.root, saved.path);
			if (catch err = abs) continue;
			int*? found =  card_index.get_ref((String)abs);
			int index   = -1;
			if (try ptr = found) index = *ptr;
			if (index < 0) continue;
			project.cards[index].rect = {
				.x = saved.x,
				.y = saved.y,
				.width = saved.w,
				.height = saved.h,
			};
			project.cards[index].open = saved.open;
			project.cards[index].preview = saved.preview;
			project.cards[index].color = card::color_tag_from_key(saved.color);
			if (saved.folds.len > 0)
			{
				editor::fold_load_begin(&project.cards[index], project.allocator);
				for (usz f = 0; f < saved.folds.len; f++)
				{
					FoldLineState range = saved.folds[f];
					if (range.start < 0 || range.end <= range.start) continue;
					editor::fold_load_range(&project.cards[index], (usz)range.start, (usz)range.end);
				}
			}
			project.cards[index].restored = true;
			changed = true;
		}

		bool body_version = state.version.compare_to("5") == 0 || state.version.compare_to(WORKSPACE_VERSION) == 0;
		for (usz i = 0; i < state.folders.len; i++)
		{
			Path? abs = absolute_path(tmem, (String)project.root, state.folders[i].path);
			if (catch err = abs) continue;
			int index = project.folder_by_path((String)abs);
			if (index >= 0)
			{
				FolderState saved = state.folders[i];
				bool valid_x      = math::is_finite(saved.x);
				bool valid_y      = math::is_finite(saved.y);
				bool valid_w      = body_version && math::is_finite(saved.w) && saved.w > 0.0f;
				bool valid_h      = body_version && math::is_finite(saved.h) && saved.h > 0.0f;
				project.folders[index].collapsed = saved.collapsed;
				project.folders[index].color = card::color_tag_from_key(saved.color);
				project.folders[index].body = {
					.x = valid_x ? saved.x : 0.0f,
					.y = valid_y ? saved.y : 0.0f,
					.width = valid_w ? saved.w : ui::pxf(project::CLUSTER_COLLAPSED_WIDTH),
					.height = valid_h ? saved.h : ui::pxf(project::CLUSTER_COLLAPSED_BODY),
				};
				changed = true;
			}
		}
		if (changed) project.invalidate_bounds();

		float camera_x                         = math::is_finite(state.camera.target_x) ? state.camera.target_x : 0.0f;
		float camera_y                         = math::is_finite(state.camera.target_y) ? state.camera.target_y : 0.0f;
		float camera_zoom                      = math::is_finite(state.camera.zoom) && state.camera.zoom > 0.0f
			? state.camera.zoom
			: 1.0f;
		canvas::CanvasSettings canvas_settings = canvas::settings();
		camera_zoom = math::clamp(camera_zoom, canvas_settings.min_zoom, canvas_settings.max_zoom);
		canvas.camera.target = { camera_x, camera_y };
		canvas.camera.zoom = camera_zoom;
		canvas.target.target = canvas.camera.target;
		canvas.target.zoom = camera_zoom;

		if (console_manager && body_version)
		{
			bool restore_sessions = console::settings().restore_sessions;
			bool persist_history  = console::settings().persist_history;
			console_manager.clear_sessions();
			if (!restore_sessions || state.console.sessions.len == 0)
			{
				(void)console_manager.add_session();
			}
			else
			{
				for (usz i = 0; i < state.console.sessions.len; i++)
				{
					ConsoleSessionState session_state = state.console.sessions[i];
					int index                         = console_manager.add_session_named(session_state.title);
					Console* restored                 = &console_manager.sessions[index].console;
					if (session_state.cwd.len > 0)
					{
						restored.restore_cwd(session_state.cwd);
					}
					if (session_state.terminal_title.len > 0)
					{
						restored.restore_title(session_state.terminal_title);
					}
					if (persist_history)
					{
						for (usz h = 0; h < session_state.history.len; h++)
						{
							restored.history.add(session_state.history[h]);
						}
					}
				}
			}
			console_manager.visible = state.console.visible;
			console_manager.height = state.console.height;
			if (console_manager.height < console::MIN_HEIGHT) console_manager.height = console::DEFAULT_HEIGHT;
			if (restore_sessions && state.console.active >= 0
				&& state.console.active < (int)console_manager.sessions.len())
			{
				console_manager.active = state.console.active;
			}
			console_manager.next_title = (int)console_manager.sessions.len() + 1;
			console_manager.sync_active_panel();
		}
	};
	return true;
}