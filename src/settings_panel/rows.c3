module yun::settings_panel;

import std::collections::list;
import std::math;
import yun::commands;
import yun::settings;
import yun::ui;

fn float row_view_height(RowKind kind)
{
	if (kind == RowKind.HEADER) return (float)ui::px(HEADER_HEIGHT);
	if (kind == RowKind.ACTION) return (float)ui::px(KEY_ACTION_HEIGHT);
	if (kind == RowKind.COMMAND) return (float)ui::px(CARD_HEIGHT);
	return (float)ui::px(ROW_HEIGHT);
}

fn bool row_ends_section(List{Row}* rows, sz index)
{
	if (index >= rows.len()) return false;
	RowKind kind = (*rows)[index].kind;
	if (kind == RowKind.HEADER || kind == RowKind.ACTION) return false;
	if (index + 1 >= rows.len()) return false;
	RowKind next = (*rows)[index + 1].kind;
	return next == RowKind.HEADER || next == RowKind.PAGE_RESET || next == RowKind.ACTION;
}

fn void Panel.layout_list(&self)
{
	float y       = 0.0f;
	float divider = (float)ui::px(SECTION_DIVIDER_HEIGHT);
	for (sz i = 0; i < self.rows.len(); i++)
	{
		Row* row = self.rows.get_ref(i);
		row.grid_y = y;
		row.divider_y = 0.0f;
		row.section_end = row_ends_section(&self.rows, i);
		y += row_view_height(row.kind);
		if (row.section_end)
		{
			row.divider_y = y + divider * 0.5f;
			y += divider;
		}
	}
	self.content_height = y;
}

fn void Panel.layout_keys(&self, int columns)
{
	if (columns < 1) columns = 1;
	self.key_columns = columns;
	float gap     = (float)ui::px(CARD_GAP);
	float divider = (float)ui::px(SECTION_DIVIDER_HEIGHT);
	float y       = 0.0f;
	int col       = 0;
	for (sz i = 0; i < self.rows.len(); i++)
	{
		Row* row = self.rows.get_ref(i);
		row.section_end = false;
		row.divider_y = 0.0f;
		if (row.kind == RowKind.HEADER || row.kind == RowKind.ACTION)
		{
			if (col > 0)
			{
				y += (float)ui::px(CARD_HEIGHT) + gap;
				col = 0;
			}
			if (i > 0 && row_ends_section(&self.rows, i - 1))
			{
				Row* prev         = self.rows.get_ref(i - 1);
				float prev_bottom = prev.grid_y + row_view_height(prev.kind);
				prev.section_end = true;
				prev.divider_y = (prev_bottom + y + divider) * 0.5f;
				y += divider;
			}
			row.grid_col = 0;
			row.grid_y = y;
			y += row_view_height(row.kind) + gap;
			continue;
		}
		row.grid_col = col;
		row.grid_y = y;
		col++;
		if (col >= columns)
		{
			col = 0;
			y += (float)ui::px(CARD_HEIGHT) + gap;
		}
	}
	if (col > 0) y += (float)ui::px(CARD_HEIGHT) + gap;
	self.content_height = y > gap ? y - gap : 0.0f;
}

fn int Panel.grid_columns(&self)
{
	Rect panel      = self.panel_rect();
	float available = panel.width - (float)ui::px(PADDING * 2);
	float min_width = (float)ui::px(CARD_MIN_WIDTH);
	float gap       = (float)ui::px(CARD_GAP);
	if (available >= min_width * 2.0f + gap) return 2;
	return 1;
}

fn void Panel.build_key_rows(&self, String query)
{
	bool has_any = false;
	for (usz g = 0; g < commands::COMMAND_GROUPS.len; g++)
	{
		String group      = commands::COMMAND_GROUPS[g];
		bool wrote_header = false;
		for (usz i = 0; i < commands::command_count(); i++)
		{
			commands::CommandId id = (commands::CommandId)i;
			if (commands::command_group(id).compare_to(group) != 0) continue;
			if (!self.key_filter_accepts(id)) continue;
			if (!command_matches(id, query)) continue;
			if (!wrote_header)
			{
				self.rows.push({ .kind = RowKind.HEADER, .section = group, .page = settings::SettingPage.KEYS });
				wrote_header = true;
			}
			self.rows.push(
				{
					.kind = RowKind.COMMAND,
					.section = group,
					.command = id,
					.page = settings::SettingPage.KEYS,
				}
			);
			has_any = true;
		}
	}
	if (has_any) self.rows.push({ .kind = RowKind.ACTION, .section = "keys", .page = settings::SettingPage.KEYS });
}

fn void Panel.rebuild(&self)
{
	self.rows.clear();
	String query = self.query_view();
	if (self.page == settings::SettingPage.KEYS)
	{
		self.build_key_rows(query);
		self.layout_keys(self.grid_columns());
	}
	else if (self.page == settings::SettingPage.SKIN)
	{
		self.build_skin_rows(query);
	}
	else if (query.len == 0)
	{
		String last_group = "";
		bool has_settings = false;
		for (usz i = 0; i < settings::SETTINGS.len; i++)
		{
			settings::SettingId id = (settings::SettingId)i;
			if (settings::page_for(id) != self.page) continue;
			String group = settings::group_for(id);
			if (group.compare_to(last_group) != 0)
			{
				self.rows.push({ .kind = RowKind.HEADER, .section = group, .page = self.page });
				last_group = group;
			}
			self.rows.push({ .kind = RowKind.SETTING, .section = group, .setting = id, .page = self.page });
			has_settings = true;
		}
		if (has_settings)
		{
			self.rows.push({ .kind = RowKind.PAGE_RESET, .section = settings::page_label(self.page) });
		}
	}
	else
	{
		settings::SettingPage last_page = settings::SettingPage.COUNT;
		for (usz i = 0; i < settings::SETTINGS.len; i++)
		{
			settings::SettingId id  = (settings::SettingId)i;
			settings::SettingSpec s = settings::spec(id);
			if (!matches(s.section, s.label, s.key, s.description, query)) continue;
			settings::SettingPage page = settings::page_for(id);
			if (page != last_page)
			{
				self.rows.push({ .kind = RowKind.HEADER, .section = settings::page_label(page), .page = page });
				last_page = page;
			}
			self.rows.push(
				{ .kind = RowKind.SETTING, .section = settings::group_for(id), .setting = id, .page = page }
			);
		}

		bool any_command = false;
		for (usz i = 0; i < commands::command_count(); i++)
		{
			if (command_matches((commands::CommandId)i, query))
			{
				any_command = true;
				break;
			}
		}
		if (any_command)
		{
			self.rows.push({ .kind = RowKind.HEADER, .section = "Keybindings", .page = settings::SettingPage.KEYS });
			self.rows.push({ .kind = RowKind.ACTION, .section = "keys", .page = settings::SettingPage.KEYS });
			for (usz i = 0; i < commands::command_count(); i++)
			{
				if (!command_matches((commands::CommandId)i, query)) continue;
				self.rows.push(
					{
						.kind = RowKind.COMMAND,
						.section = commands::command_group((commands::CommandId)i),
						.command = (commands::CommandId)i,
						.page = settings::SettingPage.KEYS,
					}
				);
			}
		}
	}
	if (self.page != settings::SettingPage.KEYS) self.layout_list();
	self.clamp_selection();
}

fn bool Panel.is_header(&self, int index)
{
	if (index < 0 || index >= (int)self.rows.len()) return true;
	return self.rows[index].kind == RowKind.HEADER;
}

fn int Panel.selected_row(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.rows.len()) return -1;
	if (self.rows[self.selected].kind == RowKind.HEADER) return -1;
	return self.selected;
}

fn int Panel.selected_setting(&self)
{
	int index = self.selected_row();
	if (index < 0 || self.rows[index].kind != RowKind.SETTING) return -1;
	return (int)self.rows[index].setting;
}

fn int Panel.selected_command(&self)
{
	int index = self.selected_row();
	if (index < 0 || self.rows[index].kind != RowKind.COMMAND) return -1;
	return (int)self.rows[index].command;
}

fn int Panel.selected_skin(&self)
{
	int index = self.selected_row();
	if (index < 0 || self.rows[index].kind != RowKind.SKIN) return -1;
	return (int)self.rows[index].skin;
}

fn int Panel.skin_row(&self, SkinItem item)
{
	for (int i = 0; i < (int)self.rows.len(); i++)
	{
		if (self.rows[i].kind == RowKind.SKIN && self.rows[i].skin == item) return i;
	}
	return -1;
}