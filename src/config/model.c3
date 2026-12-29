module yun::config;

import std::collections::list;
import std::collections::object;
import std::core::mem::alloc;
import yun::settings;

import yun::skin;

const String CONFIG_DIR     = "yun";
const String CONFIG_FILE    = "config.json";
const String PROJECT_DIR    = ".yun";
const String DEFAULT_CONFIG = "{\n  \"app\": {\n    \"theme\": \"dark\"\n  },\n  \"editor\": {\n    \"font_size\": 16\n  },\n  \"keymap\": {},\n  \"lsp\": {}\n}\n";

struct KeyBinding
{
	String command;
	String chord;
}

struct LspCommand
{
	String language;
	String command;
}

struct RunEnv
{
	String key;
	String value;
}

struct RunProfile
{
	String name;
	String command;
	String cwd;
	List{RunEnv} env;
}

struct Config
{
	Allocator allocator;
	settings::Settings settings;
	List{KeyBinding} keymap_global;
	List{KeyBinding} keymap_project;
	List{LspCommand} lsp;
	List{RunProfile} run_profiles;
	List{String} warnings;
	bool lsp_enabled;
	bool global_config_loaded;
	long update_last_check;
	int update_failures;
	String update_available_version;
	String update_release_url;
	String update_dismissed_version;
}

fn void Config.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.settings.init(allocator);
	self.keymap_global.init(allocator);
	self.keymap_project.init(allocator);
	self.lsp.init(allocator);
	self.run_profiles.init(allocator);
	self.warnings.init(allocator);
	self.lsp_enabled = true;
	self.global_config_loaded = false;
	self.update_last_check = 0;
	self.update_failures = 0;
	self.update_available_version = "";
	self.update_release_url = "";
	self.update_dismissed_version = "";
}

fn void Config.destroy(&self)
{
	self.settings.destroy();
	self.free_keymap();
	self.free_lsp();
	self.free_run_profiles();
	self.free_warnings();
	self.free_update_strings();
	self.keymap_global.free();
	self.keymap_project.free();
	self.lsp.free();
	self.run_profiles.free();
	self.warnings.free();
}

fn void Config.free_keymap(&self)
{
	self.free_keymap_layer(&self.keymap_global);
	self.free_keymap_layer(&self.keymap_project);
}

fn void Config.free_keymap_layer(&self, List{KeyBinding}* list)
{
	for (sz i = 0; i < list.len(); i++)
	{
		list.get_ref(i).command.free(self.allocator);
		list.get_ref(i).chord.free(self.allocator);
	}
	list.clear();
}

fn List{KeyBinding}* Config.keymap_layer(&self, settings::SettingLayer layer)
{
	switch (layer)
	{
		case settings::SettingLayer.GLOBAL:
			return &self.keymap_global;
		case settings::SettingLayer.PROJECT:
			return &self.keymap_project;
		case settings::SettingLayer.DEFAULT:
			return null;
	}
}

fn sz Config.keymap_index(&self, List{KeyBinding}* list, String command)
{
	for (sz i = 0; i < list.len(); i++)
	{
		if (list.get(i).command.compare_to(command) == 0) return i;
	}
	return -1;
}

fn void Config.free_lsp(&self)
{
	for (sz i = 0; i < self.lsp.len(); i++)
	{
		self.lsp[i].language.free(self.allocator);
		self.lsp[i].command.free(self.allocator);
	}
	self.lsp.clear();
}

fn void Config.free_warnings(&self)
{
	for (sz i = 0; i < self.warnings.len(); i++)
	{
		self.warnings[i].free(self.allocator);
	}
	self.warnings.clear();
}

fn void Config.free_update_strings(&self)
{
	if (self.update_available_version.len > 0)
	{
		self.update_available_version.free(self.allocator);
	}
	if (self.update_release_url.len > 0)
	{
		self.update_release_url.free(self.allocator);
	}
	if (self.update_dismissed_version.len > 0)
	{
		self.update_dismissed_version.free(self.allocator);
	}
	self.update_available_version = "";
	self.update_release_url = "";
	self.update_dismissed_version = "";
}

fn void Config.clear_update_state(&self)
{
	self.free_update_strings();
	self.update_last_check = 0;
	self.update_failures = 0;
}

fn void Config.set_update_available(&self, String version, String url)
{
	if (self.update_available_version.len > 0)
	{
		self.update_available_version.free(self.allocator);
	}
	if (self.update_release_url.len > 0)
	{
		self.update_release_url.free(self.allocator);
	}
	self.update_available_version = version.len > 0 ? version.copy(self.allocator) : "";
	self.update_release_url = url.len > 0 ? url.copy(self.allocator) : "";
}

fn void Config.set_update_dismissed(&self, String version)
{
	if (self.update_dismissed_version.len > 0)
	{
		self.update_dismissed_version.free(self.allocator);
	}
	self.update_dismissed_version = version.len > 0 ? version.copy(self.allocator) : "";
}

fn void Config.reset(&self)
{
	self.settings.reset();
	self.free_keymap();
	self.free_lsp();
	self.free_run_profiles();
	self.free_warnings();
	self.clear_update_state();
	self.global_config_loaded = false;
}

fn void Config.add_warning(&self, String message)
{
	self.warnings.push(message.copy(self.allocator));
}

fn void Config.set_key_binding(&self, String command, String chord, settings::SettingLayer layer)
{
	List{KeyBinding}* list = self.keymap_layer(layer);
	if (list == null) return;
	sz index = self.keymap_index(list, command);
	if (index >= 0)
	{
		list.get_ref(index).chord.free(self.allocator);
		list.get_ref(index).chord = chord.copy(self.allocator);
		return;
	}
	list.push({ .command = command.copy(self.allocator), .chord = chord.copy(self.allocator) });
}

fn void Config.remove_key_binding(&self, String command, settings::SettingLayer layer)
{
	List{KeyBinding}* list = self.keymap_layer(layer);
	if (list == null) return;
	sz index = self.keymap_index(list, command);
	if (index < 0) return;
	list.get_ref(index).command.free(self.allocator);
	list.get_ref(index).chord.free(self.allocator);
	list.remove_at(index);
}

fn void Config.clear_keymap(&self, settings::SettingLayer layer)
{
	List{KeyBinding}* list = self.keymap_layer(layer);
	if (list == null) return;
	for (sz i = 0; i < list.len(); i++)
	{
		list.get_ref(i).command.free(self.allocator);
		list.get_ref(i).chord.free(self.allocator);
	}
	list.clear();
}

fn bool Config.keymap_override(&self, String command, String* out_chord, settings::SettingLayer* out_layer)
{
	sz project = self.keymap_index(&self.keymap_project, command);
	if (project >= 0)
	{
		*out_chord = self.keymap_project.get(project).chord;
		*out_layer = settings::SettingLayer.PROJECT;
		return true;
	}
	sz global = self.keymap_index(&self.keymap_global, command);
	if (global >= 0)
	{
		*out_chord = self.keymap_global.get(global).chord;
		*out_layer = settings::SettingLayer.GLOBAL;
		return true;
	}
	return false;
}

fn void Config.set_lsp_command(&self, String language, String command)
{
	for (sz i = 0; i < self.lsp.len(); i++)
	{
		if (self.lsp[i].language.compare_to(language) == 0)
		{
			self.lsp[i].command.free(self.allocator);
			self.lsp[i].command = command.copy(self.allocator);
			return;
		}
	}
	self.lsp.push({ .language = language.copy(self.allocator), .command = command.copy(self.allocator) });
}

fn void Config.apply_keymap(&self, Object* map, settings::SettingLayer layer)
{
	map.@each_entry(; String key, Object* value)
	{
		if (!value.is_string())
		{
			self.add_warning(string::format(self.allocator, "Config keymap entry \"%s\" must be a string", key));
		}
		else
		{
			self.set_key_binding(key, value.s, layer);
		}
	};
}

fn void Config.apply_lsp(&self, Object* map)
{
	map.@each_entry(; String key, Object* value)
	{
		if (!value.is_string())
		{
			self.add_warning(string::format(self.allocator, "Config lsp entry \"%s\" must be a string", key));
		}
		else
		{
			self.set_lsp_command(key, value.s);
		}
	};
}