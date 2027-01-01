module yun::mods;

import lua54::lua;
import raylib6::rl;
import yun::input;

fn int api_screen_size(LuaState* l)
{
	lua::createtable(l, 0, 2);
	lua::pushinteger(l, rl::get_screen_width());
	lua::setfield(l, -2, "width");
	lua::pushinteger(l, rl::get_screen_height());
	lua::setfield(l, -2, "height");
	return 1;
}

fn int api_mouse(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime)) return 0;
	RLVector2 position = input::mouse_position();
	lua::createtable(l, 0, 8);
	lua::pushnumber(l, position[0]);
	lua::setfield(l, -2, "x");
	lua::pushnumber(l, position[1]);
	lua::setfield(l, -2, "y");
	lua::pushnumber(l, input::mouse_wheel_move());
	lua::setfield(l, -2, "wheel");
	lua::pushboolean(l, (int)(input::mouse_button_down(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left");
	lua::pushboolean(l, (int)(input::mouse_button_down(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right");
	lua::pushboolean(l, (int)(input::mouse_button_down(rl::RLMouseButton.MIDDLE)));
	lua::setfield(l, -2, "middle");
	lua::pushboolean(l, (int)(input::mouse_button_pressed(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_pressed");
	lua::pushboolean(l, (int)(input::mouse_button_pressed(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_pressed");
	return 1;
}

fn int key_from_arg(LuaState* l, int index)
{
	if (lua::type(l, index) == lua::TNUMBER)
	{
		int is_number    = 0;
		LuaInteger value = lua::tointegerx(l, index, &is_number);
		if (is_number) return value >= 0 && value < 512 ? (int)value : -1;
	}
	String name = lua_string(l, index, "key must be a name string or a raylib key code");
	if (name.len == 1)
	{
		char c = name[0];
		if (c >= 'a' && c <= 'z') return (int)c - 32;
		if (c >= 'A' && c <= 'Z') return (int)c;
		if (c >= '0' && c <= '9') return (int)c;
	}
	if (name.compare_to("space") == 0) return (int)rl::RLKeyboardKey.SPACE;
	if (name.compare_to("escape") == 0) return (int)rl::RLKeyboardKey.ESCAPE;
	if (name.compare_to("enter") == 0) return (int)rl::RLKeyboardKey.ENTER;
	if (name.compare_to("tab") == 0) return (int)rl::RLKeyboardKey.TAB;
	if (name.compare_to("backspace") == 0) return (int)rl::RLKeyboardKey.BACKSPACE;
	if (name.compare_to("delete") == 0) return (int)rl::RLKeyboardKey.DELETE;
	if (name.compare_to("insert") == 0) return (int)rl::RLKeyboardKey.INSERT;
	if (name.compare_to("home") == 0) return (int)rl::RLKeyboardKey.HOME;
	if (name.compare_to("end") == 0) return (int)rl::RLKeyboardKey.END;
	if (name.compare_to("page_up") == 0) return (int)rl::RLKeyboardKey.PAGE_UP;
	if (name.compare_to("page_down") == 0) return (int)rl::RLKeyboardKey.PAGE_DOWN;
	if (name.compare_to("left") == 0) return (int)rl::RLKeyboardKey.LEFT;
	if (name.compare_to("right") == 0) return (int)rl::RLKeyboardKey.RIGHT;
	if (name.compare_to("up") == 0) return (int)rl::RLKeyboardKey.UP;
	if (name.compare_to("down") == 0) return (int)rl::RLKeyboardKey.DOWN;
	if (name.compare_to("left_shift") == 0) return (int)rl::RLKeyboardKey.LEFT_SHIFT;
	if (name.compare_to("right_shift") == 0) return (int)rl::RLKeyboardKey.RIGHT_SHIFT;
	if (name.compare_to("left_control") == 0) return (int)rl::RLKeyboardKey.LEFT_CONTROL;
	if (name.compare_to("right_control") == 0) return (int)rl::RLKeyboardKey.RIGHT_CONTROL;
	if (name.compare_to("left_alt") == 0) return (int)rl::RLKeyboardKey.LEFT_ALT;
	if (name.compare_to("right_alt") == 0) return (int)rl::RLKeyboardKey.RIGHT_ALT;
	if (name.len >= 2 && name.len <= 3 && (name[0] == 'f' || name[0] == 'F'))
	{
		int number  = 0;
		bool digits = true;
		for (usz i = 1; i < name.len; i++)
		{
			char c = name[i];
			if (c < '0' || c > '9') digits = false;
			number = number * 10 + (int)(c - '0');
		}
		if (digits && number >= 1 && number <= 12) return (int)rl::RLKeyboardKey.F1 + number - 1;
	}
	return -1;
}

fn int api_is_key_down(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime))
	{
		lua::pushboolean(l, 0);
		return 1;
	}
	int key = key_from_arg(l, 1);
	lua::pushboolean(l, (int)(key >= 0 && rl::is_key_down((rl::RLKeyboardKey)key)));
	return 1;
}

fn int api_is_key_pressed(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime))
	{
		lua::pushboolean(l, 0);
		return 1;
	}
	int key = key_from_arg(l, 1);
	lua::pushboolean(l, (int)(key >= 0 && rl::is_key_pressed((rl::RLKeyboardKey)key)));
	return 1;
}

fn void push_input_table(LuaState* l)
{
	lua::createtable(l, 0, 10);
	RLVector2 mouse = input::mouse_position();
	lua::createtable(l, 0, 2);
	lua::pushnumber(l, mouse[0]);
	lua::setfield(l, -2, "x");
	lua::pushnumber(l, mouse[1]);
	lua::setfield(l, -2, "y");
	lua::setfield(l, -2, "mouse");
	lua::pushnumber(l, input::mouse_wheel_move());
	lua::setfield(l, -2, "wheel");
	lua::pushboolean(l, (int)(input::mouse_button_down(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_down");
	lua::pushboolean(l, (int)(input::mouse_button_down(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_down");
	lua::pushboolean(l, (int)(input::mouse_button_pressed(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_pressed");
	lua::pushboolean(l, (int)(input::mouse_button_pressed(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_pressed");
}