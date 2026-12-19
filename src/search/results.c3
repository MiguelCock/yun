module yun::search;

import std::collections::map;
import std::core::mem::alloc;
import yun::project;

fn void Search.start(&self, project::Project* project)
{
	self.clear_results();
	self.set_root((String)project.root);
	self.generation++;
	self.cancel.store(false);
	self.scanning = true;
	self.submitted = 0;
	self.received = 0;

	String query = self.query_view();
	if (query.len == 0 || !self.pool_ready)
	{
		self.scanning = false;
		return;
	}

	@pool()
	{
		HashMap{String, int} seen;
		seen.init(tmem);
		for (sz i = 0; i < project.cards.len(); i++)
		{
			String path = (String)project.cards[i].path;
			if (seen.has_key(path)) continue;
			seen.set(path, 0);

			SearchWork* work = alloc::new(self.allocator, SearchWork);
			work.search = self;
			work.path = path.copy(self.allocator);
			work.query = query.copy(self.allocator);
			work.case_sensitive = self.case_sensitive;
			work.whole_word = self.whole_word;
			work.generation = self.generation;
			if (catch err = self.pool.add_task(&search_worker, work))
			{
				work.path.free(self.allocator);
				work.query.free(self.allocator);
				alloc::free(self.allocator, work);
				continue;
			}
			self.submitted++;
		}
	};
	if (self.submitted == 0) self.scanning = false;
}

fn void Search.merge_batch(&self, SearchBatch* batch)
{
	if (batch.matches.len() > 0 && self.total_matches < (usz)g_search_settings.max_results)
	{
		int group      = -1;
		int*? existing =  self.group_index.get_ref(batch.path);
		if (catch err = existing)
		{
			SearchGroup created;
			created.path = batch.path.copy(self.allocator);
			created.matches.init(self.allocator);
			self.groups.push(created);
			group = (int)(self.groups.len() - 1);
			self.group_index.set(self.groups[group].path, group);
		}
		else
		{
			group = *existing;
		}
		for (sz i = 0; i < batch.matches.len(); i++)
		{
			self.groups[group].matches.push(batch.matches[i]);
			self.total_matches++;
		}
		batch.matches.free();
		batch.path.free(self.allocator);
		return;
	}
	free_batch(self.allocator, batch);
}

fn void Search.pump(&self, project::Project* project, double now)
{
	if (self.restart_pending && now >= self.restart_at)
	{
		self.restart_pending = false;
		if (self.open && self.query_len > 0) self.start(project);
	}
	if (self.results)
	{
		int budget = PUMP_BATCH_BUDGET;
		while (budget-- > 0)
		{
			SearchBatch? maybe = self.results.try_pop();
			if (catch err = maybe) break;
			SearchBatch batch = maybe;
			if (batch.generation == self.generation)
			{
				self.received++;
				self.merge_batch(&batch);
			}
			else
			{
				free_batch(self.allocator, &batch);
			}
		}
	}
	if (self.scanning && self.received >= self.submitted) self.scanning = false;
}

fn int Search.match_count(&self)
{
	return (int)self.total_matches;
}

fn bool Search.match_at_index(&self, int index, String* path, usz* line, usz* column)
{
	if (index < 0) return false;
	int k = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			if (k == index)
			{
				*path = self.groups[g].path;
				*line = self.groups[g].matches[m].line;
				*column = self.groups[g].matches[m].column;
				return true;
			}
			k++;
		}
	}
	return false;
}

fn void Search.move_selection(&self, int delta)
{
	int count = self.match_count();
	if (count == 0) return;
	int next = self.selected + delta;
	if (next < 0) next = 0;
	if (next >= count) next = count - 1;
	self.selected = next;
}

fn int Search.selected_ordinal(&self)
{
	int ordinal = 0;
	int k       = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		ordinal++;
		for (sz m = 0; m < self.groups[g].matches.len(); m++)
		{
			if (k == self.selected) return ordinal;
			ordinal++;
			k++;
		}
	}
	return 0;
}

fn SearchTarget Search.activate(&self)
{
	SearchTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	String path;
	usz line;
	usz column;
	if (self.match_at_index(self.selected, &path, &line, &column))
	{
		target.valid = true;
		target.path = path;
		target.line = line;
		target.column = column;
	}
	return target;
}