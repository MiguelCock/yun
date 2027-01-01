module yun;

import std::math::geometry;
import yun::card;
import yun::commands;
import yun::config;
import yun::editor;
import yun::keymap;
import yun::menu;
import yun::palette;
import yun::project;
import yun::settings;
import yun::settings_panel;
import yun::ui;

fn menu::Menu* semantics_active_menu(App* app)
{
	if (app.context_menu && app.context_menu.open) return app.context_menu;
	if (app.close_menu && app.close_menu.open) return app.close_menu;
	if (app.recovery_menu && app.recovery_menu.open) return app.recovery_menu;
	if (app.delete_menu && app.delete_menu.open) return app.delete_menu;
	if (app.reload_menu && app.reload_menu.open) return app.reload_menu;
	if (app.theme_menu && app.theme_menu.open) return app.theme_menu;
	if (app.profile_menu && app.profile_menu.open) return app.profile_menu;
	if (app.definition_menu && app.definition_menu.open) return app.definition_menu;
	return null;
}

fn bool semantics_has_focused_buffer(App* app)
{
	if (!app.project) return false;
	int index = app.project.focused;
	if (index < 0 || index >= (int)app.project.cards.len()) return false;
	return app.project.cards[(sz)index].buffer != null;
}

fn String semantics_basename(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return path[start:path.len - start];
}

fn void semantics_emit_editor(App* app, FileCard* card, int index, ui::WidgetId parent, bool inert)
{
	if (!card || !card.buffer || !card.open) return;
	if (app.project.focused != index) return;
	Rect world        = editor::inner_rect(card.rect, app.metrics);
	Rect screen       = ui::interaction_world_rect_to_screen(world, app.canvas.camera);
	char[128] excerpt = { };
	usz copy_len      = card.buffer.length();
	if (copy_len > 112) copy_len = 112;
	if (copy_len > 0) card.buffer.copy_into(0, copy_len, &excerpt[0]);
	ui::SemanticOptions options = ui::semantic_node_options(
		project::project_editor_widget(index),
		card.preview ? ui::SemanticRole.DOCUMENT : ui::SemanticRole.EDITOR,
		card.preview ? "Markdown preview" : "Editor",
		screen
	);
	options.parent = parent;
	options.order = 2000 + index;
	char[64] key_buf = { };
	options.key = semantics_index_key(card.preview ? "canvas.preview." : "canvas.editor.", index, &key_buf[0], 64);
	options.value = (String)excerpt[0:copy_len];
	options.hint = card.preview ? "Read-only rendered Markdown preview" : "Editable source document";
	options.states = ui::SEMANTIC_STATE_MULTILINE | ui::SEMANTIC_STATE_FOCUSED;
	if (card.preview) options.states |= ui::SEMANTIC_STATE_READ_ONLY;
	options.states |= ui::SEMANTIC_STATE_EDITABLE;
	if (app.ui_mode && *app.ui_mode == UiMode.EDIT) options.states |= ui::SEMANTIC_STATE_FOCUSED;
	if (inert) options.states |= ui::SEMANTIC_STATE_INERT;
	options.actions = ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_COPY;
	if (!card.preview) options.actions |= ui::SEMANTIC_ACTION_SET_VALUE;
	(void)ui::semantic_register(options);
}

fn void semantics_collect_canvas(App* app, SemanticSurface surface)
{
	if (!app.project || !app.canvas || !app.project_open) return;
	bool inert                = semantics_surface_exclusive(surface);
	project::Project* project = app.project;
	ui::WidgetId canvas_id    = semantic_app_widget(SEMANTIC_APP_CANVAS_LOCAL);
	ui::SemanticOptions canvas = ui::semantic_node_options(
		canvas_id,
		ui::SemanticRole.CANVAS,
		"Canvas",
		app.canvas.usable_rect()
	);
	canvas.key = "canvas";
	canvas.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	canvas.order = 10;
	canvas.states = inert ? ui::SEMANTIC_STATE_INERT : ui::SEMANTIC_STATE_ACTIVE;
	canvas.actions = 0;
	(void)ui::semantic_register(canvas);
	int folder_nodes = 0;
	for (sz i = 0; i < project.folders.len() && folder_nodes < 32; i++)
	{
		if (!project.cluster_visible((int)i)) continue;
		project::FolderCluster* cluster = &project.folders[i];
		Rect world                      = project.cluster_visual_bounds((int)i);
		Rect screen                     = ui::interaction_world_rect_to_screen(world, app.canvas.camera);
		String name                     = semantics_basename((String)cluster.path);
		ui::SemanticOptions options = ui::semantic_node_options(
			project::project_folder_widget((int)i),
			ui::SemanticRole.FOLDER,
			name,
			screen
		);
		char[64] key_buf = { };
		options.key = semantics_index_key("canvas.folder.", (int)i, &key_buf[0], 64);
		options.parent = canvas_id;
		options.order = 100 + (int)i;
		options.value = (String)cluster.path;
		options.hint = "Folder cluster";
		options.states = ui::SEMANTIC_STATE_EXPANDED;
		if (cluster.collapsed) options.states &= ~ui::SEMANTIC_STATE_EXPANDED;
		if (project.selected_cluster == (int)i) options.states |= ui::SEMANTIC_STATE_SELECTED;
		if (inert) options.states |= ui::SEMANTIC_STATE_INERT;
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS;
		if (cluster.collapsed)
		{
			options.actions |= ui::SEMANTIC_ACTION_EXPAND;
		}
		else
		{
			options.actions |= ui::SEMANTIC_ACTION_COLLAPSE;
		}
		(void)ui::semantic_register(options);
		folder_nodes++;
	}
	int emitted    = 0;
	int focus_only = app.project.focus_card >= 0 ? app.project.focus_card : -1;
	for (sz i = 0; i < project.cards.len() && emitted < 64; i++)
	{
		if (focus_only >= 0 && (int)i != focus_only) continue;
		if (!project.card_visible((int)i)) continue;
		FileCard* card      = &project.cards[i];
		Rect screen         = ui::interaction_world_rect_to_screen(card.effective_rect(), app.canvas.camera);
		ui::WidgetId parent = canvas_id;
		if (card.folder >= 0 && card.folder < (int)project.folders.len() && project.cluster_visible(card.folder))
		{
			parent = project::project_folder_widget(card.folder);
		}
		ui::SemanticOptions options = ui::semantic_node_options(
			project::project_card_widget((int)i),
			ui::SemanticRole.CARD,
			card.name,
			screen
		);
		char[64] key_buf = { };
		options.key = semantics_index_key("canvas.card.", (int)i, &key_buf[0], 64);
		options.parent = parent;
		options.order = 1000 + (int)i;
		options.value = (String)card.path;
		options.hint = card.open ? "Open file card" : "Closed file card";
		options.states = 0;
		if (card.open) options.states |= ui::SEMANTIC_STATE_EXPANDED;
		if (project.selected == (int)i || project.is_card_selected(
			(int)i
		)) options.states |= ui::SEMANTIC_STATE_SELECTED;
		if (project.focused == (int)i) options.states |= ui::SEMANTIC_STATE_FOCUSED;
		if (card.missing) options.states |= ui::SEMANTIC_STATE_INVALID;
		if (inert) options.states |= ui::SEMANTIC_STATE_INERT;
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_FOCUS
			| ui::SEMANTIC_ACTION_COPY;
		(void)ui::semantic_register(options);
		semantics_emit_editor(app, card, (int)i, project::project_card_widget((int)i), inert);
		emitted++;
	}
}

fn void semantics_collect_palette(App* app)
{
	if (!app.palette || !app.palette.open) return;
	palette::Palette* palette = app.palette;
	Rect panel                = palette.panel_rect();
	panel.y -= palette.motion_offset();
	ui::WidgetId panel_id = palette.widget;
	ui::SemanticOptions panel_options = ui::semantic_node_options(
		panel_id,
		ui::SemanticRole.DIALOG,
		"Command Palette",
		panel
	);
	panel_options.key = "palette";
	panel_options.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	panel_options.order = 100;
	panel_options.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	panel_options.hint = "Type to filter commands; Enter runs the selected command";
	panel_options.actions = 0;
	(void)ui::semantic_register(panel_options);
	ui::SemanticOptions field = ui::semantic_node_options(
		palette::palette_field_widget(),
		ui::SemanticRole.TEXT_FIELD,
		"Command search",
		palette.field_rect()
	);
	field.key = "palette.field";
	field.parent = panel_id;
	field.order = 1;
	field.value = palette.query_view();
	field.hint = "Search commands";
	field.states = ui::SEMANTIC_STATE_FOCUSED | ui::SEMANTIC_STATE_EDITABLE;
	field.actions = ui::SEMANTIC_ACTION_FOCUS | ui::SEMANTIC_ACTION_SET_VALUE | ui::SEMANTIC_ACTION_PRESS;
	(void)ui::semantic_register(field);
	ui::OverlayList list = palette.overlay_list(panel);
	ui::WidgetId list_id = semantic_app_widget(SEMANTIC_APP_PALETTE_LIST_LOCAL);
	ui::SemanticOptions list_options = ui::semantic_node_options(
		list_id,
		ui::SemanticRole.LIST,
		"Commands",
		list.viewport
	);
	list_options.key = "palette.list";
	list_options.parent = panel_id;
	list_options.order = 2;
	list_options.actions = 0;
	(void)ui::semantic_register(list_options);
	bool has_buffer  = semantics_has_focused_buffer(app);
	bool has_project = app.project_open != null && *app.project_open;
	bool has_more    = false;
	int visible      = list.visible_count();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = palette.scroll + slot;
		if (index < 0 || index >= (int)palette.results.len()) break;
		int id = palette.results[(sz)index];
		if (!palette.enabled_of(id, has_project, has_buffer)) has_more = true;
		ui::SemanticOptions row = ui::semantic_node_options(
			palette::palette_row_widget(index),
			ui::SemanticRole.LIST_ITEM,
			palette.label_of(id),
			list.row_rect(slot, 0.0f)
		);
		char[64] key_buf = { };
		row.key = semantics_index_key("palette.row.", index, &key_buf[0], 64);
		row.parent = list_id;
		row.order = 10 + index;
		if (id >= 0)
		{
			commands::CommandDef def = commands::command_def((commands::CommandId)id);
			row.hint = def.description;
			row.value = def.shortcut;
		}
		row.states = 0;
		if (index == palette.selected) row.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED;
		if (!palette.enabled_of(id, has_project, has_buffer)) row.states |= ui::SEMANTIC_STATE_DISABLED;
		row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(row);
	}
	(void)has_more;
}

fn void semantics_collect_menu(App* app)
{
	menu::Menu* active = semantics_active_menu(app);
	if (!active || !active.open) return;
	Rect panel                = active.panel_rect();
	ui::WidgetId panel_id     = ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 999);
	ui::SemanticOptions popup = ui::semantic_node_options(panel_id, ui::SemanticRole.MENU, "Menu", panel);
	popup.key = "menu";
	popup.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	popup.order = 100;
	popup.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	popup.actions = 0;
	(void)ui::semantic_register(popup);
	int rows = active.rows();
	for (int i = 0; i < rows && i < 32; i++)
	{
		Rect row_rect = ui::menu_list_row_rect(
			panel,
			i,
			(float)ui::px(menu::MENU_PADDING_Y),
			(float)ui::px(menu::MENU_ROW_HEIGHT),
			2.0f
		);
		ui::SemanticOptions row = ui::semantic_node_options(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1000u + (uint)i),
			ui::SemanticRole.MENU_ITEM,
			active.items[i],
			row_rect
		);
		char[64] key_buf = { };
		row.key = semantics_index_key("menu.row.", i, &key_buf[0], 64);
		row.parent = panel_id;
		row.order = 10 + i;
		row.states = 0;
		if (i == active.selected && !active.color_focused) row.states |= ui::SEMANTIC_STATE_FOCUSED;
		if (i == active.selected) row.states |= ui::SEMANTIC_STATE_SELECTED;
		if (!active.enabled[i]) row.states |= ui::SEMANTIC_STATE_DISABLED;
		row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(row);
	}
	if (!active.color_row) return;
	for (int i = 0; i < (int)card::ColorTag.COUNT; i++)
	{
		card::ColorTag tag = (card::ColorTag)i;
		ui::SemanticOptions swatch = ui::semantic_node_options(
			ui::interaction_widget_id((uint)ui::InteractionLayer.POPUP, 1500u + (uint)i),
			ui::SemanticRole.CHECKBOX,
			card::color_tag_label(tag),
			active.swatch_rect(i)
		);
		char[64] key_buf = { };
		swatch.key = semantics_index_key("menu.swatch.", i, &key_buf[0], 64);
		swatch.parent = panel_id;
		swatch.order = 100 + i;
		swatch.states = 0;
		if (active.color_focused && active.color_selected == i) swatch.states |= ui::SEMANTIC_STATE_FOCUSED;
		if (active.color_current == i) swatch.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_TOGGLED;
		swatch.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_TOGGLE
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(swatch);
	}
}