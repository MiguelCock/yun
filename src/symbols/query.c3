module yun::symbols;

import std::math;
import yun::commands;
import yun::project;
import yun::ui;

fn void Symbols.refilter(&self)
{
	self.matches.clear();
	self.dirty = false;

	String query = self.query_view();
	for (sz f = 0; f < self.files.len(); f++)
	{
		CardSymbols* file = &self.files[f];
		for (sz s = 0; s < file.symbols.len(); s++)
		{
			if (query.len == 0)
			{
				self.matches.push({ .file = (int)f, .index = (int)s });
				continue;
			}
			usz[QUERY_MAX] positions;
			int score = commands::fuzzy_match(file.symbols[s].name, query, positions[0:QUERY_MAX]);
			if (score < 0) continue;
			self.matches.push({ .file = (int)f, .index = (int)s });
		}
	}
	self.selected = math::clamp(self.selected, 0, (int)self.matches.len() - 1);
}

fn int Symbols.match_count(&self)
{
	return (int)self.matches.len();
}

fn Symbol* Symbols.symbol_of(&self, SymbolRef ref)
{
	return &self.files[(sz)ref.file].symbols[(sz)ref.index];
}

fn SymbolTarget Symbols.activate(&self)
{
	SymbolTarget target = { .valid = false, .path = "", .line = 0, .column = 0 };
	if (self.selected < 0 || self.selected >= (int)self.matches.len()) return target;
	SymbolRef ref = self.matches[(sz)self.selected];
	target.valid = true;
	target.path = self.files[(sz)ref.file].path;
	target.line = self.files[(sz)ref.file].symbols[(sz)ref.index].line;
	target.column = self.files[(sz)ref.file].symbols[(sz)ref.index].column;
	return target;
}

fn void Symbols.ensure_index(&self, project::Project* project)
{
	if (!self.auto_scan)
	{
		self.auto_scan = true;
		self.start_scan(project);
	}
	else if (!self.scanning && self.known_cards != (usz)project.cards.len())
	{
		self.start_scan(project);
	}
}

fn void Symbols.release_focus(&self)
{
	if (self.focus_capture == 0) return;
	ui::InteractionScope top = ui::interaction_focus_scope();
	if (top == 0)
	{
		self.focus_capture = 0;
		return;
	}
	if (top == self.focus_capture)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
}

fn void Symbols.show(&self, project::Project* project)
{
	self.open = true;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
	self.dirty = true;
	self.hold.stop();
	if (!self.auto_scan)
	{
		self.auto_scan = true;
		self.start_scan(project);
	}
	else if (self.known_cards != (usz)project.cards.len())
	{
		self.start_scan(project);
	}
	self.release_focus();
	if (self.focus_capture == 0)
	{
		self.focus_capture = ui::interaction_focus_capture_overlay();
	}
}

fn void Symbols.close(&self)
{
	self.open = false;
	self.hold.stop();
	self.release_focus();
}

fn void Symbols.move_selection(&self, int delta)
{
	int count = (int)self.matches.len();
	if (count == 0) return;
	int next = self.selected + delta;
	if (next < 0) next = 0;
	if (next >= count) next = count - 1;
	self.selected = next;
}

fn void Symbols.ensure_visible(&self, int visible_rows)
{
	if (visible_rows < 1) visible_rows = 1;
	if (self.selected < self.scroll) self.scroll = self.selected;
	if (self.selected >= self.scroll + visible_rows) self.scroll = self.selected - visible_rows + 1;
	if (self.scroll < 0) self.scroll = 0;
}