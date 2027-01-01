module yun;

import raylib6::rl;
import std::io;
import std::math::vector;
import yun::input;
import yun::project;
import yun::ui;

extern fn void* glfw_get_current_context() @cname("glfwGetCurrentContext");
extern fn void glfw_set_time(double time) @cname("glfwSetTime");
extern fn void glfw_input_key(void* window, int key, int scancode, int action, int mods) @cname("_glfwInputKey");
extern fn void glfw_input_cursor_pos(void* window, double x, double y) @cname("_glfwInputCursorPos");
extern fn void glfw_input_mouse_click(void* window, int button, int action, int mods) @cname("_glfwInputMouseClick");
extern fn void glfw_input_scroll(void* window, double x, double y) @cname("_glfwInputScroll");
extern fn void glfw_input_char(void* window, uint codepoint, int mods, int plain) @cname("_glfwInputChar");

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
		case MOUSE_MOVE_WIDGET:
			{
				Vec2 center;
				if (!ui::interaction_target_center(cmd.name, &center))
				{
					@pool()
					{
						input_script_fail_line(
							app,
							cmd.line,
							string::format(tmem, "unknown widget target '%s'", cmd.name)
						);
					};
					return false;
				}
				if (!g_input_script.state.move_mouse(center[0], center[1]))
				{
					input_script_fail_line(app, cmd.line, "invalid mouse position");
					return false;
				}
				return true;
			}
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
		case CLIPBOARD_SET:
			input::clipboard_set(cmd.text);
			return true;
		case CLIPBOARD_CLEAR:
			input::clipboard_clear();
			return true;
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
		case ASSERT_CLIPBOARD:
			return input_script_run_assert(app, project, cmd);
		case ASSERT_SEMANTIC:
			return input_script_run_assert_semantic(app, cmd);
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