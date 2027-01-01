module yun::connections;

import std::math::geometry;
import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import yun::connection_details;
import yun::highlight;
import yun::imports;
import yun::language;
import yun::theme;
import yun::ui;

const float PANEL_WIDTH   = 680.0f;
const float LIST_WIDTH    = 300.0f;
const float PANEL_MARGIN  = 12.0f;
const float HEADER_HEIGHT = 34.0f;
const float ROW_HEIGHT    = 44.0f;
const float DETAIL_ROW    = 24.0f;
const float USAGE_ROW     = 22.0f;

enum ConnectionRowKind : int
{
	SECTION,
	MODULE,
}

enum ConnectionFocusLevel : int
{
	MODULES,
	DETAIL,
}

struct ConnectionMember
{
	bool incoming;
	String path;
	String other;
	String specifier;
	String kind;
	usz line;
	usz column;
	bool resolved;
}

struct ConnectionRow
{
	ConnectionRowKind kind;
	bool incoming;
	String title;
	String subtitle;
	List{ConnectionMember} members;
}

struct SnippetCacheEntry
{
	language::Language language;
	String text;
	List{highlight::Span} spans;
}

struct ConnectionTarget
{
	bool valid;
	String path;
	usz line;
	usz column;
}

struct ConnectionHit
{
	Rect rect;
	String path;
	usz line;
	usz column;
	int detail_row;
	ui::WidgetId widget;
	int symbol_index;
}

struct ConnectionDetailRow
{
	sz symbol_index;
	sz usage_index;
	String path;
	usz line;
	usz column;
}

struct MemberCacheEntry
{
	String source_path;
	String target_path;
	String specifier;
	String kind;
	bool resolved;
	usz line;
	usz column;
	usz source_length;
	usz source_identity;
	usz source_edits;
	int symbols_revision;
	connection_details::Details details;
}

struct ImporterBucket
{
	String target_path;
	List{imports::ImporterRef} refs;
}

struct Connections
{
	Allocator allocator;
	bool open;
	bool focused;
	ConnectionFocusLevel focus_level;
	int scroll;
	int selected;
	int hover;
	List{ConnectionRow} rows;
	String active_label;
	int last_focus;
	bool last_hover;
	ui::Motion motion;
	int last_hover_source;
	usz last_hover_ref;
	usz last_files;
	usz last_received;
	usz last_symbols_received;
	int last_index_revision;
	int last_symbols_revision;
	bool last_symbols_scanning;
	connection_details::Details details;
	List{ConnectionDetailRow} detail_rows;
	int detail_row;
	int detail_selected;
	int detail_hover;
	float detail_scroll;
	List{ConnectionHit} hits;
	bool detail_dirty;
	usz detail_received;
	int detail_symbols_revision;
	usz detail_length;
	bool select_resolved;
	List{SnippetCacheEntry} snippet_cache;
	List{MemberCacheEntry} member_cache;
	int member_cache_index_revision;
	int member_cache_symbols_revision;
	List{ImporterBucket} importer_buckets;
	HashMap{String, int} importer_index;
	int importer_revision;
	ui::InteractionScope focus_capture;
}

fn void Connections.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.focused = false;
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.scroll = 0;
	self.selected = -1;
	self.hover = -1;
	self.rows.init(allocator);
	self.active_label = "";
	self.details.init(allocator);
	self.detail_rows.init(allocator);
	self.hits.init(allocator);
	self.detail_row = -1;
	self.detail_selected = -1;
	self.detail_hover = -1;
	self.detail_scroll = 0.0f;
	self.detail_dirty = true;
	self.detail_received = 0;
	self.detail_symbols_revision = -1;
	self.detail_length = 0;
	self.select_resolved = false;
	self.snippet_cache.init(allocator);
	self.member_cache.init(allocator);
	self.member_cache_index_revision = -1;
	self.member_cache_symbols_revision = -1;
	self.importer_buckets.init(allocator);
	self.importer_index.init(allocator);
	self.importer_revision = -1;
	self.last_focus = -2;
	self.last_hover = false;
	self.last_hover_source = -1;
	self.last_hover_ref = 0;
	self.last_files = 0;
	self.last_received = 0;
	self.last_symbols_received = 0;
	self.last_index_revision = -1;
	self.last_symbols_revision = -1;
	self.last_symbols_scanning = false;
	self.focus_capture = 0;
}

fn void Connections.clear_rows(&self)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		ConnectionRow* row = self.rows.get_ref(i);
		if (row.title.len) row.title.free(self.allocator);
		if (row.subtitle.len) row.subtitle.free(self.allocator);
		row.members.free();
	}
	self.rows.clear();
}

fn void Connections.clear_snippet_cache(&self)
{
	for (sz i = 0; i < self.snippet_cache.len(); i++)
	{
		SnippetCacheEntry* entry = self.snippet_cache.get_ref(i);
		if (entry.text.len) entry.text.free(self.allocator);
		entry.spans.free();
	}
	self.snippet_cache.clear();
}

fn void Connections.clear_member_cache(&self)
{
	for (sz i = 0; i < self.member_cache.len(); i++)
	{
		MemberCacheEntry* entry = self.member_cache.get_ref(i);
		if (entry.source_path.len) entry.source_path.free(self.allocator);
		if (entry.target_path.len) entry.target_path.free(self.allocator);
		if (entry.specifier.len) entry.specifier.free(self.allocator);
		if (entry.kind.len) entry.kind.free(self.allocator);
		entry.details.destroy(self.allocator);
	}
	self.member_cache.clear();
}

fn void Connections.clear_importer_cache(&self)
{
	self.importer_index.clear();
	for (sz i = 0; i < self.importer_buckets.len(); i++)
	{
		ImporterBucket* bucket = self.importer_buckets.get_ref(i);
		if (bucket.target_path.len) bucket.target_path.free(self.allocator);
		bucket.refs.free();
	}
	self.importer_buckets.clear();
}

fn void Connections.destroy(&self)
{
	self.release_focus_targets();
	self.clear_member_cache();
	self.member_cache.free();
	self.clear_importer_cache();
	self.importer_buckets.free();
	self.importer_index.free();
	self.clear_snippet_cache();
	self.snippet_cache.free();
	self.clear_rows();
	self.rows.free();
	self.details.destroy(self.allocator);
	self.detail_rows.free();
	self.hits.free();
	if (self.active_label.len) self.active_label.free(self.allocator);
	self.active_label = "";
}

fn void Connections.show(&self)
{
	self.open = true;
	self.focused = true;
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.select_resolved = true;
	self.refresh_pending();
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
}

fn void Connections.close(&self)
{
	self.open = false;
	self.focused = false;
	self.hover = -1;
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.detail_hover = -1;
	self.release_focus_targets();
	self.hits.clear();
}

fn void Connections.refresh_pending(&self)
{
	self.last_focus = -2;
	self.last_files = 0;
	self.last_received = 0;
	self.last_symbols_received = 0;
	self.last_index_revision = -1;
	self.last_symbols_revision = -1;
	self.last_symbols_scanning = false;
}
fn bool connections_row_focus_border_visible(bool focused, ConnectionFocusLevel level)
{
	return focused && level == ConnectionFocusLevel.MODULES;
}

fn bool connections_detail_focus_border_visible(bool focused, ConnectionFocusLevel level)
{
	return focused && level == ConnectionFocusLevel.DETAIL;
}

fn float connections_focus_border_width(bool active)
{
	return active ? ui::BORDER_STRONG : ui::BORDER_HAIRLINE;
}

fn RLColor connections_title_color(bool incoming, RLColor backdrop, Theme* t)
{
	RLColor base = incoming
		? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
		: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
	return theme::ensure_contrast(base, backdrop, 4.5f);
}

fn RLColor connections_meta_color(RLColor backdrop, Theme* t, float min_ratio)
{
	return theme::ensure_contrast(t.panel_dim, backdrop, min_ratio);
}

fn RLColor connections_selection_border(RLColor backdrop, Theme* t)
{
	return theme::ensure_contrast(t.focus_ring, backdrop, 3.0f);
}

fn RLColor connections_base_text_color(RLColor backdrop, Theme* t)
{
	return theme::ensure_contrast(t.panel_text, backdrop, 4.5f);
}