module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::io::file;
import yun::card;
import yun::language;
import yun::project;

fn void ImportIndex.start_scan(&self, project::Project* project)
{
	self.free_files();
	self.clear_pending_edit();
	self.refresh_card_paths(project);
	self.free_contexts();
	self.known_cards = (usz)project.cards.len();
	self.generation++;
	self.pending = 0;
	self.received = 0;
	self.scanning = true;

	bool cache_ok = self.load_cache(project);
	if (!cache_ok) self.free_files();
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;

	if (!self.pool_ready)
	{
		self.scan_cursor = 0;
		return;
	}

	for (sz i = 0; i < project.cards.len(); i++)
	{
		FileCard* card              = &project.cards[i];
		language::Language language = language::language_for_path((String)card.path);
		if (language == language::Language.NONE) continue;
		if (self.file_index.has_key((String)card.path)) continue;
		if (card.buffer)
		{
			self.scan_one(project, (int)i);
			continue;
		}

		ScanWork* work = alloc::new(self.allocator, ScanWork);
		work.index = self;
		work.path = ((String)card.path).copy(self.allocator);
		work.language = language;
		work.generation = self.generation;
		if (catch err = self.pool.add_task(&import_scan_worker, work))
		{
			work.path.free(self.allocator);
			alloc::free(self.allocator, work);
			continue;
		}
		self.pending++;
	}
	if (self.pending == 0) self.scanning = false;
}

fn void ImportIndex.sync(&self, project::Project* project)
{
	if (self.known_cards != (usz)project.cards.len()) self.start_scan(project);
}

fn void ImportIndex.scan_one(&self, project::Project* project, int card_index)
{
	FileCard* card              = &project.cards[card_index];
	language::Language language = language::language_for_path((String)card.path);
	@pool()
	{
		String text = "";
		if (card.buffer)
		{
			text = card.buffer.slice(0, card.buffer.length(), tmem);
		}
		else
		{
			char[]? data = file::load(tmem, (String)card.path);
			if (catch err = data) return;
			text = (String)data;
		}

		List{ImportRef} refs;
		refs.init(self.allocator);
		String module_name = "";
		bool is_test       = false;
		if (language != language::Language.NONE)
		{
			extract_imports(
				self.allocator,
				import_parser_for(language),
				import_query_for(language),
				module_query_for(language),
				text,
				&refs,
				&module_name,
				&is_test,
				language
			);
		}
		self.store((String)card.path, &refs, module_name, is_test);
	};
}

fn bool ImportIndex.scan_step(&self, project::Project* project, usz budget)
{
	if (!self.scanning) return true;
	usz processed = 0;
	while (self.scan_cursor < (usz)project.cards.len() && processed < budget)
	{
		FileCard* card = &project.cards[(sz)self.scan_cursor];
		if (!self.file_index.has_key((String)card.path)) self.scan_one(project, (int)self.scan_cursor);
		self.scan_cursor++;
		processed++;
	}
	if (self.scan_cursor >= (usz)project.cards.len())
	{
		self.scanning = false;
		self.resolve_all(project);
		return true;
	}
	return false;
}

fn void ImportIndex.pump(&self, project::Project* project)
{
	self.apply_settings();
	if (!self.pool_ready)
	{
		(void)self.scan_step(project, 16);
		if (self.cache_dirty && !self.scanning && rl::get_time() - self.cache_dirty_at >= 1.5)
		{
			self.save_cache(project);
			self.cache_dirty = false;
		}
		return;
	}
	if (self.results)
	{
		int budget = RESULT_BATCH_BUDGET;
		while (budget-- > 0)
		{
			ScanResult? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			ScanResult result = maybe;
			if (result.generation != self.generation)
			{
				free_refs(self.allocator, &result.imports);
				result.imports.free();
				if (result.module_name.len) result.module_name.free(self.allocator);
				result.path.free(self.allocator);
				continue;
			}
			self.received++;
			if (self.card_paths.has_key(result.path))
			{
				self.store(result.path, &result.imports, result.module_name, result.is_test);
			}
			else
			{
				free_refs(self.allocator, &result.imports);
				result.imports.free();
				if (result.module_name.len) result.module_name.free(self.allocator);
			}
			result.path.free(self.allocator);
		}
	}
	if (self.scanning && self.received >= self.pending)
	{
		self.scanning = false;
		self.resolve_all(project);
	}
	if (self.cache_dirty && !self.scanning && rl::get_time() - self.cache_dirty_at >= 1.5)
	{
		self.save_cache(project);
		self.cache_dirty = false;
	}
}

fn void ImportIndex.rescan(&self, project::Project* project, int card_index)
{
	if (card_index < 0 || card_index >= (int)project.cards.len()) return;
	FileCard* card = &project.cards[card_index];
	if (language::language_for_path((String)card.path) == language::Language.NONE) return;
	String path = (String)card.path;

	@pool()
	{
		String old_module = self.module_for_path(tmem, path);

		self.scan_one(project, card_index);

		String new_module = self.module_for_path(tmem, path);

		if (new_module.compare_to(old_module) != 0)
		{
			self.resolve_all(project);
		}
		else
		{
			self.resolve_one(project, path);
		}
	};
}

fn void ImportIndex.clear_pending_edit(&self)
{
	if (self.pending_path.len) self.pending_path.free(self.allocator);
	self.pending_path = "";
	self.pending_edit = false;
}

fn void ImportIndex.note_edit(&self, String path, double now)
{
	if (self.pending_path.compare_to(path) != 0)
	{
		if (self.pending_path.len) self.pending_path.free(self.allocator);
		self.pending_path = path.copy(self.allocator);
	}
	self.pending_edit = true;
	self.pending_since = now;
}

fn bool edit_debounce_elapsed(double since, double now)
{
	return now - since >= (double)g_import_settings.rescan_debounce;
}

fn void ImportIndex.flush_edits(&self, project::Project* project, double now)
{
	if (!self.pending_edit) return;
	if (!edit_debounce_elapsed(self.pending_since, now)) return;

	String path = self.pending_path;
	self.pending_path = "";
	self.pending_edit = false;
	int index = project.find_card(path);
	if (index >= 0) self.rescan(project, index);
	path.free(self.allocator);
}