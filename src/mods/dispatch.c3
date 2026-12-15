module yun::mods;

import lua54::lua;
import raylib6::rl;
import std::collections::list;
import std::io;
import std::io::path;
import std::math;
import yun::card;
import yun::editor;
import yun::language;
import yun::notify;
import yun::project;
import yun::text;
import yun::version;

fn void push_string(LuaState* l, String text)
{
	if (text.len == 0)
	{
		lua::pushstring(l, (ZString)"");
		return;
	}
	lua::pushlstring(l, (ZString)text.ptr, text.len);
}

fn void push_card_table(LuaState* l, project::Project* project, int index)
{
	lua::createtable(l, 0, 14);
	if (!project || index < 0 || index >= (int)project.cards.len())
	{
		lua::pushboolean(l, 0);
		lua::setfield(l, -2, "valid");
		return;
	}
	FileCard* card = &project.cards[index];
	lua::pushboolean(l, 1);
	lua::setfield(l, -2, "valid");
	lua::pushinteger(l, index);
	lua::setfield(l, -2, "id");
	push_string(l, (String)card.path);
	lua::setfield(l, -2, "path");
	push_string(l, card.name);
	lua::setfield(l, -2, "name");
	language::Language lang = language::language_for_path((String)card.path);
	String lang_name        = language::LANGUAGES[(int)lang].name;
	push_string(l, lang_name);
	lua::setfield(l, -2, "language");
	lua::pushboolean(l, (int)(card.open));
	lua::setfield(l, -2, "open");
	lua::pushboolean(l, (int)(card.dirty));
	lua::setfield(l, -2, "dirty");
	lua::pushboolean(l, (int)(card.missing));
	lua::setfield(l, -2, "missing");
	lua::pushboolean(l, (int)(index == project.focused));
	lua::setfield(l, -2, "focused");
	lua::pushinteger(l, (LuaInteger)card.cursor);
	lua::setfield(l, -2, "cursor");
	lua::pushinteger(l, (LuaInteger)card.selection_anchor);
	lua::setfield(l, -2, "selection_anchor");
	if (card.buffer)
	{
		lua::pushinteger(l, (LuaInteger)card.buffer.line_count());
		lua::setfield(l, -2, "line_count");
		lua::pushinteger(l, (LuaInteger)card.buffer.length());
		lua::setfield(l, -2, "text_length");
	}
	else
	{
		lua::pushinteger(l, 0);
		lua::setfield(l, -2, "line_count");
		lua::pushinteger(l, 0);
		lua::setfield(l, -2, "text_length");
	}
}

fn void push_selection_table(LuaState* l, project::Project* project)
{
	lua::createtable(l, 0, 10);
	if (!project || project.focused < 0 || project.focused >= (int)project.cards.len())
	{
		lua::pushboolean(l, 0);
		lua::setfield(l, -2, "valid");
		return;
	}
	FileCard* card = &project.cards[project.focused];
	lua::pushboolean(l, 1);
	lua::setfield(l, -2, "valid");
	lua::pushinteger(l, project.focused);
	lua::setfield(l, -2, "card");
	push_string(l, (String)card.path);
	lua::setfield(l, -2, "path");
	usz start = 0;
	usz end   = 0;
	if (card.buffer)
	{
		editor::selection_range(card.selection_anchor, card.cursor, &start, &end);
	}
	lua::pushinteger(l, (LuaInteger)start);
	lua::setfield(l, -2, "start");
	lua::pushinteger(l, (LuaInteger)end);
	lua::setfield(l, -2, "end");
	lua::pushinteger(l, (LuaInteger)card.selection_anchor);
	lua::setfield(l, -2, "anchor");
	lua::pushinteger(l, (LuaInteger)card.cursor);
	lua::setfield(l, -2, "cursor");
	if (card.buffer && end > start)
	{
		usz take = math::min(end - start, (usz)MOD_SELECTION_COPY_MAX);
		@pool()
		{
			String slice = card.buffer.slice(start, take, tmem);
			push_string(l, slice);
		};
	}
	else
	{
		lua::pushstring(l, (ZString)"");
	}
	lua::setfield(l, -2, "text");
}

fn int api_project(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project || !runtime.host.host.project_open
		|| !*runtime.host.host.project_open)
	{
		lua::pushnil(l);
		return 1;
	}
	project::Project* project = runtime.host.host.project;
	lua::createtable(l, 0, 5);
	push_string(l, (String)project.root);
	lua::setfield(l, -2, "root");
	push_string(l, ((Path)project.root).basename());
	lua::setfield(l, -2, "name");
	lua::pushinteger(l, (LuaInteger)project.cards.len());
	lua::setfield(l, -2, "card_count");
	lua::pushinteger(l, project.focused);
	lua::setfield(l, -2, "focused");
	lua::pushinteger(l, project.selected);
	lua::setfield(l, -2, "selected");
	return 1;
}

fn int api_card(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project)
	{
		lua::pushnil(l);
		return 1;
	}
	int is_number    = 0;
	LuaInteger index = lua::tointegerx(l, 1, &is_number);
	if (!is_number)
	{
		(void)lua::l_error(l, "yun.card expects an integer id");
		return 0;
	}
	if (index < 0 || index >= (LuaInteger)runtime.host.host.project.cards.len())
	{
		lua::pushnil(l);
		return 1;
	}
	push_card_table(l, runtime.host.host.project, (int)index);
	return 1;
}

fn int api_cards(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project)
	{
		lua::createtable(l, 0, 0);
		return 1;
	}
	project::Project* project = runtime.host.host.project;
	int count                 = (int)project.cards.len();
	if (count > 512) count = 512;
	lua::createtable(l, count, 0);
	for (int i = 0; i < count; i++)
	{
		push_card_table(l, project, i);
		lua::rawseti(l, -2, (LuaInteger)(i + 1));
	}
	return 1;
}

fn int api_focused(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project || runtime.host.host.project.focused < 0)
	{
		lua::pushnil(l);
		return 1;
	}
	push_card_table(l, runtime.host.host.project, runtime.host.host.project.focused);
	return 1;
}

fn int api_buffer(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project)
	{
		lua::pushnil(l);
		return 1;
	}
	int is_number = 0;
	LuaInteger id = lua::tointegerx(l, 1, &is_number);
	if (!is_number)
	{
		(void)lua::l_error(l, "yun.buffer expects an integer card id");
		return 0;
	}
	project::Project* project = runtime.host.host.project;
	if (id < 0 || id >= (LuaInteger)project.cards.len())
	{
		lua::pushnil(l);
		return 1;
	}
	FileCard* card = &project.cards[(int)id];
	if (!card.buffer)
	{
		lua::pushnil(l);
		return 1;
	}
	LuaInteger start  = 0;
	LuaInteger length = (LuaInteger)MOD_BUFFER_COPY_MAX;
	if (lua::gettop(l) >= 2 && !lua::isnoneornil(l, 2))
	{
		start = lua::tointegerx(l, 2, &is_number);
		if (!is_number)
		{
			(void)lua::l_error(l, "buffer start must be an integer");
			return 0;
		}
	}
	if (lua::gettop(l) >= 3 && !lua::isnoneornil(l, 3))
	{
		length = lua::tointegerx(l, 3, &is_number);
		if (!is_number)
		{
			(void)lua::l_error(l, "buffer length must be an integer");
			return 0;
		}
	}
	if (start < 0) start = 0;
	if (length < 0) length = 0;
	usz total  = card.buffer.length();
	usz offset = (usz)start;
	if (offset > total) offset = total;
	usz requested = (usz)length;
	usz take      = math::min(requested, (usz)MOD_BUFFER_COPY_MAX);
	if (take > total - offset) take = total - offset;
	@pool()
	{
		String slice = card.buffer.slice(offset, take, tmem);
		push_string(l, slice);
	};
	lua::pushboolean(l, (int)(take < requested));
	return 2;
}

fn int api_buffer_length(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.host.project)
	{
		lua::pushinteger(l, 0);
		return 1;
	}
	int is_number = 0;
	LuaInteger id = lua::tointegerx(l, 1, &is_number);
	if (!is_number)
	{
		(void)lua::l_error(l, "yun.buffer_length expects an integer card id");
		return 0;
	}
	project::Project* project = runtime.host.host.project;
	if (id < 0 || id >= (LuaInteger)project.cards.len())
	{
		lua::pushinteger(l, 0);
		return 1;
	}
	FileCard* card = &project.cards[(int)id];
	lua::pushinteger(l, card.buffer ? (LuaInteger)card.buffer.length() : 0);
	return 1;
}

fn int api_selection(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	push_selection_table(l, runtime && runtime.host ? runtime.host.host.project : null);
	return 1;
}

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

fn void Mods.dispatch_startup(&self)
{
	if (!self.enabled || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod) || mod.started) continue;
		mod.started = true;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.STARTUP) continue;
			lua::createtable(mod.state, 0, 3);
			lua::pushinteger(mod.state, MOD_API_VERSION);
			lua::setfield(mod.state, -2, "api_version");
			push_string(mod.state, version::APP_VERSION);
			lua::setfield(mod.state, -2, "host_version");
			push_string(mod.state, mod.name);
			lua::setfield(mod.state, -2, "mod_name");
			self.invoke(mod, mod.handlers[i].ref, 1, "on_startup", self.instruction_budget);
			if (mod.disabled) break;
		}
	}
}

fn void Mods.dispatch_file(&self, ModEvent event, int card)
{
	if (!self.enabled || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	String what = event == ModEvent.FILE_OPEN ? "on_file_open"
		: event == ModEvent.FILE_SAVE ? "on_file_save"
		: "on_file_close";
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod)) continue;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != event) continue;
			push_card_table(mod.state, self.host.project, card);
			self.invoke(mod, mod.handlers[i].ref, 1, what, self.instruction_budget);
			if (mod.disabled) break;
		}
	}
}

fn void Mods.dispatch_file_open(&self, int card)
{
	self.dispatch_file(ModEvent.FILE_OPEN, card);
}
fn void Mods.dispatch_file_save(&self, int card)
{
	self.dispatch_file(ModEvent.FILE_SAVE, card);
}
fn void Mods.dispatch_file_close(&self, int card)
{
	self.dispatch_file(ModEvent.FILE_CLOSE, card);
}

fn void Mods.dispatch_command(&self, int id, String name, String label, int card)
{
	if (!self.enabled || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod)) continue;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.COMMAND) continue;
			LuaState* l = mod.state;
			lua::createtable(l, 0, 5);
			lua::pushinteger(l, id);
			lua::setfield(l, -2, "id");
			push_string(l, name);
			lua::setfield(l, -2, "name");
			push_string(l, label);
			lua::setfield(l, -2, "label");
			lua::pushinteger(l, card);
			lua::setfield(l, -2, "card");
			self.invoke(mod, mod.handlers[i].ref, 1, "on_command", self.instruction_budget);
			if (mod.disabled) break;
		}
	}
}

fn void Mods.dispatch_selection(&self, int card, usz anchor, usz cursor)
{
	if (!self.enabled || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod)) continue;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.SELECTION) continue;
			LuaState* l = mod.state;
			lua::createtable(l, 0, 8);
			lua::pushinteger(l, card);
			lua::setfield(l, -2, "card");
			usz start = anchor < cursor ? anchor : cursor;
			usz end   = anchor < cursor ? cursor : anchor;
			lua::pushinteger(l, (LuaInteger)start);
			lua::setfield(l, -2, "start");
			lua::pushinteger(l, (LuaInteger)end);
			lua::setfield(l, -2, "end");
			lua::pushinteger(l, (LuaInteger)anchor);
			lua::setfield(l, -2, "anchor");
			lua::pushinteger(l, (LuaInteger)cursor);
			lua::setfield(l, -2, "cursor");
			if (self.host.project && card >= 0 && card < (int)self.host.project.cards.len())
			{
				FileCard* file = &self.host.project.cards[card];
				push_string(l, (String)file.path);
				lua::setfield(l, -2, "path");
				if (file.buffer && end > start)
				{
					usz take = math::min(end - start, (usz)MOD_SELECTION_COPY_MAX);
					@pool()
					{
						String slice = file.buffer.slice(start, take, tmem);
						push_string(l, slice);
					};
				}
				else
				{
					lua::pushstring(l, (ZString)"");
				}
				lua::setfield(l, -2, "text");
			}
			self.invoke(mod, mod.handlers[i].ref, 1, "on_selection", self.instruction_budget);
			if (mod.disabled) break;
		}
	}
}

fn void Mods.dispatch_input(&self)
{
	if (!self.enabled || self.in_dispatch || !self.allow_input) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod)) continue;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.INPUT) continue;
			push_input_table(mod.state);
			self.invoke(mod, mod.handlers[i].ref, 1, "on_input", self.frame_instruction_budget);
			if (mod.disabled) break;
		}
	}
}

fn void Mods.dispatch_update(&self, float dt)
{
	if (!self.enabled || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod)) continue;
		if (mod.frame_skip > 0)
		{
			mod.frame_skip--;
			continue;
		}
		double start = rl::get_time();
		mod.runtime.draw_calls = 0;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.UPDATE) continue;
			lua::pushnumber(mod.state, dt);
			self.invoke(mod, mod.handlers[i].ref, 1, "on_update", self.frame_instruction_budget);
			if (mod.disabled) break;
		}
		if (rl::get_time() - start > MOD_FRAME_TIME_BUDGET && !mod.disabled)
		{
			mod.over_budget++;
			mod.frame_skip = 2;
			@pool()
			{
				io::printfn(
					"mod %s: on_update over frame budget (%.2f ms)",
					mod.name.zstr_tcopy(),
					(rl::get_time() - start) * 1000.0
				);
			};
			if (mod.over_budget == 1 && self.host.notifier)
			{
				@pool()
				{
					self.host.notifier.push(string::format(tmem, "Mod %s is over its frame budget", mod.name));
				};
			}
			if (mod.over_budget >= MOD_FRAME_OVER_LIMIT) self.disable_mod(mod, "repeated frame overruns");
		}
	}
}

fn void Mods.frame(&self, float dt)
{
	if (!self.enabled || self.in_dispatch) return;
	if (self.allow_input) self.dispatch_input();
	if (self.allow_render || self.allow_input) self.dispatch_update(dt);
}

fn int palette_encoded(int index)
{
	return MOD_PALETTE_BASE - index;
}

fn int palette_index(int encoded)
{
	return MOD_PALETTE_BASE - encoded;
}

fn int Mods.palette_count(&self)
{
	return (int)self.commands.len();
}

fn bool Mods.palette_available(&self, int index)
{
	if (!self.enabled || index < 0 || index >= (int)self.commands.len()) return false;
	int mod_index = self.commands[index].mod;
	if (mod_index < 0 || mod_index >= (int)self.mods.len()) return false;
	return !self.mods[mod_index].disabled;
}

fn String Mods.palette_label(&self, int index)
{
	if (index < 0 || index >= (int)self.commands.len()) return "";
	return self.commands[index].label;
}

fn bool Mods.run_palette(&self, int encoded)
{
	int index = palette_index(encoded);
	if (!self.palette_available(index)) return false;
	ModCommand command = self.commands[index];
	LuaMod* mod        = self.mods[command.mod];
	if (!self.mod_ready(mod)) return false;
	self.dispatch_command(-1, command.id, command.label, self.host.project ? self.host.project.focused : -1);
	if (!self.invoke(mod, command.ref, 0, "command", self.instruction_budget)) return false;
	return true;
}

fn int Mods.menu_count(&self)
{
	return (int)self.menu_items.len();
}

fn bool Mods.menu_available(&self, int index)
{
	if (!self.enabled || index < 0 || index >= (int)self.menu_items.len()) return false;
	int mod_index = self.menu_items[index].mod;
	if (mod_index < 0 || mod_index >= (int)self.mods.len()) return false;
	return !self.mods[mod_index].disabled;
}

fn String Mods.menu_label(&self, int index)
{
	if (index < 0 || index >= (int)self.menu_items.len()) return "";
	return self.menu_items[index].label;
}

fn bool Mods.run_menu_item(&self, int index)
{
	if (!self.menu_available(index)) return false;
	ModMenuItem item = self.menu_items[index];
	LuaMod* mod      = self.mods[item.mod];
	if (!self.mod_ready(mod)) return false;
	return self.invoke(mod, item.ref, 0, "menu item", self.instruction_budget);
}

fn usz Mods.memory_used(&self)
{
	usz total = 0;
	for (sz i = 0; i < self.mods.len(); i++) total += self.mods[i].runtime.used;
	return total;
}