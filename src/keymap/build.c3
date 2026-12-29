module yun::keymap;

import yun::commands;
import yun::config;
import yun::settings;

fn ulong overlay_context_mask()
{
	return commands::CTX_PALETTE | commands::CTX_FIND | commands::CTX_SEARCH | commands::CTX_SYMBOLS
		| commands::CTX_PROBLEMS
		| commands::CTX_PROMPT
		| commands::CTX_BROWSER
		| commands::CTX_SETTINGS
		| commands::CTX_MENU;
}

fn bool contexts_overlap(ulong a, ulong b)
{
	if ((a & b) != 0) return true;
	ulong mask    = overlay_context_mask();
	bool a_global = (a & commands::CTX_GLOBAL) != 0;
	bool b_global = (b & commands::CTX_GLOBAL) != 0;
	if (a_global && b_global) return true;
	if (a_global) return (b & ~mask) != 0;
	if (b_global) return (a & ~mask) != 0;
	return false;
}

fn void Keymap.detect_conflicts(&self)
{
	for (usz i = 0; i < commands::command_count(); i++)
	{
		for (int si = 0; si < 2; si++)
		{
			if (!self.slot_bound((int)i, si)) continue;
			for (usz j = i + 1; j < commands::command_count(); j++)
			{
				for (int sj = 0; sj < 2; sj++)
				{
					if (!self.slot_bound((int)j, sj)) continue;
					if (!self.slot_conflicts((int)i, si, (int)j, sj)) continue;
					Chord chord       = self.slot_chord((int)i, si);
					String chord_text = format_chord(self.allocator, chord, is_macos());
					self.push_warning(
						string::format(
							self.allocator,
							"Shortcut %s is bound to both %s and %s",
							chord_text,
							commands::command_def((commands::CommandId)i).label,
							commands::command_def((commands::CommandId)j).label
						)
					);
					chord_text.free(self.allocator);
				}
			}
		}
	}
}

fn void Keymap.build(&self, config::Config* config)
{
	self.clear();

	for (usz i = 0; i < commands::command_count(); i++)
	{
		Chord chord = parse_chord(commands::command_def((commands::CommandId)i).shortcut);
		if (chord.valid) self.set_chord((int)i, chord);
	}

	for (usz i = 0; i < commands::command_count(); i++)
	{
		String alias_text = commands::command_def((commands::CommandId)i).alias_shortcut;
		if (alias_text.len == 0) continue;
		Chord alias_chord = parse_chord(alias_text);
		if (alias_chord.valid) self.set_alias((int)i, alias_chord);
	}

	for (usz i = 0; i < commands::command_count(); i++)
	{
		String name = commands::command_name((commands::CommandId)i);
		String text;
		settings::SettingLayer layer;
		if (!config.keymap_override(name, &text, &layer)) continue;
		if (text.len == 0)
		{
			self.unbind((int)i);
			continue;
		}
		Chord chord = parse_chord(text);
		if (!chord.valid)
		{
			self.push_warning(string::format(self.allocator, "Invalid shortcut for %s: %s", name, text));
			continue;
		}
		self.clear_alias((int)i);
		self.set_chord((int)i, chord);
	}

	self.warn_unknown_commands(config);

	self.detect_conflicts();
}

fn void Keymap.warn_unknown_commands(&self, config::Config* config)
{
	for (sz i = 0; i < config.keymap_global.len(); i++)
	{
		String name = config.keymap_global.get(i).command;
		if (commands::command_from_name(name) < 0)
		{
			self.push_warning(string::format(self.allocator, "Unknown command in keymap: %s", name));
		}
	}
	for (sz i = 0; i < config.keymap_project.len(); i++)
	{
		String name = config.keymap_project.get(i).command;
		if (commands::command_from_name(name) < 0)
		{
			self.push_warning(string::format(self.allocator, "Unknown command in keymap: %s", name));
		}
	}
}

fn String Keymap.shortcut(&self, commands::CommandId id)
{
	int i = (int)id;
	if (i < 0 || i >= MAX_COMMANDS || !self.bound[i]) return "";
	return self.display[i];
}