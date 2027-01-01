module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import yun::input;
import yun::keymap;

const float INPUT_SCRIPT_FRAME_DT       = 1.0f / 60.0f;
const int INPUT_SCRIPT_TEXT_FRAME_LIMIT = 16;
const int INPUT_SCRIPT_GLFW_KEY_MAX     = 348;
const int INPUT_SCRIPT_GLFW_PRESS       = 1;
const int INPUT_SCRIPT_GLFW_RELEASE     = 0;

enum InputScriptCommandKind : int
{
	WAIT,
	KEY_DOWN,
	KEY_UP,
	MOUSE_MOVE,
	MOUSE_MOVE_WIDGET,
	MOUSE_DOWN,
	MOUSE_UP,
	WHEEL,
	TYPE,
	CLIPBOARD_SET,
	CLIPBOARD_CLEAR,
	SNAPSHOT,
	ASSERT_MODE,
	ASSERT_STATE,
	ASSERT_SELECTED,
	ASSERT_FOCUSED,
	ASSERT_OVERLAY,
	ASSERT_THEME,
	ASSERT_CONTENT,
	ASSERT_CLIPBOARD,
	ASSERT_SEMANTIC,
	QUIT,
}

struct InputScriptCommand
{
	InputScriptCommandKind kind;
	int line;
	int count;
	uint mods;
	rl::RLKeyboardKey key;
	rl::RLMouseButton button;
	float x;
	float y;
	String text;
	String name;
	String value;
	bool flag;
}

struct InputScript
{
	Allocator allocator;
	List{InputScriptCommand} commands;
}

struct InputScriptParseResult
{
	bool ok;
	InputScript script;
	String error;
	int error_line;
}

struct InputScriptRuntime
{
	bool loaded;
	bool active;
	bool finished;
	bool failed;
	bool script_initialized;
	bool clock_initialized;
	bool bridge_mouse_set;
	String script_path;
	String out_dir;
	InputScript script;
	usz pc;
	InputState state;
	InputState previous;
	int wait_remaining;
	int frame_count;
	int snapshot_index;
	VirtualClock clock;
}

InputScriptRuntime g_input_script;

fn bool input_script_key_spec_parse(String spec, rl::RLKeyboardKey* key, uint* mods)
{
	keymap::Chord chord = keymap::parse_chord(spec);
	if (chord.valid)
	{
		*key = chord.key;
		*mods = chord.mods;
		return true;
	}
	if (input_script_equals_ci(spec, "ctrl") || input_script_equals_ci(spec, "control"))
	{
		*key = rl::RLKeyboardKey.LEFT_CONTROL;
		*mods = 0;
		return true;
	}
	if (input_script_equals_ci(spec, "shift"))
	{
		*key = rl::RLKeyboardKey.LEFT_SHIFT;
		*mods = 0;
		return true;
	}
	if (input_script_equals_ci(spec, "alt") || input_script_equals_ci(spec, "option"))
	{
		*key = rl::RLKeyboardKey.LEFT_ALT;
		*mods = 0;
		return true;
	}
	if (input_script_equals_ci(
		spec,
		"super"
	) || input_script_equals_ci(
		spec,
		"cmd"
	) || input_script_equals_ci(spec, "meta") || input_script_equals_ci(spec, "win"))
	{
		*key = rl::RLKeyboardKey.LEFT_SUPER;
		*mods = 0;
		return true;
	}
	return false;
}

fn bool input_script_mouse_button_parse(String spec, rl::RLMouseButton* out)
{
	if (input_script_equals_ci(spec, "left"))
	{
		*out = rl::RLMouseButton.LEFT;
		return true;
	}
	if (input_script_equals_ci(spec, "right"))
	{
		*out = rl::RLMouseButton.RIGHT;
		return true;
	}
	if (input_script_equals_ci(spec, "middle"))
	{
		*out = rl::RLMouseButton.MIDDLE;
		return true;
	}
	return false;
}

fn bool input_script_unescape(Allocator allocator, String inner, String* out, String* error)
{
	DString buffer;
	buffer.init(allocator, inner.len + 1);
	for (usz i = 0; i < inner.len; i++)
	{
		char c = inner[i];
		if (c != '\\')
		{
			buffer.append_char(c);
			continue;
		}
		if (i + 1 >= inner.len)
		{
			buffer.free();
			*error = "unterminated escape sequence";
			return false;
		}
		i++;
		char esc = inner[i];
		switch (esc)
		{
			case 'n':
				buffer.append_char('\n');
			case 'r':
				buffer.append_char('\r');
			case 't':
				buffer.append_char('\t');
			case '\\':
				buffer.append_char('\\');
			case '"':
				buffer.append_char('"');
			default:
				buffer.free();
				*error = "invalid escape sequence";
				return false;
		}
	}
	*out = buffer.str_view().copy(allocator);
	buffer.free();
	return true;
}

fn bool input_script_parse_type_text(Allocator allocator, String raw, String* out, String* error)
{
	String text = input_script_trim(raw);
	if (text.len == 0)
	{
		*error = "type requires text";
		return false;
	}
	String inner = text;
	if (text[0] == '"')
	{
		if (text.len < 2 || text[^1] != '"')
		{
			*error = "unterminated quoted text";
			return false;
		}
		inner = text[1:text.len - 2];
	}
	String unescaped = "";
	if (!input_script_unescape(allocator, inner, &unescaped, error)) return false;
	int count = 0;
	if (!input::input_text_validate(unescaped, &count))
	{
		if (unescaped.len) unescaped.free(allocator);
		*error = "type text is not valid UTF-8";
		return false;
	}
	if (count == 0)
	{
		if (unescaped.len) unescaped.free(allocator);
		*error = "type requires text";
		return false;
	}
	if (count > INPUT_SCRIPT_TEXT_FRAME_LIMIT)
	{
		if (unescaped.len) unescaped.free(allocator);
		*error = "type text exceeds 16 codepoints per frame";
		return false;
	}
	*out = unescaped;
	return true;
}

fn void InputScript.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.commands.init(allocator, 32);
}

fn void InputScript.destroy(&self)
{
	for (sz i = 0; i < self.commands.len(); i++)
	{
		if (self.commands[i].text.len) self.commands[i].text.free(self.allocator);
		if (self.commands[i].name.len) self.commands[i].name.free(self.allocator);
		if (self.commands[i].value.len) self.commands[i].value.free(self.allocator);
	}
	self.commands.free();
}

fn void input_script_command_push(InputScript* script, InputScriptCommand cmd)
{
	script.commands.push(cmd);
}

fn void input_script_command_clear_strings(Allocator allocator, InputScriptCommand* cmd)
{
	if (cmd.text.len) cmd.text.free(allocator);
	if (cmd.name.len) cmd.name.free(allocator);
	if (cmd.value.len) cmd.value.free(allocator);
	cmd.text = "";
	cmd.name = "";
	cmd.value = "";
}

fn InputScriptParseResult input_script_parse_fail(Allocator allocator, InputScript* script, int line, String message)
{
	InputScriptParseResult result = { };
	result.ok = false;
	result.script = *script;
	result.error_line = line;
	result.error = string::format(allocator, "line %d: %s", line, message);
	return result;
}

fn bool input_script_has_snapshot_name(InputScript* script, String name)
{
	for (sz i = 0; i < script.commands.len(); i++)
	{
		InputScriptCommand* existing = &script.commands[i];
		if (existing.kind == SNAPSHOT && existing.name.compare_to(name) == 0) return true;
	}
	return false;
}

fn void input_script_push_wait(InputScript* script, int line, int count)
{
	InputScriptCommand wait_cmd = {
		.kind = WAIT,
		.line = line,
		.count = count,
	};
	input_script_command_push(script, wait_cmd);
}