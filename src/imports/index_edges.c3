module yun::imports;

import std::collections::list;
import std::collections::map;
import yun::card;
import yun::project;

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