module yun;

import std::math::geometry;
import yun::ai;
import yun::ui;

fn String semantics_index_key(String prefix, int index, char* buffer, int capacity)
{
	int len = 0;
	for (usz i = 0; i < prefix.len && len < capacity - 12; i++)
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
		buffer[len] = digits[i - 1];
		len++;
	}
	return (String)buffer[0:(usz)len];
}

fn void semantics_ai_button(
	ui::WidgetId id,
	String key,
	String name,
	Rect bounds,
	ui::WidgetId parent,
	int order,
	bool enabled,
	bool selected,
	uint actions,
	String hint
)
{
	ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.BUTTON, name, bounds);
	options.key = key;
	options.parent = parent;
	options.order = order;
	options.hint = hint;
	if (!enabled) options.states |= ui::SEMANTIC_STATE_DISABLED;
	if (selected) options.states |= ui::SEMANTIC_STATE_SELECTED;
	options.actions = actions;
	(void)ui::semantic_register(options);
}

fn void semantics_ai_emit_popups(
	App* app,
	AiPanelLayout* layout,
	ai::AiPanel* panel,
	ai::AiPanelSession* session,
	ui::WidgetId panel_id,
	String prompt,
	usz caret
)
{
	if (panel.context_menu_open)
	{
		AiPanelMenuSpec spec;
		Rect menu = ai_panel_context_menu_rect(app, panel, layout, &spec);
		if (spec.count > 0)
		{
			ui::WidgetId popup_id = semantic_app_widget(SEMANTIC_APP_AI_POPUP_LOCAL);
			ui::SemanticOptions root = ui::semantic_node_options(
				popup_id,
				ui::SemanticRole.MENU,
				"AI context menu",
				menu
			);
			root.key = "ai.context_menu";
			root.parent = panel_id;
			root.order = 900;
			root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
			root.actions = 0;
			(void)ui::semantic_register(root);
			for (int i = 0; i < spec.count && i < 12; i++)
			{
				Rect row_rect = ai_panel_menu_row_rect(menu, i);
				ui::SemanticOptions row = ui::semantic_node_options(
					semantic_app_widget(SEMANTIC_APP_AI_POPUP_ROW_LOCAL + (uint)i),
					ui::SemanticRole.MENU_ITEM,
					spec.labels[i],
					row_rect
				);
				row.parent = popup_id;
				row.order = 10 + i;
				if (i
					== panel.context_menu_selected) row.states |= ui::SEMANTIC_STATE_SELECTED
						| ui::SEMANTIC_STATE_FOCUSED;
				if (!spec.enabled[i]) row.states |= ui::SEMANTIC_STATE_DISABLED;
				row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
					| ui::SEMANTIC_ACTION_FOCUS;
				(void)ui::semantic_register(row);
			}
		}
		return;
	}
	if (panel.chooser_open)
	{
		int count = ai_panel_chooser_count(app, panel, session, panel.chooser_kind);
		if (count > 0)
		{
			Rect popup            = ai_panel_chooser_rect(app, layout, count);
			ui::WidgetId popup_id = semantic_app_widget(SEMANTIC_APP_AI_POPUP_LOCAL);
			ui::SemanticOptions root = ui::semantic_node_options(
				popup_id,
				ui::SemanticRole.DIALOG,
				"AI chooser",
				popup
			);
			root.key = "ai.chooser";
			root.parent = panel_id;
			root.order = 900;
			root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
			root.actions = 0;
			(void)ui::semantic_register(root);
			int visible = ai_panel_chooser_visible_rows(count);
			for (int slot = 0; slot < visible; slot++)
			{
				int index = panel.chooser_scroll + slot;
				if (index < 0 || index >= count) break;
				@pool()
				{
					String label       = "";
					String description = "";
					String value       = "";
					if (!ai_panel_chooser_option(
						tmem,
						app,
						panel,
						session,
						panel.chooser_kind,
						index,
						&label,
						&description,
						&value
					)) continue;
					ui::SemanticOptions row = ui::semantic_node_options(
						semantic_app_widget(SEMANTIC_APP_AI_POPUP_ROW_LOCAL + (uint)index),
						ui::SemanticRole.LIST_ITEM,
						label,
						ai_panel_chooser_row_rect(popup, slot, panel.chooser_kind)
					);
					row.parent = popup_id;
					row.order = 10 + index;
					row.hint = description;
					row.value = value;
					if (index
						== panel.chooser_selected) row.states |= ui::SEMANTIC_STATE_SELECTED
							| ui::SEMANTIC_STATE_FOCUSED;
					row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT;
					(void)ui::semantic_register(row);
				};
			}
		}
		return;
	}
	int slash_count = 0;
	if (!ai_panel_slash_visible(app, panel, session, prompt, caret, &slash_count, null, null)) return;
	if (slash_count <= 0) return;
	Rect popup               = ai_panel_slash_popup_rect(layout, slash_count);
	ui::WidgetId popup_id    = semantic_app_widget(SEMANTIC_APP_AI_POPUP_LOCAL);
	ui::SemanticOptions root = ui::semantic_node_options(popup_id, ui::SemanticRole.DIALOG, "Slash commands", popup);
	root.key = "ai.slash";
	root.parent = panel_id;
	root.order = 900;
	root.states = ui::SEMANTIC_STATE_MODAL | ui::SEMANTIC_STATE_ACTIVE;
	root.actions = 0;
	(void)ui::semantic_register(root);
	AiSlashMatch[24] matches = { };
	int match_count          = ai_panel_slash_matches(app, panel, session, prompt, caret, &matches[0], 24);
	ui::OverlayList list     = ai_panel_slash_overlay_list(popup, slash_count);
	int visible              = list.visible_count();
	for (int slot = 0; slot < visible; slot++)
	{
		int index = list.scroll + slot;
		if (index < 0 || index >= match_count) break;
		AiSlashMatch match  = matches[index];
		char[64] key_buffer = { };
		@pool()
		{
			ui::SemanticOptions row = ui::semantic_node_options(
				semantic_app_widget(SEMANTIC_APP_AI_POPUP_ROW_LOCAL + (uint)index),
				ui::SemanticRole.LIST_ITEM,
				string::format(tmem, "/%s", match.name),
				ai_panel_slash_row_rect(popup, slot)
			);
			char[64] key_buf = { };
			row.key = semantics_index_key("ai.slash.", index, &key_buf[0], 64);
			row.parent = popup_id;
			row.order = 10 + index;
			row.value = match.input_hint;
			row.hint = match.description;
			if (index == panel.slash_selected) row.states |= ui::SEMANTIC_STATE_SELECTED | ui::SEMANTIC_STATE_FOCUSED;
			row.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_PRESS | ui::SEMANTIC_ACTION_SELECT
				| ui::SEMANTIC_ACTION_FOCUS;
			(void)ui::semantic_register(row);
		};
		(void)key_buffer;
	}
}