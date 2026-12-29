module yun::keymap;

import yun::commands;
import yun::input;

fn bool context_matches(ulong contexts, ulong context)
{
	return ((contexts & context) != 0) || ((contexts & commands::CTX_GLOBAL) != 0);
}

fn bool Keymap.active(&self, int id, ulong context)
{
	if (id < 0 || id >= MAX_COMMANDS) return false;
	if (!self.bound[id]) return false;
	return context_matches(commands::command_def((commands::CommandId)id).contexts, context);
}

fn bool Keymap.pressed(&self, int id, ulong context)
{
	if (!self.active(id, context)) return false;
	if (chord_pressed(self.chords[id])) return true;
	return self.alias_bound[id] && chord_pressed(self.alias_chords[id]);
}

fn bool Keymap.pressed_repeat(&self, int id, ulong context)
{
	if (!self.active(id, context)) return false;
	if (chord_pressed_repeat(self.chords[id])) return true;
	return self.alias_bound[id] && chord_pressed_repeat(self.alias_chords[id]);
}

fn bool chord_held(Chord chord)
{
	if (!chord.valid) return false;
	if (!input::key_down(chord.key)) return false;
	return chord_mods_ok(chord);
}

fn bool Keymap.held(&self, int id, ulong context)
{
	if (!self.active(id, context)) return false;
	if (chord_held(self.chords[id])) return true;
	return self.alias_bound[id] && chord_held(self.alias_chords[id]);
}

fn bool chord_mods_ok_ignore_shift(Chord chord)
{
	bool ctrl;
	bool shift;
	bool alt;
	bool super;
	mod_state(&ctrl, &shift, &alt, &super);

	if (((chord.mods & MOD_CTRL) != 0) != ctrl) return false;
	if (((chord.mods & MOD_ALT) != 0) != alt) return false;
	if (((chord.mods & MOD_SUPER) != 0) != super) return false;
	return true;
}

fn bool chord_pressed_move(Chord chord)
{
	if (!chord.valid) return false;
	if (!input::key_pressed(chord.key) && !input::key_pressed_repeat(chord.key)) return false;
	return chord_mods_ok_ignore_shift(chord);
}

fn bool Keymap.pressed_move(&self, int id, ulong context)
{
	if (!self.active(id, context)) return false;
	if (chord_pressed_move(self.chords[id])) return true;
	return self.alias_bound[id] && chord_pressed_move(self.alias_chords[id]);
}

fn bool Keymap.eligible(&self, int id, ulong context, bool exact)
{
	if (id < 0 || id >= MAX_COMMANDS) return false;
	if (!self.bound[id]) return false;
	ulong contexts = commands::command_def((commands::CommandId)id).contexts;
	if (exact) return (contexts & context) != 0;
	return context_matches(contexts, context);
}

fn int Keymap.poll_commands(&self, ulong context, bool exact)
{
	for (usz i = 0; i < commands::command_count(); i++)
	{
		if (!self.eligible((int)i, context, exact)) continue;
		bool repeat  = commands::command_def((commands::CommandId)i).repeat;
		bool pressed = repeat ? chord_pressed_repeat(self.chords[i]) : chord_pressed(self.chords[i]);
		if (!pressed && self.alias_bound[i])
		{
			pressed = repeat ? chord_pressed_repeat(self.alias_chords[i]) : chord_pressed(self.alias_chords[i]);
		}
		if (pressed) return (int)i;
	}
	return -1;
}

fn int Keymap.poll(&self, ulong context)
{
	return self.poll_commands(context, false);
}

fn int Keymap.poll_exact(&self, ulong context)
{
	return self.poll_commands(context, true);
}