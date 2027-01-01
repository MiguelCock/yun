module yun;

import std::math::geometry;
import yun::image_picker;
import yun::settings;
import yun::settings_panel;
import yun::ui;

fn void semantics_collect_image_picker(settings_panel::Panel* panel, ui::WidgetId panel_id)
{
	image_picker::ImagePicker* picker = &panel.image_picker;
	if (!picker.open) return;
	Rect panel_rect        = picker.panel_rect();
	ui::WidgetId picker_id = picker.widget;
	ui::SemanticOptions dialog = ui::semantic_node_options(
		picker_id,
		ui::SemanticRole.DIALOG,
		"Image picker",
		panel_rect
	);
	dialog.key = "settings.image_picker";
	dialog.parent = panel_id;
	dialog.order = 300;
	dialog.value = picker.dir;
	dialog.hint = "Choose an image file";
	dialog.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	dialog.actions = 0;
	(void)ui::semantic_register(dialog);
	int count = (int)picker.entries.len();
	int last  = picker.scroll + image_picker::VISIBLE_ROWS;
	if (last > count) last = count;
	for (int index = picker.scroll; index < last; index++)
	{
		image_picker::Entry entry = picker.entries.get((sz)index);
		Rect row_rect             = picker.row_hit_rect(panel_rect, index);
		String label              = entry.parent ? ".." : image_picker::file_name(entry.path);
		ui::SemanticOptions row = ui::semantic_node_options(
			picker.row_widget(index),
			ui::SemanticRole.LIST_ITEM,
			label,
			row_rect
		);
		char[64] key_buf = { };
		row.key = ui::semantic_format_index_key("settings.image_picker.row.", index, &key_buf[0], 64);
		row.parent = picker_id;
		row.order = 20 + index;
		row.value = entry.path;
		row.hint = entry.parent ? "Parent folder" : (entry.dir ? "Folder" : "Image file");
		if (index == picker.selected) row.states |= ui::SEMANTIC_STATE_SELECTED;
		row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(row);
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
	dialog.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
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
		tab.states = page == (int)panel.page ? ui::SEMANTIC_STATE_SELECTED : 0;
		if (base_inert) tab.states |= ui::SEMANTIC_STATE_INERT;
		tab.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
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
		scope.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_TOGGLE
			| ui::SEMANTIC_ACTION_FOCUS;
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
			filter.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
				| ui::SEMANTIC_ACTION_FOCUS;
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
			settings_panel::PanelSemanticText text = panel.row_semantic_text(index, app.config, panel.keymap, tmem);
			String label                           = text.label;
			String value                           = text.value;
			String hint                            = text.hint;
			ui::SemanticRole role                  = ui::SemanticRole.LIST_ITEM;
			ui::SemanticOptions options            = ui::semantic_node_options(row_id, role, label, row_rect);
			char[64] key_buf                       = { };
			options.key = semantics_index_key("settings.row.", index, &key_buf[0], 64);
			options.parent = panel_id;
			options.order = 100 + index;
			options.value = value;
			options.hint = hint;
			options.states = 0;
			if (index == panel.selected) options.states |= ui::SEMANTIC_STATE_SELECTED;
			if (base_inert) options.states |= ui::SEMANTIC_STATE_INERT;
			options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
				| ui::SEMANTIC_ACTION_SET_VALUE
				| ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(options);
			emitted++;
		}
	};
	if (picker_open)
	{
		semantics_collect_image_picker(panel, panel_id);
		return;
	}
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
		row.states = index == panel.dropdown_selected ? ui::SEMANTIC_STATE_SELECTED : 0;
		row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(row);
	}
}