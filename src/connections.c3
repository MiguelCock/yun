module yun::connections;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::core::mem::alloc;
import std::math;
import yun::card;
import yun::connection_details;
import yun::editor;
import yun::highlight;
import yun::icons;
import yun::imports;
import yun::input;
import yun::language;
import yun::project;
import yun::symbols;
import yun::text;
import yun::theme;
import yun::topbar;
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
}

fn void Connections.close(&self)
{
	self.open = false;
	self.focused = false;
	self.hover = -1;
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.detail_hover = -1;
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

fn String file_name_view(String path)
{
	usz cut = path.len;
	while (cut > 0)
	{
		cut--;
		if (path[cut] == '/' || path[cut] == '\\') return path[cut + 1:path.len - cut - 1];
	}
	return path;
}

fn String relative_path_label(Allocator allocator, project::Project* project, String path)
{
	if (project && project.root.len > 0 && path.len > project.root.len && project::path_is_inside(
		(String)project.root,
		path
	))
	{
		usz start = project.root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start].copy(allocator);
	}
	return file_name_view(path).copy(allocator);
}

fn String index_module_name(imports::ImportIndex* index, String path)
{
	int*? entry = index.file_index.get_ref(path);
	if (catch err = entry) return "";
	if (*entry < 0 || *entry >= (int)index.files.len()) return "";
	return index.files.get((sz)*entry).module_name;
}

fn String strip_prefix_view(String text, String prefix)
{
	if (prefix.len == 0 || text.len < prefix.len || !text.starts_with(prefix)) return text;
	return text[prefix.len:text.len - prefix.len];
}

fn String without_extension_view(String text)
{
	usz last_slash = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/' || text[i] == '\\') last_slash = i + 1;
	}
	usz dot = text.len;
	for (usz i = last_slash; i < text.len; i++)
	{
		if (text[i] == '.' && i > last_slash) dot = i;
	}
	return dot < text.len ? text[0:dot] : text;
}

fn String parent_path_view(String text)
{
	usz cut = text.len;
	while (cut > 0)
	{
		cut--;
		if (text[cut] == '/' || text[cut] == '\\') return text[0:cut];
	}
	return "";
}

fn String file_stem_view(String text)
{
	usz cut = text.len;
	while (cut > 0)
	{
		cut--;
		if (text[cut] == '/' || text[cut] == '\\') return without_extension_view(text[cut + 1:text.len - cut - 1]);
	}
	return without_extension_view(text);
}

fn String normalize_module_path(Allocator allocator, String text)
{
	DString out;
	out.init(allocator, text.len + 4);
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		out.append_char(c == '\\' ? '/' : c);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String replace_module_separator(Allocator allocator, String text, String separator)
{
	bool has_slash = false;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/')
		{
			has_slash = true;
			break;
		}
	}
	if (!has_slash) return text.copy(allocator);
	DString out;
	out.init(allocator, text.len + 8);
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/')
		{
			out.append_string(separator);
		}
		else
		{
			out.append_char(text[i]);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool file_identity_language(language::Language lang)
{
	switch (lang)
	{
		case language::Language.C:
		case language::Language.CPP:
		case language::Language.CSS:
		case language::Language.HTML:
		case language::Language.SCSS:
		case language::Language.SASS:
		case language::Language.LESS:
		case language::Language.JSON:
		case language::Language.YAML:
		case language::Language.TOML:
		case language::Language.XML:
		case language::Language.SQL:
		case language::Language.BASH:
		case language::Language.R:
		case language::Language.MARKDOWN:
		case language::Language.HEEX:
		case language::Language.VUE:
		case language::Language.GLSL:
		case language::Language.HLSL:
		case language::Language.WGSL:
		case language::Language.SLANG:
		case language::Language.METAL:
		case language::Language.INI:
		case language::Language.CSV:
		case language::Language.DOCKERFILE:
		case language::Language.HCL:
		case language::Language.NIX:
		case language::Language.GRAPHQL:
		case language::Language.LATEX:
			return true;
		default:
			return false;
	}
}

fn String dotted_or_parent_identity(Allocator allocator, String normalized, language::Language lang)
{
	String stripped = normalized;
	switch (lang)
	{
		case language::Language.JAVA:
			stripped = strip_prefix_view(stripped, "src/main/java/");
		case language::Language.KOTLIN:
			stripped = strip_prefix_view(stripped, "src/main/kotlin/");
		case language::Language.SCALA:
			stripped = strip_prefix_view(stripped, "src/main/scala/");
		case language::Language.C_SHARP:
			stripped = strip_prefix_view(stripped, "src/main/csharp/");
		default:
	}
	stripped = strip_prefix_view(stripped, "src/");
	String parent = parent_path_view(stripped);
	if (parent.len > 0) return replace_module_separator(allocator, parent, ".");
	return without_extension_view(stripped).copy(allocator);
}

fn String rust_module_identity(Allocator allocator, String normalized)
{
	String rel   = strip_prefix_view(normalized, "src/");
	String noext = without_extension_view(rel);
	if (noext.ends_with("/mod")) noext = noext[0:noext.len - 4];
	if (noext.compare_to("lib") == 0 || noext.compare_to("main") == 0 || noext.compare_to("mod") == 0)
	{
		return "crate".copy(allocator);
	}
	if (noext.ends_with("/lib"))
	{
		noext = noext[0:noext.len - 4];
	}
	else if (noext.ends_with("/main"))
	{
		noext = noext[0:noext.len - 5];
	}
	return replace_module_separator(allocator, noext, "::");
}

fn String module_identity_for_path(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String path
)
{
	if (path.len == 0) return "";
	String known = index_module_name(index, path);
	if (known.len > 0) return known.copy(allocator);
	language::Language lang = language::language_for_path(path);
	String rel_label        = relative_path_label(allocator, project, path);
	if (rel_label.len == 0) return "";
	String normalized = normalize_module_path(allocator, rel_label);
	rel_label.free(allocator);
	String result = "";
	if (file_identity_language(lang))
	{
		result = normalized.copy(allocator);
	}
	else
	{
		switch (lang)
		{
			case language::Language.PYTHON:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/__init__")) noext = noext[0:noext.len - 9];
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.LUA:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/init")) noext = noext[0:noext.len - 5];
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.NIM:
				result = replace_module_separator(allocator, without_extension_view(normalized), ".");
			case language::Language.JAVA:
			case language::Language.KOTLIN:
			case language::Language.SCALA:
			case language::Language.C_SHARP:
				result = dotted_or_parent_identity(allocator, normalized, lang);
			case language::Language.GO:
			case language::Language.ODIN:
				{
					String parent = parent_path_view(normalized);
					result = parent.len > 0 ? parent.copy(allocator) : file_stem_view(normalized).copy(allocator);
				}
			case language::Language.RUST:
				result = rust_module_identity(allocator, normalized);
			case language::Language.JAVASCRIPT:
			case language::Language.TYPESCRIPT:
			case language::Language.TSX:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/index")) noext = noext[0:noext.len - 6];
					result = noext.copy(allocator);
				}
			case language::Language.PHP:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, "\\");
				}
			case language::Language.RUBY:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "lib/");
					result = replace_module_separator(allocator, noext, "::");
				}
			case language::Language.ELIXIR:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "lib/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.JULIA:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.HASKELL:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.GLEAM:
				result = strip_prefix_view(without_extension_view(normalized), "src/").copy(allocator);
			case language::Language.DART:
				result = strip_prefix_view(without_extension_view(normalized), "lib/").copy(allocator);
			case language::Language.V:
				result = replace_module_separator(allocator, without_extension_view(normalized), ".");
			case language::Language.SOL:
				result = replace_module_separator(allocator, without_extension_view(normalized), "::");
			case language::Language.ZIG:
			case language::Language.C3:
			case language::Language.ERLANG:
				result = without_extension_view(normalized).copy(allocator);
			default:
				result = without_extension_view(normalized).copy(allocator);
		}
	}
	normalized.free(allocator);
	return result;
}

fn String module_title_for(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String source_path,
	String target_path,
	String specifier,
	bool incoming
)
{
	if (incoming)
	{
		String source_module = index_module_name(index, source_path);
		if (source_module.len > 0) return source_module.copy(allocator);
		String source_identity = module_identity_for_path(allocator, project, index, source_path);
		if (source_identity.len > 0) return source_identity;
		return relative_path_label(allocator, project, source_path);
	}
	if (target_path.len > 0)
	{
		String target_module = index_module_name(index, target_path);
		if (target_module.len > 0) return target_module.copy(allocator);
		String target_identity = module_identity_for_path(allocator, project, index, target_path);
		if (target_identity.len > 0) return target_identity;
	}
	if (specifier.len > 0)
	{
		language::Language lang = language::language_for_path(source_path);
		String relative         = specifier;
		while (relative.starts_with("./")) relative = relative[2:relative.len - 2];
		if (relative.len < specifier.len
			&& (lang == language::Language.JAVASCRIPT || lang == language::Language.TYPESCRIPT
				|| lang == language::Language.TSX))
		{
			return replace_module_separator(allocator, without_extension_view(relative), "/");
		}
		return specifier.copy(allocator);
	}
	return relative_path_label(allocator, project, target_path.len > 0 ? target_path : source_path);
}

fn String active_label_for(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String active_path
)
{
	if (active_path.len == 0) return "".copy(allocator);
	String module_name = index_module_name(index, active_path);
	if (module_name.len > 0) return module_name.copy(allocator);
	return relative_path_label(allocator, project, active_path);
}

fn Rect Connections.panel_rect(&self)
{
	Rect content = topbar::content_rect();
	float margin = ui::pxf(PANEL_MARGIN);
	float width  = ui::pxf(PANEL_WIDTH);
	return {
		.x = content.x + content.width - width - margin,
		.y = content.y + margin,
		.width = width,
		.height = content.height - margin * 2.0f,
	};
}

fn bool Connections.contains_screen(&self, RLVector2 screen)
{
	return self.open && ui::pointer_in(self.panel_rect(), screen);
}

fn void group_member_push(List{ConnectionRow}* groups, Allocator allocator, ConnectionMember member, String title)
{
	for (sz i = 0; i < groups.len(); i++)
	{
		ConnectionRow* row = groups.get_ref(i);
		if (row.kind == ConnectionRowKind.MODULE && row.incoming == member.incoming && row.title.compare_to(title) == 0)
		{
			row.members.push(member);
			if (title.len) title.free(allocator);
			return;
		}
	}
	ConnectionRow row = {
		.kind = ConnectionRowKind.MODULE,
		.incoming = member.incoming,
		.title = title,
		.subtitle = "",
	};
	row.members.init(allocator);
	row.members.push(member);
	groups.push(row);
}

fn void add_member(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	List{ConnectionRow}* groups,
	bool incoming,
	String source_path,
	String target_path,
	ImportRef ref
)
{
	String title = module_title_for(allocator, project, index, source_path, target_path, ref.specifier, incoming);
	ConnectionMember member = {
		.incoming = incoming,
		.path = incoming ? source_path : source_path,
		.other = incoming ? target_path : target_path,
		.specifier = ref.specifier,
		.kind = ref.kind,
		.line = ref.line,
		.column = ref.column,
		.resolved = ref.resolved,
	};
	group_member_push(groups, allocator, member, title);
}

struct ConnectionSourceState
{
	usz length;
	usz identity;
	usz edits;
}

fn ConnectionSourceState connection_source_state(project::Project* project, String path)
{
	int card = project.find_card(path);
	if (card < 0 || !project.cards[card].buffer) return { };
	PieceTable* buffer = project.cards[card].buffer;
	return { .length = buffer.length(), .identity = buffer.identity, .edits = buffer.edit_count };
}

fn connection_details::Details* Connections.cached_member_details(
	&self,
	project::Project* project,
	symbols::Symbols* symbols,
	ConnectionMember member
)
{
	ConnectionSourceState source = connection_source_state(project, member.path);
	for (sz i = 0; i < self.member_cache.len(); i++)
	{
		MemberCacheEntry* entry = self.member_cache.get_ref(i);
		if (entry.symbols_revision != symbols.revision) continue;
		if (entry.source_length != source.length) continue;
		if (entry.source_identity != source.identity) continue;
		if (entry.source_edits != source.edits) continue;
		if (entry.resolved != member.resolved) continue;
		if (entry.line != member.line || entry.column != member.column) continue;
		if (entry.source_path.compare_to(member.path) != 0) continue;
		if (entry.target_path.compare_to(member.other) != 0) continue;
		if (entry.specifier.compare_to(member.specifier) != 0) continue;
		if (entry.kind.compare_to(member.kind) != 0) continue;
		return &entry.details;
	}
	if (self.member_cache.len() >= 256) self.clear_member_cache();
	MemberCacheEntry entry;
	entry.source_path = member.path.len > 0 ? member.path.copy(self.allocator) : "";
	entry.target_path = member.other.len > 0 ? member.other.copy(self.allocator) : "";
	entry.specifier = member.specifier.len > 0 ? member.specifier.copy(self.allocator) : "";
	entry.kind = member.kind.len > 0 ? member.kind.copy(self.allocator) : "";
	entry.resolved = member.resolved;
	entry.line = member.line;
	entry.column = member.column;
	entry.source_length = source.length;
	entry.source_identity = source.identity;
	entry.source_edits = source.edits;
	entry.symbols_revision = symbols.revision;
	entry.details.init(self.allocator);
	entry.details.build(
		self.allocator,
		project,
		symbols,
		member.path,
		member.resolved ? member.other : "",
		member.line,
		member.specifier,
		member.kind
	);
	self.member_cache.push(entry);
	return &self.member_cache.get_ref(self.member_cache.len() - 1).details;
}

fn bool Connections.row_usage_summary(
	&self,
	project::Project* project,
	symbols::Symbols* symbols,
	ConnectionRow* row,
	int* out_symbols,
	int* out_usages,
	bool* out_dependency
)
{
	connection_details::Details aggregate;
	aggregate.init(self.allocator);
	for (sz i = 0; i < row.members.len(); i++)
	{
		ConnectionMember member             = row.members.get(i);
		connection_details::Details* cached = self.cached_member_details(project, symbols, member);
		if (cached) aggregate.merge_from(self.allocator, cached);
	}
	*out_symbols = (int)aggregate.symbols.len();
	*out_usages = aggregate.total_usages;
	*out_dependency = aggregate.is_file_dependency();
	bool keep = aggregate.symbols.len() > 0 || aggregate.is_file_dependency();
	aggregate.destroy(self.allocator);
	return keep;
}

fn void Connections.filter_groups(
	&self,
	project::Project* project,
	symbols::Symbols* symbols,
	List{ConnectionRow}* groups
)
{
	sz write = 0;
	for (sz i = 0; i < groups.len(); i++)
	{
		ConnectionRow* row = groups.get_ref(i);
		int symbol_count   = 0;
		int usage_count    = 0;
		bool dependency    = false;
		bool keep          = self.row_usage_summary(project, symbols, row, &symbol_count, &usage_count, &dependency);
		if (!keep)
		{
			if (row.title.len) row.title.free(self.allocator);
			if (row.subtitle.len) row.subtitle.free(self.allocator);
			row.members.free();
			continue;
		}
		String subtitle = "";
		if (dependency && symbol_count == 0)
		{
			subtitle = "file / asset dependency".copy(self.allocator);
		}
		else
		{
			String symbols_word = symbol_count == 1 ? "symbol" : "symbols";
			String usages_word  = usage_count == 1 ? "usage" : "usages";
			subtitle = string::format(
				self.allocator,
				"%d %s, %d %s",
				(long)symbol_count,
				symbols_word,
				(long)usage_count,
				usages_word
			);
		}
		if (row.subtitle.len) row.subtitle.free(self.allocator);
		row.subtitle = subtitle;
		if (write != i)
		{
			groups.set(write, *row);
		}
		write++;
	}
	groups.size = write;
}

fn void Connections.ensure_importer_buckets(&self, imports::ImportIndex* index)
{
	if (self.importer_revision == index.revision) return;
	self.clear_importer_cache();
	self.importer_revision = index.revision;
	for (sz i = 0; i < index.files.len(); i++)
	{
		imports::CardImports file = index.files.get(i);
		for (sz r = 0; r < file.imports.len(); r++)
		{
			ImportRef ref = file.imports.get(r);
			if (!ref.resolved || ref.target_path.len == 0) continue;
			int*? found      =  self.importer_index.get_ref(ref.target_path);
			int bucket_index = -1;
			if (catch err = found)
			{
				ImporterBucket bucket;
				bucket.target_path = ref.target_path.copy(self.allocator);
				bucket.refs.init(self.allocator);
				self.importer_buckets.push(bucket);
				bucket_index = (int)self.importer_buckets.len() - 1;
				self.importer_index.set(ref.target_path, bucket_index);
			}
			else
			{
				bucket_index = *found;
			}
			if (bucket_index >= 0 && bucket_index < (int)self.importer_buckets.len())
			{
				ImporterBucket* bucket = self.importer_buckets.get_ref((sz)bucket_index);
				bucket.refs.push({ .file = (int)i, .ref = (usz)r });
			}
		}
	}
}

fn List{imports::ImporterRef}* Connections.importers_for(&self, imports::ImportIndex* index, String target_path)
{
	self.ensure_importer_buckets(index);
	int*? found = self.importer_index.get_ref(target_path);
	if (catch err = found) return null;
	if (*found < 0 || *found >= (int)self.importer_buckets.len()) return null;
	ImporterBucket* bucket = self.importer_buckets.get_ref((sz)*found);
	return &bucket.refs;
}

fn void Connections.append_section(&self, String title, bool incoming, List{ConnectionRow}* groups)
{
	if (groups.len() == 0) return;
	ConnectionRow header = {
		.kind = ConnectionRowKind.SECTION,
		.incoming = incoming,
		.title = title.copy(self.allocator),
		.subtitle = "",
	};
	header.members.init(self.allocator);
	self.rows.push(header);
	for (sz i = 0; i < groups.len(); i++)
	{
		self.rows.push(groups.get(i));
	}
}

fn int Connections.first_module_row(&self)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows.get(i).kind == ConnectionRowKind.MODULE) return (int)i;
	}
	return -1;
}

fn void Connections.refresh(&self, project::Project* project, imports::ImportIndex* index, symbols::Symbols* symbols)
{
	if (!self.open) return;
	symbols.ensure_index(project);

	bool hover = index.hover.valid;
	int focus  = project.focused >= 0 ? project.focused : project.selected;
	if (self.last_focus == focus && self.last_hover == hover && self.last_hover_source == index.hover.source
		&& self.last_hover_ref == index.hover.ref_index
		&& self.last_files == (usz)index.files.len()
		&& self.last_received == index.received
		&& self.last_index_revision == index.revision
		&& self.last_symbols_received == symbols.received
		&& self.last_symbols_revision == symbols.revision
		&& self.last_symbols_scanning == symbols.scanning) return;

	self.last_focus = focus;
	self.last_hover = hover;
	self.last_hover_source = index.hover.source;
	self.last_hover_ref = index.hover.ref_index;
	self.last_files = (usz)index.files.len();
	self.last_received = index.received;
	self.last_index_revision = index.revision;
	self.last_symbols_received = symbols.received;
	self.last_symbols_revision = symbols.revision;
	self.last_symbols_scanning = symbols.scanning;

	String selected_title  = "";
	bool selected_incoming = false;
	if (!self.select_resolved && self.selected_valid())
	{
		ConnectionRow selected_row = self.rows.get((sz)self.selected);
		selected_title = selected_row.title.len > 0 ? selected_row.title.copy(self.allocator) : "";
		selected_incoming = selected_row.incoming;
	}

	if (self.member_cache_index_revision != index.revision || self.member_cache_symbols_revision != symbols.revision)
	{
		self.clear_member_cache();
		self.member_cache_index_revision = index.revision;
		self.member_cache_symbols_revision = symbols.revision;
	}
	self.clear_rows();
	self.details.clear(self.allocator);
	self.detail_rows.clear();
	self.hits.clear();
	self.detail_row = -1;
	self.detail_hover = -1;
	self.detail_dirty = true;
	self.detail_received = 0;
	self.detail_symbols_revision = -1;
	self.detail_length = 0;

	String active_path = "";
	if (hover && index.hover.source >= 0 && index.hover.source < (int)project.cards.len())
	{
		active_path = (String)project.cards[index.hover.source].path;
	}
	else if (focus >= 0 && focus < (int)project.cards.len())
	{
		active_path = (String)project.cards[focus].path;
	}
	if (self.active_label.len) self.active_label.free(self.allocator);
	self.active_label = active_label_for(self.allocator, project, index, active_path);

	List{ConnectionRow} outgoing;
	List{ConnectionRow} incoming;
	outgoing.init(self.allocator);
	incoming.init(self.allocator);

	if (hover && index.hover.source >= 0 && index.hover.source < (int)project.cards.len())
	{
		String source_path = (String)project.cards[index.hover.source].path;
		if (index.hover.grouped)
		{
			@pool()
			{
				List{ImporterRef} group;
				group.init(tmem);
				index.collect_group(project, index.hover, &group);
				for (sz i = 0; i < group.len(); i++)
				{
					ImporterRef importer = group.get(i);
					if (importer.file < 0 || importer.file >= (int)index.files.len()) continue;
					imports::CardImports file = index.files.get((sz)importer.file);
					if (importer.ref >= (usz)file.imports.len()) continue;
					ImportRef ref = file.imports[(sz)importer.ref];
					add_member(self.allocator, project, index, &outgoing, false, file.path, ref.target_path, ref);
				}
			};
		}
		else
		{
			int*? found = index.file_index.get_ref(source_path);
			if (catch err = found)
			{
			}
			else
			{
				imports::CardImports file = index.files.get((sz)*found);
				if (index.hover.ref_index < (usz)file.imports.len())
				{
					ImportRef ref = file.imports[(sz)index.hover.ref_index];
					add_member(self.allocator, project, index, &outgoing, false, source_path, ref.target_path, ref);
				}
			}
		}
	}
	else if (active_path.len > 0)
	{
		ImportRef[] refs = index.imports_for(active_path);
		for (usz i = 0; i < refs.len; i++)
		{
			ImportRef ref = refs[i];
			add_member(self.allocator, project, index, &outgoing, false, active_path, ref.target_path, ref);
		}
		List{imports::ImporterRef}* importers = self.importers_for(index, active_path);
		if (importers)
		{
			for (sz i = 0; i < importers.len(); i++)
			{
				ImporterRef importer = importers.get(i);
				if (importer.file < 0 || importer.file >= (int)index.files.len()) continue;
				imports::CardImports file = index.files.get((sz)importer.file);
				if (importer.ref >= (usz)file.imports.len()) continue;
				ImportRef ref = file.imports[(sz)importer.ref];
				add_member(self.allocator, project, index, &incoming, true, file.path, active_path, ref);
			}
		}
	}

	self.filter_groups(project, symbols, &outgoing);
	self.filter_groups(project, symbols, &incoming);
	self.append_section("Imported / modules used", false, &outgoing);
	self.append_section("Importing / used by", true, &incoming);
	outgoing.free();
	incoming.free();

	if (self.rows.len() == 0)
	{
		if (selected_title.len) selected_title.free(self.allocator);
		self.selected = -1;
		self.scroll = 0;
		self.detail_selected = -1;
		self.detail_hover = -1;
		self.detail_scroll = 0.0f;
		self.select_resolved = false;
		return;
	}
	int next_selected = -1;
	if (!self.select_resolved && selected_title.len > 0)
	{
		for (sz i = 0; i < self.rows.len(); i++)
		{
			ConnectionRow candidate = self.rows.get(i);
			if (candidate.kind != ConnectionRowKind.MODULE || candidate.incoming != selected_incoming) continue;
			if (candidate.title.compare_to(selected_title) != 0) continue;
			next_selected = (int)i;
			break;
		}
	}
	if (next_selected < 0) next_selected = self.first_module_row();
	bool same_module = false;
	if (!self.select_resolved && next_selected >= 0 && selected_title.len > 0)
	{
		ConnectionRow chosen = self.rows.get((sz)next_selected);
		same_module = chosen.incoming == selected_incoming && chosen.title.compare_to(selected_title) == 0;
	}
	self.selected = next_selected;
	if (!same_module)
	{
		self.detail_selected = -1;
		self.detail_hover = -1;
		self.detail_scroll = 0.0f;
	}
	if (selected_title.len) selected_title.free(self.allocator);
	self.select_resolved = false;
	self.clamp_scroll();
}

fn ui::ScrollList scroll_list_for(Rect panel, int count, int scroll)
{
	float scale  = ui::scale();
	float list_y = panel.y + HEADER_HEIGHT * scale;
	float list_h = panel.height - HEADER_HEIGHT * scale;
	float list_w = LIST_WIDTH * scale;
	return {
		.bounds = { .x = panel.x + 2.0f, .y = list_y, .width = list_w - 4.0f, .height = list_h },
		.row_height = ROW_HEIGHT * scale,
		.row_count = count,
		.scroll = scroll,
	};
}

fn ui::ScrollList Connections.list_scroll(&self)
{
	return scroll_list_for(self.panel_rect(), (int)self.rows.len(), self.scroll);
}

fn int Connections.visible_rows(&self)
{
	ui::ScrollList list = self.list_scroll();
	int rows            = list.visible_rows();
	return rows > 0 ? rows : 1;
}

fn void Connections.clamp_scroll(&self)
{
	ui::ScrollList list = self.list_scroll();
	list.clamp();
	self.scroll = list.scroll;
}

fn void Connections.reveal_selected(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.rows.len()) return;
	ui::ScrollList list = self.list_scroll();
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn int Connections.row_at(&self, RLVector2 mouse)
{
	ui::ScrollList list = self.list_scroll();
	return list.row_at(mouse);
}

fn bool Connections.selected_valid(&self)
{
	return self.selected >= 0 && self.selected < (int)self.rows.len() && self.rows.get(
		(sz)self.selected
	).kind == ConnectionRowKind.MODULE;
}

fn usz Connections.member_buffer_length(&self, project::Project* project)
{
	usz length = 0;
	if (!self.selected_valid()) return 0;
	ConnectionRow row = self.rows.get((sz)self.selected);
	for (sz i = 0; i < row.members.len(); i++)
	{
		ConnectionMember member = row.members.get(i);
		int card                = project.find_card(member.path);
		if (card >= 0 && project.cards[card].buffer) length += project.cards[card].buffer.length();
	}
	return length;
}

fn float Connections.detail_available_height(&self)
{
	float scale       = ui::scale();
	Rect panel        = self.panel_rect();
	Rect body         = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float detail_top  = body.y + (float)ui::px(8);
	float detail_h    = panel.y + panel.height - detail_top - (float)ui::px(8);
	float card_bottom = (detail_top - 4.0f) + (detail_h + 8.0f);
	float content_top = detail_top + (float)ui::px(4) + (float)ui::px(44);
	return card_bottom - content_top - (float)ui::px(8);
}

fn float Connections.detail_content_height(&self, float scale)
{
	float height = 0.0f;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback) height += DETAIL_ROW * scale;
		height += (float)symbol.usages.len() * USAGE_ROW * scale;
	}
	return height;
}

fn float Connections.detail_row_top(&self, int row_index, float scale)
{
	if (row_index <= 0) return 0.0f;
	float y       = 0.0f;
	int row_count = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback) y += DETAIL_ROW * scale;
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			if (row_count == row_index) return y;
			y += USAGE_ROW * scale;
			row_count++;
		}
	}
	return y;
}

fn void Connections.clamp_detail_scroll(&self)
{
	float scale     = ui::scale();
	float available = self.detail_available_height();
	float content   = self.detail_content_height(scale);
	float unit      = USAGE_ROW * scale;
	float max       = available > 0.0f && content > available && unit > 0.0f ? (content - available) / unit : 0.0f;
	if (self.detail_scroll < 0.0f) self.detail_scroll = 0.0f;
	if (self.detail_scroll > max) self.detail_scroll = max;
}

fn void Connections.reveal_detail_selected(&self)
{
	if (self.detail_selected < 0 || self.detail_selected >= (int)self.detail_rows.len()) return;
	float scale     = ui::scale();
	float available = self.detail_available_height();
	if (available <= 0.0f)
	{
		self.detail_scroll = 0.0f;
		return;
	}
	float unit     = USAGE_ROW * scale;
	float top      = self.detail_row_top(self.detail_selected, scale);
	float bottom   = top + unit;
	float view_top = self.detail_scroll * unit;
	if (top < view_top)
	{
		self.detail_scroll = unit > 0.0f ? top / unit : 0.0f;
	}
	else if (bottom > view_top + available)
	{
		self.detail_scroll = unit > 0.0f ? (bottom - available) / unit : 0.0f;
	}
	self.clamp_detail_scroll();
}

fn int Connections.detail_visible_rows(&self)
{
	float scale     = ui::scale();
	float available = self.detail_available_height();
	float unit      = USAGE_ROW * scale;
	if (available <= 0.0f || unit <= 0.0f) return 1;
	int rows = (int)(available / unit);
	return rows > 0 ? rows : 1;
}

fn void Connections.rebuild_detail_rows(&self)
{
	self.detail_rows.clear();
	for (sz s = 0; s < self.details.symbols.len(); s++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(s);
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			connection_details::DetailUsage usage = symbol.usages.get(u);
			String path                           = usage.source_path.len > 0
				? usage.source_path
				: (symbol.has_target ? symbol.target_path : "");
			self.detail_rows.push(
				{
					.symbol_index = s,
					.usage_index = u,
					.path = path,
					.line = usage.line,
					.column = usage.column,
				}
			);
		}
	}
	if (self.detail_selected >= (int)self.detail_rows.len()) self.detail_selected = (int)self.detail_rows.len() - 1;
	if (self.detail_selected < 0 && self.focus_level == ConnectionFocusLevel.DETAIL && self.detail_rows.len() > 0)
	{
		self.detail_selected = 0;
	}
}

fn void Connections.ensure_details(&self, project::Project* project, symbols::Symbols* symbols)
{
	if (!self.open || !self.selected_valid())
	{
		if (self.detail_row != -1)
		{
			self.details.clear(self.allocator);
			self.detail_rows.clear();
			self.hits.clear();
			self.detail_row = -1;
			self.detail_selected = -1;
			self.detail_hover = -1;
			self.detail_scroll = 0.0f;
		}
		return;
	}
	usz length = self.member_buffer_length(project);
	if (!self.detail_dirty && self.detail_row == self.selected && self.detail_length == length
		&& self.detail_received == symbols.received
		&& self.detail_symbols_revision == symbols.revision) return;
	symbols.ensure_index(project);
	self.details.clear(self.allocator);
	self.detail_rows.clear();
	self.hits.clear();
	self.detail_row = self.selected;
	self.detail_hover = -1;
	self.detail_dirty = false;
	self.detail_length = length;
	self.detail_received = symbols.received;
	self.detail_symbols_revision = symbols.revision;
	ConnectionRow row = self.rows.get((sz)self.selected);
	for (sz i = 0; i < row.members.len(); i++)
	{
		ConnectionMember member             = row.members.get(i);
		connection_details::Details* cached = self.cached_member_details(project, symbols, member);
		if (cached) self.details.merge_from(self.allocator, cached);
	}
	self.rebuild_detail_rows();
	self.clamp_detail_scroll();
}

fn ConnectionTarget Connections.target_for_selected(&self, project::Project* project, symbols::Symbols* symbols)
{
	ConnectionTarget result = { .valid = false };
	if (!self.open || !self.selected_valid()) return result;
	self.ensure_details(project, symbols);
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (symbol.usages.len() == 0) continue;
		connection_details::DetailUsage usage = symbol.usages.get(0);
		result.valid = true;
		result.path = usage.source_path.len > 0 ? usage.source_path : symbol.target_path;
		result.line = usage.line;
		result.column = usage.column;
		return result;
	}
	ConnectionRow row = self.rows.get((sz)self.selected);
	if (row.members.len() == 0) return result;
	ConnectionMember member = row.members.get(0);
	result.valid = true;
	result.path = member.path;
	result.line = member.line;
	result.column = member.column;
	return result;
}

fn ConnectionTarget Connections.detail_target_for_row(&self, int row_index)
{
	ConnectionTarget result = { .valid = false };
	if (row_index < 0 || row_index >= (int)self.detail_rows.len()) return result;
	ConnectionDetailRow row = self.detail_rows.get((sz)row_index);
	if (row.path.len == 0) return result;
	result.valid = true;
	result.path = row.path;
	result.line = row.line;
	result.column = row.column;
	return result;
}

fn ConnectionTarget Connections.enter_detail_list(&self, project::Project* project, symbols::Symbols* symbols)
{
	ConnectionTarget result = { .valid = false };
	self.ensure_details(project, symbols);
	if (self.detail_rows.len() == 0)
	{
		result = self.target_for_selected(project, symbols);
		if (result.valid) self.focused = false;
		return result;
	}
	self.focus_level = ConnectionFocusLevel.DETAIL;
	if (self.detail_selected < 0 || self.detail_selected >= (int)self.detail_rows.len())
	{
		self.detail_selected = 0;
	}
	self.reveal_detail_selected();
	return result;
}

fn void Connections.select_row(&self, int row, bool reveal, project::Project* project, symbols::Symbols* symbols)
{
	if (row < 0 || row >= (int)self.rows.len()) return;
	if (self.rows.get((sz)row).kind != ConnectionRowKind.MODULE) return;
	if (self.selected != row)
	{
		self.selected = row;
		self.detail_dirty = true;
		self.detail_selected = -1;
		self.detail_hover = -1;
		self.detail_scroll = 0.0f;
	}
	self.focus_level = ConnectionFocusLevel.MODULES;
	self.ensure_details(project, symbols);
	if (reveal) self.reveal_selected();
}

fn void Connections.move_selection(&self, int delta, project::Project* project, symbols::Symbols* symbols)
{
	if (self.rows.len() == 0) return;
	int rows      = (int)self.rows.len();
	int direction = delta >= 0 ? 1 : -1;
	int remaining = delta >= 0 ? delta : -delta;
	int current   = self.selected;
	if (current < 0 || current >= rows) current = direction > 0 ? -1 : rows;
	int found = -1;
	for (int n = 0; n < remaining; n++)
	{
		int next = current;
		bool got = false;
		for (int tries = 0; tries < rows; tries++)
		{
			next += direction;
			if (next < 0) next = rows - 1;
			if (next >= rows) next = 0;
			if (self.rows.get((sz)next).kind == ConnectionRowKind.MODULE)
			{
				got = true;
				break;
			}
		}
		if (!got) break;
		current = next;
		found = current;
	}
	if (found >= 0) self.select_row(found, true, project, symbols);
}

fn void Connections.move_detail_selection(&self, int delta)
{
	int count = (int)self.detail_rows.len();
	if (count == 0)
	{
		self.detail_selected = -1;
		return;
	}
	int current = self.detail_selected;
	if (current < 0 || current >= count) current = delta >= 0 ? 0 : count - 1;
	int next = current + delta;
	if (next < 0) next = 0;
	if (next >= count) next = count - 1;
	self.detail_selected = next;
	self.reveal_detail_selected();
}

fn ConnectionTarget Connections.handle_keys(
	&self,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	ConnectionTarget target = { .valid = false };
	if (!self.open || !self.focused) return target;
	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);
	if (self.focus_level == ConnectionFocusLevel.DETAIL)
	{
		if (input::key_pressed(rl::RLKeyboardKey.ESCAPE) || input::key_pressed(rl::RLKeyboardKey.LEFT))
		{
			self.focus_level = ConnectionFocusLevel.MODULES;
			self.detail_hover = -1;
			return target;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
		{
			self.move_detail_selection(-1);
		}
		else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
		{
			self.move_detail_selection(1);
		}
		else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
		{
			self.move_detail_selection(-self.detail_visible_rows());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
		{
			self.move_detail_selection(self.detail_visible_rows());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.HOME))
		{
			self.move_detail_selection(-(int)self.detail_rows.len());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.END))
		{
			self.move_detail_selection((int)self.detail_rows.len());
		}
		else if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			ConnectionTarget result = self.detail_target_for_row(self.detail_selected);
			if (result.valid)
			{
				self.focused = false;
				self.detail_hover = -1;
			}
			return result;
		}
		return target;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close();
		return target;
	}
	if (input::key_pressed_repeat(rl::RLKeyboardKey.UP))
	{
		self.move_selection(-1, project, symbols);
	}
	else if (input::key_pressed_repeat(rl::RLKeyboardKey.DOWN))
	{
		self.move_selection(1, project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.move_selection(-self.visible_rows(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.move_selection(self.visible_rows(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.HOME))
	{
		self.move_selection(-(int)self.rows.len(), project, symbols);
	}
	else if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		self.move_selection((int)self.rows.len(), project, symbols);
	}
	else if (input::key_pressed(
		rl::RLKeyboardKey.RIGHT
	) || input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		return self.enter_detail_list(project, symbols);
	}
	return target;
}

fn ConnectionTarget Connections.update_input(
	&self,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	ConnectionTarget target = { .valid = false };
	if (!self.open) return target;

	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);
	Rect panel        = self.panel_rect();
	float list_w      = LIST_WIDTH * ui::scale();
	RLVector2 mouse   = input::mouse_position();
	bool inside       = ui::pointer_in(panel, mouse);
	bool left_pressed = input::mouse_button_pressed(rl::RLMouseButton.LEFT);
	if (!inside)
	{
		self.hover = -1;
		self.detail_hover = -1;
		if (left_pressed) self.focused = false;
		return target;
	}
	if (left_pressed)
	{
		self.focused = true;
		if (mouse[0] > panel.x + list_w)
		{
			self.focus_level = ConnectionFocusLevel.DETAIL;
			if (self.detail_selected < 0 && self.detail_rows.len() > 0) self.detail_selected = 0;
		}
		else
		{
			self.focus_level = ConnectionFocusLevel.MODULES;
		}
	}

	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f)
	{
		int notches = (int)wheel;
		if (notches != 0)
		{
			if (mouse[0] > panel.x + list_w)
			{
				self.detail_scroll -= (float)notches * 3.0f;
				self.clamp_detail_scroll();
			}
			else
			{
				ui::ScrollList list = self.list_scroll();
				list.scroll_by(-notches * 3);
				self.scroll = list.scroll;
			}
		}
	}
	int hovered_detail = -1;
	bool over_hit      =  false;
	for (sz i = 0; i < self.hits.len(); i++)
	{
		ConnectionHit hit = self.hits.get(i);
		if (!ui::pointer_in(hit.rect, mouse)) continue;
		over_hit = true;
		hovered_detail = hit.detail_row;
		if (left_pressed)
		{
			if (hit.detail_row >= 0)
			{
				self.detail_selected = hit.detail_row;
				self.focus_level = ConnectionFocusLevel.DETAIL;
			}
			if (hit.path.len > 0)
			{
				target.valid = true;
				target.path = hit.path;
				target.line = hit.line;
				target.column = hit.column;
				self.focused = false;
				self.detail_hover = -1;
				return target;
			}
		}
		ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		break;
	}
	self.detail_hover = over_hit ? hovered_detail : -1;

	int row = self.row_at(mouse);
	if (row >= 0 && self.rows.get((sz)row).kind != ConnectionRowKind.MODULE) row = -1;
	self.hover = row;
	if (row >= 0) ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
	if (left_pressed && row >= 0)
	{
		self.select_row(row, false, project, symbols);
		self.focus_level = ConnectionFocusLevel.MODULES;
	}
	self.clamp_scroll();
	self.clamp_detail_scroll();
	return target;
}

fn List{highlight::Span}* Connections.snippet_spans(&self, language::Language language, String text)
{
	for (sz i = 0; i < self.snippet_cache.len(); i++)
	{
		SnippetCacheEntry* entry = self.snippet_cache.get_ref(i);
		if (entry.language == language && entry.text.compare_to(text) == 0) return &entry.spans;
	}
	if (self.snippet_cache.len() >= 128) self.clear_snippet_cache();
	SnippetCacheEntry entry;
	entry.language = language;
	entry.text = text.copy(self.allocator);
	entry.spans.init(self.allocator);
	highlight::highlight_text(self.allocator, language, text, &entry.spans);
	self.snippet_cache.push(entry);
	SnippetCacheEntry* added = self.snippet_cache.get_ref(self.snippet_cache.len() - 1);
	return &added.spans;
}

fn void draw_code_snippet(
	RLFont font,
	float x,
	float y,
	float base_size,
	float max_width,
	String text,
	List{highlight::Span}* spans,
	String emphasis,
	usz emphasis_offset,
	usz emphasis_len,
	RLColor emphasis_color,
	RLColor base_color
)
{
	if (text.len == 0 || max_width <= 0.0f) return;
	if (!spans || spans.len() == 0)
	{
		String shown = ui::elide_text(font, text, base_size, max_width);
		if (shown.len > 0) ui::text_draw(font, shown, x, y, base_size, base_color);
		return;
	}
	{
		usz em_start = emphasis.len > 0 && emphasis_len > 0 ? emphasis_offset : text.len;
		usz em_end   = em_start + emphasis_len;
		if (em_end > text.len) em_end = text.len;
		if (em_start > em_end) em_start = text.len;
		float right    = x + max_width;
		float cursor_x = x;
		float em_size  = base_size * 1.17f;
		float em_dy    = (em_size - base_size) * 0.45f;
		usz pos        = 0;
		sz span_index  = 0;
		bool clipped   = false;
		while (pos < text.len && !clipped && cursor_x < right)
		{
			while (span_index < spans.len() && (usz)spans.get(span_index).end <= pos) span_index++;
			highlight::SyntaxRole role = highlight::SyntaxRole.TEXT;
			usz next                   = text.len;
			if (span_index < spans.len())
			{
				highlight::Span span = spans.get(span_index);
				if ((usz)span.start <= pos && (usz)span.end > pos)
				{
					role = span.role;
					next = span.end;
				}
				else if ((usz)span.start > pos)
				{
					next = span.start;
				}
			}
			if (next > text.len) next = text.len;
			if (next <= pos) next = pos + 1;
			if (pos < em_start && next > em_start) next = em_start;
			if (pos < em_end && next > em_end) next = em_end;
			bool emph     = pos >= em_start && pos < em_end;
			float size    = emph ? em_size : base_size;
			RLColor color = emph
				? emphasis_color
				: (role == highlight::SyntaxRole.TEXT || role == highlight::SyntaxRole.NONE
					? base_color
					: highlight::role_color(role));
			String piece  = text[pos:next - pos];
			float width   = ui::measure_text_ex(font, piece.zstr_tcopy(), size, 0.0f)[0];
			float avail   = right - cursor_x;
			String shown  = piece;
			if (width > avail)
			{
				shown = ui::elide_text(font, piece, size, avail);
				clipped = true;
			}
			if (shown.len > 0)
			{
				float shown_w = width > avail ? ui::measure_text_ex(font, shown.zstr_tcopy(), size, 0.0f)[0] : width;
				float draw_y  = emph ? y - em_dy : y;
				if (emph)
				{
					ui::rounded_rect(
						{
							.x = cursor_x - 2.0f,
							.y = draw_y - 1.0f,
							.width = shown_w + 4.0f,
							.height = em_size + 3.0f,
						},
						3.0f,
						theme::with_alpha(emphasis_color, 38)
					);
				}
				ui::text_draw(font, shown, cursor_x, draw_y, size, color);
				if (emph)
				{
					rl::draw_rectangle_rec(
						{
							.x = cursor_x,
							.y = draw_y + em_size + 1.0f,
							.width = shown_w,
							.height = 1.5f,
						},
						theme::with_alpha(emphasis_color, 210)
					);
				}
				cursor_x += shown_w;
			}
			if (!clipped) pos = next;
		}
	}
}

fn void Connections.draw(
	&self,
	RLFont font,
	project::Project* project,
	imports::ImportIndex* index,
	symbols::Symbols* symbols
)
{
	if (!self.open)
	{
		self.motion.update(false);
		return;
	}
	self.motion.update(true);
	self.refresh(project, index, symbols);
	self.ensure_details(project, symbols);

	float scale = ui::scale();
	float text  = ui::text_scale();
	Rect panel  = self.panel_rect();
	panel.x += self.motion.offset(ui::pxf(12.0f));
	ui::PanelStyle style = ui::modal_style();
	ui::panel_draw(panel, style);
	self.hits.clear();

	float list_w     = LIST_WIDTH * scale;
	float icon_px    = icons::icon_size(20);
	Rect header_rect = ui::panel_header_rect(panel, HEADER_HEIGHT * scale);
	Rect body        = ui::panel_body_rect(panel, HEADER_HEIGHT * scale);
	float list_y     = body.y;
	ui::panel_header_surface(header_rect, style);
	ui::HeaderIconLayout header_layout = ui::header_icon_layout(
		header_rect,
		(float)ui::px(12),
		(float)ui::px(9),
		icon_px,
		(float)ui::px(6)
	);
	Theme* t = theme::current();
	icons::draw(icons::IconKind.CONNECTIONS, header_layout.icon, t.panel_header);
	@pool()
	{
		String title = self.active_label.len > 0
			? string::format(tmem, "Connections - %s", self.active_label)
			: "Connections".copy(tmem);
		ui::text_draw(
			font,
			ui::elide_text(font, title, 17.0f * text, header_layout.title.width),
			header_layout.title.x,
			header_layout.title.y,
			17.0f * text,
			t.panel_text
		);
	};
	ui::separator_h(
		{
			.x = header_rect.x + 2.0f,
			.y = header_rect.y + header_rect.height - 1.0f,
			.width = header_rect.width - 4.0f,
			.height = 1.0f,
		}
	);
	ui::separator_v({ .x = panel.x + list_w, .y = list_y, .width = 1.0f, .height = body.height });
	if (self.rows.len() == 0)
	{
		ui::empty_state(
			font,
			{ .x = panel.x + 2.0f, .y = list_y, .width = list_w - 4.0f, .height = body.height },
			"No connections",
			"Open imports from a card or hover an arrow"
		);
		ui::empty_state(
			font,
			{
				.x = panel.x + list_w + 8.0f,
				.y = list_y,
				.width = panel.width - list_w - 16.0f,
				.height = body.height
			},
			"No module selected",
			"Only used imports and importers are listed"
		);
		return;
	}

	ui::ScrollList list = scroll_list_for(panel, (int)self.rows.len(), self.scroll);
	float row_h         = list.row_height;
	int visible         = self.visible_rows();
	int shown           = (int)self.rows.len() - self.scroll;
	if (shown > visible) shown = visible;
	rl::begin_scissor_mode((int)panel.x + 2, (int)list_y, (int)list_w - 4, (int)((float)shown * row_h));
	bool pressed               = rl::is_mouse_button_down(rl::RLMouseButton.LEFT);
	ui::ListRowStyle row_style = ui::list_row_style();
	for (int slot = 0; slot < visible; slot++)
	{
		int row_index = self.scroll + slot;
		if (row_index >= (int)self.rows.len()) break;
		ConnectionRow kind_row = self.rows.get((sz)row_index);
		Rect row_rect          = list.row_rect(row_index);
		if (kind_row.kind == ConnectionRowKind.SECTION)
		{
			RLColor section_color = theme::with_alpha(t.panel_header, 230);
			rl::draw_rectangle_rec(
				{
					.x = row_rect.x + (float)ui::px(8),
					.y = row_rect.y + row_rect.height - (float)ui::px(7),
					.width = math::max(0.0f, row_rect.width - (float)ui::px(16)),
					.height = 1.0f,
				},
				theme::with_alpha(t.panel_border, 140)
			);
			ui::text_draw(
				font,
				kind_row.title,
				row_rect.x + (float)ui::px(12),
				row_rect.y + (float)ui::px(12),
				12.0f * text,
				section_color
			);
			continue;
		}
		ConnectionRow row = kind_row;
		float y           = row_rect.y;
		ui::ControlState row_state = ui::control_state_from(
			{
				.hovered = row_index == self.hover && row_index != self.selected,
				.pressed = row_index == self.hover && row_index != self.selected && pressed,
				.selected = row_index == self.selected,
			}
		);
		RLColor row_fill = ui::list_row_fill(row_state, row_style);
		if (row_fill[3] != 0) ui::row(row_rect, row_fill);
		if (row_index == self.selected)
		{
			RLColor border = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
			if (self.focused && self.focus_level == ConnectionFocusLevel.DETAIL)
			{
				border = theme::mix(border, t.panel_border, 0.45f);
			}
			ui::rounded_rect_lines(
				{
					.x = row_rect.x + 3.0f,
					.y = row_rect.y + 3.0f,
					.width = row_rect.width - 6.0f,
					.height = row_rect.height - 6.0f
				},
				ui::row_radius(),
				1.5f,
				border
			);
			rl::draw_rectangle_rec(
				{
					.x = row_rect.x + 3.0f,
					.y = row_rect.y + 8.0f,
					.width = 3.0f,
					.height = row_rect.height - 16.0f,
				},
				border
			);
		}
		RLColor title_color = row.incoming
			? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
			: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
		float x             = row_rect.x + (float)ui::px(14);
		float max_x         = row_rect.x + list_w - (float)ui::px(12);
		@pool()
		{
			ui::text_draw(
				font,
				ui::elide_text(font, row.title, 15.0f * text, max_x - x),
				x,
				y + (float)ui::px(5),
				15.0f * text,
				title_color
			);
			ui::text_draw(
				font,
				ui::elide_text(font, row.subtitle, 12.0f * text, max_x - x),
				x,
				y + (float)ui::px(25),
				12.0f * text,
				t.panel_dim
			);
		};
	}
	rl::end_scissor_mode();
	if ((int)self.rows.len() > visible)
	{
		Rect track = {
			.x = panel.x + list_w - (float)ui::px(5),
			.y = list_y + 2.0f,
			.width = (float)ui::px(3),
			.height = panel.y + panel.height - list_y - 4.0f,
		};
		list.draw_scrollbar(track);
	}

	float detail_left = panel.x + list_w + (float)ui::px(8);
	float detail_w    = panel.width - list_w - (float)ui::px(16);
	float detail_top  = list_y + (float)ui::px(8);
	float detail_h    = panel.y + panel.height - detail_top - (float)ui::px(8);
	Rect card = {
		.x = detail_left - 4.0f,
		.y = detail_top - 4.0f,
		.width = detail_w + 8.0f,
		.height = detail_h + 8.0f,
	};
	float card_radius    = card.width > 0.0f ? ui::row_radius() : 0.0f;
	bool detail_active   = self.focused && self.focus_level == ConnectionFocusLevel.DETAIL;
	float shadow_dx      = detail_active ? 4.0f : 3.0f;
	float shadow_dy      = detail_active ? 5.0f : 4.0f;
	RLColor shadow_color = theme::with_alpha(t.shadow, detail_active ? 195 : 150);
	ui::rounded_rect(
		{ .x = card.x + shadow_dx, .y = card.y + shadow_dy, .width = card.width, .height = card.height },
		card_radius,
		shadow_color
	);
	RLColor card_fill = theme::mix(t.panel_bg_alt, t.panel_bg, 0.35f);
	ui::rounded_rect(card, card_radius, card_fill);
	RLColor focus_color = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
	RLColor card_border = detail_active ? focus_color : theme::mix(focus_color, t.panel_border, 0.55f);
	ui::rounded_rect_lines(card, card_radius, detail_active ? 1.8f : 1.3f, card_border);
	rl::draw_rectangle_rec(
		{
			.x = card.x + 3.0f,
			.y = card.y + 9.0f,
			.width = 3.0f,
			.height = math::max(0.0f, card.height - 18.0f),
		},
		focus_color
	);
	float detail_x      = detail_left + (float)ui::px(4);
	float detail_y      = detail_top + (float)ui::px(4);
	float inner_w       = detail_w - (float)ui::px(8);
	ConnectionRow row   = self.rows.get((sz)self.selected);
	RLColor title_color = row.incoming
		? theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f)
		: theme::ensure_contrast(t.import_solid, t.panel_bg, 3.0f);
	@pool()
	{
		ui::text_draw(
			font,
			ui::elide_text(font, row.title, 17.0f * text, inner_w),
			detail_x,
			detail_y,
			17.0f * text,
			title_color
		);
		String subtitle = string::format(
			tmem,
			"%s  -  %s",
			row.subtitle,
			row.members.len() == 1 ? "1 source" : string::format(tmem, "%d sources", (long)row.members.len())
		);
		ui::text_draw(
			font,
			ui::elide_text(font, subtitle, 12.0f * text, inner_w),
			detail_x,
			detail_y + (float)ui::px(23),
			12.0f * text,
			t.panel_dim
		);
	};
	RLColor accent_color = theme::ensure_contrast(t.focus_ring, t.panel_bg, 3.0f);
	float content_top    = detail_y + (float)ui::px(44);
	float available_h    = card.y + card.height - content_top - (float)ui::px(8);

	if (self.details.symbols.len() == 0)
	{
		if (symbols.scanning)
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"Scanning symbols",
				"The target file is being indexed"
			);
		}
		else if (self.details.is_file_dependency())
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"File or asset dependency",
				"This import references a file rather than named symbols"
			);
		}
		else
		{
			ui::empty_state(
				font,
				{ .x = detail_x, .y = content_top, .width = inner_w, .height = available_h },
				"No used symbols",
				"Only symbols referenced by this import are shown"
			);
		}
		return;
	}

	self.clamp_detail_scroll();
	float content_h                   = self.detail_content_height(scale);
	ui::ListRowStyle detail_row_style = ui::list_row_style();
	rl::begin_scissor_mode((int)detail_x, (int)content_top, (int)inner_w, (int)available_h);
	float y              = content_top - self.detail_scroll * USAGE_ROW * scale;
	int detail_row_index = 0;
	for (sz i = 0; i < self.details.symbols.len(); i++)
	{
		connection_details::DetailSymbol symbol = self.details.symbols.get(i);
		if (!symbol.module_fallback)
		{
			Rect def_rect = {
				.x = detail_x,
				.y = y,
				.width = inner_w - (float)ui::px(4),
				.height = DETAIL_ROW * scale,
			};
			if (y + DETAIL_ROW * scale >= content_top && y <= content_top + available_h)
			{
				@pool()
				{
					String kind_text = string::format(tmem, "%s", symbol.kind);
					ui::text_draw(
						font,
						kind_text,
						detail_x + (float)ui::px(4),
						y + (float)ui::px(5),
						11.0f * text,
						t.panel_dim
					);
					float kind_w   = ui::measure_text_ex(font, kind_text.zstr_tcopy(), 11.0f * text, 0.0f)[0];
					String display = symbol.alias_name.len > 0
						? string::format(tmem, "%s as %s", symbol.name, symbol.alias_name)
						: symbol.name;
					float name_x   = detail_x + (float)ui::px(8) + kind_w;
					ui::text_draw(
						font,
						ui::elide_text(
							font,
							display,
							15.0f * text,
							math::max(0.0f, inner_w - (name_x - detail_x) - (float)ui::px(70))
						),
						name_x,
						y + (float)ui::px(1),
						15.0f * text,
						accent_color
					);
					String where = symbol.has_target
						? string::format(tmem, "%d:%d", (long)(symbol.line + 1), (long)(symbol.column + 1))
						: "";
					if (where.len > 0)
					{
						float where_w = ui::measure_text_ex(font, where.zstr_tcopy(), 13.0f * text, 0.0f)[0];
						ui::text_draw(
							font,
							where,
							detail_x + inner_w - where_w - (float)ui::px(6),
							y + (float)ui::px(4),
							13.0f * text,
							t.panel_dim
						);
					}
				};
				if (symbol.has_target && symbol.target_path.len > 0)
				{
					self.hits.push(
						{
							.rect = def_rect,
							.path = symbol.target_path,
							.line = symbol.line,
							.column = symbol.column,
							.detail_row = -1,
						}
					);
				}
			}
			y += DETAIL_ROW * scale;
		}
		for (sz u = 0; u < symbol.usages.len(); u++)
		{
			connection_details::DetailUsage usage = symbol.usages.get(u);
			int current_detail_row                = detail_row_index;
			detail_row_index++;
			Rect usage_rect = {
				.x = detail_x + (float)ui::px(4),
				.y = y,
				.width = inner_w - (float)ui::px(8),
				.height = USAGE_ROW * scale,
			};
			if (y + USAGE_ROW * scale >= content_top && y <= content_top + available_h)
			{
				bool selected        = current_detail_row == self.detail_selected;
				bool selected_active = selected && self.focused && self.focus_level == ConnectionFocusLevel.DETAIL;
				bool hovered         = current_detail_row == self.detail_hover && !selected;
				ui::ControlState detail_state = ui::control_state_from(
					{ .hovered = hovered, .pressed = hovered && pressed, .selected = selected }
				);
				RLColor detail_fill = ui::list_row_fill(detail_state, detail_row_style);
				if (detail_fill[3] != 0) ui::row(usage_rect, detail_fill);
				if (selected)
				{
					RLColor row_border = selected_active ? focus_color : theme::mix(focus_color, t.panel_border, 0.55f);
					ui::rounded_rect_lines(
						{
							.x = usage_rect.x + 1.0f,
							.y = usage_rect.y + 2.0f,
							.width = usage_rect.width - 2.0f,
							.height = usage_rect.height - 4.0f,
						},
						ui::row_radius(),
						1.5f,
						row_border
					);
					rl::draw_rectangle_rec(
						{
							.x = usage_rect.x + 1.0f,
							.y = usage_rect.y + 5.0f,
							.width = 3.0f,
							.height = usage_rect.height - 10.0f,
						},
						row_border
					);
				}
				@pool()
				{
					String loc = string::format(tmem, "%d:%d", (long)(usage.line + 1), (long)(usage.column + 1));
					ui::text_draw(
						font,
						loc,
						detail_x + (float)ui::px(12),
						y + (float)ui::px(3),
						13.0f * text,
						t.panel_dim
					);
					float loc_w             = ui::measure_text_ex(font, loc.zstr_tcopy(), 13.0f * text, 0.0f)[0];
					String emphasis         = symbol.alias_name.len > 0 ? symbol.alias_name : symbol.name;
					language::Language lang = usage.source_path.len > 0
						? language::language_for_path(usage.source_path)
						: language::Language.NONE;
					float snippet_x         = detail_x + (float)ui::px(18) + loc_w;
					draw_code_snippet(
						font,
						snippet_x,
						y + (float)ui::px(3),
						12.0f * text,
						detail_x + inner_w - (float)ui::px(4) - snippet_x,
						usage.preview,
						self.snippet_spans(lang, usage.preview),
						emphasis,
						usage.token_offset,
						usage.token_len,
						accent_color,
						t.panel_text
					);
				};
				self.hits.push(
					{
						.rect = usage_rect,
						.path = usage.source_path,
						.line = usage.line,
						.column = usage.column,
						.detail_row = current_detail_row,
					}
				);
			}
			y += USAGE_ROW * scale;
		}
	}
	rl::end_scissor_mode();
	if (content_h > available_h)
	{
		Rect track = {
			.x = panel.x + panel.width - (float)ui::px(5),
			.y = content_top,
			.width = (float)ui::px(3),
			.height = available_h,
		};
		ui::draw_scrollbar(
			track,
			content_h / (USAGE_ROW * scale),
			available_h / (USAGE_ROW * scale),
			self.detail_scroll,
			false,
			t.editor_scrollbar,
			t.panel_dim,
			t.panel_text
		);
	}
}