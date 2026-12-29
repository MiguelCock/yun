module yun::keymap;

import raylib6::rl;
import std::collections::list;
import std::os::env;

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