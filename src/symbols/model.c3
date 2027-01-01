module yun::symbols;

import std::atomic::types;
import std::collections::list;
import std::collections::map;
import std::os;
import std::thread;
import std::thread::channel;
import yun::language;
import yun::text;
import yun::ui;

enum SymbolKind : int
{
	FUNCTION,
	METHOD,
	CLASS,
	TYPE,
	ENUM,
	CONST,
	VARIABLE,
}

struct Symbol
{
	String name;
	SymbolKind kind;
	usz line;
	usz column;
}

struct CardSymbols
{
	String path;
	List{Symbol} symbols;
}

struct SymbolBatch
{
	String path;
	List{Symbol} symbols;
	uint generation;
}

struct SymbolWork
{
	Symbols* owner;
	String path;
	language::Language language;
	uint generation;
}

struct SymbolRef
{
	int file;
	int index;
}

struct SymbolTarget
{
	bool valid;
	String path;
	usz line;
	usz column;
}

const int MAX_SYMBOL_WORKERS = 4;
const int PUMP_BATCH_BUDGET  = 32;
const int QUERY_MAX          = 128;
const double EDIT_DEBOUNCE   = 0.15;
const int MAX_VISIBLE_ROWS   = 14;
const float TOP_MARGIN       = 24.0f;

struct Symbols
{
	Allocator allocator;
	// index
	List{CardSymbols} files;
	HashMap{String, int} file_index;
	ThreadPool pool;
	bool pool_ready;
	UnboundedChannel{SymbolBatch}* results;
	uint generation;
	usz pending;
	usz received;
	bool scanning;
	usz known_cards;
	Atomic{bool} cancel;
	bool pending_edit;
	String pending_path;
	double pending_since;
	String root;
	// overlay
	bool open;
	char[QUERY_MAX + 1] query;
	usz query_len;
	List{SymbolRef} matches;
	bool dirty;
	int selected;
	int scroll;
	bool consumed;
	ui::HoldRepeat hold;
	bool auto_scan;
	bool cache_dirty;
	double cache_dirty_at;
	int revision;
	ui::Motion motion;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn CardSymbols* Symbols.file_for_path(&self, String path)
{
	int*? entry = self.file_index.get_ref(path);
	if (catch err = entry) return null;
	return &self.files[*entry];
}

fn void Symbols.clear_files(&self)
{
	for (sz i = 0; i < self.files.len(); i++)
	{
		for (sz s = 0; s < self.files[i].symbols.len(); s++)
		{
			self.files[i].symbols[s].name.free(self.allocator);
		}
		self.files[i].symbols.free();
		self.files[i].path.free(self.allocator);
	}
	self.files.clear();
	self.file_index.clear();
}

fn void Symbols.clear_pending_edit(&self)
{
	if (self.pending_path.len) self.pending_path.free(self.allocator);
	self.pending_path = "";
	self.pending_edit = false;
}

fn void Symbols.init_pool(&self)
{
	int workers = os::num_cpu();
	if (workers < 2) workers = 2;
	if (workers > MAX_SYMBOL_WORKERS) workers = MAX_SYMBOL_WORKERS;
	if (catch err = self.pool.init(self.allocator, workers))
	{
		self.pool_ready = false;
		return;
	}
	UnboundedChannel{SymbolBatch}*? created = channel::create_unbounded{SymbolBatch}(self.allocator);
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

fn void Symbols.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.files.init(allocator);
	self.file_index.init(allocator);
	self.matches.init(allocator);
	self.generation = 0;
	self.pending = 0;
	self.received = 0;
	self.scanning = false;
	self.known_cards = 0;
	self.cancel.store(false);
	self.pending_edit = false;
	self.pending_path = "";
	self.pending_since = 0.0;
	self.root = "";
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.dirty = false;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.hold = ui::hold_repeat();
	self.auto_scan = false;
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;
	self.revision = 0;
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, SYMBOLS_PANEL_WIDGET);
	self.focus_capture = 0;
	self.results = null;
	self.pool_ready = false;
	self.init_pool();
}

fn void Symbols.destroy(&self)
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
			SymbolBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SymbolBatch batch = maybe;
			self.free_batch(&batch);
		}
		self.results.destroy();
		self.results = null;
	}
	self.clear_files();
	self.clear_pending_edit();
	self.files.free();
	self.file_index.free();
	self.matches.free();
	if (self.root.len) self.root.free(self.allocator);
}

fn String Symbols.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn String Symbols.relative(&self, String path)
{
	return text::path_relative_under(self.root, path);
}

fn void Symbols.set_root(&self, String root)
{
	if (self.root.len) self.root.free(self.allocator);
	self.root = root.copy(self.allocator);
}