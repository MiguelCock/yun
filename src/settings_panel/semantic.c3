module yun::settings_panel;

import std::math::geometry;
import yun::commands;
import yun::config;
import yun::keymap;
import yun::notify;
import yun::settings;
import yun::ui;

struct PanelSemanticText
{
	String label;
	String value;
	String hint;
}

fn String panel_semantic_setting_value(
	config::Config* config,
	settings::SettingId id,
	settings::SettingKind kind,
	Allocator allocator
)
{
	settings::SettingValue value = config.settings.effective(id);
	switch (kind)
	{
		case settings::SettingKind.INT:
			return string::format(allocator, "%d", value.i);
		case settings::SettingKind.FLOAT:
			return string::format(allocator, "%.1f", value.f);
		case settings::SettingKind.BOOL:
			return value.b ? "On" : "Off";
		case settings::SettingKind.STRING:
		case settings::SettingKind.ENUM:
			return value.s;
	}
}

fn PanelSemanticText Panel.row_semantic_text(
	&self,
	int index,
	config::Config* config,
	keymap::Keymap* keymap,
	Allocator allocator
)
{
	PanelSemanticText out = { .label = "", .value = "", .hint = "" };
	if (index < 0 || index >= (int)self.rows.len()) return out;
	Row row = self.rows[index];
	switch (row.kind)
	{
		case RowKind.SETTING:
			{
				settings::SettingSpec spec = settings::spec(row.setting);
				out.label = spec.label;
				out.hint = spec.description;
				out.value = panel_semantic_setting_value(config, row.setting, spec.kind, allocator);
			}
		case RowKind.COMMAND:
			{
				commands::CommandDef def = commands::command_def(row.command);
				out.label = def.label;
				out.hint = def.description;
				out.value = keymap != null ? keymap.shortcut(row.command) : def.shortcut;
				if (out.value.len == 0) out.value = "(unbound)";
			}
		case RowKind.SKIN:
			{
				out.label = skin_item_label(row.skin);
				out.hint = skin_item_description(row.skin);
			}
		case RowKind.ACTION:
			out.label = "Reset all keybindings";
			out.hint = "Reset all keybindings in the current scope";
		case RowKind.PAGE_RESET:
			out.label = string::format(allocator, "Reset %s to defaults", row.section);
			out.hint = "Reset this settings page to defaults";
		case RowKind.HEADER:
			break;
	}
	return out;
}

fn bool Panel.consume_semantic_actions(
	&self,
	keymap::Keymap* keymap,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier,
	bool keys_page,
	bool skin_page
)
{
	if (ui::semantic_pending_action_count() == 0) return false;
	for (int page = 0; page < (int)settings::SettingPage.COUNT; page++)
	{
		char[64] key_buf = { };
		String key       = ui::semantic_format_index_key("settings.page.", page, &key_buf[0], 64);
		uint action;
		if (ui::semantic_take_action_identity(
			self.page_widget(page),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT,
			ui::SemanticRole.TAB,
			key,
			settings::page_label((settings::SettingPage)page),
			"",
			"",
			&action
		))
		{
			self.consumed = true;
			self.set_page((settings::SettingPage)page);
			return true;
		}
	}
	for (int i = 0; i < 2; i++)
	{
		bool project = i == 1;
		bool enabled = !project || project_open;
		String key   = project ? "settings.scope.project" : "settings.scope.global";
		String name  = project ? "Project scope" : "Global scope";
		uint action;
		if (ui::semantic_take_action_identity(
			self.scope_widget(project),
			ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
				| ui::SEMANTIC_ACTION_TOGGLE,
			ui::SemanticRole.TOGGLE,
			key,
			name,
			"",
			"",
			&action
		))
		{
			self.consumed = true;
			if (enabled)
			{
				self.scope = project ? settings::SettingLayer.PROJECT : settings::SettingLayer.GLOBAL;
			}
			return true;
		}
	}
	{
		uint action;
		if (ui::semantic_take_action_identity(
			self.field_widget(),
			ui::SEMANTIC_ACTION_PRESS,
			ui::SemanticRole.TEXT_FIELD,
			"settings.field",
			"Search settings and commands",
			self.query_view(),
			"Search settings and commands",
			&action
		))
		{
			self.consumed = true;
			ui::interaction_focus_set(self.field_widget());
			return true;
		}
	}
	if (keys_page && keymap != null)
	{
		for (int i = 0; i < (int)KEY_FILTER_LABELS.len; i++)
		{
			char[64] key_buf = { };
			String key       = ui::semantic_format_index_key("settings.filter.", i, &key_buf[0], 64);
			uint action;
			if (ui::semantic_take_action_identity(
				self.filter_widget(i),
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
					| ui::SEMANTIC_ACTION_SELECT,
				ui::SemanticRole.TOGGLE,
				key,
				KEY_FILTER_LABELS[i],
				"",
				"",
				&action
			))
			{
				self.consumed = true;
				self.set_key_filter((KeyFilter)i);
				return true;
			}
		}
	}
	int target_index = -1;
	int target_kind  = -1;
	uint taken       =  0;
	@pool()
	{
		Rect list_bounds = self.list_bounds();
		float top        = list_bounds.y;
		float bottom     = list_bounds.y + list_bounds.height;
		int emitted      = 0;
		for (int index = 0; index < (int)self.rows.len() && emitted < 96; index++)
		{
			Row row = self.rows[index];
			if (row.kind == RowKind.HEADER) continue;
			Rect row_rect = self.row_hit_rect(index);
			if (row_rect.width <= 0.0f || row_rect.height <= 0.0f) continue;
			if (row_rect.y + row_rect.height < top || row_rect.y > bottom) continue;
			ui::WidgetId row_id = self.row_widget(index);
			if (row_id == 0) continue;
			PanelSemanticText text = self.row_semantic_text(index, config, keymap, tmem);
			char[64] key_buf       = { };
			String key             = ui::semantic_format_index_key("settings.row.", index, &key_buf[0], 64);
			uint action;
			if (ui::semantic_take_action_identity(
				row_id,
				ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
					| ui::SEMANTIC_ACTION_TOGGLE,
				ui::SemanticRole.LIST_ITEM,
				key,
				text.label,
				text.value,
				text.hint,
				&action
			))
			{
				target_index = index;
				target_kind = (int)row.kind;
				taken = action;
				break;
			}
			emitted++;
		}
	};
	if (target_index < 0) return false;
	self.consumed = true;
	self.selected = target_index;
	self.clamp_scroll();
	if (taken == ui::SEMANTIC_ACTION_SELECT) return true;
	Row row = self.rows[target_index];
	switch (row.kind)
	{
		case RowKind.SETTING:
			{
				settings::SettingKind kind = settings::spec(row.setting).kind;
				if (kind == settings::SettingKind.INT || kind == settings::SettingKind.FLOAT)
				{
					self.change_selected(config, 1, project_open, project_root);
				}
				else
				{
					self.activate_setting(config, project_open, project_root);
				}
			}
		case RowKind.COMMAND:
			self.start_capture(row.command);
		case RowKind.ACTION:
			self.reset_all(keymap, config, project_open, project_root, notifier);
		case RowKind.PAGE_RESET:
			self.reset_page(keymap, config, project_open, project_root, notifier);
		case RowKind.SKIN:
			self.activate_skin(config, project_open, project_root, notifier);
		case RowKind.HEADER:
			break;
	}
	(void)target_kind;
	(void)skin_page;
	return true;
}