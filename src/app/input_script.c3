module yun;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::io;
import std::io::file;
import std::io::path;
import std::math;
import yun::input;
import yun::keymap;
import yun::project;
import yun::text;

extern fn void* glfw_get_current_context() @cname("glfwGetCurrentContext");
extern fn void glfw_set_time(double time) @cname("glfwSetTime");
extern fn void glfw_input_key(void* window, int key, int scancode, int action, int mods) @cname("_glfwInputKey");
extern fn void glfw_input_cursor_pos(void* window, double x, double y) @cname("_glfwInputCursorPos");
extern fn void glfw_input_mouse_click(void* window, int button, int action, int mods) @cname("_glfwInputMouseClick");
extern fn void glfw_input_scroll(void* window, double x, double y) @cname("_glfwInputScroll");
extern fn void glfw_input_char(void* window, uint codepoint, int mods, int plain) @cname("_glfwInputChar");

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
	MOUSE_DOWN,
	MOUSE_UP,
	WHEEL,
	TYPE,
	SNAPSHOT,
	ASSERT_MODE,
	ASSERT_STATE,
	ASSERT_SELECTED,
	ASSERT_FOCUSED,
	ASSERT_OVERLAY,
	ASSERT_THEME,
	ASSERT_CONTENT,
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

fn bool input_script_equals_ci(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		char ca = a[i];
		char cb = b[i];
		if (ca >= 'A' && ca <= 'Z') ca = (char)(ca + 32);
		if (cb >= 'A' && cb <= 'Z') cb = (char)(cb + 32);
		if (ca != cb) return false;
	}
	return true;
}

fn String input_script_trim(String value)
{
	usz start = 0;
	usz end   = value.len;
	while (start < end && (value[start] == ' ' || value[start] == '\t')) start++;
	while (end > start && (value[end - 1] == ' ' || value[end - 1] == '\t')) end--;
	return value[start:end - start];
}

fn bool input_script_next_token(String line, usz* pos, String* token)
{
	while (*pos < line.len && (line[*pos] == ' ' || line[*pos] == '\t')) (*pos)++;
	if (*pos >= line.len) return false;
	usz start = *pos;
	while (*pos < line.len && line[*pos] != ' ' && line[*pos] != '\t') (*pos)++;
	*token = line[start:*pos - start];
	return true;
}

fn bool input_script_parse_bool(String text, bool* out)
{
	if (input_script_equals_ci(
		text,
		"on"
	) || input_script_equals_ci(
		text,
		"true"
	) || input_script_equals_ci(text, "1") || input_script_equals_ci(text, "yes"))
	{
		*out = true;
		return true;
	}
	if (input_script_equals_ci(
		text,
		"off"
	) || input_script_equals_ci(
		text,
		"false"
	) || input_script_equals_ci(text, "0") || input_script_equals_ci(text, "no"))
	{
		*out = false;
		return true;
	}
	return false;
}

fn bool input_script_mode_valid(String mode)
{
	return input_script_equals_ci(
		mode,
		"move"
	) || input_script_equals_ci(
		mode,
		"edit"
	) || input_script_equals_ci(
		mode,
		"topbar"
	) || input_script_equals_ci(
		mode,
		"console"
	) || input_script_equals_ci(
		mode,
		"source-control"
	) || input_script_equals_ci(
		mode,
		"diff"
	) || input_script_equals_ci(mode, "conflict") || input_script_equals_ci(mode, "history");
}

fn bool input_script_overlay_valid(String name)
{
	return input_script_equals_ci(
		name,
		"settings"
	) || input_script_equals_ci(
		name,
		"connections"
	) || input_script_equals_ci(
		name,
		"source-control"
	) || input_script_equals_ci(
		name,
		"source_control"
	) || input_script_equals_ci(
		name,
		"console"
	) || input_script_equals_ci(
		name,
		"problems"
	) || input_script_equals_ci(
		name,
		"search"
	) || input_script_equals_ci(
		name,
		"symbols"
	) || input_script_equals_ci(
		name,
		"palette"
	) || input_script_equals_ci(
		name,
		"browser"
	) || input_script_equals_ci(
		name,
		"context-menu"
	) || input_script_equals_ci(
		name,
		"context_menu"
	) || input_script_equals_ci(
		name,
		"image-picker"
	) || input_script_equals_ci(
		name,
		"image_picker"
	) || input_script_equals_ci(
		name,
		"ai-panel"
	) || input_script_equals_ci(
		name,
		"ai_panel"
	) || input_script_equals_ci(name, "vim-command") || input_script_equals_ci(name, "vim_command");
}

fn bool input_script_state_key_valid(String key)
{
	return input_script_equals_ci(
		key,
		"mode"
	) || input_script_equals_ci(
		key,
		"ui_mode"
	) || input_script_equals_ci(
		key,
		"camera_mode"
	) || input_script_equals_ci(
		key,
		"camera"
	) || input_script_equals_ci(
		key,
		"theme"
	) || input_script_equals_ci(
		key,
		"topbar"
	) || input_script_equals_ci(
		key,
		"topbar_position"
	) || input_script_equals_ci(
		key,
		"selected"
	) || input_script_equals_ci(
		key,
		"selected_count"
	) || input_script_equals_ci(
		key,
		"focused"
	) || input_script_equals_ci(
		key,
		"selected_name"
	) || input_script_equals_ci(
		key,
		"focused_name"
	) || input_script_equals_ci(
		key,
		"cards"
	) || input_script_equals_ci(
		key,
		"folders"
	) || input_script_equals_ci(
		key,
		"notifications"
	) || input_script_equals_ci(
		key,
		"zoom"
	) || input_script_equals_ci(
		key,
		"focused_dirty"
	) || input_script_equals_ci(
		key,
		"findbar_open"
	) || input_script_equals_ci(
		key,
		"find_query"
	) || input_script_equals_ci(
		key,
		"find_replace"
	) || input_script_equals_ci(
		key,
		"find_replace_field"
	) || input_script_equals_ci(
		key,
		"find_current"
	) || input_script_equals_ci(
		key,
		"find_total"
	) || input_script_equals_ci(
		key,
		"vim_mode"
	) || input_script_equals_ci(
		key,
		"vim_cursor"
	) || input_script_equals_ci(
		key,
		"vim_text"
	) || input_script_equals_ci(
		key,
		"vim_bar_visible"
	) || input_script_equals_ci(
		key,
		"vim_bar_mode"
	) || input_script_equals_ci(
		key,
		"vim_bar_pending"
	) || input_script_equals_ci(
		key,
		"vim_bar_prompt"
	) || input_script_equals_ci(
		key,
		"vim_bar_message"
	) || input_script_equals_ci(
		key,
		"ai_ghost"
	) || input_script_equals_ci(
		key,
		"ai_ghost_text"
	) || input_script_equals_ci(
		key,
		"ai_ghost_cursor"
	) || input_script_equals_ci(
		key,
		"ai_sessions"
	) || input_script_equals_ci(
		key,
		"ai_active_session"
	) || input_script_equals_ci(
		key,
		"ai_entries"
	) || input_script_equals_ci(
		key,
		"ai_streaming"
	) || input_script_equals_ci(
		key,
		"ai_permissions"
	) || input_script_equals_ci(
		key,
		"ai_proposals"
	) || input_script_equals_ci(
		key,
		"ai_diff"
	) || input_script_equals_ci(
		key,
		"ai_slash_open"
	) || input_script_equals_ci(
		key,
		"ai_chooser_open"
	) || input_script_equals_ci(
		key,
		"ai_context_menu_open"
	) || input_script_equals_ci(
		key,
		"ai_renaming"
	) || input_script_equals_ci(key, "ai_model") || input_script_equals_ci(key, "ai_variant");
}

fn bool input_script_state_key_is_int(String key)
{
	return input_script_equals_ci(
		key,
		"selected"
	) || input_script_equals_ci(
		key,
		"selected_count"
	) || input_script_equals_ci(
		key,
		"focused"
	) || input_script_equals_ci(
		key,
		"cards"
	) || input_script_equals_ci(
		key,
		"folders"
	) || input_script_equals_ci(
		key,
		"notifications"
	) || input_script_equals_ci(
		key,
		"vim_cursor"
	) || input_script_equals_ci(
		key,
		"find_current"
	) || input_script_equals_ci(
		key,
		"find_total"
	) || input_script_equals_ci(
		key,
		"ai_ghost_cursor"
	) || input_script_equals_ci(
		key,
		"ai_sessions"
	) || input_script_equals_ci(
		key,
		"ai_active_session"
	) || input_script_equals_ci(
		key,
		"ai_entries"
	) || input_script_equals_ci(key, "ai_permissions") || input_script_equals_ci(key, "ai_proposals");
}

fn bool input_script_state_key_is_bool(String key)
{
	return input_script_equals_ci(
		key,
		"focused_dirty"
	) || input_script_equals_ci(
		key,
		"findbar_open"
	) || input_script_equals_ci(
		key,
		"find_replace_field"
	) || input_script_equals_ci(
		key,
		"vim_bar_visible"
	) || input_script_equals_ci(
		key,
		"ai_ghost"
	) || input_script_equals_ci(
		key,
		"ai_streaming"
	) || input_script_equals_ci(
		key,
		"ai_diff"
	) || input_script_equals_ci(
		key,
		"ai_slash_open"
	) || input_script_equals_ci(
		key,
		"ai_chooser_open"
	) || input_script_equals_ci(key, "ai_context_menu_open") || input_script_equals_ci(key, "ai_renaming");
}

fn bool input_script_snapshot_name_valid(String name)
{
	if (name.len == 0 || name.len > 64) return false;
	if (input_script_equals_ci(name, ".") || input_script_equals_ci(name, "..")) return false;
	for (usz i = 0; i < name.len; i++)
	{
		char c     = name[i];
		bool alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
		bool digit = c >= '0' && c <= '9';
		if (!alpha && !digit && c != '_' && c != '-' && c != '.') return false;
	}
	return true;
}

fn bool input_script_parse_number_float(String text, float* out)
{
	float? parsed = text.to_float();
	if (catch err = parsed) return false;
	float value = parsed;
	if (!math::is_finite(value)) return false;
	*out = value;
	return true;
}

fn bool input_script_parse_number_int(String text, int* out)
{
	int? parsed = text.to_int();
	if (catch err = parsed) return false;
	*out = parsed;
	return true;
}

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

fn InputScriptParseResult input_script_parse(Allocator allocator, String source)
{
	InputScript script;
	script.init(allocator);
	usz line_start  = 0;
	int line_number = 0;
	while (line_start <= source.len)
	{
		usz line_end = line_start;
		while (line_end < source.len && source[line_end] != '\n') line_end++;
		String raw_line = source[line_start:line_end - line_start];
		if (raw_line.len > 0 && raw_line[^1] == '\r') raw_line = raw_line[0:raw_line.len - 1];
		line_number++;
		String line = input_script_trim(raw_line);
		if (line.len > 0 && line[0] != '#')
		{
			usz pos = 0;
			String command;
			if (!input_script_next_token(line, &pos, &command))
			{
				return input_script_parse_fail(allocator, &script, line_number, "missing command");
			}

			if (command.compare_to("wait") == 0)
			{
				String count_token;
				if (!input_script_next_token(line, &pos, &count_token))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wait requires a frame count");
				}
				String extra;
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wait takes one argument");
				}
				int count = 0;
				if (!input_script_parse_number_int(count_token, &count) || count < 1)
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"wait count must be a positive integer"
					);
				}
				input_script_push_wait(&script, line_number, count);
			}
			else if (command.compare_to("key") == 0)
			{
				String action;
				String key_spec;
				String extra;
				if (!input_script_next_token(line, &pos, &action) || !input_script_next_token(line, &pos, &key_spec))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"key requires down, up, or press and a key"
					);
				}
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "key takes two arguments");
				}
				rl::RLKeyboardKey key = rl::RLKeyboardKey.NONE;
				uint mods             = 0;
				if (!input_script_key_spec_parse(key_spec, &key, &mods))
				{
					return input_script_parse_fail(allocator, &script, line_number, "invalid key name");
				}
				if (!input::input_mods_valid(mods))
				{
					return input_script_parse_fail(allocator, &script, line_number, "invalid key modifiers");
				}
				bool press = input_script_equals_ci(action, "press");
				InputScriptCommandKind kind;
				if (input_script_equals_ci(action, "down"))
				{
					kind = KEY_DOWN;
				}
				else if (input_script_equals_ci(action, "up"))
				{
					kind = KEY_UP;
				}
				else if (press)
				{
					kind = KEY_DOWN;
				}
				else
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"key action must be down, up, or press"
					);
				}
				InputScriptCommand key_cmd = {
					.kind = kind,
					.line = line_number,
					.mods = mods,
					.key = key,
				};
				input_script_command_push(&script, key_cmd);
				if (press)
				{
					InputScriptCommand release_cmd = {
						.kind = KEY_UP,
						.line = line_number,
						.mods = mods,
						.key = key,
					};
					input_script_push_wait(&script, line_number, 1);
					input_script_command_push(&script, release_cmd);
					input_script_push_wait(&script, line_number, 1);
				}
			}
			else if (command.compare_to("mouse") == 0)
			{
				String action;
				if (!input_script_next_token(line, &pos, &action))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"mouse requires move, down, up, or click"
					);
				}
				if (input_script_equals_ci(action, "move"))
				{
					String x_token;
					String y_token;
					String extra;
					if (!input_script_next_token(
						line,
						&pos,
						&x_token
					) || !input_script_next_token(line, &pos, &y_token))
					{
						return input_script_parse_fail(allocator, &script, line_number, "mouse move requires x and y");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse move takes two arguments"
						);
					}
					float x = 0.0f;
					float y = 0.0f;
					if (!input_script_parse_number_float(x_token, &x) || !input_script_parse_number_float(y_token, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse move requires finite numbers"
						);
					}
					InputScriptCommand move_cmd = {
						.kind = MOUSE_MOVE,
						.line = line_number,
						.x = x,
						.y = y,
					};
					input_script_command_push(&script, move_cmd);
				}
				else
				{
					String button_token;
					String extra;
					if (!input_script_next_token(line, &pos, &button_token))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button action requires a button"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button action takes one argument"
						);
					}
					rl::RLMouseButton button = rl::RLMouseButton.LEFT;
					if (!input_script_mouse_button_parse(button_token, &button))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse button must be left, right, or middle"
						);
					}
					bool click = input_script_equals_ci(action, "click");
					InputScriptCommandKind kind;
					if (input_script_equals_ci(action, "down"))
					{
						kind = MOUSE_DOWN;
					}
					else if (input_script_equals_ci(action, "up"))
					{
						kind = MOUSE_UP;
					}
					else if (click)
					{
						kind = MOUSE_DOWN;
					}
					else
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"mouse action must be move, down, up, or click"
						);
					}
					InputScriptCommand mouse_cmd = {
						.kind = kind,
						.line = line_number,
						.button = button,
					};
					input_script_command_push(&script, mouse_cmd);
					if (click)
					{
						InputScriptCommand release_cmd = {
							.kind = MOUSE_UP,
							.line = line_number,
							.button = button,
						};
						input_script_push_wait(&script, line_number, 1);
						input_script_command_push(&script, release_cmd);
						input_script_push_wait(&script, line_number, 1);
					}
				}
			}
			else if (command.compare_to("wheel") == 0)
			{
				String first;
				String second;
				String extra;
				if (!input_script_next_token(line, &pos, &first))
				{
					return input_script_parse_fail(allocator, &script, line_number, "wheel requires a delta");
				}
				if (input_script_next_token(line, &pos, &second))
				{
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel takes one or two arguments"
						);
					}
					float x = 0.0f;
					float y = 0.0f;
					if (!input_script_parse_number_float(first, &x) || !input_script_parse_number_float(second, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel requires finite numbers"
						);
					}
					InputScriptCommand wheel_cmd = {
						.kind = WHEEL,
						.line = line_number,
						.x = x,
						.y = y,
					};
					input_script_command_push(&script, wheel_cmd);
				}
				else
				{
					float y = 0.0f;
					if (!input_script_parse_number_float(first, &y))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"wheel requires a finite number"
						);
					}
					InputScriptCommand wheel_cmd = {
						.kind = WHEEL,
						.line = line_number,
						.y = y,
					};
					input_script_command_push(&script, wheel_cmd);
				}
			}
			else if (command.compare_to("type") == 0)
			{
				usz rest_start = pos;
				while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
				String text  = "";
				String error = "";
				if (!input_script_parse_type_text(allocator, line[rest_start:line.len - rest_start], &text, &error))
				{
					return input_script_parse_fail(allocator, &script, line_number, error);
				}
				InputScriptCommand type_cmd = {
					.kind = TYPE,
					.line = line_number,
					.text = text,
				};
				input_script_command_push(&script, type_cmd);
			}
			else if (command.compare_to("snapshot") == 0)
			{
				String name;
				String extra;
				if (!input_script_next_token(line, &pos, &name))
				{
					return input_script_parse_fail(allocator, &script, line_number, "snapshot requires a name");
				}
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "snapshot takes one argument");
				}
				if (!input_script_snapshot_name_valid(name))
				{
					return input_script_parse_fail(
						allocator,
						&script,
						line_number,
						"snapshot name must be 1-64 safe filename characters"
					);
				}
				if (input_script_has_snapshot_name(&script, name))
				{
					return input_script_parse_fail(allocator, &script, line_number, "duplicate snapshot name");
				}
				InputScriptCommand snap_cmd = {
					.kind = SNAPSHOT,
					.line = line_number,
					.name = name.copy(allocator),
				};
				input_script_command_push(&script, snap_cmd);
			}
			else if (command.compare_to("assert") == 0)
			{
				String kind_token;
				if (!input_script_next_token(line, &pos, &kind_token))
				{
					return input_script_parse_fail(allocator, &script, line_number, "assert requires a kind");
				}
				if (input_script_equals_ci(kind_token, "mode"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert mode requires a value");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert mode takes one argument"
						);
					}
					if (!input_script_mode_valid(value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "invalid ui mode");
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_MODE,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(
					kind_token,
					"selected"
				) || input_script_equals_ci(kind_token, "focused"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert card requires a value");
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert card takes one argument"
						);
					}
					InputScriptCommandKind kind = input_script_equals_ci(kind_token, "selected")
						? ASSERT_SELECTED
						: ASSERT_FOCUSED;
					InputScriptCommand assert_cmd = {
						.kind = kind,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "overlay"))
				{
					String name;
					String flag_token;
					String extra;
					if (!input_script_next_token(
						line,
						&pos,
						&name
					) || !input_script_next_token(line, &pos, &flag_token))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert overlay requires a name and on/off"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert overlay takes two arguments"
						);
					}
					if (!input_script_overlay_valid(name))
					{
						return input_script_parse_fail(allocator, &script, line_number, "unknown overlay name");
					}
					bool expected = false;
					if (!input_script_parse_bool(flag_token, &expected))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"overlay expectation must be on or off"
						);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_OVERLAY,
						.line = line_number,
						.name = name.copy(allocator),
						.flag = expected,
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "theme"))
				{
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &value))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert theme requires a value"
						);
					}
					if (input_script_next_token(line, &pos, &extra))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert theme takes one argument"
						);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_THEME,
						.line = line_number,
						.value = value.copy(allocator),
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "content"))
				{
					usz rest_start = pos;
					while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t')) rest_start++;
					String raw  = input_script_trim(line[rest_start:line.len - rest_start]);
					String text = "";
					if (raw.len == 0)
					{
						return input_script_parse_fail(allocator, &script, line_number, "assert content requires text");
					}
					if (raw[0] == '"')
					{
						if (raw.len < 2 || raw[^1] != '"')
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"unterminated quoted content"
							);
						}
						String error = "";
						if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &error))
						{
							return input_script_parse_fail(allocator, &script, line_number, error);
						}
					}
					else
					{
						text = raw.copy(allocator);
					}
					InputScriptCommand assert_cmd = {
						.kind = ASSERT_CONTENT,
						.line = line_number,
						.text = text,
					};
					input_script_command_push(&script, assert_cmd);
				}
				else if (input_script_equals_ci(kind_token, "state"))
				{
					String key;
					String value;
					String extra;
					if (!input_script_next_token(line, &pos, &key))
					{
						return input_script_parse_fail(
							allocator,
							&script,
							line_number,
							"assert state requires a key and value"
						);
					}
					if (!input_script_state_key_valid(key))
					{
						return input_script_parse_fail(allocator, &script, line_number, "unknown state key");
					}
					if (input_script_equals_ci(
						key,
						"ai_ghost_text"
					) || input_script_equals_ci(key, "ai_model") || input_script_equals_ci(key, "ai_variant"))
					{
						usz rest_start = pos;
						while (rest_start < line.len && (line[rest_start] == ' ' || line[rest_start] == '\t'))
						{
							rest_start++;
						}
						String raw = input_script_trim(line[rest_start:line.len - rest_start]);
						if (raw.len == 0)
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state requires a key and value"
							);
						}
						String text = "";
						if (raw[0] == '"')
						{
							if (raw.len < 2 || raw[^1] != '"')
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"unterminated quoted state text"
								);
							}
							String decode_error = "";
							if (!input_script_unescape(allocator, raw[1:raw.len - 2], &text, &decode_error))
							{
								return input_script_parse_fail(allocator, &script, line_number, decode_error);
							}
						}
						else
						{
							text = raw.copy(allocator);
						}
						InputScriptCommand assert_cmd = {
							.kind = ASSERT_STATE,
							.line = line_number,
							.name = key.copy(allocator),
							.value = text,
						};
						input_script_command_push(&script, assert_cmd);
					}
					else
					{
						if (!input_script_next_token(line, &pos, &value))
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state requires a key and value"
							);
						}
						if (input_script_next_token(line, &pos, &extra))
						{
							return input_script_parse_fail(
								allocator,
								&script,
								line_number,
								"assert state takes two arguments"
							);
						}
						if (input_script_state_key_is_bool(key))
						{
							bool parsed = false;
							if (!input_script_parse_bool(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be on or off"
								);
							}
						}
						else if (input_script_state_key_is_int(key))
						{
							int parsed = 0;
							if (!input_script_parse_number_int(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be an integer"
								);
							}
						}
						else if (input_script_equals_ci(key, "zoom"))
						{
							float parsed = 0.0f;
							if (!input_script_parse_number_float(value, &parsed))
							{
								return input_script_parse_fail(
									allocator,
									&script,
									line_number,
									"state value must be a finite number"
								);
							}
						}
						InputScriptCommand assert_cmd = {
							.kind = ASSERT_STATE,
							.line = line_number,
							.name = key.copy(allocator),
							.value = value.copy(allocator),
						};
						input_script_command_push(&script, assert_cmd);
					}
				}
				else
				{
					return input_script_parse_fail(allocator, &script, line_number, "unknown assert kind");
				}
			}
			else if (command.compare_to("quit") == 0)
			{
				String extra;
				if (input_script_next_token(line, &pos, &extra))
				{
					return input_script_parse_fail(allocator, &script, line_number, "quit takes no arguments");
				}
				InputScriptCommand quit_cmd = {
					.kind = QUIT,
					.line = line_number,
				};
				input_script_command_push(&script, quit_cmd);
			}
			else
			{
				return input_script_parse_fail(allocator, &script, line_number, "unknown command");
			}
		}
		if (line_end >= source.len) break;
		line_start = line_end + 1;
	}
	InputScriptParseResult result = { };
	result.ok = true;
	result.script = script;
	result.error = "";
	return result;
}

fn InputScriptParseResult input_script_load(Allocator allocator, String path_text)
{
	char[]? loaded = file::load(allocator, path_text);
	if (catch err = loaded)
	{
		InputScriptParseResult result = { };
		result.script.init(allocator);
		result.ok = false;
		result.error = string::format(allocator, "could not read %s", path_text);
		result.error_line = 0;
		return result;
	}
	String source = (String)loaded;
	defer source.free(allocator);
	return input_script_parse(allocator, source);
}

fn String input_script_manifest_json_for(Allocator allocator, InputScript* script, String script_path)
{
	int total_snapshots = 0;
	for (sz i = 0; i < script.commands.len(); i++)
	{
		if (script.commands[i].kind == SNAPSHOT) total_snapshots++;
	}
	DString out;
	out.init(allocator, 1024);
	out.append_string("{\n");
	out.append_string("  \"version\": 1,\n");
	out.append_string("  \"suite\": \"yun-input-script\",\n");
	(void)out.appendf("  \"window\": { \"width\": %d, \"height\": %d },\n", VISUAL_WINDOW_WIDTH, VISUAL_WINDOW_HEIGHT);
	(void)out.appendf("  \"dt\": %.9f,\n", (double)INPUT_SCRIPT_FRAME_DT);
	out.append_string("  \"script\": ");
	visual_json_string(&out, script_path);
	out.append_string(",\n  \"snapshots\": [\n");
	int snapshot_index = 0;
	for (sz i = 0; i < script.commands.len(); i++)
	{
		if (script.commands[i].kind != SNAPSHOT) continue;
		out.append_string("    { \"name\": ");
		visual_json_string(&out, script.commands[i].name);
		(void)out.appendf(
			", \"index\": %d, \"snapshot\": \"snapshots/%s.json\" }",
			snapshot_index,
			script.commands[i].name
		);
		snapshot_index++;
		if (snapshot_index < total_snapshots) out.append_char(',');
		out.append_char('\n');
	}
	out.append_string("  ]\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool input_script_snapshot_overlay(VisualSnapshot* snap, String name, bool* found)
{
	*found = true;
	if (input_script_equals_ci(name, "settings")) return snap.settings_open;
	if (input_script_equals_ci(name, "connections")) return snap.connections_open;
	if (input_script_equals_ci(name, "source-control") || input_script_equals_ci(name, "source_control"))
	{
		return snap.source_control_open;
	}
	if (input_script_equals_ci(name, "console")) return snap.console_open;
	if (input_script_equals_ci(name, "problems")) return snap.problems_open;
	if (input_script_equals_ci(name, "search")) return snap.search_open;
	if (input_script_equals_ci(name, "symbols")) return snap.symbols_open;
	if (input_script_equals_ci(name, "palette")) return snap.palette_open;
	if (input_script_equals_ci(name, "browser")) return snap.browser_open;
	if (input_script_equals_ci(name, "context-menu") || input_script_equals_ci(name, "context_menu"))
	{
		return snap.context_menu_open;
	}
	if (input_script_equals_ci(name, "image-picker") || input_script_equals_ci(name, "image_picker"))
	{
		return snap.image_picker_open;
	}
	if (input_script_equals_ci(name, "vim-command") || input_script_equals_ci(name, "vim_command"))
	{
		return snap.vim_command_open;
	}
	if (input_script_equals_ci(name, "ai-panel") || input_script_equals_ci(name, "ai_panel"))
	{
		return snap.ai_panel_open;
	}
	*found = false;
	return false;
}

fn bool input_script_assert_text_value(
	Allocator allocator,
	char* buffer,
	int len,
	String expected,
	String label,
	String* error
)
{
	String actual = (String)buffer[0:(usz)len];
	if (actual.compare_to(expected) != 0)
	{
		*error = string::format(allocator, "%s expected '%s', got '%s'", label, expected, actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_int_value(Allocator allocator, int actual, String expected, String label, String* error)
{
	int parsed = 0;
	if (!input_script_parse_number_int(expected, &parsed))
	{
		*error = string::format(allocator, "%s expected integer '%s'", label, expected);
		return false;
	}
	if (parsed != actual)
	{
		*error = string::format(allocator, "%s expected %d, got %d", label, parsed, actual);
		return false;
	}
	return true;
}

fn bool input_script_assert_card_value(
	Allocator allocator,
	int actual_index,
	String actual_name,
	String expected,
	String label,
	String* error
)
{
	int parsed = 0;
	if (input_script_parse_number_int(expected, &parsed))
	{
		if (parsed != actual_index)
		{
			*error = string::format(
				allocator,
				"%s index expected %d, got %d ('%s')",
				label,
				parsed,
				actual_index,
				actual_name
			);
			return false;
		}
		return true;
	}
	if (actual_name.compare_to(expected) != 0)
	{
		*error = string::format(allocator, "%s name expected '%s', got '%s'", label, expected, actual_name);
		return false;
	}
	return true;
}

fn bool input_script_assert_bool_value(Allocator allocator, bool actual, String expected, String label, String* error)
{
	bool parsed = false;
	if (!input_script_parse_bool(expected, &parsed))
	{
		*error = string::format(allocator, "%s expected on or off, got '%s'", label, expected);
		return false;
	}
	if (parsed != actual)
	{
		*error = string::format(
			allocator,
			"%s expected %s, got %s",
			label,
			parsed ? "on" : "off",
			actual ? "on" : "off"
		);
		return false;
	}
	return true;
}

fn bool input_script_assert_matches(Allocator allocator, VisualSnapshot* snap, InputScriptCommand* cmd, String* error)
{
	*error = "";
	switch (cmd.kind)
	{
		case ASSERT_MODE:
			if (!input_script_equals_ci(snap.ui_mode, cmd.value))
			{
				*error = string::format(allocator, "mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
				return false;
			}
			return true;
		case ASSERT_THEME:
			if (snap.theme.compare_to(cmd.value) != 0)
			{
				*error = string::format(allocator, "theme expected '%s', got '%s'", cmd.value, snap.theme);
				return false;
			}
			return true;
		case ASSERT_CONTENT:
			if (!snap.has_focused_buffer || !snap.focused_buffer)
			{
				*error = "content requires a focused buffer";
				return false;
			}
			{
				String actual = snap.focused_buffer.slice(0, snap.focused_buffer.length(), allocator);
				if (actual.compare_to(cmd.text) != 0)
				{
					*error = string::format(allocator, "content expected '%s', got '%s'", cmd.text, actual);
					return false;
				}
			}
			return true;
		case ASSERT_SELECTED:
			return input_script_assert_card_value(
				allocator,
				snap.selected,
				snap.selected_name,
				cmd.value,
				"selected",
				error
			);
		case ASSERT_FOCUSED:
			return input_script_assert_card_value(
				allocator,
				snap.focused,
				snap.focused_name,
				cmd.value,
				"focused",
				error
			);
		case ASSERT_OVERLAY:
			bool found = false;
			bool actual = input_script_snapshot_overlay(snap, cmd.name, &found);
			if (!found)
			{
				*error = string::format(allocator, "unknown overlay '%s'", cmd.name);
				return false;
			}
			if (actual != cmd.flag)
			{
				*error = string::format(
					allocator,
					"overlay '%s' expected %s, got %s",
					cmd.name,
					cmd.flag ? "on" : "off",
					actual ? "on" : "off"
				);
				return false;
			}
			return true;
		case ASSERT_STATE:
			if (input_script_equals_ci(cmd.name, "mode") || input_script_equals_ci(cmd.name, "ui_mode"))
			{
				if (!input_script_equals_ci(snap.ui_mode, cmd.value))
				{
					*error = string::format(allocator, "state mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "camera_mode") || input_script_equals_ci(cmd.name, "camera"))
			{
				if (!input_script_equals_ci(snap.camera_mode, cmd.value))
				{
					*error = string::format(
						allocator,
						"state camera_mode expected '%s', got '%s'",
						cmd.value,
						snap.camera_mode
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "theme"))
			{
				if (snap.theme.compare_to(cmd.value) != 0)
				{
					*error = string::format(allocator, "state theme expected '%s', got '%s'", cmd.value, snap.theme);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "topbar") || input_script_equals_ci(cmd.name, "topbar_position"))
			{
				if (snap.topbar_position.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state topbar_position expected '%s', got '%s'",
						cmd.value,
						snap.topbar_position
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "selected"))
			{
				return input_script_assert_int_value(allocator, snap.selected, cmd.value, "state selected", error);
			}
			if (input_script_equals_ci(cmd.name, "selected_count"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.selected_count,
					cmd.value,
					"state selected_count",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "focused"))
			{
				return input_script_assert_int_value(allocator, snap.focused, cmd.value, "state focused", error);
			}
			if (input_script_equals_ci(cmd.name, "cards"))
			{
				return input_script_assert_int_value(allocator, snap.cards, cmd.value, "state cards", error);
			}
			if (input_script_equals_ci(cmd.name, "folders"))
			{
				return input_script_assert_int_value(allocator, snap.folders, cmd.value, "state folders", error);
			}
			if (input_script_equals_ci(cmd.name, "notifications"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.notifications,
					cmd.value,
					"state notifications",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "focused_dirty"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.focused_dirty,
					cmd.value,
					"state focused_dirty",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "findbar_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.findbar_open,
					cmd.value,
					"state findbar_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_replace_field"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.find_replace_field,
					cmd.value,
					"state find_replace_field",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_query"))
			{
				if (snap.find_query.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state find_query expected '%s', got '%s'",
						cmd.value,
						snap.find_query
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "find_replace"))
			{
				if (snap.find_replace.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state find_replace expected '%s', got '%s'",
						cmd.value,
						snap.find_replace
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "find_current"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.find_current,
					cmd.value,
					"state find_current",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_total"))
			{
				return input_script_assert_int_value(allocator, snap.find_total, cmd.value, "state find_total", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_sessions"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_sessions,
					cmd.value,
					"state ai_sessions",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_active_session"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_active_session,
					cmd.value,
					"state ai_active_session",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_entries"))
			{
				return input_script_assert_int_value(allocator, snap.ai_entries, cmd.value, "state ai_entries", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_streaming"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_streaming,
					cmd.value,
					"state ai_streaming",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_permissions"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_permissions,
					cmd.value,
					"state ai_permissions",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_proposals"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_proposals,
					cmd.value,
					"state ai_proposals",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_diff"))
			{
				return input_script_assert_bool_value(allocator, snap.ai_diff_open, cmd.value, "state ai_diff", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_slash_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_slash_open,
					cmd.value,
					"state ai_slash_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_chooser_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_chooser_open,
					cmd.value,
					"state ai_chooser_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_context_menu_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_context_menu_open,
					cmd.value,
					"state ai_context_menu_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_renaming"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_renaming,
					cmd.value,
					"state ai_renaming",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_model"))
			{
				if (snap.ai_model.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_model expected '%s', got '%s'",
						cmd.value,
						snap.ai_model
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "ai_variant"))
			{
				if (snap.ai_variant.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_variant expected '%s', got '%s'",
						cmd.value,
						snap.ai_variant
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "selected_name"))
			{
				if (snap.selected_name.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state selected_name expected '%s', got '%s'",
						cmd.value,
						snap.selected_name
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "focused_name"))
			{
				if (snap.focused_name.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state focused_name expected '%s', got '%s'",
						cmd.value,
						snap.focused_name
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_mode"))
			{
				if (!input_script_equals_ci(snap.vim_mode, cmd.value))
				{
					*error = string::format(
						allocator,
						"state vim_mode expected '%s', got '%s'",
						cmd.value,
						snap.vim_mode
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_cursor"))
			{
				return input_script_assert_int_value(allocator, snap.vim_cursor, cmd.value, "state vim_cursor", error);
			}
			if (input_script_equals_ci(cmd.name, "vim_text"))
			{
				String actual_text = (String)snap.vim_text[0:snap.vim_text_len];
				if (actual_text.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state vim_text expected '%s', got '%s'",
						cmd.value,
						actual_text
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_visible"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.vim_bar_visible,
					cmd.value,
					"state vim_bar_visible",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_mode"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_mode[0],
					snap.vim_bar_mode_len,
					cmd.value,
					"state vim_bar_mode",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_pending"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_pending[0],
					snap.vim_bar_pending_len,
					cmd.value,
					"state vim_bar_pending",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_prompt"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_prompt[0],
					snap.vim_bar_prompt_len,
					cmd.value,
					"state vim_bar_prompt",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_message"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_message[0],
					snap.vim_bar_message_len,
					cmd.value,
					"state vim_bar_message",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_ghost_visible,
					cmd.value,
					"state ai_ghost",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost_cursor"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_ghost_cursor,
					cmd.value,
					"state ai_ghost_cursor",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost_text"))
			{
				String actual_ghost = (String)snap.ai_ghost_text[0:snap.ai_ghost_text_len];
				if (actual_ghost.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_ghost_text expected '%s', got '%s'",
						cmd.value,
						actual_ghost
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "zoom"))
			{
				float expected = 0.0f;
				if (!input_script_parse_number_float(cmd.value, &expected))
				{
					*error = string::format(allocator, "state zoom expected finite number, got '%s'", cmd.value);
					return false;
				}
				if (math::abs(snap.zoom - expected) > 0.0005f)
				{
					*error = string::format(
						allocator,
						"state zoom expected %.3f, got %.3f",
						(double)expected,
						(double)snap.zoom
					);
					return false;
				}
				return true;
			}
			*error = string::format(allocator, "unknown state key '%s'", cmd.name);
			return false;
		default:
			*error = "not an assertion command";
			return false;
	}
}

fn void input_script_bridge_release_keys(InputState* previous)
{
	void* window = glfw_get_current_context();
	if (window == null) return;
	for (int i = 1; i < input::INPUT_KEY_COUNT; i++)
	{
		if (!previous.keys_down[i]) continue;
		if (i <= INPUT_SCRIPT_GLFW_KEY_MAX)
		{
			glfw_input_key(window, i, 0, INPUT_SCRIPT_GLFW_RELEASE, 0);
		}
	}
	for (int i = 0; i < input::INPUT_MOUSE_BUTTON_COUNT; i++)
	{
		if (previous.mouse_down[i])
		{
			glfw_input_mouse_click(window, i, INPUT_SCRIPT_GLFW_RELEASE, 0);
		}
	}
}

fn void input_script_release_input()
{
	input_script_bridge_release_keys(&g_input_script.previous);
	input::virtual_activate(false);
	g_input_script.state.reset();
	g_input_script.previous.reset();
	g_input_script.bridge_mouse_set = false;
}

fn void input_script_fail(App* app, String message)
{
	@pool()
	{
		io::printfn("input script: error: %s", message.zstr_tcopy());
	};
	g_input_script.failed = true;
	g_input_script.finished = true;
	g_input_script.active = false;
	input_script_release_input();
	if (app != null && app.quit_requested != null) *app.quit_requested = true;
}

fn bool input_script_failed()
{
	return g_input_script.failed;
}

fn void input_script_fail_line(App* app, int line, String message)
{
	@pool()
	{
		input_script_fail(app, string::format(tmem, "line %d: %s", line, message));
	};
}

fn bool input_script_preload(String path_text, String out_dir)
{
	if (g_input_script.script_initialized)
	{
		g_input_script.script.destroy();
		g_input_script.script_initialized = false;
	}
	InputScriptParseResult parsed = input_script_load(mem, path_text);
	if (!parsed.ok)
	{
		@pool()
		{
			io::printfn("input script: error: %s", parsed.error.zstr_tcopy());
		};
		if (parsed.error.len) parsed.error.free(mem);
		parsed.script.destroy();
		return false;
	}
	g_input_script.script = parsed.script;
	g_input_script.script_initialized = true;
	g_input_script.loaded = true;
	g_input_script.active = false;
	g_input_script.finished = false;
	g_input_script.failed = false;
	if (g_input_script.script_path.len) g_input_script.script_path.free(mem);
	g_input_script.script_path = path_text.copy(mem);
	if (g_input_script.out_dir.len) g_input_script.out_dir.free(mem);
	g_input_script.out_dir = (out_dir.len > 0 ? out_dir : ".yun/input-script-out").copy(mem);
	g_input_script.clock.init(INPUT_SCRIPT_FRAME_DT);
	g_input_script.clock_initialized = true;
	g_input_script.bridge_mouse_set = false;
	return true;
}

fn double input_script_frame_now(float dt)
{
	if (!g_input_script.clock_initialized)
	{
		g_input_script.clock.init(dt);
		g_input_script.clock_initialized = true;
	}
	double now = g_input_script.clock.tick();
	if (glfw_get_current_context() != null) glfw_set_time(now);
	return now;
}

fn void input_script_begin(App* app, project::Project* project)
{
	(void)project;
	if (!g_input_script.loaded || g_input_script.active || g_input_script.finished) return;
	g_input_script.active = true;
	g_input_script.finished = false;
	g_input_script.failed = false;
	g_input_script.pc = 0;
	g_input_script.wait_remaining = 0;
	g_input_script.frame_count = 0;
	g_input_script.snapshot_index = 0;
	g_input_script.state.reset();
	g_input_script.previous.reset();
	g_input_script.bridge_mouse_set = false;
	input::virtual_activate(false);
	bool ok = true;
	@pool()
	{
		if (!visual_clear_output(g_input_script.out_dir)) ok = false;
		if (ok)
		{
			if (catch err = path::mkdir((Path)g_input_script.out_dir, recursive: true)) ok = false;
		}
		if (ok)
		{
			String snapshots = visual_join_path(tmem, g_input_script.out_dir, "snapshots");
			if (catch err = path::mkdir((Path)snapshots, recursive: true)) ok = false;
		}
		if (ok)
		{
			String manifest_path = visual_join_path(tmem, g_input_script.out_dir, "manifest.json");
			String manifest = input_script_manifest_json_for(tmem, &g_input_script.script, g_input_script.script_path);
			if (catch err = file::save((Path)manifest_path, manifest.ptr[0:manifest.len])) ok = false;
		}
	};
	if (!ok)
	{
		input_script_fail(app, "could not prepare output directory");
		return;
	}
	@pool()
	{
		io::printfn(
			"input script: running %s -> %s",
			g_input_script.script_path.zstr_tcopy(),
			g_input_script.out_dir.zstr_tcopy()
		);
	};
}

fn bool input_script_write_snapshot(App* app, project::Project* project, InputScriptCommand* cmd)
{
	bool ok = true;
	@pool()
	{
		VisualSnapshot snap = visual_capture_snapshot(app, project, cmd.name, g_input_script.snapshot_index);
		String json         = visual_snapshot_json(tmem, &snap);
		String path_text    = string::format(tmem, "%s/snapshots/%s.json", g_input_script.out_dir, cmd.name);
		io::printfn("input script: %s", path_text.zstr_tcopy());
		if (catch err = file::save((Path)path_text, json.ptr[0:json.len]))
		{
			ok = false;
			input_script_fail(app, string::format(tmem, "could not write snapshot '%s'", cmd.name));
		}
	};
	return ok;
}

fn bool input_script_run_assert(App* app, project::Project* project, InputScriptCommand* cmd)
{
	VisualSnapshot snap = visual_capture_snapshot(app, project, "", 0);
	bool ok             = true;
	@pool()
	{
		String error = "";
		if (!input_script_assert_matches(tmem, &snap, cmd, &error))
		{
			ok = false;
			input_script_fail(app, string::format(tmem, "line %d: assertion failed: %s", cmd.line, error));
		}
	};
	return ok;
}

fn bool input_script_apply_chord_keys(InputState* state, InputScriptCommand* cmd, bool down)
{
	bool ok = true;
	if ((cmd.mods & input::INPUT_MOD_CTRL) != 0) ok = state.set_key(rl::RLKeyboardKey.LEFT_CONTROL, down) && ok;
	if ((cmd.mods & input::INPUT_MOD_SHIFT) != 0) ok = state.set_key(rl::RLKeyboardKey.LEFT_SHIFT, down) && ok;
	if ((cmd.mods & input::INPUT_MOD_ALT) != 0) ok = state.set_key(rl::RLKeyboardKey.LEFT_ALT, down) && ok;
	if ((cmd.mods & input::INPUT_MOD_SUPER) != 0) ok = state.set_key(rl::RLKeyboardKey.LEFT_SUPER, down) && ok;
	ok = state.set_key(cmd.key, down) && ok;
	return ok;
}

fn bool input_script_execute_command(App* app, project::Project* project, InputScriptCommand* cmd)
{
	switch (cmd.kind)
	{
		case KEY_DOWN:
		case KEY_UP:
			if (!input_script_apply_chord_keys(&g_input_script.state, cmd, cmd.kind == KEY_DOWN))
			{
				input_script_fail_line(app, cmd.line, "invalid key state");
				return false;
			}
			return true;
		case MOUSE_MOVE:
			if (!g_input_script.state.move_mouse(cmd.x, cmd.y))
			{
				input_script_fail_line(app, cmd.line, "invalid mouse position");
				return false;
			}
			return true;
		case MOUSE_DOWN:
		case MOUSE_UP:
			if (!g_input_script.state.set_mouse_button(cmd.button, cmd.kind == MOUSE_DOWN))
			{
				input_script_fail_line(app, cmd.line, "invalid mouse button");
				return false;
			}
			return true;
		case WHEEL:
			if (!g_input_script.state.add_wheel(cmd.x, cmd.y))
			{
				input_script_fail_line(app, cmd.line, "invalid wheel delta");
				return false;
			}
			return true;
		case TYPE:
			{
				int count = 0;
				if (!input::input_text_validate(cmd.text, &count))
				{
					input_script_fail_line(app, cmd.line, "invalid type text");
					return false;
				}
				if (g_input_script.state.text_count + count > INPUT_SCRIPT_TEXT_FRAME_LIMIT)
				{
					input_script_fail_line(app, cmd.line, "too many typed characters in one frame");
					return false;
				}
				if (!g_input_script.state.push_text_utf8(cmd.text))
				{
					input_script_fail_line(app, cmd.line, "could not queue type text");
					return false;
				}
				return true;
			}
		case SNAPSHOT:
			if (!input_script_write_snapshot(app, project, cmd)) return false;
			g_input_script.snapshot_index++;
			return true;
		case ASSERT_MODE:
		case ASSERT_STATE:
		case ASSERT_SELECTED:
		case ASSERT_FOCUSED:
		case ASSERT_OVERLAY:
		case ASSERT_THEME:
		case ASSERT_CONTENT:
			return input_script_run_assert(app, project, cmd);
		case WAIT:
			g_input_script.wait_remaining = cmd.count;
			return true;
		case QUIT:
			g_input_script.finished = true;
			if (app != null && app.quit_requested != null) *app.quit_requested = true;
			return false;
	}
}

fn void input_script_bridge_apply(InputState* state, InputState* previous)
{
	void* window = glfw_get_current_context();
	if (window == null) return;
	bool first_mouse = !g_input_script.bridge_mouse_set;
	if (first_mouse)
	{
		glfw_input_cursor_pos(window, (double)state.mouse_x + 0.25, (double)state.mouse_y + 0.25);
		g_input_script.bridge_mouse_set = true;
	}
	if (first_mouse || state.mouse_x != previous.mouse_x || state.mouse_y != previous.mouse_y)
	{
		glfw_input_cursor_pos(window, (double)state.mouse_x, (double)state.mouse_y);
	}
	if (state.wheel_x != 0.0f || state.wheel_y != 0.0f)
	{
		glfw_input_scroll(window, (double)state.wheel_x, (double)state.wheel_y);
	}
	int mods = (int)state.mods;
	for (int i = 1; i < input::INPUT_KEY_COUNT; i++)
	{
		bool now    = state.keys_down[i];
		bool before = previous.keys_down[i];
		if (now == before) continue;
		if (i > INPUT_SCRIPT_GLFW_KEY_MAX) continue;
		glfw_input_key(window, i, 0, now ? INPUT_SCRIPT_GLFW_PRESS : INPUT_SCRIPT_GLFW_RELEASE, mods);
	}
	for (int i = 0; i < input::INPUT_MOUSE_BUTTON_COUNT; i++)
	{
		bool now    = state.mouse_down[i];
		bool before = previous.mouse_down[i];
		if (now == before) continue;
		glfw_input_mouse_click(window, i, now ? INPUT_SCRIPT_GLFW_PRESS : INPUT_SCRIPT_GLFW_RELEASE, mods);
	}
	for (int i = 0; i < state.text_count; i++)
	{
		glfw_input_char(window, (uint)state.text[i], 0, 1);
	}
}

fn void input_script_prepare_frame(App* app, project::Project* project, float dt)
{
	if (!g_input_script.active || g_input_script.finished) return;
	while (g_input_script.wait_remaining == 0 && !g_input_script.finished && !g_input_script.failed)
	{
		if (g_input_script.pc >= (usz)g_input_script.script.commands.len()) break;
		InputScriptCommand* cmd = &g_input_script.script.commands[(sz)g_input_script.pc];
		g_input_script.pc++;
		if (!input_script_execute_command(app, project, cmd)) break;
	}
	if (!g_input_script.finished && !g_input_script.failed && g_input_script.wait_remaining == 0
		&& g_input_script.pc >= (usz)g_input_script.script.commands.len())
	{
		g_input_script.finished = true;
		if (app != null && app.quit_requested != null) *app.quit_requested = true;
	}
	if (g_input_script.finished || g_input_script.failed)
	{
		g_input_script.active = false;
		input_script_release_input();
		return;
	}
	InputSnapshot snapshot = input::input_snapshot_from_state(&g_input_script.state, &g_input_script.previous);
	String error;
	if (!input::input_snapshot_validate(&snapshot, &error))
	{
		@pool()
		{
			input_script_fail(app, string::format(tmem, "invalid input snapshot: %s", error));
		};
		return;
	}
	(void)dt;
	input::virtual_begin_frame(snapshot);
	input_script_bridge_apply(&g_input_script.state, &g_input_script.previous);
	g_input_script.state.copy_held(&g_input_script.previous);
	g_input_script.state.wheel_x = 0.0f;
	g_input_script.state.wheel_y = 0.0f;
	g_input_script.state.text_count = 0;
	g_input_script.frame_count++;
}

fn void input_script_frame_end()
{
	if (!g_input_script.active) return;
	if (g_input_script.wait_remaining > 0) g_input_script.wait_remaining--;
}