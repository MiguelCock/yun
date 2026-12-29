module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::mem::alloc;
import std::math;
import std::os;
import std::thread::channel;
import yun::language;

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
	return math::clamp(workers, 1, MAX_SCAN_WORKERS);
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