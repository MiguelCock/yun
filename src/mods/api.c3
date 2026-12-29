module yun::mods;

import lua54::lua;
import std::io::path;
import std::math;
import yun::card;
import yun::editor;
import yun::language;
import yun::project;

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