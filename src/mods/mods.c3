module yun::mods;

import libc;
import lua54::lua;
import raylib6::rl;
import std::collections::list;
import std::core::mem;
import std::io;
import std::io::path;
import std::os::env;
import yun::config;
import yun::notify;
import yun::project;

const int MOD_API_VERSION              =  1;
const int MOD_FAILURE_LIMIT            =  3;
const int MOD_FRAME_OVER_LIMIT         =  5;
const usz MOD_MEMORY_CAP               =  8 * 1024 * 1024;
const int MOD_INSTRUCTION_BUDGET       =  2_000_000;
const int MOD_FRAME_INSTRUCTION_BUDGET =  200_000;
const int MOD_HOOK_STEP                =  1000;
const int MOD_DRAW_LIMIT               =  4096;
const int MOD_TEXT_LIMIT               =  4096;
const int MOD_BUFFER_COPY_MAX          =  1024 * 1024;
const int MOD_SELECTION_COPY_MAX       =  4096;
const int MOD_MAX_LOADED               =  128;
const int MOD_MAX_TEXTURES             =  16;
const int MOD_MAX_HANDLERS             =  256;
const int MOD_MAX_COMMANDS             =  256;
const int MOD_MAX_MENU_ITEMS           =  32;
const double MOD_FRAME_TIME_BUDGET     =  0.008;
const int MOD_PALETTE_BASE             = -1000;

enum ModEvent : int
{
	STARTUP,
	FILE_OPEN,
	FILE_SAVE,
	FILE_CLOSE,
	COMMAND,
	SELECTION,
	UPDATE,
	DRAW,
	INPUT,
}

enum ModSource : int
{
	GLOBAL,
	PROJECT,
}

enum ModOverlay : int
{
	BELOW,
	ABOVE,
}

struct ModRuntime
{
	Mods* host;
	int mod_index;
	usz used;
	usz cap;
	bool alloc_failed;
	int hook_ticks;
	int hook_limit;
	int draw_calls;
	bool drawing;
}

struct ModTexture
{
	String path;
	RLTexture2D texture;
}

struct ModHandler
{
	ModEvent event;
	int ref;
}

struct LuaMod
{
	String name;
	String version;
	String path;
	String dir;
	ModSource source;
	LuaState* state;
	ModRuntime runtime;
	List{ModHandler} handlers;
	List{ModTexture} textures;
	int error_count;
	int over_budget;
	int frame_skip;
	bool disabled;
	bool started;
	ModOverlay overlay;
}

struct ModCommand
{
	String id;
	String label;
	int ref;
	int mod;
}

struct ModMenuItem
{
	String label;
	int ref;
	int mod;
}

struct ModsHost
{
	project::Project* project;
	notify::Notifier* notifier;
	config::Config* config;
	bool* project_open;
}

struct Mods
{
	Allocator allocator;
	ModsHost host;
	List{LuaMod*} mods;
	List{ModCommand} commands;
	List{ModMenuItem} menu_items;
	List{String} skipped;
	String project_root;
	bool enabled;
	bool allow_render;
	bool allow_input;
	bool loaded_global;
	bool loaded_project;
	bool in_dispatch;
	usz memory_cap;
	int instruction_budget;
	int frame_instruction_budget;
}

struct ModScanEntry
{
	String path;
	String name;
	int priority;
}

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

fn void* mod_alloc(void* ud, void* ptr, usz osize, usz nsize)
{
	ModRuntime* runtime = (ModRuntime*)ud;
	if (!runtime) return null;
	if (nsize == 0)
	{
		if (ptr) libc::free(ptr);
		runtime.used = runtime.used >= osize ? runtime.used - osize : 0;
		return null;
	}
	usz base = ptr ? osize : 0;
	usz held = runtime.used >= base ? runtime.used - base : 0;
	if (nsize > runtime.cap || held > runtime.cap - nsize)
	{
		runtime.alloc_failed = true;
		return null;
	}
	void* result = ptr ? libc::realloc(ptr, nsize) : libc::malloc(nsize);
	if (!result)
	{
		runtime.alloc_failed = true;
		return null;
	}
	runtime.used = held + nsize;
	return result;
}

fn void mod_hook(LuaState* l, LuaDebug* ar)
{
	(void)ar;
	void* ud;
	lua::getallocf(l, &ud);
	ModRuntime* runtime = (ModRuntime*)ud;
	if (!runtime) return;
	runtime.hook_ticks++;
	if (runtime.hook_ticks > runtime.hook_limit)
	{
		runtime.hook_ticks = runtime.hook_limit;
		(void)lua::l_error(l, "instruction budget exceeded");
	}
}

fn int mod_traceback(LuaState* l)
{
	ZString message = lua::tostring(l, 1);
	if (!message) message = (ZString)"(error)";
	lua::l_traceback(l, l, message, 1);
	return 1;
}

fn ZString metadata_string(LuaState* l, int index, usz* len)
{
	if (!lua::isstring(l, index)) return null;
	ZString text = lua::tolstring(l, index, len);
	if (!text || *len == 0 || *len > 256) return null;
	return text;
}

fn int mod_extract_metadata(LuaState* l)
{
	int result       = lua::absindex(l, 1);
	bool has_table   = lua::type(l, result) == lua::TTABLE;
	int version_slot = lua::gettop(l) + 1;
	lua::pushnil(l);
	int name_slot = lua::gettop(l) + 1;
	lua::pushnil(l);
	bool have_version = false;
	if (has_table)
	{
		lua::getfield(l, result, "version");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text && ((String)text[0:len]).compare_to("unknown") != 0)
		{
			lua::replace(l, version_slot);
			have_version = true;
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	if (!have_version)
	{
		lua::getglobal(l, "MOD_VERSION");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text)
		{
			lua::replace(l, version_slot);
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	if (has_table)
	{
		lua::getfield(l, result, "name");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text)
		{
			lua::replace(l, name_slot);
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	lua::getglobal(l, "MOD_NAME");
	usz len;
	ZString text = metadata_string(l, -1, &len);
	if (text)
	{
		lua::replace(l, name_slot);
	}
	else
	{
		lua::pop(l, 1);
	}
	lua::remove(l, 1);
	return 2;
}

fn void apply_metadata_string(Mods* host, LuaState* l, int index, String* target)
{
	if (!lua::isstring(l, index)) return;
	usz len;
	ZString text = lua::tolstring(l, index, &len);
	if (!text || len == 0 || len > 256) return;
	if (target.len) target.free(host.allocator);
	*target = ((String)text[0:len]).copy(host.allocator);
}

fn ModRuntime* current_runtime(LuaState* l)
{
	void* ud;
	lua::getallocf(l, &ud);
	return (ModRuntime*)ud;
}

fn LuaMod* runtime_mod(ModRuntime* runtime)
{
	if (!runtime || !runtime.host) return null;
	if (runtime.mod_index < 0 || runtime.mod_index >= (int)runtime.host.mods.len()) return null;
	return runtime.host.mods[runtime.mod_index];
}

fn bool mod_render_allowed(ModRuntime* runtime)
{
	return runtime && runtime.host && runtime.host.allow_render;
}

fn bool mod_input_allowed(ModRuntime* runtime)
{
	return runtime && runtime.host && runtime.host.allow_input;
}

fn String lua_string(LuaState* l, int index, ZString what)
{
	usz len;
	ZString text = lua::tolstring(l, index, &len);
	if (!text)
	{
		(void)lua::l_error(l, what);
		return "";
	}
	return (String)text[0:len];
}

fn void open_restricted_libs(LuaState* l)
{
	lua::open_base(l);
	lua::pop(l, 1);
	lua::open_string(l);
	lua::setglobal(l, "string");
	lua::open_table(l);
	lua::setglobal(l, "table");
	lua::open_math(l);
	lua::setglobal(l, "math");
	lua::open_utf8(l);
	lua::setglobal(l, "utf8");
	lua::pushnil(l);
	lua::setglobal(l, "io");
	lua::pushnil(l);
	lua::setglobal(l, "os");
	lua::pushnil(l);
	lua::setglobal(l, "package");
	lua::pushnil(l);
	lua::setglobal(l, "debug");
	lua::pushnil(l);
	lua::setglobal(l, "require");
	lua::pushnil(l);
	lua::setglobal(l, "dofile");
	lua::pushnil(l);
	lua::setglobal(l, "loadfile");
	lua::pushnil(l);
	lua::setglobal(l, "load");
	lua::pushnil(l);
	lua::setglobal(l, "print");
	lua::pushnil(l);
	lua::setglobal(l, "warn");
}

fn void LuaMod.init(&self, Mods* owner, String name, String version_text, String path, ModSource source)
{
	self.name = name;
	self.version = version_text;
	self.path = path;
	self.dir = path_parent(path).copy(owner.allocator);
	self.source = source;
	self.handlers.init(owner.allocator);
	self.textures.init(owner.allocator);
	self.overlay = ModOverlay.ABOVE;
	self.runtime.cap = owner.memory_cap;
}

fn void LuaMod.destroy(&self, Mods* owner)
{
	if (self.state)
	{
		for (sz i = 0; i < self.textures.len(); i++)
		{
			if (self.textures[i].texture.is_valid()) rl::unload_texture(self.textures[i].texture);
			if (self.textures[i].path.len) self.textures[i].path.free(owner.allocator);
		}
		lua::sethook(self.state, null, 0, 0);
		lua::close(self.state);
		self.state = null;
	}
	self.textures.clear();
	self.textures.free();
	self.handlers.clear();
	self.handlers.free();
	if (self.runtime.used != 0)
	{
		@pool()
		{
			io::printfn("mods: %s leaked %d bytes after close", self.name.zstr_tcopy(), (long)self.runtime.used);
		};
	}
	if (self.name.len) self.name.free(owner.allocator);
	if (self.version.len) self.version.free(owner.allocator);
	if (self.path.len) self.path.free(owner.allocator);
	if (self.dir.len) self.dir.free(owner.allocator);
	mem::free(self);
}

fn void Mods.init(&self, Allocator allocator, ModsHost host)
{
	self.allocator = allocator;
	self.host = host;
	self.mods.init(allocator);
	self.commands.init(allocator);
	self.menu_items.init(allocator);
	self.skipped.init(allocator);
	self.project_root = "";
	self.enabled = true;
	self.allow_render = false;
	self.allow_input = false;
	self.loaded_global = false;
	self.loaded_project = false;
	self.in_dispatch = false;
	self.memory_cap = MOD_MEMORY_CAP;
	self.instruction_budget = MOD_INSTRUCTION_BUDGET;
	self.frame_instruction_budget = MOD_FRAME_INSTRUCTION_BUDGET;
}

fn void Mods.apply_settings(&self, bool enabled, bool allow_render, bool allow_input)
{
	self.enabled = enabled;
	self.allow_render = allow_render;
	self.allow_input = allow_input;
}

fn void Mods.add_skipped(&self, String message)
{
	self.skipped.push(message);
}

fn void Mods.clear_commands(&self)
{
	for (sz i = 0; i < self.commands.len(); i++)
	{
		if (self.commands[i].id.len) self.commands[i].id.free(self.allocator);
		if (self.commands[i].label.len) self.commands[i].label.free(self.allocator);
	}
	self.commands.clear();
	for (sz i = 0; i < self.menu_items.len(); i++)
	{
		if (self.menu_items[i].label.len) self.menu_items[i].label.free(self.allocator);
	}
	self.menu_items.clear();
}

fn void Mods.unload_all(&self)
{
	for (sz i = 0; i < self.mods.len(); i++)
	{
		self.mods[i].destroy(self);
	}
	self.mods.clear();
	self.clear_commands();
	if (self.project_root.len) self.project_root.free(self.allocator);
	self.project_root = "";
	self.loaded_global = false;
	self.loaded_project = false;
}

fn void Mods.destroy(&self)
{
	self.unload_all();
	for (sz i = 0; i < self.skipped.len(); i++)
	{
		if (self.skipped[i].len) self.skipped[i].free(self.allocator);
	}
	self.skipped.clear();
	self.skipped.free();
	self.mods.free();
	self.commands.free();
	self.menu_items.free();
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

fn bool Mods.mod_ready(&self, LuaMod* mod)
{
	return mod && !mod.disabled && mod.state;
}

fn void Mods.report_error(&self, LuaMod* mod, String what, String message)
{
	mod.error_count++;
	@pool()
	{
		io::printfn("mod %s: %s failed: %s", mod.name.zstr_tcopy(), what.zstr_tcopy(), message.zstr_tcopy());
	};
	if (mod.runtime.alloc_failed || message.starts_with(
		"not enough memory"
	) || message.starts_with("instruction budget exceeded"))
	{
		self.disable_mod(mod, "limit exceeded");
		return;
	}
	if (mod.error_count >= MOD_FAILURE_LIMIT) self.disable_mod(mod, "repeated errors");
}

fn void Mods.disable_mod(&self, LuaMod* mod, String reason)
{
	if (mod.disabled) return;
	mod.disabled = true;
	@pool()
	{
		io::printfn("mods: disabled %s (%s)", mod.name.zstr_tcopy(), reason.zstr_tcopy());
		if (self.host.notifier)
		{
			self.host.notifier.push(string::format(tmem, "Mod disabled: %s", mod.name));
		}
	};
}

fn void Mods.set_call_budget(&self, LuaMod* mod, int budget)
{
	int steps = budget / MOD_HOOK_STEP;
	if (steps < 1) steps = 1;
	mod.runtime.hook_ticks = 0;
	mod.runtime.hook_limit = steps;
}

fn bool Mods.invoke(&self, LuaMod* mod, int ref, int nargs, String what, int budget)
{
	if (!self.mod_ready(mod)) return false;
	self.set_call_budget(mod, budget);
	LuaState* l   = mod.state;
	int base      = lua::gettop(l);
	int args_from = base - nargs + 1;
	lua::pushcfunction(l, &mod_traceback);
	lua::rawgeti(l, lua::REGISTRYINDEX, ref);
	if (lua::type(l, -1) != lua::TFUNCTION)
	{
		lua::settop(l, base - nargs);
		return false;
	}
	lua::rotate(l, args_from, 2);
	int status = lua::pcall(l, nargs, 0, args_from);
	if (status != lua::OK)
	{
		usz len;
		ZString error  = lua::tolstring(l, -1, &len);
		String message = error ? (String)error[0:len] : (String)"unknown error";
		self.report_error(mod, what, message);
		lua::settop(l, base);
		return false;
	}
	lua::settop(l, base);
	return true;
}