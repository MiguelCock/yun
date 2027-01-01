module yun::input;

import raylib6::rl;
import std::math;

bool g_virtual_active;
InputSnapshot g_virtual_frame;
int g_virtual_text_cursor;
int g_virtual_key_cursor;

fn void virtual_activate(bool active)
{
	g_virtual_active = active;
	if (!active)
	{
		g_virtual_frame = { };
		g_virtual_text_cursor = 0;
		g_virtual_key_cursor = 0;
	}
}

fn bool virtual_active()
{
	return g_virtual_active;
}

fn void virtual_begin_frame(InputSnapshot snapshot)
{
	g_virtual_active = true;
	g_virtual_frame = snapshot;
	g_virtual_text_cursor = 0;
	g_virtual_key_cursor = 0;
}

fn void virtual_begin_frame_parked()
{
	InputSnapshot snapshot = { };
	snapshot.mouse_x = -4096.0f;
	snapshot.mouse_y = -4096.0f;
	virtual_begin_frame(snapshot);
}

fn bool key_down(rl::RLKeyboardKey key)
{
	if (!input_key_valid(key)) return false;
	if (g_virtual_active) return g_virtual_frame.keys_down[(int)key];
	return rl::is_key_down(key);
}

fn bool key_pressed(rl::RLKeyboardKey key)
{
	if (!input_key_valid(key)) return false;
	if (g_virtual_active) return g_virtual_frame.keys_pressed[(int)key];
	return rl::is_key_pressed(key);
}

fn bool key_pressed_repeat(rl::RLKeyboardKey key)
{
	if (!input_key_valid(key)) return false;
	if (g_virtual_active)
	{
		int index = (int)key;
		return g_virtual_frame.keys_pressed[index] || g_virtual_frame.keys_repeat[index];
	}
	return rl::is_key_pressed(key) || rl::is_key_pressed_repeat(key);
}

fn bool key_released(rl::RLKeyboardKey key)
{
	if (!input_key_valid(key)) return false;
	if (g_virtual_active) return g_virtual_frame.keys_released[(int)key];
	return rl::is_key_released(key);
}

fn rl::RLKeyboardKey key_pressed_queue()
{
	if (!g_virtual_active) return rl::get_key_pressed();
	while (g_virtual_key_cursor < INPUT_KEY_COUNT)
	{
		int index = g_virtual_key_cursor;
		g_virtual_key_cursor++;
		if (g_virtual_frame.keys_pressed[index]) return (rl::RLKeyboardKey)index;
	}
	return rl::RLKeyboardKey.NONE;
}

fn int char_pressed()
{
	if (!g_virtual_active) return rl::get_char_pressed();
	if (g_virtual_text_cursor >= g_virtual_frame.text_count) return 0;
	int codepoint = g_virtual_frame.text[g_virtual_text_cursor];
	g_virtual_text_cursor++;
	return codepoint;
}

fn rl::RLVector2 mouse_position()
{
	if (!g_virtual_active) return rl::get_mouse_position();
	return { g_virtual_frame.mouse_x, g_virtual_frame.mouse_y };
}

fn rl::RLVector2 mouse_delta()
{
	if (!g_virtual_active) return rl::get_mouse_delta();
	return { g_virtual_frame.mouse_dx, g_virtual_frame.mouse_dy };
}

fn bool mouse_button_down(rl::RLMouseButton button)
{
	if (!input_mouse_button_valid(button)) return false;
	if (g_virtual_active) return g_virtual_frame.mouse_down[(int)button];
	return rl::is_mouse_button_down(button);
}

fn bool mouse_button_pressed(rl::RLMouseButton button)
{
	if (!input_mouse_button_valid(button)) return false;
	if (g_virtual_active) return g_virtual_frame.mouse_pressed[(int)button];
	return rl::is_mouse_button_pressed(button);
}

fn bool mouse_button_released(rl::RLMouseButton button)
{
	if (!input_mouse_button_valid(button)) return false;
	if (g_virtual_active) return g_virtual_frame.mouse_released[(int)button];
	return rl::is_mouse_button_released(button);
}

fn float mouse_wheel_move()
{
	if (!g_virtual_active) return rl::get_mouse_wheel_move();
	float wheel_x = g_virtual_frame.wheel_x;
	float wheel_y = g_virtual_frame.wheel_y;
	if (math::abs(wheel_x) > math::abs(wheel_y)) return wheel_x;
	return wheel_y;
}

fn bool window_focused()
{
	if (g_virtual_active) return true;
	return rl::is_window_focused();
}

fn bool any_key_pressed()
{
	if (g_virtual_active)
	{
		if (g_virtual_text_cursor < g_virtual_frame.text_count) return true;
		for (int i = 1; i < INPUT_KEY_COUNT; i++)
		{
			if (g_virtual_frame.keys_pressed[i]) return true;
		}
		return false;
	}
	for (int i = 1; i < INPUT_KEY_COUNT; i++)
	{
		if (rl::is_key_pressed((rl::RLKeyboardKey)i)) return true;
	}
	return false;
}