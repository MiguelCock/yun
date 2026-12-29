module yun::mods;

import lua54::lua;
import std::collections::list;
import std::core::mem;
import std::io;
import std::io::path;
import std::os::env;
import yun::project;

fn String mods_global_dir(Allocator allocator)
{
	Path? config_dir = env::get_config_dir(allocator);
	if (catch err = config_dir) return "";
	Path? dir = config_dir.append(allocator, "yun");
	if (catch err = dir) return "";
	Path? mods = dir.append(allocator, "mods");
	if (catch err = mods) return "";
	return (String)mods;
}

fn String path_parent(String path)
{
	usz slash  = 0;
	bool found = false;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\')
		{
			slash = i;
			found = true;
		}
	}
	if (!found) return ".";
	return path[0:slash];
}

fn void add_scan_entry(List{ModScanEntry}* entries, String path, String name, int priority)
{
	for (sz i = 0; i < entries.len(); i++)
	{
		if (entries.get(i).name.compare_to(name) == 0)
		{
			if (priority > entries.get(i).priority)
			{
				entries.get_ref(i).path = path;
				entries.get_ref(i).priority = priority;
			}
			return;
		}
	}
	sz insert = entries.len();
	for (sz i = 0; i < entries.len(); i++)
	{
		if (name.compare_to(entries.get(i).name) < 0)
		{
			insert = i;
			break;
		}
	}
	entries.insert_at(insert, { .path = path, .name = name, .priority = priority });
}

fn void scan_mod_dir(List{ModScanEntry}* entries, String dir, int priority, Allocator allocator)
{
	if (dir.len == 0 || !path::is_dir((Path)dir)) return;
	PathList? files = path::ls(allocator, (Path)dir, no_dirs: true, mask: "*.lua");
	if (catch err = files) return;
	defer files.free();
	foreach (Path file : files)
	{
		String name = ((String)file).ends_with(".lua") ? ((String)file)[0:(usz)file.len - 4] : (String)file;
		Path? full  = ((Path)dir).append(allocator, (String)file);
		if (catch err = full) continue;
		add_scan_entry(entries, (String)full, name, priority);
	}
}

fn int Mods.mod_index_by_name(&self, String name)
{
	for (sz i = 0; i < self.mods.len(); i++)
	{
		if (self.mods[i].name.compare_to(name) == 0) return (int)i;
	}
	return -1;
}

fn void Mods.load_scan_entries(&self, List{ModScanEntry}* entries)
{
	for (sz i = 0; i < entries.len(); i++)
	{
		String name = entries.get(i).name;
		if (self.mod_index_by_name(name) >= 0)
		{
			@pool()
			{
				io::printfn("mods: skipped duplicate %s (already loaded)", name.zstr_tcopy());
			};
			continue;
		}
		(void)self.load_mod(
			entries.get(i).path,
			name,
			entries.get(i).priority == 1 ? ModSource.PROJECT : ModSource.GLOBAL
		);
	}
}

fn void Mods.drop_mod_entries(&self, int mod_index)
{
	for (sz i = self.commands.len(); i > 0; i--)
	{
		if (self.commands[i - 1].mod != mod_index) continue;
		if (self.commands[i - 1].id.len) self.commands[i - 1].id.free(self.allocator);
		if (self.commands[i - 1].label.len) self.commands[i - 1].label.free(self.allocator);
		self.commands.remove_at(i - 1);
	}
	for (sz i = self.menu_items.len(); i > 0; i--)
	{
		if (self.menu_items[i - 1].mod != mod_index) continue;
		if (self.menu_items[i - 1].label.len) self.menu_items[i - 1].label.free(self.allocator);
		self.menu_items.remove_at(i - 1);
	}
}

fn bool Mods.load_mod(&self, String path, String name, ModSource source)
{
	if (self.mods.len() >= (sz)MOD_MAX_LOADED)
	{
		@pool()
		{
			io::printfn("mods: skipped %s: too many mods", path.zstr_tcopy());
		};
		self.add_skipped(string::format(self.allocator, "%s: too many mods", path));
		return false;
	}
	LuaMod* mod = mem::new(LuaMod);
	mod.init(self, name.copy(self.allocator), "unknown".copy(self.allocator), path.copy(self.allocator), source);
	mod.runtime.host = self;
	mod.runtime.cap = self.memory_cap;
	mod.runtime.mod_index = (int)self.mods.len();
	self.mods.push(mod);

	mod.state = lua::newstate(&mod_alloc, &mod.runtime);
	if (!mod.state)
	{
		@pool()
		{
			String reason = "could not create Lua state";
			io::printfn("mods: skipped %s: %s", path.zstr_tcopy(), reason.zstr_tcopy());
			self.add_skipped(string::format(self.allocator, "%s: %s", path, reason));
			if (self.host.notifier)
			{
				self.host.notifier.push(string::format(tmem, "Mod skipped: %s", name));
			}
		};
		self.drop_mod_entries((int)self.mods.len() - 1);
		self.mods.remove_at(self.mods.len() - 1);
		mod.destroy(self);
		return false;
	}
	open_restricted_libs(mod.state);
	register_api(mod.state, mod);
	lua::sethook(mod.state, &mod_hook, lua::MASKCOUNT, MOD_HOOK_STEP);
	mod.runtime.hook_limit = self.instruction_budget / MOD_HOOK_STEP;

	int base = lua::gettop(mod.state);
	lua::pushcfunction(mod.state, &mod_traceback);
	int msgh = base + 1;
	int status;
	@pool()
	{
		status = lua::l_loadfilex(mod.state, path.zstr_tcopy(), null);
		if (status != lua::OK)
		{
			ZString raw_error = lua::tostring(mod.state, -1);
			String message    = raw_error ? raw_error.str_view() : (String)"unknown error";
			io::printfn("mods: skipped %s: %s", path.zstr_tcopy(), message.zstr_tcopy());
			self.add_skipped(string::format(self.allocator, "%s: %s", path, message));
			if (self.host.notifier)
			{
				self.host.notifier.push(string::format(tmem, "Mod skipped: %s", name));
			}
			lua::settop(mod.state, base);
			self.drop_mod_entries((int)self.mods.len() - 1);
			self.mods.remove_at(self.mods.len() - 1);
			mod.destroy(self);
			return false;
		}
		status = lua::pcall(mod.state, 0, 1, msgh);
		if (status != lua::OK)
		{
			usz len;
			ZString error  = lua::tolstring(mod.state, -1, &len);
			String message = error ? (String)error[0:len] : (String)"unknown error";
			io::printfn("mods: skipped %s: %s", path.zstr_tcopy(), message.zstr_tcopy());
			self.add_skipped(string::format(self.allocator, "%s: %s", path, message));
			if (self.host.notifier)
			{
				self.host.notifier.push(string::format(tmem, "Mod skipped: %s", name));
			}
			lua::settop(mod.state, base);
			self.drop_mod_entries((int)self.mods.len() - 1);
			self.mods.remove_at(self.mods.len() - 1);
			mod.destroy(self);
			return false;
		}
		int result = lua::absindex(mod.state, -1);
		lua::pushcfunction(mod.state, &mod_extract_metadata);
		lua::pushvalue(mod.state, result);
		status = lua::pcall(mod.state, 1, 2, msgh);
		if (status != lua::OK)
		{
			usz len;
			ZString error  = lua::tolstring(mod.state, -1, &len);
			String message = error ? (String)error[0:len] : (String)"unknown error";
			io::printfn("mods: skipped %s: %s", path.zstr_tcopy(), message.zstr_tcopy());
			self.add_skipped(string::format(self.allocator, "%s: %s", path, message));
			if (self.host.notifier)
			{
				self.host.notifier.push(string::format(tmem, "Mod skipped: %s", name));
			}
			lua::settop(mod.state, base);
			self.drop_mod_entries((int)self.mods.len() - 1);
			self.mods.remove_at(self.mods.len() - 1);
			mod.destroy(self);
			return false;
		}
		int top = lua::gettop(mod.state);
		apply_metadata_string(self, mod.state, top - 1, &mod.version);
		apply_metadata_string(self, mod.state, top, &mod.name);
		lua::settop(mod.state, base);

		io::printfn("mods: loaded %s v%s (%s)", mod.name.zstr_tcopy(), mod.version.zstr_tcopy(), path.zstr_tcopy());
	};
	return true;
}

fn void Mods.load_global(&self)
{
	if (!self.enabled || self.loaded_global) return;
	@pool()
	{
		String dir = mods_global_dir(tmem);
		if (dir.len > 0 && path::is_dir((Path)dir))
		{
			List{ModScanEntry} entries;
			entries.init(tmem);
			scan_mod_dir(&entries, dir, 0, tmem);
			self.load_scan_entries(&entries);
			entries.free();
		}
		else
		{
			io::printfn("mods: global mods folder not found (%s)", dir.zstr_tcopy());
		}
	};
	self.loaded_global = true;
}

fn void Mods.load_project(&self, String root)
{
	if (!self.enabled || self.loaded_project || root.len == 0) return;
	if (self.project_root.len) self.project_root.free(self.allocator);
	self.project_root = root.copy(self.allocator);
	self.loaded_project = true;
	@pool()
	{
		Path? base = ((Path)root).append(tmem, ".yun");
		if (catch err = base) return;
		Path? dir = base.append(tmem, "mods");
		if (catch err = dir) return;
		String mods_dir = (String)dir;
		if (!path::is_dir((Path)mods_dir)) return;
		List{ModScanEntry} entries;
		entries.init(tmem);
		scan_mod_dir(&entries, mods_dir, 1, tmem);
		self.load_scan_entries(&entries);
		entries.free();
	};
}

fn void Mods.ensure_loaded(&self, project::Project* project, bool include_project)
{
	if (!self.enabled) return;
	self.load_global();
	if (!include_project || !project) return;
	String root = (String)project.root;
	if (root.len == 0) return;
	if (self.loaded_project && self.project_root.compare_to(root) != 0)
	{
		self.unload_all();
		self.load_global();
	}
	self.load_project(root);
}