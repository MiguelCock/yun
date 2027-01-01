module yun::mods;

import lua54::lua;
import raylib6::rl;
import std::collections::list;
import yun::config;
import yun::notify;
import yun::project;
import yun::render;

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
	RenderTexture texture;
	char[] pending_pixels;
	int width;
	int height;
	bool failed;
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
	bool test_fail_texture_upload;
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

fn void Mods.init(&self, Allocator allocator, ModsHost host)
{
	self.allocator = allocator;
	self.host = host;
	self.test_fail_texture_upload = false;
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