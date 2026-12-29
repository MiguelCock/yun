module yun::config;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import std::encoding::json;
import std::io;
import std::io::file;
import std::io::path;
import std::os::env;
import yun::commands;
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

fn void RunProfile.free(&self, Allocator allocator)
{
	if (self.name.len > 0) self.name.free(allocator);
	if (self.command.len > 0) self.command.free(allocator);
	if (self.cwd.len > 0) self.cwd.free(allocator);
	for (sz i = 0; i < self.env.len(); i++)
	{
		if (self.env[i].key.len > 0) self.env[i].key.free(allocator);
		if (self.env[i].value.len > 0) self.env[i].value.free(allocator);
	}
	self.env.free();
}

fn void Config.free_run_profiles(&self)
{
	for (sz i = 0; i < self.run_profiles.len(); i++) self.run_profiles[i].free(self.allocator);
	self.run_profiles.clear();
}

fn void Config.set_run_profile(&self, RunProfile profile)
{
	for (sz i = 0; i < self.run_profiles.len(); i++)
	{
		if (self.run_profiles[i].name.compare_to(profile.name) == 0)
		{
			self.run_profiles[i].free(self.allocator);
			self.run_profiles[i] = profile;
			return;
		}
	}
	self.run_profiles.push(profile);
}

fn bool run_env_name_valid(String key)
{
	if (key.len == 0) return false;
	char c = key[0];
	if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_')) return false;
	for (usz i = 1; i < key.len; i++)
	{
		c = key[i];
		if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'))
		{
			return false;
		}
	}
	return true;
}

fn void Config.apply_run_profile(&self, String name, Object* value)
{
	if (name.len == 0 || !value.is_map())
	{
		self.add_warning(string::format(self.allocator, "Config run profile \"%s\" must be an object", name));
		return;
	}
	Object*? command_obj = value.get("command");
	if (catch err = command_obj)
	{
		self.add_warning(string::format(self.allocator, "Run profile \"%s\" is missing a command", name));
		return;
	}
	if (!command_obj.is_string() || command_obj.s.len == 0)
	{
		self.add_warning(string::format(self.allocator, "Run profile \"%s\" command must be a non-empty string", name));
		return;
	}
	String cwd       = ".";
	Object*? cwd_obj = value.get("cwd");
	if (try cwd_value = cwd_obj)
	{
		if (!cwd_value.is_string() || cwd_value.s.len == 0)
		{
			self.add_warning(string::format(self.allocator, "Run profile \"%s\" cwd must be a non-empty string", name));
			return;
		}
		cwd = cwd_value.s;
	}
	List{RunEnv} env;
	env.init(self.allocator);
	Object*? env_obj = value.get("env");
	if (try env_value_obj = env_obj)
	{
		if (!env_value_obj.is_map())
		{
			self.add_warning(string::format(self.allocator, "Run profile \"%s\" env must be an object", name));
			env.free();
			return;
		}
		env_value_obj.@each_entry(; String key, Object* env_value)
		{
			if (!run_env_name_valid(key) || !env_value.is_string())
			{
				self.add_warning(
					string::format(
						self.allocator,
						"Run profile \"%s\" env entries must use valid names and string values",
						name
					)
				);
			}
			else
			{
				env.push({ .key = key.copy(self.allocator), .value = env_value.s.copy(self.allocator) });
			}
		};
	}
	RunProfile profile = {
		.name = name.copy(self.allocator),
		.command = command_obj.s.copy(self.allocator),
		.cwd = cwd.copy(self.allocator),
		.env = env,
	};
	self.set_run_profile(profile);
}

fn void Config.apply_run(&self, Object* map)
{
	map.@each_entry(; String name, Object* value)
	{
		self.apply_run_profile(name, value);
	};
}

fn void Config.apply_updates(&self, Object* value)
{
	if (!value.is_map())
	{
		self.add_warning("Config \"updates\" must be an object");
		return;
	}
	value.@each_entry(; String key, Object* entry)
	{
		if (key.compare_to("last_update_check") == 0)
		{
			if (!entry.is_int())
			{
				self.add_warning("Config \"updates.last_update_check\" must be an integer");
			}
			else
			{
				long parsed = (long)entry.i;
				self.update_last_check = parsed > 0 ? parsed : 0;
			}
		}
		else if (key.compare_to("failures") == 0)
		{
			if (!entry.is_int())
			{
				self.add_warning("Config \"updates.failures\" must be an integer");
			}
			else
			{
				long parsed  = (long)entry.i;
				int failures = (int)parsed;
				if (failures < 0) failures = 0;
				if (failures > 3) failures = 3;
				self.update_failures = failures;
			}
		}
		else if (key.compare_to("available_version") == 0)
		{
			if (!entry.is_string())
			{
				self.add_warning("Config \"updates.available_version\" must be a string");
			}
			else
			{
				String parsed = entry.s;
				if (parsed.len == 0)
				{
					self.set_update_available("", "");
				}
				else
				{
					String url = self.update_release_url.len > 0 ? self.update_release_url.copy(self.allocator) : "";
					self.set_update_available(parsed, url);
					if (url.len > 0) url.free(self.allocator);
				}
			}
		}
		else if (key.compare_to("release_url") == 0)
		{
			if (!entry.is_string())
			{
				self.add_warning("Config \"updates.release_url\" must be a string");
			}
			else
			{
				String parsed  = entry.s;
				String version = self.update_available_version.len > 0 ? self.update_available_version.copy(
					self.allocator
				)
					: "";
				self.set_update_available(version, parsed);
				if (version.len > 0) version.free(self.allocator);
			}
		}
		else if (key.compare_to("dismissed_version") == 0)
		{
			if (!entry.is_string())
			{
				self.add_warning("Config \"updates.dismissed_version\" must be a string");
			}
			else
			{
				self.set_update_dismissed(entry.s);
			}
		}
		else
		{
			@pool()
			{
				self.add_warning(string::format(tmem, "Unknown config key: updates.%s", key));
			};
		}
	};
}

fn void Config.apply_object(&self, Object* obj, String base, settings::SettingLayer layer)
{
	if (!obj.is_map())
	{
		self.add_warning("Config root must be an object");
		return;
	}

	obj.@each_entry(; String key, Object* value)
	{
		bool handled = key.compare_to(
			"keymap"
		) == 0 || key.compare_to(
			"lsp"
		) == 0 || key.compare_to("run") == 0 || key.compare_to("skin") == 0 || key.compare_to("updates") == 0;
		if (key.compare_to("skin") == 0)
		{
			skin::apply_object(value, base, layer);
		}
		if (key.compare_to("updates") == 0)
		{
			if (layer == settings::SettingLayer.PROJECT)
			{
				self.add_warning("Config \"updates\" is global-only; project values were ignored");
			}
			else
			{
				self.apply_updates(value);
			}
		}
		if (!handled && settings::is_section(key))
		{
			self.settings.apply_section(key, value, layer, &self.warnings);
			handled = true;
		}
		if (!handled)
		{
			self.add_warning(string::format(self.allocator, "Unknown config key: %s", key));
		}
	};

	if (obj.has_key("keymap"))
	{
		Object*? keymap = obj.get("keymap");
		if (catch err = keymap)
		{
			self.add_warning("Config \"keymap\" is invalid");
		}
		else if (keymap.is_map())
		{
			self.apply_keymap(keymap, layer);
		}
		else
		{
			self.add_warning("Config \"keymap\" must be an object");
		}
	}
	if (obj.has_key("lsp"))
	{
		Object*? lsp = obj.get("lsp");
		if (catch err = lsp)
		{
			self.add_warning("Config \"lsp\" is invalid");
		}
		else if (lsp.is_map())
		{
			self.apply_lsp(lsp);
		}
		else
		{
			self.add_warning("Config \"lsp\" must be an object");
		}
	}
	if (obj.has_key("run"))
	{
		Object*? run = obj.get("run");
		if (catch err = run)
		{
			self.add_warning("Config \"run\" is invalid");
		}
		else if (run.is_map())
		{
			self.apply_run(run);
		}
		else
		{
			self.add_warning("Config \"run\" must be an object");
		}
	}
}

fn bool Config.apply_json(&self, String json_text, String base, settings::SettingLayer layer)
{
	Object*? parsed = json::parse(self.allocator, json_text);
	if (catch err = parsed) return false;
	Object* obj = parsed;
	self.apply_object(obj, base, layer);
	obj.free();
	return true;
}

fn bool Config.load_path(&self, Path path, String base, settings::SettingLayer layer)
{
	if (!path::exists(path)) return false;
	bool ok = false;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data)
		{
			ok = false;
		}
		else
		{
			ok = self.apply_json((String)data, base, layer);
		}
	};
	if (!ok) self.add_warning(string::format(self.allocator, "Malformed config: %s", (String)path));
	return ok;
}

fn bool Config.apply_skin_json(&self, String json_text, String base, settings::SettingLayer layer)
{
	Object*? parsed = json::parse(self.allocator, json_text);
	if (catch err = parsed) return false;
	Object* obj       = parsed;
	Object*? skin_obj = obj.get("skin");
	if (try value = skin_obj)
	{
		if (value.is_map()) skin::apply_object(value, base, layer);
	}
	obj.free();
	return true;
}

fn bool Config.load_skin_path(&self, Path path, String base, settings::SettingLayer layer)
{
	if (!path::exists(path)) return false;
	bool ok = false;
	@pool()
	{
		char[]? data = file::load(tmem, path);
		if (catch err = data)
		{
			ok = false;
		}
		else
		{
			ok = self.apply_skin_json((String)data, base, layer);
		}
	};
	if (!ok) self.add_warning(string::format(self.allocator, "Malformed config: %s", (String)path));
	return ok;
}

fn void Config.reload_skin(&self, String project_root)
{
	if (!skin::is_ready()) skin::init_headless(self.allocator);
	skin::reset();
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir)
		{
		}
		else
		{
			Path? dir = config_dir.append(tmem, CONFIG_DIR);
			if (try global_dir = dir)
			{
				skin::set_base((String)global_dir, settings::SettingLayer.GLOBAL);
				Path? file = global_dir.append(tmem, CONFIG_FILE);
				if (try global_file = file)
				{
					self.load_skin_path(global_file, (String)global_dir, settings::SettingLayer.GLOBAL);
				}
			}
		}
		if (project_root.len > 0)
		{
			Path? dir = ((Path)project_root).append(tmem, PROJECT_DIR);
			if (try project_dir = dir)
			{
				skin::set_base((String)project_dir, settings::SettingLayer.PROJECT);
				Path? file = project_dir.append(tmem, CONFIG_FILE);
				if (try project_file = file)
				{
					self.load_skin_path(project_file, (String)project_dir, settings::SettingLayer.PROJECT);
				}
			}
		}
	};
}

fn bool Config.ensure_defaults(&self, Path dir, Path file)
{
	if (path::exists(file)) return true;
	if (catch err = path::mkdir(dir, recursive: true))
	{
		@pool()
		{
			self.add_warning(string::format(tmem, "Could not create config directory: %s", (String)dir));
		};
		return false;
	}
	if (!write_config_file(file, DEFAULT_CONFIG))
	{
		@pool()
		{
			self.add_warning(string::format(tmem, "Could not save config: %s", (String)file));
		};
		return false;
	}
	return true;
}

fn void Config.load_global(&self)
{
	self.global_config_loaded = true;
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir)
		{
			self.add_warning("Could not resolve config directory");
			return;
		}
		Path? dir = config_dir.append(tmem, CONFIG_DIR);
		if (catch err = dir)
		{
			self.add_warning("Could not resolve config directory");
			return;
		}
		Path? file = dir.append(tmem, CONFIG_FILE);
		if (catch err = file)
		{
			self.add_warning("Could not resolve config path");
			return;
		}
		skin::set_base((String)dir, settings::SettingLayer.GLOBAL);
		self.ensure_defaults(dir, file);
		self.load_path(file, (String)dir, settings::SettingLayer.GLOBAL);
	};
}

fn void Config.load_project(&self, String project_root)
{
	if (project_root.len == 0) return;
	@pool()
	{
		Path? dir = ((Path)project_root).append(tmem, PROJECT_DIR);
		if (catch err = dir) return;
		Path? file = dir.append(tmem, CONFIG_FILE);
		if (catch err = file) return;
		skin::set_base((String)dir, settings::SettingLayer.PROJECT);
		self.load_path(file, (String)dir, settings::SettingLayer.PROJECT);
	};
}

fn void Config.load(&self, String project_root)
{
	self.reset();
	skin::reset();
	self.load_global();
	self.load_project(project_root);
	self.lsp_enabled = self.settings.get_bool(settings::SettingId.LSP_ENABLED);
	self.settings.mark_all_changed();
}

fn String Config.key_binding(&self, commands::CommandId id)
{
	String name = commands::command_name(id);
	String chord;
	settings::SettingLayer layer;
	if (self.keymap_override(name, &chord, &layer)) return chord;
	return "";
}

fn String Config.lsp_command(&self, String language)
{
	for (sz i = 0; i < self.lsp.len(); i++)
	{
		if (self.lsp[i].language.compare_to(language) == 0) return self.lsp[i].command;
	}
	return "";
}

fn void append_json_string(DString* out, String s)
{
	out.append_char('"');
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		switch (c)
		{
			case '"':
				out.append_string("\\\"");
			case '\\':
				out.append_string("\\\\");
			case '\n':
				out.append_string("\\n");
			case '\r':
				out.append_string("\\r");
			case '\t':
				out.append_string("\\t");
			case '\b':
				out.append_string("\\b");
			case '\f':
				out.append_string("\\f");
			default:
				if ((int)c < 32)
				{
					(void)out.appendf("\\u%04x", (int)(int)c);
				}
				else
				{
					out.append_char(c);
				}
		}
	}
	out.append_char('"');
}

fn bool write_config_file(Path path, String content)
{
	File? opened = file::open(path, "wb");
	if (catch err = opened) return false;
	File handle = opened;
	sz? written = io::write_all(&handle, content.ptr[0:content.len]);
	if (catch err = written)
	{
		(void)handle.close();
		return false;
	}
	if (catch err = handle.close()) return false;
	return true;
}

fn bool Config.has_update_state(&self)
{
	return self.update_last_check > 0 || self.update_failures > 0 || self.update_available_version.len > 0
		|| self.update_release_url.len > 0
		|| self.update_dismissed_version.len > 0;
}

fn void Config.write_update_state(&self, DString* out)
{
	out.append_string(",\n  \"updates\": {\n");
	bool first = true;
	if (self.update_last_check > 0)
	{
		(void)out.appendf("    \"last_update_check\": %d", self.update_last_check);
		first = false;
	}
	if (self.update_failures > 0)
	{
		if (!first) out.append_string(",\n");
		(void)out.appendf("    \"failures\": %d", self.update_failures);
		first = false;
	}
	if (self.update_available_version.len > 0)
	{
		if (!first) out.append_string(",\n");
		out.append_string("    \"available_version\": ");
		append_json_string(out, self.update_available_version);
		first = false;
	}
	if (self.update_release_url.len > 0)
	{
		if (!first) out.append_string(",\n");
		out.append_string("    \"release_url\": ");
		append_json_string(out, self.update_release_url);
		first = false;
	}
	if (self.update_dismissed_version.len > 0)
	{
		if (!first) out.append_string(",\n");
		out.append_string("    \"dismissed_version\": ");
		append_json_string(out, self.update_dismissed_version);
		first = false;
	}
	out.append_string("\n  }");
}

fn bool Config.save_path(&self, Path path, settings::SettingLayer scope)
{
	bool ok = false;
	@pool()
	{
		DString out;
		out.init(tmem, 256);
		out.append_string("{\n");
		self.settings.write_sections(&out, scope);
		List{KeyBinding}* keymap = self.keymap_layer(scope);
		out.append_string("  \"keymap\": {");
		if (keymap != null)
		{
			for (sz i = 0; i < keymap.len(); i++)
			{
				if (i > 0) out.append_string(", ");
				append_json_string(&out, keymap.get(i).command);
				out.append_string(": ");
				append_json_string(&out, keymap.get(i).chord);
			}
		}
		out.append_string("},\n");
		out.append_string("  \"lsp\": {");
		for (sz i = 0; i < self.lsp.len(); i++)
		{
			if (i > 0) out.append_string(", ");
			append_json_string(&out, self.lsp[i].language);
			out.append_string(": ");
			append_json_string(&out, self.lsp[i].command);
		}
		out.append_string("},\n  \"run\": {");
		for (sz i = 0; i < self.run_profiles.len(); i++)
		{
			if (i > 0) out.append_string(", ");
			RunProfile* profile = &self.run_profiles[i];
			append_json_string(&out, profile.name);
			out.append_string(": {\"command\": ");
			append_json_string(&out, profile.command);
			out.append_string(", \"cwd\": ");
			append_json_string(&out, profile.cwd);
			out.append_string(", \"env\": {");
			for (sz e = 0; e < profile.env.len(); e++)
			{
				if (e > 0) out.append_string(", ");
				append_json_string(&out, profile.env[e].key);
				out.append_string(": ");
				append_json_string(&out, profile.env[e].value);
			}
			out.append_string("}}");
		}
		out.append_string("}");
		if (skin::has_output(scope))
		{
			out.append_string(",\n  \"skin\": ");
			skin::write_json(&out, scope);
		}
		if (scope == settings::SettingLayer.GLOBAL && self.has_update_state())
		{
			self.write_update_state(&out);
		}
		out.append_string("\n}\n");
		ok = write_config_file(path, out.str_view());
		out.free();
		if (!ok)
		{
			self.add_warning(string::format(tmem, "Could not save config: %s", (String)path));
		}
	};
	return ok;
}

fn bool Config.save_global(&self)
{
	bool ok = false;
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir)
		{
			self.add_warning("Could not resolve config directory");
			return false;
		}
		Path? dir = config_dir.append(tmem, CONFIG_DIR);
		if (catch err = dir)
		{
			self.add_warning("Could not resolve config directory");
			return false;
		}
		if (catch err = path::mkdir(dir, recursive: true))
		{
			self.add_warning(string::format(tmem, "Could not create config directory: %s", (String)dir));
			return false;
		}
		Path? file = dir.append(tmem, CONFIG_FILE);
		if (catch err = file)
		{
			self.add_warning("Could not resolve config path");
			return false;
		}
		ok = self.save_path(file, settings::SettingLayer.GLOBAL);
	};
	return ok;
}

fn bool Config.save_project(&self, String project_root)
{
	if (project_root.len == 0) return false;
	bool ok = false;
	@pool()
	{
		Path? dir = ((Path)project_root).append(tmem, PROJECT_DIR);
		if (catch err = dir)
		{
			self.add_warning("Could not resolve project config directory");
			return false;
		}
		Path? file = dir.append(tmem, CONFIG_FILE);
		if (catch err = file)
		{
			self.add_warning("Could not resolve project config path");
			return false;
		}
		if (catch err = path::mkdir(dir, recursive: true))
		{
			self.add_warning(string::format(tmem, "Could not create config directory: %s", (String)dir));
			return false;
		}
		ok = self.save_path(file, settings::SettingLayer.PROJECT);
	};
	return ok;
}