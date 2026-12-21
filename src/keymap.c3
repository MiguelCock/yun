module yun::keymap;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::os::env;
import yun::commands;
import yun::config;
import yun::input;
import yun::settings;

const uint MOD_CTRL    = 1;
const uint MOD_SHIFT   = 2;
const uint MOD_ALT     = 4;
const uint MOD_SUPER   = 8;
const int MAX_COMMANDS = 256;

struct Chord
{
	uint mods;
	rl::RLKeyboardKey key;
	bool valid;
}

struct Keymap
{
	Allocator allocator;
	Chord[MAX_COMMANDS] chords;
	String[MAX_COMMANDS] display;
	bool[MAX_COMMANDS] bound;
	Chord[MAX_COMMANDS] alias_chords;
	String[MAX_COMMANDS] alias_display;
	bool[MAX_COMMANDS] alias_bound;
	List{String} warnings;
}

fn char lower_ascii(char c)
{
	if (c >= 'A' && c <= 'Z') return (char)(c + 32);
	return c;
}

fn bool equals_ci(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (lower_ascii(a[i]) != lower_ascii(b[i])) return false;
	}
	return true;
}

fn bool is_macos()
{
	$if env::DARWIN:
		return true;
	$else
		return false;
	$endif
}

fn bool key_from_name(String token, rl::RLKeyboardKey* out)
{
	if (token.len == 1)
	{
		char c = token[0];
		if (c >= 'a' && c <= 'z') c = (char)(c - 32);
		if (c >= 33 && c <= 126)
		{
			*out = (rl::RLKeyboardKey)(int)c;
			return true;
		}
		return false;
	}

	if (equals_ci(token, "enter") || equals_ci(token, "return"))
	{
		*out = rl::RLKeyboardKey.ENTER;
		return true;
	}
	if (equals_ci(token, "esc") || equals_ci(token, "escape"))
	{
		*out = rl::RLKeyboardKey.ESCAPE;
		return true;
	}
	if (equals_ci(token, "tab"))
	{
		*out = rl::RLKeyboardKey.TAB;
		return true;
	}
	if (equals_ci(token, "space"))
	{
		*out = rl::RLKeyboardKey.SPACE;
		return true;
	}
	if (equals_ci(token, "backspace"))
	{
		*out = rl::RLKeyboardKey.BACKSPACE;
		return true;
	}
	if (equals_ci(token, "delete") || equals_ci(token, "del"))
	{
		*out = rl::RLKeyboardKey.DELETE;
		return true;
	}
	if (equals_ci(token, "up"))
	{
		*out = rl::RLKeyboardKey.UP;
		return true;
	}
	if (equals_ci(token, "down"))
	{
		*out = rl::RLKeyboardKey.DOWN;
		return true;
	}
	if (equals_ci(token, "left"))
	{
		*out = rl::RLKeyboardKey.LEFT;
		return true;
	}
	if (equals_ci(token, "right"))
	{
		*out = rl::RLKeyboardKey.RIGHT;
		return true;
	}
	if (equals_ci(token, "home"))
	{
		*out = rl::RLKeyboardKey.HOME;
		return true;
	}
	if (equals_ci(token, "end"))
	{
		*out = rl::RLKeyboardKey.END;
		return true;
	}
	if (equals_ci(token, "pageup") || equals_ci(token, "pgup"))
	{
		*out = rl::RLKeyboardKey.PAGE_UP;
		return true;
	}
	if (equals_ci(token, "pagedown") || equals_ci(token, "pgdn"))
	{
		*out = rl::RLKeyboardKey.PAGE_DOWN;
		return true;
	}

	if (equals_ci(token, "insert") || equals_ci(token, "ins"))
	{
		*out = rl::RLKeyboardKey.INSERT;
		return true;
	}
	if (equals_ci(token, "caps_lock") || equals_ci(token, "capslock"))
	{
		*out = rl::RLKeyboardKey.CAPS_LOCK;
		return true;
	}
	if (equals_ci(token, "scroll_lock"))
	{
		*out = rl::RLKeyboardKey.SCROLL_LOCK;
		return true;
	}
	if (equals_ci(token, "num_lock"))
	{
		*out = rl::RLKeyboardKey.NUM_LOCK;
		return true;
	}
	if (equals_ci(token, "print_screen") || equals_ci(token, "printscreen"))
	{
		*out = rl::RLKeyboardKey.PRINT_SCREEN;
		return true;
	}
	if (equals_ci(token, "pause"))
	{
		*out = rl::RLKeyboardKey.PAUSE;
		return true;
	}
	if (equals_ci(token, "kb_menu") || equals_ci(token, "menu"))
	{
		*out = rl::RLKeyboardKey.KB_MENU;
		return true;
	}
	if (equals_ci(token, "kp_decimal"))
	{
		*out = rl::RLKeyboardKey.KP_DECIMAL;
		return true;
	}
	if (equals_ci(token, "kp_divide"))
	{
		*out = rl::RLKeyboardKey.KP_DIVIDE;
		return true;
	}
	if (equals_ci(token, "kp_multiply"))
	{
		*out = rl::RLKeyboardKey.KP_MULTIPLY;
		return true;
	}
	if (equals_ci(token, "kp_subtract"))
	{
		*out = rl::RLKeyboardKey.KP_SUBTRACT;
		return true;
	}
	if (equals_ci(token, "kp_add"))
	{
		*out = rl::RLKeyboardKey.KP_ADD;
		return true;
	}
	if (equals_ci(token, "kp_enter"))
	{
		*out = rl::RLKeyboardKey.KP_ENTER;
		return true;
	}
	if (equals_ci(token, "kp_equal"))
	{
		*out = rl::RLKeyboardKey.KP_EQUAL;
		return true;
	}
	if (token.len == 3 && lower_ascii(
		token[0]
	) == 'k' && lower_ascii(token[1]) == 'p' && token[2] >= '0' && token[2] <= '9')
	{
		*out = (rl::RLKeyboardKey)((int)rl::RLKeyboardKey.KP_0 + (token[2] - '0'));
		return true;
	}
	if (token.len == 4 && lower_ascii(
		token[0]
	) == 'k' && lower_ascii(token[1]) == 'p' && token[2] == '_' && token[3] >= '0' && token[3] <= '9')
	{
		*out = (rl::RLKeyboardKey)((int)rl::RLKeyboardKey.KP_0 + (token[3] - '0'));
		return true;
	}

	if (lower_ascii(token[0]) == 'f')
	{
		int number  = 0;
		bool digits = token.len > 1;
		for (usz i = 1; i < token.len; i++)
		{
			if (token[i] < '0' || token[i] > '9')
			{
				digits = false;
				break;
			}
			number = number * 10 + (int)(token[i] - '0');
		}
		if (digits && number >= 1 && number <= 12)
		{
			*out = (rl::RLKeyboardKey)((int)rl::RLKeyboardKey.F1 + number - 1);
			return true;
		}
	}
	return false;
}

fn bool mod_from_token(String token, uint* out)
{
	if (equals_ci(token, "ctrl") || equals_ci(token, "control"))
	{
		*out = MOD_CTRL;
		return true;
	}
	if (equals_ci(token, "shift"))
	{
		*out = MOD_SHIFT;
		return true;
	}
	if (equals_ci(token, "alt") || equals_ci(token, "option"))
	{
		*out = MOD_ALT;
		return true;
	}
	if (equals_ci(token, "cmd") || equals_ci(token, "super") || equals_ci(token, "meta") || equals_ci(token, "win"))
	{
		*out = MOD_SUPER;
		return true;
	}
	return false;
}

fn Chord parse_chord(String text)
{
	Chord chord = { .valid = false };
	if (text.len == 0) return chord;

	uint mods             = 0;
	usz start             = 0;
	bool have_key         = false;
	rl::RLKeyboardKey key = rl::RLKeyboardKey.SPACE;

	for (usz i = 0; i <= text.len; i++)
	{
		if (i < text.len && text[i] != '+') continue;
		String token = text[start:i - start];
		start = i + 1;
		if (token.len == 0) return chord;

		uint mod;
		if (mod_from_token(token, &mod))
		{
			mods |= mod;
			continue;
		}
		if (have_key) return chord;
		if (!key_from_name(token, &key)) return chord;
		have_key = true;
	}
	if (!have_key) return chord;

	chord.mods = mods;
	chord.key = key;
	chord.valid = true;
	return chord;
}

fn void append_string(DString* out, String text)
{
	out.append_bytes(text.ptr[0:text.len]);
}

fn void append_key_name(DString* out, Allocator allocator, rl::RLKeyboardKey key)
{
	switch (key)
	{
		case rl::RLKeyboardKey.ENTER:
			append_string(out, "Enter");
			return;
		case rl::RLKeyboardKey.ESCAPE:
			append_string(out, "Esc");
			return;
		case rl::RLKeyboardKey.TAB:
			append_string(out, "Tab");
			return;
		case rl::RLKeyboardKey.SPACE:
			append_string(out, "Space");
			return;
		case rl::RLKeyboardKey.BACKSPACE:
			append_string(out, "Backspace");
			return;
		case rl::RLKeyboardKey.DELETE:
			append_string(out, "Delete");
			return;
		case rl::RLKeyboardKey.UP:
			append_string(out, "Up");
			return;
		case rl::RLKeyboardKey.DOWN:
			append_string(out, "Down");
			return;
		case rl::RLKeyboardKey.LEFT:
			append_string(out, "Left");
			return;
		case rl::RLKeyboardKey.RIGHT:
			append_string(out, "Right");
			return;
		case rl::RLKeyboardKey.HOME:
			append_string(out, "Home");
			return;
		case rl::RLKeyboardKey.END:
			append_string(out, "End");
			return;
		case rl::RLKeyboardKey.PAGE_UP:
			append_string(out, "PageUp");
			return;
		case rl::RLKeyboardKey.PAGE_DOWN:
			append_string(out, "PageDown");
			return;
		case rl::RLKeyboardKey.INSERT:
			append_string(out, "Insert");
			return;
		case rl::RLKeyboardKey.CAPS_LOCK:
			append_string(out, "CapsLock");
			return;
		case rl::RLKeyboardKey.SCROLL_LOCK:
			append_string(out, "ScrollLock");
			return;
		case rl::RLKeyboardKey.NUM_LOCK:
			append_string(out, "NumLock");
			return;
		case rl::RLKeyboardKey.PRINT_SCREEN:
			append_string(out, "PrintScreen");
			return;
		case rl::RLKeyboardKey.PAUSE:
			append_string(out, "Pause");
			return;
		case rl::RLKeyboardKey.KB_MENU:
			append_string(out, "Menu");
			return;
		case rl::RLKeyboardKey.KP_DECIMAL:
			append_string(out, "KP_Decimal");
			return;
		case rl::RLKeyboardKey.KP_DIVIDE:
			append_string(out, "KP_Divide");
			return;
		case rl::RLKeyboardKey.KP_MULTIPLY:
			append_string(out, "KP_Multiply");
			return;
		case rl::RLKeyboardKey.KP_SUBTRACT:
			append_string(out, "KP_Subtract");
			return;
		case rl::RLKeyboardKey.KP_ADD:
			append_string(out, "KP_Add");
			return;
		case rl::RLKeyboardKey.KP_ENTER:
			append_string(out, "KP_Enter");
			return;
		case rl::RLKeyboardKey.KP_EQUAL:
			append_string(out, "KP_Equal");
			return;
		default:
			break;
	}

	int k = (int)key;
	String name;
	if (k >= 33 && k <= 126)
	{
		name = string::format(allocator, "%c", (char)k);
	}
	else if (k >= (int)rl::RLKeyboardKey.KP_0 && k <= (int)rl::RLKeyboardKey.KP_9)
	{
		name = string::format(allocator, "KP_%d", k - (int)rl::RLKeyboardKey.KP_0);
	}
	else if (k >= (int)rl::RLKeyboardKey.F1 && k <= (int)rl::RLKeyboardKey.F12)
	{
		name = string::format(allocator, "F%d", k - (int)rl::RLKeyboardKey.F1 + 1);
	}
	else
	{
		name = string::format(allocator, "Key%d", k);
	}
	append_string(out, name);
	name.free(allocator);
}

fn String format_chord(Allocator allocator, Chord chord, bool macos)
{
	if (!chord.valid) return "".copy(allocator);

	DString out;
	out.init(allocator, 16);
	if ((chord.mods & MOD_CTRL) != 0) append_string(&out, macos ? "Cmd+" : "Ctrl+");
	if ((chord.mods & MOD_SUPER) != 0) append_string(&out, "Super+");
	if ((chord.mods & MOD_SHIFT) != 0) append_string(&out, "Shift+");
	if ((chord.mods & MOD_ALT) != 0) append_string(&out, "Alt+");
	append_key_name(&out, allocator, chord.key);

	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool chord_equals(Chord a, Chord b)
{
	return a.valid && b.valid && a.mods == b.mods && a.key == b.key;
}

fn void mod_state(bool* ctrl, bool* shift, bool* alt, bool* super)
{
	$if env::DARWIN:
		*ctrl = input::key_down(rl::RLKeyboardKey.LEFT_SUPER) || input::key_down(rl::RLKeyboardKey.RIGHT_SUPER);
		*super = false;
	$else
		*ctrl = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
		*super = input::key_down(rl::RLKeyboardKey.LEFT_SUPER) || input::key_down(rl::RLKeyboardKey.RIGHT_SUPER);
	$endif
	*shift = input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
	*alt = input::key_down(rl::RLKeyboardKey.LEFT_ALT) || input::key_down(rl::RLKeyboardKey.RIGHT_ALT);
}

fn bool chord_mods_ok(Chord chord)
{
	bool ctrl;
	bool shift;
	bool alt;
	bool super;
	mod_state(&ctrl, &shift, &alt, &super);

	if (((chord.mods & MOD_CTRL) != 0) != ctrl) return false;
	if (((chord.mods & MOD_SHIFT) != 0) != shift) return false;
	if (((chord.mods & MOD_ALT) != 0) != alt) return false;
	if (((chord.mods & MOD_SUPER) != 0) != super) return false;
	return true;
}

fn bool chord_pressed(Chord chord)
{
	if (!chord.valid) return false;
	if (!input::key_pressed(chord.key)) return false;
	return chord_mods_ok(chord);
}

fn bool chord_pressed_repeat(Chord chord)
{
	if (!chord.valid) return false;
	if (!input::key_pressed(chord.key) && !input::key_pressed_repeat(chord.key)) return false;
	return chord_mods_ok(chord);
}

fn bool is_modifier_key(rl::RLKeyboardKey key)
{
	switch (key)
	{
		case rl::RLKeyboardKey.LEFT_SHIFT:
		case rl::RLKeyboardKey.RIGHT_SHIFT:
		case rl::RLKeyboardKey.LEFT_CONTROL:
		case rl::RLKeyboardKey.RIGHT_CONTROL:
		case rl::RLKeyboardKey.LEFT_ALT:
		case rl::RLKeyboardKey.RIGHT_ALT:
		case rl::RLKeyboardKey.LEFT_SUPER:
		case rl::RLKeyboardKey.RIGHT_SUPER:
			return true;
		default:
			return false;
	}
}

fn int capture_chord(Chord* out)
{
	rl::RLKeyboardKey key = input::key_pressed_queue();
	while (key != rl::RLKeyboardKey.NONE)
	{
		if (key == rl::RLKeyboardKey.ESCAPE) return -1;
		if (!is_modifier_key(key))
		{
			bool ctrl;
			bool shift;
			bool alt;
			bool super;
			mod_state(&ctrl, &shift, &alt, &super);
			uint mods = 0;
			if (ctrl) mods |= MOD_CTRL;
			if (shift) mods |= MOD_SHIFT;
			if (alt) mods |= MOD_ALT;
			if (super) mods |= MOD_SUPER;
			*out = { .mods = mods, .key = key, .valid = true };
			return 1;
		}
		key = input::key_pressed_queue();
	}
	return 0;
}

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