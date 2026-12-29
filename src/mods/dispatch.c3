module yun::mods;

import lua54::lua;
import raylib6::rl;
import std::io;
import std::math;
import yun::card;
import yun::version;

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