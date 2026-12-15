module yun::settings;

import std::collections::list;
import std::collections::object;

struct Override
{
	SettingId id;
	SettingValue value;
}

struct Settings
{
	Allocator allocator;
	List{Override} global;
	List{Override} project;
	bool[SETTING_COUNT] changed;
}

fn void free_value(Allocator allocator, SettingValue* value)
{
	if (value.s.ptr != null) value.s.free(allocator);
}

fn long clamp_int(SettingSpec s, long value)
{
	if (value < (long)s.min) return (long)s.min;
	if (value > (long)s.max) return (long)s.max;
	return value;
}

fn double clamp_float(SettingSpec s, double value)
{
	if (value < s.min) return s.min;
	if (value > s.max) return s.max;
	return value;
}

fn void Settings.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.global.init(allocator);
	self.project.init(allocator);
	for (int i = 0; i < SETTING_COUNT; i++) self.changed[i] = false;
}

fn void Settings.free_layer(&self, List{Override}* list)
{
	for (sz i = 0; i < list.len(); i++)
	{
		free_value(self.allocator, &list.get_ref(i).value);
	}
	list.clear();
}

fn void Settings.destroy(&self)
{
	self.free_layer(&self.global);
	self.free_layer(&self.project);
	self.global.free();
	self.project.free();
}

fn void Settings.reset(&self)
{
	self.free_layer(&self.global);
	self.free_layer(&self.project);
	for (int i = 0; i < SETTING_COUNT; i++) self.changed[i] = false;
}

fn void Settings.mark_all_changed(&self)
{
	for (int i = 0; i < SETTING_COUNT; i++) self.changed[i] = true;
}

fn bool Settings.consume_change(&self, SettingId id)
{
	int i        = (int)id;
	bool changed = self.changed[i];
	self.changed[i] = false;
	return changed;
}

fn List{Override}* Settings.layer_list(&self, SettingLayer layer)
{
	switch (layer)
	{
		case SettingLayer.GLOBAL:
			return &self.global;
		case SettingLayer.PROJECT:
			return &self.project;
		case SettingLayer.DEFAULT:
			return null;
	}
}

fn sz Settings.layer_index(&self, List{Override}* list, SettingId id)
{
	if (list == null) return -1;
	for (sz i = 0; i < list.len(); i++)
	{
		if (list.get(i).id == id) return i;
	}
	return -1;
}

fn SettingValue Settings.value_in(&self, SettingId id, SettingLayer layer)
{
	List{Override}* list = self.layer_list(layer);
	sz index             = self.layer_index(list, id);
	if (index >= 0) return list.get(index).value;
	return spec(id).fallback;
}

fn SettingValue Settings.effective(&self, SettingId id)
{
	sz project = self.layer_index(&self.project, id);
	if (project >= 0) return self.project.get(project).value;
	sz global = self.layer_index(&self.global, id);
	if (global >= 0) return self.global.get(global).value;
	return spec(id).fallback;
}

fn SettingLayer Settings.source(&self, SettingId id)
{
	if (self.layer_index(&self.project, id) >= 0) return SettingLayer.PROJECT;
	if (self.layer_index(&self.global, id) >= 0) return SettingLayer.GLOBAL;
	return SettingLayer.DEFAULT;
}

fn long Settings.get_int(&self, SettingId id)
{
	return self.effective(id).i;
}

fn double Settings.get_float(&self, SettingId id)
{
	return self.effective(id).f;
}

fn bool Settings.get_bool(&self, SettingId id)
{
	return self.effective(id).b;
}

fn String Settings.get_string(&self, SettingId id)
{
	return self.effective(id).s;
}

fn void Settings.set_value(&self, SettingId id, SettingValue value, SettingLayer layer)
{
	List{Override}* list = self.layer_list(layer);
	if (list == null) return;

	SettingKind kind    = spec(id).kind;
	SettingValue stored = value;
	if (kind == SettingKind.STRING || kind == SettingKind.ENUM)
	{
		stored.s = value.s.copy(self.allocator);
	}

	sz index = self.layer_index(list, id);
	if (index >= 0)
	{
		free_value(self.allocator, &list.get_ref(index).value);
		list.set(index, { .id = id, .value = stored });
	}
	else
	{
		list.push({ .id = id, .value = stored });
	}
	self.changed[(int)id] = true;
}

fn void Settings.clear(&self, SettingId id, SettingLayer layer)
{
	List{Override}* list = self.layer_list(layer);
	if (list == null) return;
	sz index = self.layer_index(list, id);
	if (index < 0) return;
	free_value(self.allocator, &list.get_ref(index).value);
	list.remove_at(index);
	self.changed[(int)id] = true;
}

fn void Settings.set_int(&self, SettingId id, long value, SettingLayer layer)
{
	self.set_value(id, { .i = value }, layer);
}

fn void Settings.set_float(&self, SettingId id, double value, SettingLayer layer)
{
	self.set_value(id, { .f = value }, layer);
}

fn void Settings.set_bool(&self, SettingId id, bool value, SettingLayer layer)
{
	self.set_value(id, { .b = value }, layer);
}

fn void Settings.set_string(&self, SettingId id, String value, SettingLayer layer)
{
	self.set_value(id, { .s = value }, layer);
}

fn void Settings.push_warning(&self, List{String}* warnings, String message)
{
	warnings.push(message);
}

fn void Settings.apply_key(&self, SettingId id, SettingSpec s, Object* obj, SettingLayer layer, List{String}* warnings)
{
	switch (s.kind)
	{
		case SettingKind.INT:

			{
				int? value = obj.get_int(s.key);
				if (catch err = value)
				{
					self.push_warning(
						warnings,
						string::format(self.allocator, "Config \"%s.%s\" must be an integer", s.section, s.key)
					);
				}
				else
				{
					self.set_int(id, clamp_int(s, (long)value), layer);
				}
				break;
			}
		case SettingKind.FLOAT:

			{
				double? value = obj.get_float(s.key);
				if (catch err = value)
				{
					self.push_warning(
						warnings,
						string::format(self.allocator, "Config \"%s.%s\" must be a number", s.section, s.key)
					);
				}
				else
				{
					self.set_float(id, clamp_float(s, value), layer);
				}
				break;
			}
		case SettingKind.BOOL:

			{
				bool? value = obj.get_bool(s.key);
				if (catch err = value)
				{
					self.push_warning(
						warnings,
						string::format(self.allocator, "Config \"%s.%s\" must be a boolean", s.section, s.key)
					);
				}
				else
				{
					self.set_bool(id, value, layer);
				}
				break;
			}
		case SettingKind.STRING:
		case SettingKind.ENUM:

			{
				String? value = obj.get_string(s.key);
				if (catch err = value)
				{
					self.push_warning(
						warnings,
						string::format(self.allocator, "Config \"%s.%s\" must be a string", s.section, s.key)
					);
				}
				else
				{
					self.set_string(id, value, layer);
				}
				break;
			}
	}
}

fn void Settings.apply_section(&self, String name, Object* obj, SettingLayer layer, List{String}* warnings)
{
	if (!obj.is_map())
	{
		self.push_warning(warnings, string::format(self.allocator, "Config \"%s\" must be an object", name));
		return;
	}

	obj.@each_entry(; String key, Object* value)
	{
		bool legacy_arrow = name.compare_to(
			"arrows"
		) == 0 && (key.compare_to(
			"aggregation"
		) == 0 || key.compare_to(
			"show_internal"
		) == 0 || key.compare_to("show_external") == 0 || key.compare_to("external_style") == 0);
		if (!legacy_arrow && !section_has_key(name, key))
		{
			self.push_warning(warnings, string::format(self.allocator, "Unknown config key: %s.%s", name, key));
		}
	};

	for (usz i = 0; i < SETTINGS.len; i++)
	{
		SettingSpec s = SETTINGS[i];
		if (s.section.compare_to(name) != 0) continue;
		if (!obj.has_key(s.key)) continue;
		self.apply_key((SettingId)i, s, obj, layer, warnings);
	}
}