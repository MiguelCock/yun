module yun::keymap;

import yun::commands;

fn bool Keymap.slot_bound(&self, int id, int slot)
{
	if (slot == 0) return self.bound[id];
	return self.alias_bound[id];
}

fn Chord Keymap.slot_chord(&self, int id, int slot)
{
	if (slot == 0) return self.chords[id];
	return self.alias_chords[id];
}

fn bool Keymap.slot_conflicts(&self, int id, int slot_id, int other, int slot_other)
{
	Chord a = self.slot_chord(id, slot_id);
	Chord b = self.slot_chord(other, slot_other);
	if (!a.valid || !b.valid) return false;
	if (!chord_equals(a, b)) return false;
	return contexts_overlap(
		commands::command_def((commands::CommandId)id).contexts,
		commands::command_def((commands::CommandId)other).contexts
	);
}

fn bool Keymap.conflicts(&self, int id)
{
	if (id < 0 || (usz)id >= commands::command_count()) return false;
	if (!self.slot_bound(id, 0) && !self.slot_bound(id, 1)) return false;
	for (usz j = 0; j < commands::command_count(); j++)
	{
		if ((int)j == id) continue;
		for (int si = 0; si < 2; si++)
		{
			if (!self.slot_bound(id, si)) continue;
			for (int sj = 0; sj < 2; sj++)
			{
				if (!self.slot_bound((int)j, sj)) continue;
				if (self.slot_conflicts(id, si, (int)j, sj)) return true;
			}
		}
	}
	return false;
}

fn void Keymap.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.warnings.init(allocator);
	self.clear();
}

fn void Keymap.clear(&self)
{
	for (int i = 0; i < MAX_COMMANDS; i++)
	{
		if (self.display[i].len > 0) self.display[i].free(self.allocator);
		self.display[i] = "";
		self.chords[i] = { .valid = false };
		self.bound[i] = false;
		self.alias_chords[i] = { .valid = false };
		if (self.alias_display[i].len > 0) self.alias_display[i].free(self.allocator);
		self.alias_display[i] = "";
		self.alias_bound[i] = false;
	}
	for (sz i = 0; i < self.warnings.len(); i++)
	{
		self.warnings[i].free(self.allocator);
	}
	self.warnings.clear();
}

fn void Keymap.destroy(&self)
{
	self.clear();
	self.warnings.free();
}

fn void Keymap.push_warning(&self, String message)
{
	self.warnings.push(message);
}

fn void Keymap.refresh_display(&self, int id)
{
	if (id < 0 || id >= MAX_COMMANDS) return;
	if (self.display[id].len > 0) self.display[id].free(self.allocator);
	self.display[id] = "";
	if (!self.bound[id]) return;
	String primary = format_chord(self.allocator, self.chords[id], is_macos());
	if (self.alias_bound[id] && self.alias_display[id].len > 0)
	{
		self.display[id] = string::format(self.allocator, "%s / %s", primary, self.alias_display[id]);
		primary.free(self.allocator);
	}
	else
	{
		self.display[id] = primary;
	}
}

fn void Keymap.clear_alias(&self, int id)
{
	if (id < 0 || id >= MAX_COMMANDS) return;
	if (self.alias_display[id].len > 0) self.alias_display[id].free(self.allocator);
	self.alias_display[id] = "";
	self.alias_chords[id] = { .valid = false };
	self.alias_bound[id] = false;
	if (self.bound[id]) self.refresh_display(id);
}

fn void Keymap.set_alias(&self, int id, Chord chord)
{
	if (id < 0 || id >= MAX_COMMANDS) return;
	if (self.alias_display[id].len > 0) self.alias_display[id].free(self.allocator);
	self.alias_display[id] = "";
	self.alias_chords[id] = chord;
	self.alias_bound[id] = chord.valid;
	if (chord.valid)
	{
		self.alias_display[id] = format_chord(self.allocator, chord, is_macos());
	}
	self.refresh_display(id);
}

fn void Keymap.unbind(&self, int id)
{
	if (id < 0 || id >= MAX_COMMANDS) return;
	if (self.display[id].len > 0) self.display[id].free(self.allocator);
	self.display[id] = "";
	self.chords[id] = { .valid = false };
	self.bound[id] = false;
	if (self.alias_display[id].len > 0) self.alias_display[id].free(self.allocator);
	self.alias_display[id] = "";
	self.alias_chords[id] = { .valid = false };
	self.alias_bound[id] = false;
}

fn void Keymap.set_chord(&self, int id, Chord chord)
{
	if (id < 0 || id >= MAX_COMMANDS) return;
	self.chords[id] = chord;
	self.bound[id] = true;
	self.refresh_display(id);
}