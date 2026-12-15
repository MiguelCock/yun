module yun::input;

import raylib6::rl;
import std::math;

const double REPEAT_DELAY    = 0.30;
const double REPEAT_INTERVAL = 0.08;

const int INPUT_KEY_COUNT          = 512;
const int INPUT_MOUSE_BUTTON_COUNT = 7;
const int INPUT_TEXT_CAPACITY      = 64;
const float INPUT_FIXED_DT         = 1.0f / 60.0f;
const uint INPUT_MOD_CTRL          = 1;
const uint INPUT_MOD_SHIFT         = 2;
const uint INPUT_MOD_ALT           = 4;
const uint INPUT_MOD_SUPER         = 8;
const uint INPUT_MOD_MASK          = INPUT_MOD_CTRL | INPUT_MOD_SHIFT | INPUT_MOD_ALT | INPUT_MOD_SUPER;

enum WordClass : int
{
	SPACE,
	WORD,
	PUNCT,
}

fn WordClass word_class(char c)
{
	int b = (int)c & 0xFF;
	if (b <= 32) return WordClass.SPACE;
	if ((b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_')
	{
		return WordClass.WORD;
	}
	if (b >= 0x80) return WordClass.WORD;
	return WordClass.PUNCT;
}

struct RepeatState
{
	int dir;
	double next;
}

fn void RepeatState.start(&self, int dir, double now)
{
	self.dir = dir;
	self.next = now + REPEAT_DELAY;
}

fn void RepeatState.reset(&self)
{
	self.dir = 0;
	self.next = 0.0;
}

fn int RepeatState.tick(&self, int held_dir, double now)
{
	if (held_dir == 0)
	{
		self.dir = 0;
		return 0;
	}
	if (self.dir != held_dir)
	{
		self.dir = held_dir;
		self.next = now + REPEAT_DELAY;
		return 0;
	}
	if (now < self.next) return 0;
	self.next = now + REPEAT_INTERVAL;
	return held_dir;
}

enum InputEventKind : int
{
	KEY_DOWN,
	KEY_UP,
	KEY_REPEAT,
	TEXT,
	MOUSE_MOVE,
	MOUSE_DOWN,
	MOUSE_UP,
	WHEEL,
}

struct InputEvent
{
	InputEventKind kind;
	rl::RLKeyboardKey key;
	rl::RLMouseButton button;
	uint mods;
	float x;
	float y;
	int codepoint;
}

struct InputState
{
	bool[INPUT_KEY_COUNT] keys_down;
	bool[INPUT_MOUSE_BUTTON_COUNT] mouse_down;
	float mouse_x;
	float mouse_y;
	uint mods;
	int[INPUT_TEXT_CAPACITY] text;
	int text_count;
	float wheel_x;
	float wheel_y;
}

struct InputSnapshot
{
	bool[INPUT_KEY_COUNT] keys_down;
	bool[INPUT_KEY_COUNT] keys_pressed;
	bool[INPUT_KEY_COUNT] keys_released;
	bool[INPUT_KEY_COUNT] keys_repeat;
	bool[INPUT_MOUSE_BUTTON_COUNT] mouse_down;
	bool[INPUT_MOUSE_BUTTON_COUNT] mouse_pressed;
	bool[INPUT_MOUSE_BUTTON_COUNT] mouse_released;
	float mouse_x;
	float mouse_y;
	float mouse_dx;
	float mouse_dy;
	float wheel_x;
	float wheel_y;
	uint mods;
	int[INPUT_TEXT_CAPACITY] text;
	int text_count;
}

struct VirtualClock
{
	double now;
	float dt;
	ulong frame;
}

fn bool input_fixed_dt_valid(float dt)
{
	return math::is_finite(dt) && dt > 0.0f && dt <= 1.0f;
}

fn void VirtualClock.init(&self, float dt)
{
	self.dt = input_fixed_dt_valid(dt) ? dt : INPUT_FIXED_DT;
	self.now = 0.0;
	self.frame = 0;
}

fn double VirtualClock.tick(&self)
{
	self.frame++;
	self.now += (double)self.dt;
	return self.now;
}

fn bool input_key_valid(rl::RLKeyboardKey key)
{
	int value = (int)key;
	return value > 0 && value < INPUT_KEY_COUNT;
}

fn bool input_mouse_button_valid(rl::RLMouseButton button)
{
	int value = (int)button;
	return value >= 0 && value < INPUT_MOUSE_BUTTON_COUNT;
}

fn bool input_codepoint_valid(int codepoint)
{
	if (codepoint <= 0 || codepoint > 0x10FFFF) return false;
	if (codepoint >= 0xD800 && codepoint <= 0xDFFF) return false;
	return true;
}

fn bool input_mods_valid(uint mods)
{
	return (mods & ~INPUT_MOD_MASK) == 0;
}

fn bool input_utf8_next(String text, usz* index, int* codepoint)
{
	if (*index >= text.len) return false;
	int b0 = (int)text[*index] & 0xFF;
	if (b0 == 0) return false;
	if (b0 < 0x80)
	{
		*codepoint = b0;
		*index = *index + 1;
		return true;
	}

	int need;
	int min_cp;
	int cp;
	if ((b0 & 0xE0) == 0xC0)
	{
		need = 1;
		min_cp = 0x80;
		cp = b0 & 0x1F;
	}
	else if ((b0 & 0xF0) == 0xE0)
	{
		need = 2;
		min_cp = 0x800;
		cp = b0 & 0x0F;
	}
	else if ((b0 & 0xF8) == 0xF0)
	{
		need = 3;
		min_cp = 0x10000;
		cp = b0 & 0x07;
	}
	else
	{
		return false;
	}
	if (*index + (usz)need >= text.len) return false;
	for (int i = 1; i <= need; i++)
	{
		int b = (int)text[*index + (usz)i] & 0xFF;
		if ((b & 0xC0) != 0x80) return false;
		cp = (cp << 6) | (b & 0x3F);
	}
	if (cp < min_cp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return false;
	*index = *index + (usz)(need + 1);
	*codepoint = cp;
	return true;
}

fn bool input_text_validate(String text, int* codepoint_count)
{
	usz index = 0;
	int count = 0;
	while (index < text.len)
	{
		int codepoint;
		if (!input_utf8_next(text, &index, &codepoint)) return false;
		count++;
	}
	if (codepoint_count != null) *codepoint_count = count;
	return true;
}

fn void InputState.reset(&self)
{
	for (int i = 0; i < INPUT_KEY_COUNT; i++) self.keys_down[i] = false;
	for (int i = 0; i < INPUT_MOUSE_BUTTON_COUNT; i++) self.mouse_down[i] = false;
	self.mouse_x = 0.0f;
	self.mouse_y = 0.0f;
	self.mods = 0;
	self.text_count = 0;
	self.wheel_x = 0.0f;
	self.wheel_y = 0.0f;
	for (int i = 0; i < INPUT_TEXT_CAPACITY; i++) self.text[i] = 0;
}

fn void InputState.refresh_mods(&self)
{
	uint mods = 0;
	if (self.keys_down[(int)rl::RLKeyboardKey.LEFT_CONTROL] || self.keys_down[(int)rl::RLKeyboardKey.RIGHT_CONTROL])
	{
		mods |= INPUT_MOD_CTRL;
	}
	if (self.keys_down[(int)rl::RLKeyboardKey.LEFT_SHIFT] || self.keys_down[(int)rl::RLKeyboardKey.RIGHT_SHIFT])
	{
		mods |= INPUT_MOD_SHIFT;
	}
	if (self.keys_down[(int)rl::RLKeyboardKey.LEFT_ALT] || self.keys_down[(int)rl::RLKeyboardKey.RIGHT_ALT])
	{
		mods |= INPUT_MOD_ALT;
	}
	if (self.keys_down[(int)rl::RLKeyboardKey.LEFT_SUPER] || self.keys_down[(int)rl::RLKeyboardKey.RIGHT_SUPER])
	{
		mods |= INPUT_MOD_SUPER;
	}
	self.mods = mods;
}

fn bool InputState.set_key(&self, rl::RLKeyboardKey key, bool down)
{
	if (!input_key_valid(key)) return false;
	self.keys_down[(int)key] = down;
	self.refresh_mods();
	return true;
}

fn bool InputState.set_mouse_button(&self, rl::RLMouseButton button, bool down)
{
	if (!input_mouse_button_valid(button)) return false;
	self.mouse_down[(int)button] = down;
	return true;
}

fn bool InputState.move_mouse(&self, float x, float y)
{
	if (!math::is_finite(x) || !math::is_finite(y)) return false;
	self.mouse_x = x;
	self.mouse_y = y;
	return true;
}

fn bool InputState.add_wheel(&self, float x, float y)
{
	if (!math::is_finite(x) || !math::is_finite(y)) return false;
	self.wheel_x += x;
	self.wheel_y += y;
	return true;
}

fn bool InputState.push_text_codepoint(&self, int codepoint)
{
	if (!input_codepoint_valid(codepoint)) return false;
	if (self.text_count >= INPUT_TEXT_CAPACITY) return false;
	self.text[self.text_count] = codepoint;
	self.text_count++;
	return true;
}

fn bool InputState.push_text_utf8(&self, String text)
{
	int count = 0;
	if (!input_text_validate(text, &count)) return false;
	if (self.text_count + count > INPUT_TEXT_CAPACITY) return false;
	usz index = 0;
	while (index < text.len)
	{
		int codepoint;
		if (!input_utf8_next(text, &index, &codepoint)) return false;
		self.text[self.text_count] = codepoint;
		self.text_count++;
	}
	return true;
}

fn void InputState.copy_held(&self, InputState* target)
{
	for (int i = 0; i < INPUT_KEY_COUNT; i++) target.keys_down[i] = self.keys_down[i];
	for (int i = 0; i < INPUT_MOUSE_BUTTON_COUNT; i++) target.mouse_down[i] = self.mouse_down[i];
	target.mouse_x = self.mouse_x;
	target.mouse_y = self.mouse_y;
	target.mods = self.mods;
}

fn InputSnapshot input_snapshot_from_state(InputState* state, InputState* previous)
{
	InputSnapshot snapshot = { };
	for (int i = 0; i < INPUT_KEY_COUNT; i++)
	{
		bool now    = state.keys_down[i];
		bool before = previous.keys_down[i];
		snapshot.keys_down[i] = now;
		snapshot.keys_pressed[i] = now && !before;
		snapshot.keys_released[i] = !now && before;
	}
	for (int i = 0; i < INPUT_MOUSE_BUTTON_COUNT; i++)
	{
		bool now    = state.mouse_down[i];
		bool before = previous.mouse_down[i];
		snapshot.mouse_down[i] = now;
		snapshot.mouse_pressed[i] = now && !before;
		snapshot.mouse_released[i] = !now && before;
	}
	snapshot.mouse_x = state.mouse_x;
	snapshot.mouse_y = state.mouse_y;
	snapshot.mouse_dx = state.mouse_x - previous.mouse_x;
	snapshot.mouse_dy = state.mouse_y - previous.mouse_y;
	snapshot.wheel_x = state.wheel_x;
	snapshot.wheel_y = state.wheel_y;
	snapshot.mods = state.mods;
	snapshot.text_count = state.text_count;
	for (int i = 0; i < state.text_count; i++) snapshot.text[i] = state.text[i];
	return snapshot;
}

fn bool input_event_validate(InputEvent event, String* error)
{
	if (error != null) *error = "";
	if (!input_mods_valid(event.mods))
	{
		if (error != null) *error = "invalid modifier bits";
		return false;
	}
	switch (event.kind)
	{
		case KEY_DOWN:
		case KEY_UP:
		case KEY_REPEAT:
			if (!input_key_valid(event.key))
			{
				if (error != null) *error = "invalid key";
				return false;
			}
		case TEXT:
			if (!input_codepoint_valid(event.codepoint))
			{
				if (error != null) *error = "invalid text codepoint";
				return false;
			}
		case MOUSE_MOVE:
		case WHEEL:
			if (!math::is_finite(event.x) || !math::is_finite(event.y))
			{
				if (error != null) *error = "non-finite coordinate";
				return false;
			}
		case MOUSE_DOWN:
		case MOUSE_UP:
			if (!input_mouse_button_valid(event.button))
			{
				if (error != null) *error = "invalid mouse button";
				return false;
			}
	}
	return true;
}

fn bool input_event_apply(InputState* state, InputEvent event)
{
	String error;
	if (!input_event_validate(event, &error)) return false;
	switch (event.kind)
	{
		case KEY_DOWN:
			return state.set_key(event.key, true);
		case KEY_UP:
			return state.set_key(event.key, false);
		case KEY_REPEAT:
			return true;
		case TEXT:
			return state.push_text_codepoint(event.codepoint);
		case MOUSE_MOVE:
			return state.move_mouse(event.x, event.y);
		case MOUSE_DOWN:
			return state.set_mouse_button(event.button, true);
		case MOUSE_UP:
			return state.set_mouse_button(event.button, false);
		case WHEEL:
			return state.add_wheel(event.x, event.y);
	}
}

fn bool input_snapshot_validate(InputSnapshot* snapshot, String* error)
{
	if (error != null) *error = "";
	if (!input_mods_valid(snapshot.mods))
	{
		if (error != null) *error = "invalid modifier bits";
		return false;
	}
	if (!math::is_finite(
		snapshot.mouse_x
	) || !math::is_finite(
		snapshot.mouse_y
	) || !math::is_finite(snapshot.mouse_dx) || !math::is_finite(snapshot.mouse_dy))
	{
		if (error != null) *error = "non-finite mouse position or delta";
		return false;
	}
	if (!math::is_finite(snapshot.wheel_x) || !math::is_finite(snapshot.wheel_y))
	{
		if (error != null) *error = "non-finite mouse wheel";
		return false;
	}
	if (snapshot.text_count < 0 || snapshot.text_count > INPUT_TEXT_CAPACITY)
	{
		if (error != null) *error = "invalid text count";
		return false;
	}
	for (int i = 0; i < snapshot.text_count; i++)
	{
		if (!input_codepoint_valid(snapshot.text[i]))
		{
			if (error != null) *error = "invalid text codepoint";
			return false;
		}
	}
	for (int i = 0; i < INPUT_KEY_COUNT; i++)
	{
		bool down = snapshot.keys_down[i];
		if (snapshot.keys_pressed[i] && snapshot.keys_released[i])
		{
			if (error != null) *error = "key cannot be both pressed and released";
			return false;
		}
		if (snapshot.keys_pressed[i] && !down)
		{
			if (error != null) *error = "pressed key is not down";
			return false;
		}
		if (snapshot.keys_released[i] && down)
		{
			if (error != null) *error = "released key is down";
			return false;
		}
		if (snapshot.keys_repeat[i] && !down)
		{
			if (error != null) *error = "repeated key is not down";
			return false;
		}
	}
	for (int i = 0; i < INPUT_MOUSE_BUTTON_COUNT; i++)
	{
		bool down = snapshot.mouse_down[i];
		if (snapshot.mouse_pressed[i] && snapshot.mouse_released[i])
		{
			if (error != null) *error = "mouse button cannot be both pressed and released";
			return false;
		}
		if (snapshot.mouse_pressed[i] && !down)
		{
			if (error != null) *error = "pressed mouse button is not down";
			return false;
		}
		if (snapshot.mouse_released[i] && down)
		{
			if (error != null) *error = "released mouse button is down";
			return false;
		}
	}
	return true;
}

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