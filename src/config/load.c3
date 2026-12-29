module yun::config;

import std::collections::object;
import std::encoding::json;
import std::io::file;
import std::io::path;
import std::os::env;
import yun::commands;
import yun::settings;
import yun::skin;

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