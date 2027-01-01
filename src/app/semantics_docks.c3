module yun;

import std::math::geometry;
import yun::connections;
import yun::project;
import yun::ui;

fn bool semantics_indexed_target_rect(String prefix, int index, Rect* out)
{
	if (index < 0) return false;
	char[64] buffer = { };
	int len         = 0;
	usz limit       = prefix.len < 48 ? prefix.len : 48;
	for (usz i = 0; i < limit; i++)
	{
		buffer[len] = prefix[i];
		len++;
	}
	char[12] digits = { };
	int digits_len  = 0;
	int value       = index;
	if (value == 0)
	{
		digits[digits_len] = '0';
		digits_len++;
	}
	while (value > 0 && digits_len < 10)
	{
		digits[digits_len] = (char)('0' + (value % 10));
		digits_len++;
		value /= 10;
	}
	for (int i = digits_len; i > 0; i--)
	{
		if (len >= 63) break;
		buffer[len] = digits[i - 1];
		len++;
	}
	return ui::interaction_target_rect((String)buffer[0:(usz)len], out);
}

fn bool semantics_target_rect(String name, Rect* out)
{
	return ui::interaction_target_rect(name, out);
}

fn void semantics_emit_text_field(
	ui::WidgetId id,
	String key,
	String name,
	String value,
	String hint,
	Rect bounds,
	ui::WidgetId parent,
	int order,
	bool editable,
	bool focused,
	uint actions
)
{
	ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.TEXT_FIELD, name, bounds);
	options.key = key;
	options.parent = parent;
	options.order = order;
	options.value = value;
	options.hint = hint;
	options.states = ui::SEMANTIC_STATE_MULTILINE;
	if (editable)
	{
		options.states |= ui::SEMANTIC_STATE_EDITABLE;
	}
	else
	{
		options.states |= ui::SEMANTIC_STATE_READ_ONLY;
	}
	if (focused) options.states |= ui::SEMANTIC_STATE_FOCUSED;
	options.actions = actions;
	(void)ui::semantic_register(options);
}

fn void semantics_collect_connections(App* app)
{
	if (!app.connections || !app.connections.open) return;
	connections::Connections* connections = app.connections;
	Rect panel = connections.panel_rect();
	ui::WidgetId panel_id = connections::connections_panel_widget();
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.PANEL, "Connections", panel);
	root.key = "connections";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 220;
	root.states = connections.focused ? ui::SEMANTIC_STATE_FOCUSED : 0;
	root.actions = 0;
	(void)ui::semantic_register(root);
	Rect list_clip           = connections.list_clip_rect(panel);
	ui::WidgetId list_id     = semantic_app_widget(SEMANTIC_APP_CONNECTIONS_LIST_LOCAL);
	ui::SemanticOptions list = ui::semantic_node_options(list_id, ui::SemanticRole.LIST, "Imported modules", list_clip);
	list.key = "connections.list";
	list.parent = panel_id;
	list.order = 10;
	list.actions = 0;
	(void)ui::semantic_register(list);
	int count = (int)connections.rows.len();
	for (int i = connections.scroll; i < count && i < 128; i++)
	{
		connections::ConnectionRow row = connections.rows.get((sz)i);
		if (row.kind != connections::ConnectionRowKind.MODULE) continue;
		Rect row_rect;
		if (!semantics_indexed_target_rect("connections.row.", i, &row_rect)) continue;
		ui::SemanticOptions item = ui::semantic_node_options(
			connections::connections_row_widget(i),
			ui::SemanticRole.LIST_ITEM,
			row.title,
			row_rect
		);
		item.parent = list_id;
		item.order = 20 + i;
		item.value = row.subtitle;
		item.states = i == connections.selected ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		item.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		(void)ui::semantic_register(item);
	}
	Rect detail_rect;
	if (semantics_target_rect("connections.detail", &detail_rect))
	{
		ui::SemanticOptions detail = ui::semantic_node_options(
			connections::connections_detail_widget(),
			ui::SemanticRole.DOCUMENT,
			"Connection details",
			detail_rect
		);
		detail.key = "connections.detail";
		detail.parent = panel_id;
		detail.order = 20;
		detail.value = connections.active_label;
		detail.hint = "Selected module imports and usages";
		detail.states = ui::SEMANTIC_STATE_READ_ONLY | ui::SEMANTIC_STATE_MULTILINE;
		detail.actions = connections.active_label.len > 0 ? ui::SEMANTIC_ACTION_COPY : 0;
		(void)ui::semantic_register(detail);
	}
}

fn void semantics_collect_explorer(App* app)
{
	if (!app.explorer || !app.explorer.open || !app.project) return;
	Explorer* explorer       = app.explorer;
	Rect panel               = explorer.panel_rect();
	ui::WidgetId panel_id    = explorer_panel_widget();
	ui::SemanticOptions root = ui::semantic_node_options(panel_id, ui::SemanticRole.PANEL, "Explorer", panel);
	root.key = "explorer";
	root.parent = semantic_app_widget(SEMANTIC_APP_ROOT_LOCAL);
	root.order = 225;
	root.states = explorer.focused ? ui::SEMANTIC_STATE_FOCUSED : 0;
	root.actions = 0;
	(void)ui::semantic_register(root);
	ui::ScrollList list  = explorer.list_for(app.project);
	ui::WidgetId list_id = semantic_app_widget(SEMANTIC_APP_EXPLORER_LIST_LOCAL);
	ui::SemanticOptions list_node = ui::semantic_node_options(
		list_id,
		ui::SemanticRole.TREE,
		"Project files",
		list.bounds
	);
	list_node.key = "explorer.list";
	list_node.parent = panel_id;
	list_node.order = 10;
	list_node.actions = 0;
	(void)ui::semantic_register(list_node);
	int visible = list.visible_rows();
	for (int slot = 0; slot < visible; slot++)
	{
		int row_index = list.scroll + slot;
		if (row_index < 0 || row_index >= (int)explorer.rows.len()) break;
		Rect row_rect;
		if (!semantics_indexed_target_rect("explorer.row.", row_index, &row_rect)) continue;
		ExplorerRow row = explorer.rows.get((sz)row_index);
		String label    = "";
		String value    = "";
		if (row.kind == ExplorerRowKind.FOLDER && row.index >= 0 && row.index < (int)app.project.folders.len())
		{
			value = (String)app.project.folders[(sz)row.index].path;
			label = semantics_basename(value);
		}
		else if (row.kind == ExplorerRowKind.FILE && row.index >= 0 && row.index < (int)app.project.cards.len())
		{
			label = app.project.cards[(sz)row.index].name;
			value = (String)app.project.cards[(sz)row.index].path;
		}
		ui::SemanticOptions item = ui::semantic_node_options(
			explorer_row_widget(row_index),
			row.kind == ExplorerRowKind.FOLDER ? ui::SemanticRole.TREE_ITEM : ui::SemanticRole.LIST_ITEM,
			label,
			row_rect
		);
		item.parent = list_id;
		item.order = 20 + row_index;
		item.value = value;
		item.states = row_index == explorer.selected_row ? ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED : 0;
		if (row.kind == ExplorerRowKind.FOLDER && row.expanded) item.states |= ui::SEMANTIC_STATE_EXPANDED;
		item.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
			| ui::SEMANTIC_ACTION_FOCUS;
		if (row.kind == ExplorerRowKind.FOLDER)
		{
			if (row.expanded)
			{
				item.actions |= ui::SEMANTIC_ACTION_COLLAPSE;
			}
			else
			{
				item.actions |= ui::SEMANTIC_ACTION_EXPAND;
			}
		}
		(void)ui::semantic_register(item);
	}
}

fn void semantics_collect_workspace_panels(App* app)
{
	semantics_collect_console(app);
	semantics_collect_git(app);
	semantics_collect_connections(app);
	semantics_collect_explorer(app);
}