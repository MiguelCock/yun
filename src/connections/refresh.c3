module yun::connections;

import std::math::geometry;
import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import yun::connection_details;
import yun::imports;
import yun::project;
import yun::symbols;
import yun::text;
import yun::topbar;
import yun::ui;

fn Rect Connections.panel_rect(&self)
{
	Rect content = topbar::content_rect();
	if (content.width <= 0.0f || content.height <= 0.0f)
	{
		content = topbar::content_rect_for(topbar::position(), 1280.0f, 720.0f);
	}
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
	return self.open && ui::pointer_in(self.content_panel_rect(), screen);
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