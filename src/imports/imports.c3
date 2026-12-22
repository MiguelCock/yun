module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::math;
import std::thread;
import std::thread::channel;
import tree_sitter;
import yun::language;

const int MAX_SCAN_WORKERS         = 8;
const int RESULT_BATCH_BUDGET      = 32;
const float ARROW_HIT_PX           = 6.0f;
const float ARROW_MIN_DRAW_PX      = 2.0f;
const int ARROW_MAX_PER_FRAME      = 400;
const float ARROW_LABEL_MIN_ZOOM   = 0.5f;
const float ORTHO_STUB_PX          = 16.0f;
const int ORTHO_ROUTE_POINTS       = 6;
const double EDIT_DEBOUNCE_SECONDS = 0.15;

enum ArrowStyle : int
{
	SOLID,
	DASHED,
	DOTTED,
	LONG_DASH,
	DASH_DOT,
}

struct ImportSettings
{
	bool enabled;
	bool related_only;
	bool draw_on_top;
	float min_zoom;
	bool labels;
	float line_thickness;
	float hover_thickness;
	float arrowhead_size;
	float hit_tolerance;
	float rescan_debounce;
	int scan_workers;
	ArrowStyle internal_style;
	float dash_length;
	float dash_gap;
}

fn ArrowStyle parse_arrow_style(String value)
{
	if (value.compare_to("dashed") == 0) return ArrowStyle.DASHED;
	if (value.compare_to("dotted") == 0) return ArrowStyle.DOTTED;
	if (value.compare_to("long-dash") == 0) return ArrowStyle.LONG_DASH;
	if (value.compare_to("dash-dot") == 0) return ArrowStyle.DASH_DOT;
	return ArrowStyle.SOLID;
}

enum ArrowMode : int
{
	OFF,
	RELATED,
	ALL,
	ALL_ON_TOP,
}

const ImportSettings DEFAULT_SETTINGS = {
	.enabled = true,
	.related_only = true,
	.draw_on_top = false,
	.min_zoom = 0.05f,
	.labels = true,
	.line_thickness = 2.0f,
	.hover_thickness = 3.6f,
	.arrowhead_size = 10.0f,
	.hit_tolerance = ARROW_HIT_PX,
	.rescan_debounce = (float)EDIT_DEBOUNCE_SECONDS,
	.scan_workers = 0,
	.internal_style = ArrowStyle.SOLID,
	.dash_length = 8.0f,
	.dash_gap = 6.0f,
};

ImportSettings g_import_settings = DEFAULT_SETTINGS;

fn ImportSettings settings()
{
	return g_import_settings;
}

fn ArrowMode mode()
{
	if (!g_import_settings.enabled) return ArrowMode.OFF;
	if (g_import_settings.draw_on_top) return ArrowMode.ALL_ON_TOP;
	return g_import_settings.related_only ? ArrowMode.RELATED : ArrowMode.ALL;
}

fn String mode_name()
{
	switch (mode())
	{
		case ArrowMode.OFF:
			return "off";
		case ArrowMode.RELATED:
			return "related";
		case ArrowMode.ALL:
			return "all";
		case ArrowMode.ALL_ON_TOP:
			return "all on top";
	}
}

fn void cycle_mode()
{
	switch (mode())
	{
		case ArrowMode.OFF:
			g_import_settings.enabled = true;
			g_import_settings.related_only = true;
			g_import_settings.draw_on_top = false;
		case ArrowMode.RELATED:
			g_import_settings.enabled = true;
			g_import_settings.related_only = false;
			g_import_settings.draw_on_top = false;
		case ArrowMode.ALL:
			g_import_settings.enabled = true;
			g_import_settings.related_only = false;
			g_import_settings.draw_on_top = true;
		case ArrowMode.ALL_ON_TOP:
			g_import_settings.enabled = false;
			g_import_settings.related_only = true;
			g_import_settings.draw_on_top = false;
	}
}

fn bool draw_on_top()
{
	return mode() == ArrowMode.ALL_ON_TOP;
}

fn void set_draw_on_top(bool enabled)
{
	g_import_settings.draw_on_top = enabled;
	if (enabled)
	{
		g_import_settings.enabled = true;
		g_import_settings.related_only = false;
	}
}

fn void reset_settings()
{
	g_import_settings = DEFAULT_SETTINGS;
}

fn void set_settings(ImportSettings value)
{
	if (value.draw_on_top)
	{
		value.enabled = true;
		value.related_only = false;
	}
	if (value.line_thickness < 0.0f) value.line_thickness = 0.0f;
	if (value.hover_thickness < 0.0f) value.hover_thickness = 0.0f;
	if (value.arrowhead_size < 0.0f) value.arrowhead_size = 0.0f;
	if (value.hit_tolerance < 0.0f) value.hit_tolerance = 0.0f;
	if (value.rescan_debounce < 0.0f) value.rescan_debounce = 0.0f;
	if (value.scan_workers < 0) value.scan_workers = 0;
	if (value.scan_workers > MAX_SCAN_WORKERS) value.scan_workers = MAX_SCAN_WORKERS;
	if (value.min_zoom < 0.001f) value.min_zoom = 0.001f;
	if (value.min_zoom > 1.0f) value.min_zoom = 1.0f;
	if (value.dash_length < 1.0f) value.dash_length = 1.0f;
	if (value.dash_gap < 1.0f) value.dash_gap = 1.0f;
	g_import_settings = value;
}

struct ImportRef
{
	String specifier;
	String target_path;
	String kind;
	bool resolved;
	bool angled;
	usz line;
	usz column;
}

struct ImportHit
{
	bool valid;
	int source;
	usz ref_index;
	int target;
	RLVector2 world;
	bool grouped;
	int group_count;
}

struct ImportEdge
{
	String label;
	int count;
	int source_card;
	int target_card;
	usz source_ref;
}

struct EdgeRoute
{
	RLVector2[ORTHO_ROUTE_POINTS] points;
	int count;
}

struct EdgeRouteCache
{
	EdgeRoute route;
	float length;
	float zoom;
	float arrowhead_size;
	float stub;
	Rect source_rect;
	Rect target_rect;
	int source_card;
	int target_card;
	int card_count;
	int cards_revision;
	int order_revision;
	bool valid;
}

struct ImportExtractCache
{
	Allocator allocator;
	TSParser*[language::LANGUAGE_COUNT] parsers;
	TSQuery*[language::LANGUAGE_COUNT] import_queries;
	TSQuery*[language::LANGUAGE_COUNT] module_queries;
	bool[language::LANGUAGE_COUNT] import_loaded;
	bool[language::LANGUAGE_COUNT] module_loaded;
}

struct ImporterRef
{
	int file;
	usz ref;
}

struct CardImports
{
	String path;
	String module_name;
	bool is_test;
	List{ImportRef} imports;
}

struct ScanWork
{
	ImportIndex* index;
	String path;
	language::Language language;
	uint generation;
}

struct ScanResult
{
	String path;
	String module_name;
	bool is_test;
	List{ImportRef} imports;
	uint generation;
}

struct ImportIndex
{
	Allocator allocator;
	List{CardImports} files;
	HashMap{String, int} file_index;
	HashMap{String, int} card_paths;
	ThreadPool pool;
	bool pool_ready;
	int workers;
	UnboundedChannel{ScanResult}* results;
	uint generation;
	usz pending;
	usz received;
	bool scanning;
	usz scan_cursor;
	usz known_cards;
	int cached_revision;
	int cached_order_revision;
	ImportHit hover;
	bool pending_edit;
	String pending_path;
	double pending_since;
	List{ImportContext*} contexts;
	HashMap{String, int} context_index;
	List{ImportEdge} edges;
	bool edges_dirty;
	List{EdgeRouteCache} route_cache;
	usz route_cache_builds;
	HashMap{String, int} module_heads;
	HashMap{String, int} module_tails;
	List{int} module_next;
	bool module_index_valid;
	bool cache_dirty;
	double cache_dirty_at;
	int revision;
}

const ImportRef[] NO_IMPORTS = { };