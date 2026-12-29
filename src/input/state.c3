module yun::input;

import raylib6::rl;
import std::math;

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