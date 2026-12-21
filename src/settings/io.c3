module yun::settings;

import std::core::dstring;

fn void append_json_string(DString* out, String s)
{
	out.append_char('"');
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c == '"' || c == '\\') out.append_char('\\');
		out.append_char(c);
	}
	out.append_char('"');
}

fn bool Settings.section_has_output(&self, String section, SettingLayer scope)
{
	for (usz i = 0; i < SETTINGS.len; i++)
	{
		if (SETTINGS[i].section.compare_to(section) != 0) continue;
		if (scope == SettingLayer.PROJECT)
		{
			if (setting_is_global_only((SettingId)i)) continue;
			if (self.layer_index(&self.project, (SettingId)i) >= 0) return true;
		}
		else
		{
			return true;
		}
	}
	return false;
}

fn void write_value(DString* out, SettingValue value, SettingKind kind)
{
	switch (kind)
	{
		case SettingKind.INT:
			(void)out.appendf("%d", value.i);
		case SettingKind.FLOAT:
			(void)out.appendf("%f", value.f);
		case SettingKind.BOOL:
			out.append_string(value.b ? "true" : "false");
		case SettingKind.STRING:
		case SettingKind.ENUM:
			append_json_string(out, value.s);
	}
}

fn void Settings.write_sections(&self, DString* out, SettingLayer scope)
{
	for (usz i = 0; i < SETTINGS.len; i++)
	{
		String section = SETTINGS[i].section;
		if (!section_is_first(i)) continue;
		if (!self.section_has_output(section, scope)) continue;

		out.append_string("  ");
		append_json_string(out, section);
		out.append_string(": {\n");
		bool first = true;
		for (usz j = 0; j < SETTINGS.len; j++)
		{
			if (SETTINGS[j].section.compare_to(section) != 0) continue;
			if (scope == SettingLayer.PROJECT)
			{
				if (setting_is_global_only((SettingId)j)) continue;
				if (self.layer_index(&self.project, (SettingId)j) < 0) continue;
			}
			if (!first) out.append_string(",\n");
			first = false;
			out.append_string("    ");
			append_json_string(out, SETTINGS[j].key);
			out.append_string(": ");
			write_value(out, self.value_in((SettingId)j, scope), SETTINGS[j].kind);
		}
		out.append_string("\n  },\n");
	}
}