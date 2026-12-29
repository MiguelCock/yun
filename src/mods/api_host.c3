module yun::mods;

import lua54::lua;
import std::io;
import yun::version;

fn int api_notify(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.notifier) return 0;
	String message = lua_string(l, 1, "yun.notify expects a message string");
	if (message.len > 4096)
	{
		(void)lua::l_error(l, "notification is too long");
		return 0;
	}
	runtime.host.host.notifier.push(message);
	return 0;
}

fn int api_log(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod) return 0;
	String level   = "info";
	String message = "";
	int top        = lua::gettop(l);
	if (top >= 2)
	{
		level = lua_string(l, 1, "yun.log level must be a string");
		message = lua_string(l, 2, "yun.log message must be a string");
	}
	else if (top == 1)
	{
		message = lua_string(l, 1, "yun.log message must be a string");
	}
	if (level.len > 16) level = (String)level[0:16];
	if (message.len > 8192) message = (String)message[0:8192];
	@pool()
	{
		io::printfn("mod %s [%s]: %s", mod.name.zstr_tcopy(), level.zstr_tcopy(), message.zstr_tcopy());
	};
	return 0;
}

fn int api_has_capability(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	String name         = lua_string(l, 1, "yun.has_capability expects a capability name");
	bool allowed        = false;
	if (name.compare_to("render") == 0)
	{
		allowed = mod_render_allowed(runtime);
	}
	else if (name.compare_to("input") == 0)
	{
		allowed = mod_input_allowed(runtime);
	}
	else if (name.compare_to("notify") == 0 || name.compare_to("read") == 0)
	{
		allowed = true;
	}
	lua::pushboolean(l, (int)allowed);
	return 1;
}

fn int api_capabilities(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	lua::createtable(l, 0, 4);
	lua::pushboolean(l, 1);
	lua::setfield(l, -2, "read");
	lua::pushboolean(l, 1);
	lua::setfield(l, -2, "notify");
	lua::pushboolean(l, (int)mod_render_allowed(runtime));
	lua::setfield(l, -2, "render");
	lua::pushboolean(l, (int)mod_input_allowed(runtime));
	lua::setfield(l, -2, "input");
	return 1;
}

fn int api_add_menu_item(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod || !runtime.host) return 0;
	String label = lua_string(l, 1, "yun.add_menu_item expects a label string");
	if (label.len == 0 || label.len > 256)
	{
		(void)lua::l_error(l, "menu label must be between 1 and 256 bytes");
		return 0;
	}
	if (lua::type(l, 2) != lua::TFUNCTION)
	{
		(void)lua::l_error(l, "yun.add_menu_item expects a function");
		return 0;
	}
	if (runtime.host.menu_items.len() >= (sz)MOD_MAX_MENU_ITEMS)
	{
		(void)lua::l_error(l, "too many mod menu items");
		return 0;
	}
	lua::pushvalue(l, 2);
	int ref    = lua::l_ref(l, lua::REGISTRYINDEX);
	Mods* host = runtime.host;
	host.menu_items.push({ .label = label.copy(host.allocator), .ref = ref, .mod = runtime.mod_index });
	return 0;
}

fn int api_register_command(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod || !runtime.host) return 0;
	String id    = lua_string(l, 1, "yun.register_command expects an id string");
	String label = lua_string(l, 2, "yun.register_command expects a label string");
	if (id.len == 0 || id.len > 128)
	{
		(void)lua::l_error(l, "command id must be between 1 and 128 bytes");
		return 0;
	}
	if (label.len == 0) label = id;
	if (label.len > 256)
	{
		(void)lua::l_error(l, "command label must be at most 256 bytes");
		return 0;
	}
	if (lua::type(l, 3) != lua::TFUNCTION)
	{
		(void)lua::l_error(l, "yun.register_command expects a function");
		return 0;
	}
	Mods* host = runtime.host;
	if (host.commands.len() >= (sz)MOD_MAX_COMMANDS)
	{
		(void)lua::l_error(l, "too many mod commands");
		return 0;
	}
	for (sz i = 0; i < host.commands.len(); i++)
	{
		if (host.commands[i].id.compare_to(id) == 0)
		{
			(void)lua::l_error(l, "command id is already registered");
			return 0;
		}
	}
	lua::pushvalue(l, 3);
	int ref = lua::l_ref(l, lua::REGISTRYINDEX);
	host.commands.push(
		{
			.id = id.copy(host.allocator),
			.label = label.copy(host.allocator),
			.ref = ref,
			.mod = runtime.mod_index,
		}
	);
	return 0;
}

fn int register_handler(LuaState* l, ModEvent event)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod) return 0;
	if (lua::type(l, 1) != lua::TFUNCTION)
	{
		(void)lua::l_error(l, "event handler must be a function");
		return 0;
	}
	if (mod.handlers.len() >= (sz)MOD_MAX_HANDLERS)
	{
		(void)lua::l_error(l, "too many event handlers");
		return 0;
	}
	lua::pushvalue(l, 1);
	int ref = lua::l_ref(l, lua::REGISTRYINDEX);
	mod.handlers.push({ .event = event, .ref = ref });
	return 0;
}

fn int api_on_startup(LuaState* l)
{
	return register_handler(l, ModEvent.STARTUP);
}
fn int api_on_file_open(LuaState* l)
{
	return register_handler(l, ModEvent.FILE_OPEN);
}
fn int api_on_file_save(LuaState* l)
{
	return register_handler(l, ModEvent.FILE_SAVE);
}
fn int api_on_file_close(LuaState* l)
{
	return register_handler(l, ModEvent.FILE_CLOSE);
}
fn int api_on_command(LuaState* l)
{
	return register_handler(l, ModEvent.COMMAND);
}
fn int api_on_selection(LuaState* l)
{
	return register_handler(l, ModEvent.SELECTION);
}
fn int api_on_update(LuaState* l)
{
	return register_handler(l, ModEvent.UPDATE);
}
fn int api_on_draw(LuaState* l)
{
	return register_handler(l, ModEvent.DRAW);
}
fn int api_on_input(LuaState* l)
{
	return register_handler(l, ModEvent.INPUT);
}

fn int api_read_only(LuaState* l)
{
	(void)lua::l_error(l, "the yun API table is read-only");
	return 0;
}

fn void set_api_function(LuaState* l, ZString name, LuaCFunction function)
{
	lua::pushcclosure(l, function, 0);
	lua::setfield(l, -2, name);
}

fn void register_api(LuaState* l, LuaMod* mod)
{
	lua::createtable(l, 0, 40);
	lua::pushinteger(l, MOD_API_VERSION);
	lua::setfield(l, -2, "api_version");
	push_string(l, version::APP_VERSION);
	lua::setfield(l, -2, "host_version");
	push_string(l, mod.name);
	lua::setfield(l, -2, "mod_name");
	set_api_function(l, "project", &api_project);
	set_api_function(l, "cards", &api_cards);
	set_api_function(l, "card", &api_card);
	set_api_function(l, "focused", &api_focused);
	set_api_function(l, "selection", &api_selection);
	set_api_function(l, "buffer", &api_buffer);
	set_api_function(l, "buffer_length", &api_buffer_length);
	set_api_function(l, "notify", &api_notify);
	set_api_function(l, "log", &api_log);
	set_api_function(l, "has_capability", &api_has_capability);
	set_api_function(l, "capabilities", &api_capabilities);
	set_api_function(l, "add_menu_item", &api_add_menu_item);
	set_api_function(l, "register_command", &api_register_command);
	set_api_function(l, "on_startup", &api_on_startup);
	set_api_function(l, "on_file_open", &api_on_file_open);
	set_api_function(l, "on_file_save", &api_on_file_save);
	set_api_function(l, "on_file_close", &api_on_file_close);
	set_api_function(l, "on_command", &api_on_command);
	set_api_function(l, "on_selection", &api_on_selection);
	set_api_function(l, "on_update", &api_on_update);
	set_api_function(l, "on_draw", &api_on_draw);
	set_api_function(l, "on_input", &api_on_input);
	set_api_function(l, "set_overlay", &api_set_overlay);
	set_api_function(l, "overlay", &api_overlay);
	set_api_function(l, "screen_size", &api_screen_size);
	set_api_function(l, "mouse", &api_mouse);
	set_api_function(l, "is_key_down", &api_is_key_down);
	set_api_function(l, "is_key_pressed", &api_is_key_pressed);

	lua::createtable(l, 0, 7);
	set_api_function(l, "clear", &api_draw_clear);
	set_api_function(l, "rect", &api_draw_rect);
	set_api_function(l, "rect_lines", &api_draw_rect_lines);
	set_api_function(l, "line", &api_draw_line);
	set_api_function(l, "circle", &api_draw_circle);
	set_api_function(l, "text", &api_draw_text);
	set_api_function(l, "image", &api_draw_image);
	set_api_function(l, "texture", &api_draw_texture);
	lua::setfield(l, -2, "draw");

	lua::createtable(l, 0, 2);
	set_api_function(l, "__newindex", &api_read_only);
	lua::pushboolean(l, 0);
	lua::setfield(l, -2, "__metatable");
	lua::setmetatable(l, -2);
	lua::setglobal(l, "yun");
}