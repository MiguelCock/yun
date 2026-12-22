module yun::symbols;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import std::io::file;
import tree_sitter;
import yun::language;
import yun::lsp;
import yun::project;

fn TSQuery* make_query(language::Language language, String text)
{
	if (text.len == 0) return null;
	TSLanguage* lang = language::grammar_language(language);
	if (!lang) return null;
	uint offset        = 0;
	TSQueryError error = TS_QUERY_ERROR_NONE;
	TSQuery* query     = tree_sitter::ts_query_new(lang, (char*)text.ptr, (uint)text.len, &offset, &error);
	if (!query || error != TS_QUERY_ERROR_NONE) return null;
	return query;
}

fn bool kind_from_capture(String name, SymbolKind* out)
{
	if (name.compare_to("function") == 0)
	{
		*out = SymbolKind.FUNCTION;
		return true;
	}
	if (name.compare_to("method") == 0)
	{
		*out = SymbolKind.METHOD;
		return true;
	}
	if (name.compare_to("class") == 0)
	{
		*out = SymbolKind.CLASS;
		return true;
	}
	if (name.compare_to("type") == 0)
	{
		*out = SymbolKind.TYPE;
		return true;
	}
	if (name.compare_to("enum") == 0)
	{
		*out = SymbolKind.ENUM;
		return true;
	}
	if (name.compare_to("const") == 0)
	{
		*out = SymbolKind.CONST;
		return true;
	}
	if (name.compare_to("variable") == 0)
	{
		*out = SymbolKind.VARIABLE;
		return true;
	}
	return false;
}

fn String kind_label(SymbolKind kind)
{
	switch (kind)
	{
		case SymbolKind.FUNCTION:
			return "fn";
		case SymbolKind.METHOD:
			return "method";
		case SymbolKind.CLASS:
			return "class";
		case SymbolKind.TYPE:
			return "type";
		case SymbolKind.ENUM:
			return "enum";
		case SymbolKind.CONST:
			return "const";
		case SymbolKind.VARIABLE:
			return "var";
	}
}

fn void extract_file(Allocator allocator, String path, language::Language language, List{Symbol}* out)
{
	if (language == language::Language.NONE) return;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data) return;
		String text = (String)data;

		TSParser* parser = tree_sitter::ts_parser_new();
		if (!parser) return;
		if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
		{
			tree_sitter::ts_parser_delete(parser);
			return;
		}
		TSQuery* query = make_query(language, language::symbols_query_text(language));
		if (!query)
		{
			tree_sitter::ts_parser_delete(parser);
			return;
		}

		TSTree* tree = tree_sitter::ts_parser_parse_string(parser, null, (char*)text.ptr, (uint)text.len);
		if (tree)
		{
			TSNode root           = tree_sitter::ts_tree_root_node(tree);
			TSQueryCursor* cursor = tree_sitter::ts_query_cursor_new();
			if (cursor)
			{
				tree_sitter::ts_query_cursor_exec(cursor, query, root);
				TSQueryMatch match;
				uint capture_index = 0;
				uint last_match    = 0xFFFFFFFF;
				bool first         = true;
				while (tree_sitter::ts_query_cursor_next_capture(cursor, &match, &capture_index))
				{
					if (!first && match.id == last_match) continue;
					last_match = match.id;
					first = false;
					for (uint c = 0; c < match.capture_count; c++)
					{
						TSQueryCapture capture = match.captures[c];
						uint name_len = 0;
						char* capture_name = tree_sitter::ts_query_capture_name_for_id(query, capture.index, &name_len);
						if (!capture_name || name_len == 0) continue;
						SymbolKind kind;
						if (!kind_from_capture((String)capture_name[0:name_len], &kind)) continue;

						uint start = tree_sitter::ts_node_start_byte(capture.node);
						uint end   = tree_sitter::ts_node_end_byte(capture.node);
						if (end <= start || end > text.len) continue;
						TSPoint point = tree_sitter::ts_node_start_point(capture.node);
						out.push(
							{
								.name = text[start:end - start].copy(allocator),
								.kind = kind,
								.line = point.row,
								.column = point.column,
							}
						);
					}
				}
				tree_sitter::ts_query_cursor_delete(cursor);
			}
			tree_sitter::ts_tree_delete(tree);
		}
		tree_sitter::ts_query_delete(query);
		tree_sitter::ts_parser_delete(parser);
	};
}

fn void symbol_worker(void* arg)
{
	SymbolWork* work            = (SymbolWork*)arg;
	Symbols* symbols            = work.owner;
	String path                 = work.path;
	language::Language language = work.language;
	uint generation             = work.generation;

	List{Symbol} out;
	out.init(symbols.allocator);
	if (!symbols.cancel.load())
	{
		extract_file(symbols.allocator, path, language, &out);
	}
	SymbolBatch batch = { .path = path, .symbols = out, .generation = generation };
	if (symbols.results) (void)symbols.results.push(batch);
	alloc::free(symbols.allocator, work);
}

fn void Symbols.defer_project(&self, project::Project* project)
{
	self.clear_files();
	self.set_root((String)project.root);
	self.known_cards = (usz)project.cards.len();
	self.generation++;
	self.scanning = false;
	self.pending = 0;
	self.received = 0;
	self.dirty = true;
	self.clear_pending_edit();
	self.auto_scan = false;
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;
}

fn void Symbols.start_scan(&self, project::Project* project)
{
	self.clear_files();
	self.set_root((String)project.root);
	self.known_cards = (usz)project.cards.len();
	self.generation++;
	self.cancel.store(false);
	self.scanning = true;
	self.pending = 0;
	self.received = 0;
	self.dirty = true;
	self.clear_pending_edit();

	bool cache_ok = self.load_cache(project);
	if (!cache_ok) self.clear_files();
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;

	if (!self.pool_ready) return;

	@pool()
	{
		HashMap{String, int} seen;
		seen.init(tmem);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			String path = (String)project.cards[i].path;
			if (seen.has_key(path)) continue;
			seen.set(path, 0);
			if (self.file_index.has_key(path)) continue;
			language::Language language = language::language_for_path(path);
			if (language == language::Language.NONE) continue;

			SymbolWork* work = alloc::new(self.allocator, SymbolWork);
			work.owner = self;
			work.path = path.copy(self.allocator);
			work.language = language;
			work.generation = self.generation;
			if (catch err = self.pool.add_task(&symbol_worker, work))
			{
				work.path.free(self.allocator);
				alloc::free(self.allocator, work);
				continue;
			}
			self.pending++;
		}
	};
	if (self.pending == 0) self.scanning = false;
}

fn void Symbols.sync(&self, project::Project* project)
{
	if (!self.auto_scan) return;
	if (self.known_cards != (usz)project.cards.len()) self.start_scan(project);
}

fn void Symbols.note_edit(&self, String path, double now)
{
	if (!self.auto_scan) return;
	if (self.pending_path.compare_to(path) != 0)
	{
		if (self.pending_path.len) self.pending_path.free(self.allocator);
		self.pending_path = path.copy(self.allocator);
	}
	self.pending_edit = true;
	self.pending_since = now;
}

fn SymbolKind kind_from_lsp(int kind)
{
	switch (kind)
	{
		case 5:
			return SymbolKind.CLASS;
		case 6:
		case 9:
			return SymbolKind.METHOD;
		case 10:
			return SymbolKind.ENUM;
		case 12:
		case 25:
			return SymbolKind.FUNCTION;
		case 14:
		case 22:
			return SymbolKind.CONST;
		case 13:
		case 7:
		case 8:
			return SymbolKind.VARIABLE;
		default:
			return SymbolKind.TYPE;
	}
}

fn void Symbols.merge_lsp(&self, List{lsp::LspSymbol}* symbols)
{
	if (symbols.len() == 0) return;
	@pool()
	{
		HashMap{String, int} group_index;
		group_index.init(tmem);
		List{CardSymbols} groups;
		groups.init(self.allocator);
		for (sz i = 0; i < symbols.len(); i++)
		{
			lsp::LspSymbol source = symbols.get(i);
			int*? existing        = group_index.get_ref(source.path);
			sz group              = 0;
			if (catch err = existing)
			{
				CardSymbols created;
				created.path = source.path.copy(self.allocator);
				created.symbols.init(self.allocator);
				groups.push(created);
				group = groups.len() - 1;
				group_index.set(groups[group].path, (int)group);
			}
			else
			{
				group = (sz)*existing;
			}

			CardSymbols* target = &groups[group];
			bool duplicate      = false;
			for (sz s = 0; s < target.symbols.len(); s++)
			{
				if (target.symbols[s].line == (usz)source.line && target.symbols[s].column == (usz)source.character
					&& target.symbols[s].name.compare_to(
					source.name
				) == 0)
				{
					duplicate = true;
					break;
				}
			}
			if (duplicate) continue;
			target.symbols.push(
				{
					.name = source.name.copy(self.allocator),
					.kind = kind_from_lsp(source.kind),
					.line = source.line,
					.column = source.character,
				}
			);
		}
		for (sz g = 0; g < groups.len(); g++)
		{
			CardSymbols* group = &groups[g];
			if (group.symbols.len() == 0)
			{
				group.path.free(self.allocator);
				continue;
			}
			self.store(group.path, &group.symbols);
			group.path.free(self.allocator);
		}
		groups.free();
	};
	self.dirty = true;
}

fn void Symbols.store(&self, String path, List{Symbol}* symbols)
{
	int*? existing = self.file_index.get_ref(path);
	if (catch err = existing)
	{
		CardSymbols entry;
		entry.path = path.copy(self.allocator);
		entry.symbols = *symbols;
		self.files.push(entry);
		self.file_index.set(entry.path, (int)(self.files.len() - 1));
		self.cache_dirty = true;
		self.cache_dirty_at = rl::get_time();
		self.revision++;
		return;
	}
	CardSymbols* entry = &self.files[*existing];
	for (sz i = 0; i < entry.symbols.len(); i++) entry.symbols[i].name.free(self.allocator);
	entry.symbols.free();
	entry.symbols = *symbols;
	self.cache_dirty = true;
	self.cache_dirty_at = rl::get_time();
	self.revision++;
}

fn void Symbols.flush_edits(&self, project::Project* project, double now)
{
	if (!self.pending_edit) return;
	if (now - self.pending_since < EDIT_DEBOUNCE) return;

	String path = self.pending_path;
	self.pending_path = "";
	self.pending_edit = false;

	int index = project.find_card(path);
	if (index >= 0)
	{
		language::Language language = language::language_for_path(path);
		List{Symbol} out;
		out.init(self.allocator);
		extract_file(self.allocator, path, language, &out);
		self.store(path, &out);
		self.dirty = true;
	}
	path.free(self.allocator);
}

fn void Symbols.free_batch(&self, SymbolBatch* batch)
{
	for (sz i = 0; i < batch.symbols.len(); i++) batch.symbols[i].name.free(self.allocator);
	batch.symbols.free();
	batch.path.free(self.allocator);
}

fn void Symbols.pump(&self, project::Project* project, double now)
{
	if (!self.auto_scan) return;
	self.sync(project);
	self.flush_edits(project, now);

	if (self.results)
	{
		int budget = PUMP_BATCH_BUDGET;
		while (budget-- > 0)
		{
			SymbolBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SymbolBatch batch = maybe;
			if (batch.generation == self.generation)
			{
				self.received++;
				self.store(batch.path, &batch.symbols);
				batch.path.free(self.allocator);
				self.dirty = true;
			}
			else
			{
				self.free_batch(&batch);
			}
		}
	}
	if (self.scanning && self.received >= self.pending) self.scanning = false;
	if (self.cache_dirty && !self.scanning && now - self.cache_dirty_at >= 1.5)
	{
		self.save_cache(project);
		self.cache_dirty = false;
	}
}