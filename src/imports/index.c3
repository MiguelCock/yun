module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import std::os;
import std::thread::channel;
import yun::card;
import yun::language;
import yun::project;

fn void ImportIndex.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.files.init(allocator);
	self.file_index.init(allocator);
	self.card_paths.init(allocator);
	self.module_heads.init(allocator);
	self.module_tails.init(allocator);
	self.module_next.init(allocator);
	self.module_index_valid = false;
	self.scanning = false;
	self.scan_cursor = 0;
	self.known_cards = 0;
	self.cached_revision = -1;
	self.cached_order_revision = -1;
	self.generation = 0;
	self.pending = 0;
	self.received = 0;
	self.pool_ready = false;
	self.results = null;
	self.hover.valid = false;
	self.pending_edit = false;
	self.pending_path = "";
	self.pending_since = 0.0;
	self.contexts.init(allocator);
	self.context_index.init(allocator);
	self.edges.init(allocator);
	self.edges_dirty = true;
	self.route_cache.init(allocator);
	self.route_cache_builds = 0;
	self.cache_dirty = false;
	self.cache_dirty_at = 0.0;
	self.revision = 0;
	self.init_pool();
}

fn void ImportIndex.free_contexts(&self)
{
	for (sz i = 0; i < self.contexts.len(); i++)
	{
		context_destroy(self.contexts[i]);
		alloc::free(self.allocator, self.contexts[i]);
	}
	self.contexts.clear();
	self.context_index.clear();
}

fn ImportContext* ImportIndex.context_for(&self, String source_path, language::Language language, String project_root)
{
	String root = find_module_root(self.allocator, project_root, source_path, language);
	int*? hit   = self.context_index.get_ref(root);
	if (try existing = hit)
	{
		root.free(self.allocator);
		return self.contexts[*existing];
	}

	ImportContext* ctx = alloc::new(self.allocator, ImportContext);
	context_build(ctx, self.allocator, root);
	root.free(self.allocator);
	self.contexts.push(ctx);
	self.context_index.set(ctx.root, (int)(self.contexts.len() - 1));
	return ctx;
}

fn int resolve_scan_workers()
{
	int workers = g_import_settings.scan_workers;
	if (workers <= 0) workers = os::num_cpu();
	if (workers < 1) workers = 1;
	if (workers > MAX_SCAN_WORKERS) workers = MAX_SCAN_WORKERS;
	return workers;
}

fn void ImportIndex.init_pool(&self)
{
	int workers = resolve_scan_workers();
	self.workers = workers;
	if (catch err = self.pool.init(self.allocator, workers))
	{
		self.pool_ready = false;
		return;
	}
	UnboundedChannel{ScanResult}*? created = channel::create_unbounded{ScanResult}(self.allocator);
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

fn void ImportIndex.apply_settings(&self)
{
	int want = resolve_scan_workers();
	if (want == self.workers) return;
	if (self.scanning) return;
	self.destroy_pool();
	self.init_pool();
}

fn void ImportIndex.destroy_pool(&self)
{
	if (self.pool_ready)
	{
		self.pool.destroy();
		self.pool_ready = false;
	}
	if (self.results)
	{
		while (true)
		{
			ScanResult? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			ScanResult result = maybe;
			free_scan_result(self.allocator, &result);
		}
		self.results.destroy();
		self.results = null;
	}
}

fn void ImportIndex.destroy(&self)
{
	self.destroy_pool();
	self.free_files();
	self.files.free();
	self.file_index.free();
	self.card_paths.free();
	self.clear_pending_edit();
	self.free_contexts();
	self.contexts.free();
	self.context_index.free();
	self.edges.free();
	self.route_cache.free();
	self.module_heads.free();
	self.module_tails.free();
	self.module_next.free();
}

fn void free_refs(Allocator allocator, List{ImportRef}* refs)
{
	for (sz i = 0; i < refs.len(); i++)
	{
		ImportRef* ref = refs.get_ref(i);
		if (ref.specifier.len) ref.specifier.free(allocator);
		if (ref.target_path.len) ref.target_path.free(allocator);
		if (ref.kind.len) ref.kind.free(allocator);
	}
}

fn void free_scan_result(Allocator allocator, ScanResult* result)
{
	free_refs(allocator, &result.imports);
	result.imports.free();
	if (result.module_name.len) result.module_name.free(allocator);
	if (result.path.len) result.path.free(allocator);
}

fn void ImportIndex.free_files(&self)
{
	for (sz i = 0; i < self.files.len(); i++)
	{
		free_refs(self.allocator, &self.files[i].imports);
		self.files[i].imports.free();
		self.files[i].path.free(self.allocator);
		if (self.files[i].module_name.len) self.files[i].module_name.free(self.allocator);
	}
	self.files.clear();
	self.file_index.clear();
	self.edges.clear();
	self.edges_dirty = true;
	self.route_cache.clear();
	self.module_heads.clear();
	self.module_tails.clear();
	self.module_next.clear();
	self.module_index_valid = false;
	self.hover.valid = false;
}

fn void ImportIndex.refresh_card_paths(&self, project::Project* project)
{
	if (self.cached_revision == project.cards_revision && self.cached_order_revision == project.order_revision) return;
	self.card_paths.clear();
	for (sz i = 0; i < project.cards.len(); i++)
	{
		self.card_paths.set((String)project.cards[i].path, (int)i);
	}
	self.cached_revision = project.cards_revision;
	self.cached_order_revision = project.order_revision;
	self.edges_dirty = true;
}

fn void ImportIndex.ensure_module_index(&self)
{
	if (self.module_index_valid) return;
	self.module_heads.clear();
	self.module_tails.clear();
	self.module_next.clear();
	for (sz i = 0; i < self.files.len(); i++) self.module_next.push(-1);
	for (int i = 0; i < (int)self.files.len(); i++)
	{
		CardImports* file = &self.files[i];
		if (file.is_test || file.module_name.len == 0) continue;
		int*? tail = self.module_tails.get_ref(file.module_name);
		if (try prev = tail)
		{
			self.module_next[(usz)*prev] = i;
			self.module_tails.set(file.module_name, i);
		}
		else
		{
			self.module_heads.set(file.module_name, i);
			self.module_tails.set(file.module_name, i);
		}
	}
	self.module_index_valid = true;
}

fn bool same_import_statement(ImportRef* a, ImportRef* b)
{
	return a.angled == b.angled && a.line == b.line && a.column == b.column && a.specifier.compare_to(
		b.specifier
	) == 0 && a.kind.compare_to(b.kind) == 0;
}

fn void ImportIndex.resolve_file(&self, project::Project* project, CardImports[] all_files, CardImports* file)
{
	language::Language language = language::language_for_path((String)file.path);
	if (language == language::Language.NONE) return;
	self.ensure_module_index();
	ImportContext* ctx = self.context_for((String)file.path, language, (String)project.root);
	List{String} roots;
	roots.init(tmem);
	roots_for(tmem, ctx.root, (String)file.path, &roots);
	String[] root_view = roots.entries[0:roots.len()];

	List{ImportRef} statements;
	statements.init(self.allocator);
	for (sz r = 0; r < file.imports.len(); r++)
	{
		ImportRef* ref = &file.imports[r];
		bool seen      = false;
		for (sz s = 0; s < statements.len(); s++)
		{
			if (same_import_statement(ref, statements.get_ref(s)))
			{
				seen = true;
				break;
			}
		}
		if (!seen) statements.push(*ref);
	}

	List{ImportRef} next;
	next.init(self.allocator);
	for (sz r = 0; r < statements.len(); r++)
	{
		ImportRef* ref = statements.get_ref(r);
		List{String} targets;
		targets.init(tmem);
		bool ok = resolve_import_with_index(
			ctx,
			root_view,
			&self.card_paths,
			all_files,
			self,
			tmem,
			(String)file.path,
			ref.specifier,
			ref.kind,
			ref.angled,
			&targets
		);
		if (!ok)
		{
			next.push(
				{
					.specifier = ref.specifier.copy(self.allocator),
					.target_path = "",
					.kind = ref.kind.len > 0 ? ref.kind.copy(self.allocator) : "",
					.resolved = false,
					.angled = ref.angled,
					.line = ref.line,
					.column = ref.column,
				}
			);
		}
		else
		{
			for (usz t = 0; t < (usz)targets.len(); t++)
			{
				next.push(
					{
						.specifier = ref.specifier.copy(self.allocator),
						.target_path = targets[(sz)t].copy(self.allocator),
						.kind = ref.kind.len > 0 ? ref.kind.copy(self.allocator) : "",
						.resolved = true,
						.angled = ref.angled,
						.line = ref.line,
						.column = ref.column,
					}
				);
			}
		}
		targets.free();
	}
	statements.free();
	free_refs(self.allocator, &file.imports);
	file.imports.free();
	file.imports = next;
	self.cache_dirty = true;
	self.cache_dirty_at = rl::get_time();
}

fn void ImportIndex.resolve_all(&self, project::Project* project)
{
	CardImports[] all_files = self.files.entries[0:self.files.len()];
	for (sz i = 0; i < self.files.len(); i++)
	{
		@pool()
		{
			self.resolve_file(project, all_files, &self.files[i]);
		};
	}
	self.edges_dirty = true;
}

fn void ImportIndex.resolve_one(&self, project::Project* project, String path)
{
	@pool()
	{
		CardImports[] all_files = self.files.entries[0:self.files.len()];
		int*? entry             = self.file_index.get_ref(path);
		if (catch err = entry) return;
		self.resolve_file(project, all_files, &self.files[*entry]);
	};
	self.edges_dirty = true;
}

fn void ImportIndex.store(&self, String path, List{ImportRef}* refs, String module_name, bool is_test)
{
	int*? existing = self.file_index.get_ref(path);
	if (catch err = existing)
	{
		CardImports file;
		file.path = path.copy(self.allocator);
		file.module_name = module_name;
		file.is_test = is_test;
		file.imports = *refs;
		self.files.push(file);
		self.file_index.set(file.path, (int)(self.files.len() - 1));
		self.module_index_valid = false;
		self.cache_dirty = true;
		self.cache_dirty_at = rl::get_time();
		self.edges_dirty = true;
		self.hover.valid = false;
		self.revision++;
		return;
	}
	CardImports* file = &self.files[*existing];
	self.module_index_valid = false;
	free_refs(self.allocator, &file.imports);
	file.imports.free();
	if (file.module_name.len) file.module_name.free(self.allocator);
	file.module_name = module_name;
	file.is_test = is_test;
	file.imports = *refs;
	self.cache_dirty = true;
	self.cache_dirty_at = rl::get_time();
	self.edges_dirty = true;
	self.hover.valid = false;
	self.revision++;
}

fn String ImportIndex.module_for_path(&self, Allocator allocator, String path)
{
	int*? entry = self.file_index.get_ref(path);
	if (catch err = entry) return "";
	return self.files[*entry].module_name.copy(allocator);
}

fn void ImportIndex.importers_of(&self, String target_path, List{ImporterRef}* out)
{
	out.clear();
	if (target_path.len == 0) return;
	for (sz i = 0; i < self.files.len(); i++)
	{
		for (sz r = 0; r < self.files[i].imports.len(); r++)
		{
			ImportRef ref = self.files[i].imports[r];
			if (!ref.resolved) continue;
			if (ref.target_path.compare_to(target_path) != 0) continue;
			out.push({ .file = (int)i, .ref = (usz)r });
		}
	}
}

fn ImportRef[] ImportIndex.imports_for(&self, String path)
{
	int*? entry = self.file_index.get_ref(path);
	if (catch err = entry) return NO_IMPORTS;
	CardImports* file = &self.files[*entry];
	return file.imports.entries[0:file.imports.len()];
}

fn void ImportIndex.build_edges(&self, project::Project* project, List{ImportEdge}* out)
{
	out.clear();
	self.refresh_card_paths(project);
	HashMap{long, int} seen;
	seen.init(tmem);

	for (sz c = 0; c < project.cards.len(); c++)
	{
		FileCard* card   = &project.cards[c];
		ImportRef[] refs = self.imports_for((String)card.path);
		for (usz r = 0; r < refs.len; r++)
		{
			ImportRef ref = refs[r];
			if (!ref.resolved || ref.target_path.len == 0) continue;
			int*? target = self.card_paths.get_ref(ref.target_path);
			if (catch err = target) continue;
			int target_card = *target;
			if (target_card < 0 || target_card >= (int)project.cards.len()) continue;
			if (target_card == (int)c) continue;

			long key       = ((long)(uint)(int)c << 32) | (long)(uint)target_card;
			int*? existing = seen.get_ref(key);
			if (catch err = existing)
			{
				seen.set(key, (int)out.len());
				out.push(
					{
						.label = ref.specifier,
						.count = 1,
						.source_card = (int)c,
						.target_card = target_card,
						.source_ref = r,
					}
				);
			}
			else
			{
				out.get_ref(*existing).count++;
			}
		}
	}
}

fn void ImportIndex.ensure_edges(&self, project::Project* project)
{
	self.refresh_card_paths(project);
	if (!self.edges_dirty) return;
	@pool()
	{
		self.build_edges(project, &self.edges);
	};
	self.edges_dirty = false;
	self.route_cache.clear();
	for (sz i = 0; i < self.edges.len(); i++)
	{
		EdgeRouteCache entry;
		self.route_cache.push(entry);
	}
	self.hover.valid = false;
}

fn void ImportIndex.collect_group(&self, project::Project* project, ImportHit hit, List{ImporterRef}* out)
{
	out.clear();
	if (!hit.valid) return;
	if (hit.source < 0 || hit.source >= (int)project.cards.len()) return;
	int*? source = self.file_index.get_ref((String)project.cards[hit.source].path);
	if (catch err = source) return;
	CardImports* source_file = &self.files[*source];
	if ((sz)hit.ref_index >= source_file.imports.len()) return;
	ImportRef first = source_file.imports[(sz)hit.ref_index];
	if (!first.resolved || first.target_path.len == 0) return;

	for (sz r = 0; r < source_file.imports.len(); r++)
	{
		ImportRef ref = source_file.imports[r];
		if (!ref.resolved) continue;
		if (ref.target_path.compare_to(first.target_path) != 0) continue;
		out.push({ .file = *source, .ref = (usz)r });
	}
}