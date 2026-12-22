module yun::project;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::io::path;
import std::math;
import yun::card;
import yun::editor;
import yun::gitignore;
import yun::spatial;
import yun::vim;

const int ROOT_FOLDER               = -1;
const double POLL_SECONDS           =  1.0;
const float CLUSTER_PADDING         =  34.0f;
const float CLUSTER_TITLE_HEIGHT    =  38.0f;
const float CLUSTER_COLLAPSED_WIDTH =  240.0f;
const float CLUSTER_COLLAPSED_BODY  =  140.0f;
const float CLUSTER_GAP             =  16.0f;
const float CARD_GAP                =  16.0f;
const int CLUSTER_COLUMNS           =  3;
const String[] IGNORED_NAMES        =  { ".git", ".gitmodules", ".yun", "build", "out", "node_modules" };
const float DRAW_CULL_MARGIN        =  64.0f;
const int STACK_CARDS               =  10;
const float STACK_GAP               =  6.0f;
const float STACK_DIAGONAL_X        =  22.0f;
const float STACK_FAN_X             =  40.0f;

enum CardLayout : int
{
	GRID,
	DECK,
	FAN,
}
const float CARD_MIN_DRAW_PX        = 3.0f;
const float CARD_LOD_MIN_PX         = 48.0f;
const float CARD_DETAIL_MIN_PX      = 180.0f;
const float CLUSTER_TEXT_MIN_ZOOM   = 0.45f;
const double DOUBLE_CLICK_SECONDS   = 0.35;
const float DOUBLE_CLICK_DIST       = 6.0f;
const usz OPEN_SCAN_BUDGET          = 64;
const usz OPEN_BUILD_BUDGET         = 4096;
const double JUMP_HIGHLIGHT_SECONDS = 1.0;
const int JUMP_HIGHLIGHT_ALPHA      = 80;

enum OpenPhase : int
{
	SCAN,
	SORT,
	BUILD_FOLDERS,
	BUILD_CARDS,
	LAYOUT,
	DONE,
	FAILED,
}

enum Dir : int
{
	LEFT,
	RIGHT,
	UP,
	DOWN,
}

struct NavItem
{
	bool folder;
	int index;
}

struct OpenJob
{
	Allocator allocator;
	Project* project;
	Path root;
	PathList entries;
	List{Path} pending;
	List{Path} submodules;
	gitignore::Gitignore ignore;
	OpenPhase phase;
	bool cancelled;
	bool skip_nested;
	usz scanned_dirs;
	usz build_cursor;
}

faultdef COPY_FAILED;
faultdef RESOLVE_FAILED;

struct FolderCluster
{
	Path path;
	Rect bounds;
	Rect body;
	bool collapsed;
	int parent;
	bool bounds_valid;
	int card_count;
	card::ColorTag color;
}

struct CardDragOrigin
{
	int index;
	Rect rect;
}

struct Project
{
	Path root;
	List{FileCard} cards;
	List{FolderCluster} folders;
	HashMap{String, int} folder_index;
	Allocator allocator;
	int focused;
	int selected;
	int selected_cluster;
	int current_folder;
	List{int} selection_group;
	List{String} explorer_collapsed;
	bool selection_cleared;
	bool marquee_active;
	bool marquee_dragging;
	bool marquee_holding;
	RLVector2 marquee_start_world;
	RLVector2 marquee_end_world;
	float marquee_threshold;
	bool grabbing;
	bool grab_accum_valid;
	bool grab_moved;
	RLVector2 grab_accum;
	bool focus_toggle_requested;
	int hover_card;
	bool drag_card;
	int drag_index;
	List{CardDragOrigin} drag_group;
	List{Rect} drag_drop_bounds;
	int drag_drop_target;
	bool drag_card_moved;
	bool drag_collapse_on_release;
	bool drop_failed;
	bool drag_cluster;
	int drag_cluster_index;
	bool drag_cluster_title;
	bool cluster_moved;
	RLVector2 drag_world;
	RLVector2 drag_origin_world;
	Rect drag_origin_rect;
	Rect drag_cluster_origin_bounds;
	double last_input_time;
	double last_poll;
	double poll_seconds;
	double jump_highlight_seconds;
	bool external_reload;
	bool sleep_editors;
	bool autosave_enabled;
	double autosave_interval;
	double last_autosave;
	int pending_reload;
	int pending_close;
	bool resizing;
	int resize_card;
	int resize_handle;
	RLVector2 resize_origin_world;
	Rect resize_origin_rect;
	bool selecting;
	double last_click_time;
	RLVector2 last_click_pos;
	int click_count;
	String jump_path;
	usz jump_line;
	double jump_until;
	int awake_count;
	int asleep_count;
	int stat_visible_cards;
	int stat_hidden_cards;
	int stat_culled_cards;
	int cards_revision;
	int order_revision;
	bool skip_nested_repos;
	CardLayout card_layout;
	bool editing;
	int focus_card;
	int focus_saved_focused;
	Rect focus_saved_rect;
	RLCamera2D focus_saved_camera;
	RLCamera2D focus_saved_target;
	float focus_screen_w;
	float focus_screen_h;
	float focus_right_reserve;
	float focus_left_panel_dock;
	float focus_right_obstacle;
	spatial::Grid grid;
	bool grid_dirty;
	bool content_bounds_valid;
	Rect content_bounds_cache;
	int bounds_batch_depth;
	bool bounds_batch_pending;
	int hover_cluster;
	EditorMetrics card_metrics;
	vim::State vim_state;
	bool vim_fold_pending;
	String clipboard;
}

fn void Project.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.cards.init(allocator);
	self.folders.init(allocator);
	self.folder_index.init(allocator);
	self.selection_group.init(allocator);
	self.explorer_collapsed.init(allocator);
	self.focused = -1;
	self.selected = -1;
	self.selected_cluster = -1;
	self.current_folder = ROOT_FOLDER;
	self.selection_cleared = false;
	self.marquee_active = false;
	self.marquee_dragging = false;
	self.marquee_holding = false;
	self.marquee_start_world = { 0.0f, 0.0f };
	self.marquee_end_world = { 0.0f, 0.0f };
	self.marquee_threshold = 0.0f;
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.grab_accum = { 0.0f, 0.0f };
	self.focus_toggle_requested = false;
	self.drag_card = false;
	self.drag_group.init(allocator);
	self.drag_drop_bounds.init(allocator);
	self.drag_drop_target = ROOT_FOLDER;
	self.drag_card_moved = false;
	self.drag_collapse_on_release = false;
	self.drop_failed = false;
	self.drag_cluster = false;
	self.drag_cluster_title = false;
	self.last_poll = 0.0;
	self.poll_seconds = POLL_SECONDS;
	self.jump_highlight_seconds = JUMP_HIGHLIGHT_SECONDS;
	self.external_reload = true;
	self.sleep_editors = true;
	self.autosave_enabled = false;
	self.autosave_interval = 30.0;
	self.last_autosave = 0.0;
	self.pending_reload = -1;
	self.pending_close = -1;
	self.resizing = false;
	self.selecting = false;
	self.last_click_time = -1000.0;
	self.last_click_pos = { 0.0f, 0.0f };
	self.click_count = 0;
	self.jump_path = "";
	self.jump_line = 0;
	self.jump_until = 0.0;
	self.awake_count = 0;
	self.asleep_count = 0;
	self.stat_visible_cards = 0;
	self.stat_hidden_cards = 0;
	self.stat_culled_cards = 0;
	self.cards_revision = 0;
	self.order_revision = 0;
	self.skip_nested_repos = true;
	self.card_layout = CardLayout.DECK;
	self.editing = false;
	self.focus_card = -1;
	self.focus_saved_focused = -1;
	self.focus_screen_w = 0.0f;
	self.focus_screen_h = 0.0f;
	self.focus_right_reserve = 0.0f;
	self.focus_left_panel_dock = 0.0f;
	self.focus_right_obstacle = 0.0f;
	self.grid.init(allocator, spatial::CELL_SIZE);
	self.grid_dirty = true;
	self.content_bounds_valid = false;
	self.bounds_batch_depth = 0;
	self.bounds_batch_pending = false;
	self.hover_card = -1;
	self.hover_cluster = -1;
	self.drag_index = -1;
	self.resize_card = -1;
	self.card_metrics = editor::default_metrics();
	self.clipboard = "";
	self.vim_state.init(allocator);
	self.vim_state.enable_clipboard();
	self.vim_fold_pending = false;
	Path? cwd = path::cwd(allocator);
	if (catch err = cwd)
	{
		self.root = (Path)"";
		return;
	}
	Path cwd_path      = cwd;
	String trimmed_cwd = path_trim_trailing_separators((String)cwd_path);
	self.root = (Path)trimmed_cwd.copy(allocator);
	cwd_path.free(allocator);
}

fn void Project.destroy_card(&self, FileCard* card)
{
	editor::destroy_buffer(card, self.allocator);
	editor::destroy_folds(card, self.allocator);
	if (((String)card.path).len) ((String)card.path).free(self.allocator);
	if (card.name.len) card.name.free(self.allocator);
}

fn void Project.clear_explorer_collapsed(&self)
{
	for (sz i = 0; i < self.explorer_collapsed.len(); i++)
	{
		if (self.explorer_collapsed[i].len > 0) self.explorer_collapsed[i].free(self.allocator);
	}
	self.explorer_collapsed.clear();
}

fn bool Project.explorer_folder_collapsed(&self, String path)
{
	for (sz i = 0; i < self.explorer_collapsed.len(); i++)
	{
		if (self.explorer_collapsed[i].compare_to(path) == 0) return true;
	}
	return false;
}

fn void Project.set_explorer_collapsed(&self, String path, bool collapsed)
{
	for (sz i = 0; i < self.explorer_collapsed.len(); i++)
	{
		if (self.explorer_collapsed[i].compare_to(path) != 0) continue;
		if (collapsed) return;
		self.explorer_collapsed[i].free(self.allocator);
		self.explorer_collapsed.remove_at(i);
		return;
	}
	if (collapsed && path.len > 0) self.explorer_collapsed.push(path.copy(self.allocator));
}

fn void Project.destroy_cards(&self)
{
	for (sz i = 0; i < self.cards.len(); i++)
	{
		self.destroy_card(&self.cards[i]);
	}
	self.cards.clear();
}

fn void Project.destroy_folders(&self)
{
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if (((String)self.folders[i].path).len) ((String)self.folders[i].path).free(self.allocator);
	}
	self.folders.clear();
	self.folder_index.clear();
}

fn void Project.destroy(&self)
{
	self.vim_state.destroy();
	if (self.clipboard.len > 0) self.clipboard.free(self.allocator);
	self.clipboard = "";
	self.destroy_cards();
	self.destroy_folders();
	self.clear_explorer_collapsed();
	self.explorer_collapsed.free();
	self.cards.free();
	self.folders.free();
	self.folder_index.free();
	self.selection_group.free();
	self.drag_group.free();
	self.drag_drop_bounds.free();
	self.grid.destroy();
	self.clear_jump();
	if (((String)self.root).len) ((String)self.root).free(self.allocator);
}

fn void Project.reset(&self)
{
	self.discard_ephemeral(-1);
	self.destroy_cards();
	self.destroy_folders();
	self.cards_revision++;
	self.order_revision = 0;
	self.focused = -1;
	self.selected = -1;
	self.selected_cluster = -1;
	self.current_folder = ROOT_FOLDER;
	self.selection_group.clear();
	self.clear_explorer_collapsed();
	self.selection_cleared = false;
	self.marquee_active = false;
	self.marquee_dragging = false;
	self.marquee_holding = false;
	self.marquee_start_world = { 0.0f, 0.0f };
	self.marquee_end_world = { 0.0f, 0.0f };
	self.marquee_threshold = 0.0f;
	self.focus_card = -1;
	self.focus_saved_focused = -1;
	self.grabbing = false;
	self.grab_accum_valid = false;
	self.grab_moved = false;
	self.grab_accum = { 0.0f, 0.0f };
	self.focus_toggle_requested = false;
	self.drag_card = false;
	self.drag_group.clear();
	self.drag_drop_bounds.clear();
	self.drag_drop_target = ROOT_FOLDER;
	self.drag_card_moved = false;
	self.drag_collapse_on_release = false;
	self.drop_failed = false;
	self.drag_cluster = false;
	self.drag_cluster_title = false;
	self.cluster_moved = false;
	self.selecting = false;
	self.click_count = 0;
	self.hover_card = -1;
	self.hover_cluster = -1;
	self.drag_index = -1;
	self.resize_card = -1;
	self.vim_state.reset();
	self.vim_fold_pending = false;
	if (self.clipboard.len > 0) self.clipboard.free(self.allocator);
	self.clipboard = "";
	self.grid_dirty = true;
	self.content_bounds_valid = false;
	if (self.bounds_batch_depth == 0) self.bounds_batch_pending = false;
	self.clear_jump();
}

fn void Project.begin_bounds_batch(&self)
{
	self.bounds_batch_depth++;
}

fn void Project.end_bounds_batch(&self)
{
	if (self.bounds_batch_depth <= 0) return;
	self.bounds_batch_depth--;
	if (self.bounds_batch_depth != 0 || !self.bounds_batch_pending) return;
	self.bounds_batch_pending = false;
	self.invalidate_bounds();
}

fn void Project.request_bounds_invalidation(&self)
{
	if (self.bounds_batch_depth > 0)
	{
		self.bounds_batch_pending = true;
		self.grid_dirty = true;
		self.content_bounds_valid = false;
		return;
	}
	self.invalidate_bounds();
}

fn float jump_fade_for(double now, double until, double duration, bool reduced_motion)
{
	if (duration <= 0.0) return 0.0f;
	float t = (float)((until - now) / duration);
	if (t < 0.0f) t = 0.0f;
	if (t > 1.0f) t = 1.0f;
	if (reduced_motion) return t > 0.0f ? 1.0f : 0.0f;
	return t;
}

fn float jump_fade(double now, double until, double duration)
{
	return jump_fade_for(now, until, duration, false);
}

fn void Project.mark_jump(&self, String path, usz line, double now)
{
	if (self.jump_path.len) self.jump_path.free(self.allocator);
	self.jump_path = path.copy(self.allocator);
	self.jump_line = line;
	self.jump_until = now + self.jump_highlight_seconds;
}

fn void Project.clear_jump(&self)
{
	if (self.jump_path.len) self.jump_path.free(self.allocator);
	self.jump_path = "";
	self.jump_line = 0;
	self.jump_until = 0.0;
}


fn bool Project.open(&self, String new_root)
{
	OpenJob* job = open_job_create(self.allocator, self, new_root);
	self.begin_bounds_batch();
	while (!job.step(OPEN_BUILD_BUDGET))
	{
	}
	bool ok = job.phase == OpenPhase.DONE;
	open_job_destroy(job);
	self.end_bounds_batch();
	if (ok)
	{
		self.layout();
		for (sz i = 0; i < self.folders.len(); i++) self.folders[i].collapsed = true;
	}
	return ok;
}