module yun::search;

import std::atomic::types;
import std::collections::list;
import std::collections::map;
import std::thread;
import std::thread::channel;
import yun::text;
import yun::ui;

const int MAX_MATCHES_PER_FILE = 200;
const int MAX_RESULTS          = 2000;
const long MAX_FILE_BYTES      = 2 * 1024 * 1024;
const int BINARY_SCAN_BYTES    = 8192;
const int PREVIEW_MAX          = 120;
const int MAX_SEARCH_WORKERS   = 4;
const int PUMP_BATCH_BUDGET    = 32;
const int QUERY_MAX            = 256;
const double RESTART_DEBOUNCE  = 0.15;

struct SearchSettings
{
	int max_file_mb;
	int max_matches_per_file;
	int max_results;
	int workers;
	int debounce_ms;
	int preview_length;
}

const SearchSettings DEFAULT_SETTINGS = { 2, 200, 2000, 4, 150, 120 };

SearchSettings g_search_settings = DEFAULT_SETTINGS;

fn SearchSettings settings()
{
	return g_search_settings;
}

fn void reset_settings()
{
	g_search_settings = DEFAULT_SETTINGS;
}

fn void set_settings(SearchSettings s)
{
	g_search_settings.max_file_mb = s.max_file_mb < 1 ? 1 : s.max_file_mb;
	g_search_settings.max_matches_per_file = s.max_matches_per_file < 1 ? 1 : s.max_matches_per_file;
	g_search_settings.max_results = s.max_results < 1 ? 1 : s.max_results;
	g_search_settings.workers = s.workers < 1 ? 1 : s.workers;
	g_search_settings.debounce_ms = s.debounce_ms < 1 ? 1 : s.debounce_ms;
	g_search_settings.preview_length = s.preview_length < 1 ? 1 : s.preview_length;
}
const float TOP_MARGIN = 24.0f;

struct SearchMatch
{
	usz line;
	usz column;
	String preview;
}

struct SearchGroup
{
	String path;
	List{SearchMatch} matches;
}

struct SearchBatch
{
	String path;
	List{SearchMatch} matches;
	uint generation;
}

struct SearchWork
{
	Search* search;
	String path;
	String query;
	bool case_sensitive;
	bool whole_word;
	uint generation;
}

struct SearchTarget
{
	bool valid;
	String path;
	usz line;
	usz column;
}

struct Search
{
	Allocator allocator;
	bool open;
	char[QUERY_MAX + 1] query;
	usz query_len;
	char[QUERY_MAX + 1] replacement;
	usz replace_len;
	bool replace_open;
	int field;
	bool pending_replace;
	bool pending_replace_all;
	bool case_sensitive;
	bool whole_word;
	List{SearchGroup} groups;
	HashMap{String, int} group_index;
	bool scanning;
	usz submitted;
	usz received;
	uint generation;
	ThreadPool pool;
	bool pool_ready;
	UnboundedChannel{SearchBatch}* results;
	Atomic{bool} cancel;
	int selected;
	int scroll;
	ui::HoldRepeat hold;
	usz total_matches;
	bool restart_pending;
	double restart_at;
	String root;
	bool consumed;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn void Search.init_pool(&self)
{
	int workers = g_search_settings.workers;
	if (workers < 1) workers = 1;
	if (workers > MAX_SEARCH_WORKERS) workers = MAX_SEARCH_WORKERS;
	if (catch err = self.pool.init(self.allocator, workers))
	{
		self.pool_ready = false;
		return;
	}
	UnboundedChannel{SearchBatch}*? created = channel::create_unbounded{SearchBatch}(self.allocator);
	if (catch err = created)
	{
		self.pool.destroy();
		self.pool_ready = false;
		return;
	}
	self.results = created;
	self.pool_ready = true;
	(void)self.pool.prewarm(workers);
}

fn void Search.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.replace_len = 0;
	self.replacement[0] = 0;
	self.replace_open = false;
	self.field = 0;
	self.pending_replace = false;
	self.pending_replace_all = false;
	self.case_sensitive = false;
	self.whole_word = false;
	self.groups.init(allocator);
	self.group_index.init(allocator);
	self.scanning = false;
	self.submitted = 0;
	self.received = 0;
	self.generation = 0;
	self.selected = 0;
	self.scroll = 0;
	self.hold = ui::hold_repeat();
	self.total_matches = 0;
	self.restart_pending = false;
	self.restart_at = 0.0;
	self.root = "";
	self.consumed = false;
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SEARCH_PANEL_WIDGET);
	self.focus_capture = 0;
	self.cancel.store(false);
	self.results = null;
	self.pool_ready = false;
	self.init_pool();
}

fn void Search.clear_results(&self)
{
	for (sz i = 0; i < self.groups.len(); i++)
	{
		for (sz m = 0; m < self.groups[i].matches.len(); m++)
		{
			if (self.groups[i].matches[m].preview.len) self.groups[i].matches[m].preview.free(self.allocator);
		}
		self.groups[i].matches.free();
		self.groups[i].path.free(self.allocator);
	}
	self.groups.clear();
	self.group_index.clear();
	self.total_matches = 0;
	self.selected = 0;
	self.scroll = 0;
}

fn void Search.destroy(&self)
{
	if (self.open || self.focus_capture != 0) self.close();
	if (self.pool_ready)
	{
		self.pool.destroy();
		self.pool_ready = false;
	}
	if (self.results)
	{
		while (true)
		{
			SearchBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SearchBatch batch = maybe;
			free_batch(self.allocator, &batch);
		}
		self.results.destroy();
		self.results = null;
	}
	self.clear_results();
	self.groups.free();
	self.group_index.free();
	if (self.root.len) self.root.free(self.allocator);
}

fn String Search.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn void Search.set_root(&self, String root)
{
	if (self.root.len) self.root.free(self.allocator);
	self.root = root.copy(self.allocator);
}

fn String Search.relative(&self, String path)
{
	return text::path_relative_under(self.root, path);
}

fn void Search.release_focus(&self)
{
	if (self.focus_capture == 0) return;
	ui::InteractionScope top = ui::interaction_focus_scope();
	if (top == 0)
	{
		self.focus_capture = 0;
		return;
	}
	if (top == self.focus_capture)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
}

fn void Search.show(&self)
{
	self.open = true;
	self.query_len = 0;
	self.query[0] = 0;
	self.replace_len = 0;
	self.replacement[0] = 0;
	self.replace_open = false;
	self.field = 0;
	self.pending_replace = false;
	self.pending_replace_all = false;
	self.case_sensitive = false;
	self.whole_word = false;
	self.restart_pending = false;
	self.hold.stop();
	self.cancel_run();
	self.clear_results();
	self.release_focus();
	if (self.focus_capture == 0)
	{
		self.focus_capture = ui::interaction_focus_capture_overlay();
	}
}

fn void Search.show_replace(&self)
{
	self.show();
	self.replace_open = true;
	self.field = 0;
}

fn String Search.replacement_view(&self)
{
	return (String)self.replacement[0:self.replace_len];
}

fn void Search.close(&self)
{
	self.cancel_run();
	self.hold.stop();
	self.open = false;
	self.release_focus();
}

fn void Search.cancel_run(&self)
{
	self.cancel.store(true);
	self.generation++;
	self.scanning = false;
	self.submitted = 0;
	self.received = 0;
	self.restart_pending = false;
}

fn void Search.schedule_restart(&self, double now)
{
	self.restart_pending = true;
	self.restart_at = now + (double)g_search_settings.debounce_ms / 1000.0;
}