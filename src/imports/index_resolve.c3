module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import yun::language;
import yun::project;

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