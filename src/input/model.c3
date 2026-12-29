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