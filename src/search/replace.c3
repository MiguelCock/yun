module yun::search;

import std::collections::list;
import yun::card;
import yun::editor;
import yun::find;
import yun::lsp;
import yun::markdown;
import yun::project;

fn bool search_apply_file(
	Search* self,
	project::Project* project,
	String path,
	List{SearchMatch}* matches,
	String replacement,
	double now,
	String* error,
	int* replaced
)
{
	int index = project.find_card(path);
	if (index < 0)
	{
		*error = "File is no longer in the project";
		return false;
	}
	FileCard* card = &project.cards[index];
	bool was_open  = card.buffer != null;
	editor::ensure_buffer(card, project.allocator);
	if (!card.buffer || !card.history)
	{
		*error = "Could not load a matched file";
		return false;
	}
	String query    = self.query_view();
	int changed     = 0;
	sz history_mark = project.begin_external_history_edit(card);
	for (sz i = matches.len(); i > 0; i--)
	{
		SearchMatch match = matches.get(i - 1);
		usz line_start    = card.buffer.line_start(match.line);
		usz start         = line_start + match.column;
		if (start > card.buffer.length()) continue;
		if (!find::match_at(card.buffer, start, query, self.case_sensitive, self.whole_word)) continue;
		card.cursor = card.history.replace(card.buffer, start, query.len, replacement, now);
		changed++;
	}
	project.end_external_history_edit(card, history_mark);
	if (changed == 0)
	{
		if (!was_open) (void)editor::unload_buffer(card, project.allocator);
		return true;
	}
	if (card.cursor > card.buffer.length()) card.cursor = card.buffer.length();
	card.selection_anchor = card.cursor;
	card.dirty = true;
	if (card.highlight) card.highlight.mark_dirty();
	if (card.view) markdown::view_mark_dirty(card.view);
	lsp::lsp_did_change((String)card.path, card.buffer);
	if (!was_open)
	{
		if (!editor::save_buffer(card, project.allocator))
		{
			*error = "Could not write a closed matched file";
			return false;
		}
		(void)editor::unload_buffer(card, project.allocator);
	}
	*replaced += changed;
	return true;
}

fn bool Search.replace_current(&self, project::Project* project, double now, String* error)
{
	if (self.query_len == 0)
	{
		*error = "Type a search query first";
		return false;
	}
	if (self.scanning)
	{
		*error = "Wait for the search to finish";
		return false;
	}
	String path;
	usz line;
	usz column;
	if (!self.match_at_index(self.selected, &path, &line, &column))
	{
		*error = "No search match selected";
		return false;
	}
	int*? group_index = self.group_index.get_ref(path);
	if (catch err = group_index) return false;
	SearchGroup* group = &self.groups[*group_index];
	for (sz m = 0; m < group.matches.len(); m++)
	{
		SearchMatch match = group.matches[m];
		if (match.line != line || match.column != column) continue;
		List{SearchMatch} one;
		one.init(self.allocator);
		one.push(match);
		int replaced = 0;
		bool ok      = search_apply_file(self, project, path, &one, self.replacement_view(), now, error, &replaced);
		one.free();
		if (ok) self.schedule_restart(now);
		return ok;
	}
	return false;
}

fn int Search.replace_all_matches(&self, project::Project* project, double now, String* error, int* files)
{
	int replaced = 0;
	*files = 0;
	for (sz g = 0; g < self.groups.len(); g++)
	{
		SearchGroup* group = &self.groups[g];
		if (group.matches.len() == 0) continue;
		int before = replaced;
		if (!search_apply_file(
			self,
			project,
			group.path,
			&group.matches,
			self.replacement_view(),
			now,
			error,
			&replaced
		))
		{
			return replaced;
		}
		if (replaced > before) (*files)++;
	}
	if (replaced > 0) self.schedule_restart(now);
	return replaced;
}