module yun::config;

import std::collections::object;
import yun::settings;
import yun::skin;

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
				String version = self.update_available_version.len > 0
					? self.update_available_version.copy(self.allocator)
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