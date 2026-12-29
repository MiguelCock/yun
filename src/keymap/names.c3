module yun::keymap;

import raylib6::rl;
import std::core::dstring;
import std::os::env;
import yun::input;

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