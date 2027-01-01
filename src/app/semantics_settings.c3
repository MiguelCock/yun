module yun;

import std::math::geometry;
import yun::commands;
import yun::config;
import yun::keymap;
import yun::settings;
import yun::settings_panel;
import yun::ui;

fn String semantics_setting_value(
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

fn void semantics_collect_settings(App* app)
{
	if (!app.settings_panel || !app.settings_panel.open) return;
	settings_panel::Panel* panel = app.settings_panel;
	ui::WidgetId panel_id        = panel.widget;
	bool picker_open             = panel.image_picker.open;
	bool dropdown_open           = panel.dropdown_open && !picker_open;
	bool base_inert              = picker_open || dropdown_open;
	ui::SemanticOptions dialog = ui::semantic_node_options(
		panel_id,
		ui::SemanticRole.DIALOG,
		"Settings",
		panel.outer_rect()
	);
	dialog.key = "settings";
	dialog.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	dialog.order = 100;
	dialog.states = ui::SEMANTIC_STATE_MODAL;
	if (!base_inert) dialog.states |= ui::SEMANTIC_STATE_ACTIVE;
	if (base_inert) dialog.states |= ui::SEMANTIC_STATE_INERT;
	dialog.actions = 0;
	(void)ui::semantic_register(dialog);
	for (int page = 0; page < (int)settings::SettingPage.COUNT; page++)
	{
		ui::SemanticOptions tab = ui::semantic_node_options(
			panel.page_widget(page),
			ui::SemanticRole.TAB,
			settings::page_label((settings::SettingPage)page),
			panel.page_rect(page)
		);
		char[64] key_buf = { };
		tab.key = semantics_index_key("settings.page.", page, &key_buf[0], 64);
		tab.parent = panel_id;
		tab.order = 10 + page;
		tab.states = page == (int)panel.page ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		if (base_inert) tab.states |= ui::SEMANTIC_STATE_INERT;
		tab.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT;
		(void)ui::semantic_register(tab);
	}
	for (int i = 0; i < 2; i++)
	{
		bool project = i == 1;
		bool enabled = !project || (app.project_open != null && *app.project_open);
		ui::SemanticOptions scope = ui::semantic_node_options(
			panel.scope_widget(project),
			ui::SemanticRole.TOGGLE,
			project ? "Project scope" : "Global scope",
			panel.scope_rect(project)
		);
		scope.key = project ? "settings.scope.project" : "settings.scope.global";
		scope.parent = panel_id;
		scope.order = 40 + i;
		bool active = project
			? panel.scope == settings::SettingLayer.PROJECT
			: panel.scope == settings::SettingLayer.GLOBAL;
		scope.states = active ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_TOGGLED : 0;
		if (!enabled) scope.states |= ui::SEMANTIC_STATE_DISABLED;
		if (base_inert) scope.states |= ui::SEMANTIC_STATE_INERT;
		scope.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT;
		(void)ui::semantic_register(scope);
	}
	ui::SemanticOptions field = ui::semantic_node_options(
		panel.field_widget(),
		ui::SemanticRole.TEXT_FIELD,
		"Search settings and commands",
		panel.field_rect()
	);
	field.key = "settings.field";
	field.parent = panel_id;
	field.order = 50;
	field.value = panel.query_view();
	field.hint = "Search settings and commands";
	field.states = ui::SEMANTIC_STATE_EDITABLE;
	if (base_inert) field.states |= ui::SEMANTIC_STATE_INERT;
	field.actions = ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS;
	(void)ui::semantic_register(field);
	if (panel.page == settings::SettingPage.KEYS && panel.keymap != null)
	{
		for (int i = 0; i < (int)settings_panel::KEY_FILTER_LABELS.len; i++)
		{
			ui::SemanticOptions filter = ui::semantic_node_options(
				panel.filter_widget(i),
				ui::SemanticRole.TOGGLE,
				settings_panel::KEY_FILTER_LABELS[i],
				panel.filter_rect(i)
			);
			char[64] key_buf = { };
			filter.key = semantics_index_key("settings.filter.", i, &key_buf[0], 64);
			filter.parent = panel_id;
			filter.order = 60 + i;
			filter.states = i == (int)panel.key_filter ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_TOGGLED : 0;
			if (base_inert) filter.states |= ui::SEMANTIC_STATE_INERT;
			filter.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE;
			(void)ui::semantic_register(filter);
		}
	}
	@pool()
	{
		Rect list_bounds = panel.list_bounds();
		float top        = list_bounds.y;
		float bottom     = list_bounds.y + list_bounds.height;
		int emitted      = 0;
		for (int index = 0; index < (int)panel.rows.len() && emitted < 96; index++)
		{
			settings_panel::Row row = panel.rows[index];
			if (row.kind == settings_panel::RowKind.HEADER) continue;
			Rect row_rect = panel.row_hit_rect(index);
			if (row_rect.width <= 0.0f || row_rect.height <= 0.0f) continue;
			if (row_rect.y + row_rect.height < top || row_rect.y > bottom) continue;
			ui::WidgetId row_id = panel.row_widget(index);
			if (row_id == 0) continue;
			String label          = "";
			String value          = "";
			String hint           = "";
			ui::SemanticRole role = ui::SemanticRole.LIST_ITEM;
			switch (row.kind)
			{
				case settings_panel::RowKind.SETTING:
					{
						settings::SettingSpec spec = settings::spec(row.setting);
						label = spec.label;
						hint = spec.description;
						value = semantics_setting_value(app.config, row.setting, spec.kind, tmem);
					}
				case settings_panel::RowKind.COMMAND:
					{
						commands::CommandDef def = commands::command_def(row.command);
						label = def.label;
						hint = def.description;
						value = panel.keymap != null ? panel.keymap.shortcut(row.command) : def.shortcut;
						if (value.len == 0) value = "(unbound)";
					}
				case settings_panel::RowKind.SKIN:
					{
						label = settings_panel::skin_item_label(row.skin);
						hint = settings_panel::skin_item_description(row.skin);
					}
				case settings_panel::RowKind.ACTION:
					label = "Reset all keybindings";
					hint = "Reset all keybindings in the current scope";
				case settings_panel::RowKind.PAGE_RESET:
					label = string::format(tmem, "Reset %s to defaults", row.section);
					hint = "Reset this settings page to defaults";
				case settings_panel::RowKind.HEADER:
					continue;
			}
			ui::SemanticOptions options = ui::semantic_node_options(row_id, role, label, row_rect);
			char[64] key_buf            = { };
			options.key = semantics_index_key("settings.row.", index, &key_buf[0], 64);
			options.parent = panel_id;
			options.order = 100 + index;
			options.value = value;
			options.hint = hint;
			options.states = 0;
			if (index == panel.selected) options.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED;
			if (base_inert) options.states |= ui::SEMANTIC_STATE_INERT;
			options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
				| ui::SEMANTIC_ACTION_SET_VALUE;
			if (!base_inert) options.actions |= ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(options);
			emitted++;
		}
	};
	if (!dropdown_open) return;
	String[] options = settings::setting_options(panel.dropdown_id);
	int count        = (int)options.len;
	if (count <= 0) return;
	Rect popup            = panel.dropdown_popup_rect(count);
	ui::WidgetId popup_id = panel.dropdown_widget();
	ui::SemanticOptions list = ui::semantic_node_options(
		popup_id,
		ui::SemanticRole.LIST,
		settings::spec(panel.dropdown_id).label,
		popup
	);
	list.key = "settings.dropdown";
	list.parent = panel_id;
	list.order = 200;
	list.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	list.hint = "Choose a value";
	list.actions = 0;
	(void)ui::semantic_register(list);
	ui::OverlayList overlay = panel.dropdown_overlay_list(popup, count);
	int visible             = overlay.visible_count();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = overlay.scroll + slot;
		if (index < 0 || index >= count) break;
		String label = settings_panel::dropdown_option_label(panel.dropdown_id, options[index]);
		ui::SemanticOptions row = ui::semantic_node_options(
			panel.dropdown_row_widget(index),
			ui::SemanticRole.LIST_ITEM,
			label,
			overlay.row_rect(slot, 3.0f)
		);
		char[64] key_buf = { };
		row.key = semantics_index_key("settings.dropdown.row.", index, &key_buf[0], 64);
		row.parent = popup_id;
		row.order = 10 + index;
		row.states = index == panel.dropdown_selected ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT;
		(void)ui::semantic_register(row);
	}
}