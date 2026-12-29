module yun::config;

import std::collections::list;
import std::core::dstring;
import std::io;
import std::io::file;
import std::io::path;
import std::os::env;
import yun::settings;
import yun::skin;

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